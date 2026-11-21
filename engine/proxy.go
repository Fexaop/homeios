package lanyard

// An HTTP + SOCKS5 proxy for devices that can't run WireGuard (TVs, consoles,
// locked-down laptops). Both protocols share one port: a first byte of 5 is a
// SOCKS5 greeting, anything else is an HTTP request. Each connection is made
// again with the iPhone's own sockets, exactly like a tunnel device's traffic.

import (
	"bufio"
	"context"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/netip"
	"strconv"
	"strings"
	"sync"
	"time"
)

const (
	proxyHandshake    = 10 * time.Second
	proxyPlainTimeout = 2 * time.Minute

	socksVersion   = 5
	socksConnect   = 1
	socksAssociate = 3

	atypIPv4 = 1
	atypName = 3
	atypIPv6 = 4

	socksUDPIdle = 2 * time.Minute
)

var hotspotClients = netip.MustParsePrefix("172.20.10.0/28")

type proxyServer struct {
	s      *Server
	lns    []net.Listener
	mu     sync.Mutex
	closed bool
	wg     sync.WaitGroup
}

func startProxy(s *Server, hosts []netip.Addr, port int, allowAny bool) (*proxyServer, error) {
	p := &proxyServer{s: s}
	for _, h := range hosts {
		ln, err := net.Listen("tcp", netip.AddrPortFrom(h, uint16(port)).String())
		if err != nil {
			continue
		}
		p.lns = append(p.lns, ln)
	}
	if len(p.lns) == 0 {
		return nil, fmt.Errorf("can't listen on port %d on the hotspot address", port)
	}
	for _, ln := range p.lns {
		p.wg.Add(1)
		go p.acceptLoop(ln, allowAny)
	}
	return p, nil
}

func (p *proxyServer) acceptLoop(ln net.Listener, allowAny bool) {
	defer p.wg.Done()
	for {
		c, err := ln.Accept()
		if err != nil {
			return
		}
		if !allowAny && !isHotspotClient(c.RemoteAddr()) {
			_ = c.Close()
			continue
		}
		if !p.s.track(c) {
			_ = c.Close()
			return
		}
		go func() {
			defer p.s.untrack(c)
			defer c.Close()
			p.serve(c)
		}()
	}
}

func isHotspotClient(a net.Addr) bool {
	ta, ok := a.(*net.TCPAddr)
	if !ok {
		return false
	}
	ip, ok := netip.AddrFromSlice(ta.IP)
	if !ok {
		return false
	}
	return hotspotClients.Contains(ip.Unmap())
}

func (p *proxyServer) serve(c net.Conn) {
	_ = c.SetReadDeadline(time.Now().Add(proxyHandshake))
	br := bufio.NewReaderSize(c, 32<<10)
	first, err := br.Peek(1)
	if err != nil {
		return
	}
	if first[0] == socksVersion {
		p.serveSOCKS(c, br)
	} else {
		p.serveHTTP(c, br)
	}
}

// dial makes the outbound connection from the iPhone. host may be a name.
func (p *proxyServer) dial(host string, port int) (net.Conn, error) {
	ctx, cancel := context.WithTimeout(p.s.ctx, dialTimeout)
	defer cancel()
	return p.s.dial(ctx, "tcp", net.JoinHostPort(host, strconv.Itoa(port)))
}

// ---------- HTTP proxy ----------

func (p *proxyServer) serveHTTP(c net.Conn, br *bufio.Reader) {
	req, err := http.ReadRequest(br)
	if err != nil {
		return
	}
	if req.Method == http.MethodConnect {
		p.httpConnect(c, br, req)
		return
	}
	p.httpForward(c, req)
}

func (p *proxyServer) httpError(c net.Conn, code int) {
	text := http.StatusText(code)
	fmt.Fprintf(c, "HTTP/1.1 %d %s\r\nContent-Type: text/plain\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s\n",
		code, text, len(text)+1, text)
}

func (p *proxyServer) httpConnect(c net.Conn, br *bufio.Reader, req *http.Request) {
	target := req.Host
	if target == "" {
		p.httpError(c, http.StatusBadRequest)
		return
	}
	if _, _, err := net.SplitHostPort(target); err != nil {
		target = net.JoinHostPort(target, "443")
	}
	out, err := p.dialHostPort(target)
	if err != nil {
		p.httpError(c, http.StatusBadGateway)
		return
	}
	if !p.s.track(out) {
		_ = out.Close()
		return
	}
	defer p.s.untrack(out)
	defer out.Close()

	if _, err := io.WriteString(c, "HTTP/1.1 200 Connection Established\r\nProxy-Agent: Lanyard\r\n\r\n"); err != nil {
		return
	}
	_ = c.SetDeadline(time.Time{})
	relay(&bufferedConn{Conn: c, r: br}, out, &p.s.tr)
}

func (p *proxyServer) dialHostPort(target string) (net.Conn, error) {
	ctx, cancel := context.WithTimeout(p.s.ctx, dialTimeout)
	defer cancel()
	return p.s.dial(ctx, "tcp", target)
}

func (p *proxyServer) httpForward(c net.Conn, req *http.Request) {
	target := req.URL.Host
	if target == "" {
		target = req.Host
	}
	if target == "" {
		p.httpError(c, http.StatusBadRequest)
		return
	}
	if _, _, err := net.SplitHostPort(target); err != nil {
		target = net.JoinHostPort(target, "80")
	}
	out, err := p.dialHostPort(target)
	if err != nil {
		p.httpError(c, http.StatusBadGateway)
		return
	}
	if !p.s.track(out) {
		_ = out.Close()
		return
	}
	defer p.s.untrack(out)
	defer out.Close()

	deadline := time.Now().Add(proxyPlainTimeout)
	_ = c.SetDeadline(deadline)
	_ = out.SetDeadline(deadline)

	req.RequestURI = ""
	req.URL.Scheme = "http"
	req.URL.Host = target
	req.Header.Del("Proxy-Connection")
	req.Header.Del("Proxy-Authorization")
	req.Close = true

	// Meter the outbound side: writes are upload, reads are download.
	mo := &meteredConn{Conn: out, reads: &p.s.tr.down, writes: &p.s.tr.up}
	if err := req.Write(mo); err != nil {
		return
	}
	resp, err := http.ReadResponse(bufio.NewReader(mo), req)
	if err != nil {
		p.httpError(c, http.StatusBadGateway)
		return
	}
	defer resp.Body.Close()
	resp.Close = true
	_ = resp.Write(c)
}

// ---------- SOCKS5 ----------

func socksReply(rep byte, bound netip.AddrPort) []byte {
	b := []byte{socksVersion, rep, 0}
	switch {
	case bound.Addr().Is4():
		a := bound.Addr().As4()
		b = append(b, atypIPv4)
		b = append(b, a[:]...)
	case bound.Addr().Is6():
		a := bound.Addr().As16()
		b = append(b, atypIPv6)
		b = append(b, a[:]...)
	default:
		b = append(b, atypIPv4, 0, 0, 0, 0)
	}
	return append(b, byte(bound.Port()>>8), byte(bound.Port()))
}

func readSocksAddr(r io.Reader, atyp byte) (string, int, error) {
	switch atyp {
	case atypIPv4:
		var b [6]byte
		if _, err := io.ReadFull(r, b[:]); err != nil {
			return "", 0, err
		}
		var a [4]byte
		copy(a[:], b[:4])
		return netip.AddrFrom4(a).String(), int(binary.BigEndian.Uint16(b[4:])), nil
	case atypIPv6:
		var b [18]byte
		if _, err := io.ReadFull(r, b[:]); err != nil {
			return "", 0, err
		}
		var a [16]byte
		copy(a[:], b[:16])
		return netip.AddrFrom16(a).String(), int(binary.BigEndian.Uint16(b[16:])), nil
	case atypName:
		var l [1]byte
		if _, err := io.ReadFull(r, l[:]); err != nil {
			return "", 0, err
		}
		if l[0] == 0 {
			return "", 0, errors.New("empty name")
		}
		b := make([]byte, int(l[0])+2)
		if _, err := io.ReadFull(r, b); err != nil {
			return "", 0, err
		}
		host := string(b[:l[0]])
		for i := 0; i < len(host); i++ {
			if host[i] <= ' ' || host[i] > '~' {
				return "", 0, errors.New("bad name")
			}
		}
		return host, int(binary.BigEndian.Uint16(b[l[0]:])), nil
	default:
		return "", 0, fmt.Errorf("unsupported address type %d", atyp)
	}
}

func (p *proxyServer) serveSOCKS(c net.Conn, br *bufio.Reader) {
	fail := func(rep byte) {
		_, _ = c.Write(socksReply(rep, netip.AddrPort{}))
	}

	// Greeting: version, nmethods, methods.
	var head [2]byte
	if _, err := io.ReadFull(br, head[:]); err != nil || head[0] != socksVersion {
		return
	}
	methods := make([]byte, head[1])
	if _, err := io.ReadFull(br, methods); err != nil {
		return
	}
	noAuth := false
	for _, m := range methods {
		if m == 0 {
			noAuth = true
			break
		}
	}
	if !noAuth {
		_, _ = c.Write([]byte{socksVersion, 0xff})
		return
	}
	if _, err := c.Write([]byte{socksVersion, 0}); err != nil {
		return
	}

	// Request: version, command, reserved, address type.
	var req [4]byte
	if _, err := io.ReadFull(br, req[:]); err != nil || req[0] != socksVersion {
		return
	}
	host, port, err := readSocksAddr(br, req[3])
	if err != nil {
		if strings.HasPrefix(err.Error(), "unsupported") {
			fail(8) // address type not supported
		}
		return
	}
	switch req[1] {
	case socksConnect:
		if port == 0 {
			fail(2) // not allowed
			return
		}
		out, derr := p.dial(host, port)
		if derr != nil {
			fail(4) // host unreachable
			return
		}
		if !p.s.track(out) {
			_ = out.Close()
			return
		}
		defer p.s.untrack(out)
		defer out.Close()
		if _, werr := c.Write(socksReply(0, netip.AddrPort{})); werr != nil {
			return
		}
		_ = c.SetDeadline(time.Time{})
		relay(&bufferedConn{Conn: c, r: br}, out, &p.s.tr)
	case socksAssociate:
		p.socksAssociate(c, br)
	default:
		fail(7) // command not supported
	}
}

// parseSocksUDP reads the SOCKS5 UDP request header: RSV RSV FRAG ATYP DST.ADDR DST.PORT DATA.
func parseSocksUDP(b []byte) (host string, port int, payload []byte, ok bool) {
	if len(b) < 4 || b[2] != 0 { // fragments are dropped
		return "", 0, nil, false
	}
	switch b[3] {
	case atypIPv4:
		if len(b) < 10 {
			return "", 0, nil, false
		}
		var a [4]byte
		copy(a[:], b[4:8])
		return netip.AddrFrom4(a).String(), int(binary.BigEndian.Uint16(b[8:10])), b[10:], true
	case atypIPv6:
		if len(b) < 22 {
			return "", 0, nil, false
		}
		var a [16]byte
		copy(a[:], b[4:20])
		return netip.AddrFrom16(a).String(), int(binary.BigEndian.Uint16(b[20:22])), b[22:], true
	case atypName:
		if len(b) < 5 {
			return "", 0, nil, false
		}
		l := int(b[4])
		if l == 0 || len(b) < 5+l+2 {
			return "", 0, nil, false
		}
		return string(b[5 : 5+l]), int(binary.BigEndian.Uint16(b[5+l : 5+l+2])), b[5+l+2:], true
	}
	return "", 0, nil, false
}

func socksUDPHeader(from netip.AddrPort) []byte {
	b := []byte{0, 0, 0}
	if from.Addr().Is4() {
		a := from.Addr().As4()
		b = append(b, atypIPv4)
		b = append(b, a[:]...)
	} else {
		a := from.Addr().As16()
		b = append(b, atypIPv6)
		b = append(b, a[:]...)
	}
	return append(b, byte(from.Port()>>8), byte(from.Port()))
}

func (p *proxyServer) resolveUDP(host string, port int) (netip.AddrPort, error) {
	if ip, err := netip.ParseAddr(host); err == nil {
		ip = ip.Unmap()
		if !ip.Is4() {
			return netip.AddrPort{}, errors.New("SOCKS5 UDP supports IPv4 only")
		}
		return netip.AddrPortFrom(ip, uint16(port)), nil
	}
	ctx, cancel := context.WithTimeout(p.s.ctx, 5*time.Second)
	defer cancel()
	ips, err := net.DefaultResolver.LookupNetIP(ctx, "ip4", host)
	if err != nil {
		return netip.AddrPort{}, err
	}
	if len(ips) == 0 {
		return netip.AddrPort{}, errors.New("name has no IPv4 address")
	}
	return netip.AddrPortFrom(ips[0].Unmap(), uint16(port)), nil
}

// socksAssociate answers UDP ASSOCIATE and relays datagrams until the control
// connection closes or the association sits idle. The client talks to one UDP
// socket of ours; we talk to the internet from one socket, so replies from any
// destination reach the client.
func (p *proxyServer) socksAssociate(c net.Conn, br *bufio.Reader) {
	local, ok := c.LocalAddr().(*net.TCPAddr)
	if !ok || local.IP.To4() == nil {
		_, _ = c.Write(socksReply(1, netip.AddrPort{}))
		return
	}
	relaySock, err := net.ListenUDP("udp4", &net.UDPAddr{IP: local.IP, Port: 0})
	if err != nil {
		_, _ = c.Write(socksReply(1, netip.AddrPort{}))
		return
	}
	if !p.s.track(relaySock) {
		_ = relaySock.Close()
		return
	}
	out, err := net.ListenUDP("udp4", &net.UDPAddr{})
	if err != nil {
		p.s.untrack(relaySock)
		_ = relaySock.Close()
		_, _ = c.Write(socksReply(1, netip.AddrPort{}))
		return
	}
	if !p.s.track(out) {
		p.s.untrack(relaySock)
		_ = relaySock.Close()
		_ = out.Close()
		return
	}
	_ = relaySock.SetReadBuffer(socketBuffer)
	_ = out.SetReadBuffer(socketBuffer)
	_ = out.SetWriteBuffer(socketBuffer)

	bound := relaySock.LocalAddr().(*net.UDPAddr).AddrPort()
	if _, err := c.Write(socksReply(0, bound)); err != nil {
		p.s.untrack(out)
		p.s.untrack(relaySock)
		_ = out.Close()
		_ = relaySock.Close()
		return
	}
	_ = c.SetDeadline(time.Time{})

	done := make(chan struct{})
	var once sync.Once
	stop := func() {
		once.Do(func() {
			close(done)
			_ = relaySock.Close()
			_ = out.Close()
		})
	}
	defer func() {
		stop()
		p.s.untrack(out)
		p.s.untrack(relaySock)
	}()

	var clientMu sync.Mutex
	var client netip.AddrPort

	// The association lives as long as its control connection.
	go func() {
		buf := make([]byte, 1)
		for {
			if _, err := br.Read(buf); err != nil {
				stop()
				return
			}
		}
	}()

	// Client -> internet.
	go func() {
		buf := make([]byte, 65535)
		for {
			_ = relaySock.SetReadDeadline(time.Now().Add(socksUDPIdle))
			n, from, rerr := relaySock.ReadFromUDPAddrPort(buf)
			if rerr != nil {
				stop()
				return
			}
			if n < 4 {
				continue
			}
			clientMu.Lock()
			if !client.IsValid() {
				client = from
			}
			mine := client == from
			clientMu.Unlock()
			if !mine {
				continue
			}
			host, port, payload, ok := parseSocksUDP(buf[:n])
			if !ok || port == 0 {
				continue
			}
			target, rerr := p.resolveUDP(host, port)
			if rerr != nil {
				continue
			}
			if _, werr := out.WriteToUDPAddrPort(payload, target); werr == nil {
				p.s.tr.up.Add(uint64(len(payload)))
			}
		}
	}()

	// Internet -> client.
	go func() {
		buf := make([]byte, 65535)
		for {
			_ = out.SetReadDeadline(time.Now().Add(socksUDPIdle))
			n, from, rerr := out.ReadFromUDPAddrPort(buf)
			if rerr != nil {
				stop()
				return
			}
			clientMu.Lock()
			cl := client
			clientMu.Unlock()
			if !cl.IsValid() {
				continue
			}
			pkt := append(socksUDPHeader(from), buf[:n]...)
			if _, werr := relaySock.WriteToUDPAddrPort(pkt, cl); werr == nil {
				p.s.tr.down.Add(uint64(n))
			}
		}
	}()

	<-done
}

func (p *proxyServer) Close() {
	p.mu.Lock()
	if p.closed {
		p.mu.Unlock()
		return
	}
	p.closed = true
	for _, ln := range p.lns {
		_ = ln.Close()
	}
	p.mu.Unlock()
	p.wg.Wait()
}
