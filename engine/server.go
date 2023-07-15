// Package lanyard is the engine behind the Lanyard app.
//
// wireguard-go decrypts what the devices send, a gVisor userspace TCP/IP stack
// ends their TCP connections and UDP flows, and each one is made again with
// the iPhone's own sockets. So to the carrier the connections come from the
// phone itself, and nothing needs root, a jailbreak or a VPN entitlement.
//
// The architecture follows Tether (github.com/viktor-svirsky/tether, MIT); the
// code here is a trimmed-down, self-contained rewrite.
package lanyard

import (
	"context"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net"
	"net/netip"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"time"

	"golang.zx2c4.com/wireguard/device"
	"gvisor.dev/gvisor/pkg/tcpip"
	"gvisor.dev/gvisor/pkg/tcpip/adapters/gonet"
	"gvisor.dev/gvisor/pkg/tcpip/header"
	"gvisor.dev/gvisor/pkg/tcpip/link/channel"
	"gvisor.dev/gvisor/pkg/tcpip/network/ipv4"
	"gvisor.dev/gvisor/pkg/tcpip/network/ipv6"
	"gvisor.dev/gvisor/pkg/tcpip/stack"
	"gvisor.dev/gvisor/pkg/tcpip/transport/tcp"
	"gvisor.dev/gvisor/pkg/tcpip/transport/udp"
	"gvisor.dev/gvisor/pkg/waiter"
)

const (
	// queueLen is how many packets wait between the stack and wireguard-go,
	// both ways. Past it a packet is dropped, like on a real network card.
	queueLen = 1024
	// maxInFlight caps the TCP connections being dialed at once.
	maxInFlight = 1024
	dialTimeout = 10 * time.Second
	// udpIdle is how long a UDP flow may sit without a datagram before its
	// sockets are closed.
	udpIdle = 2 * time.Minute
	// relayBuf is the copy buffer for each direction of a TCP relay.
	relayBuf = 64 << 10
	// socketBuffer is what we ask the kernel for on each outbound socket.
	socketBuffer = 1 << 20
	nicID        = tcpip.NICID(1)
)

// traffic counts bytes through the tunnel and the proxy together.
type traffic struct {
	up   atomic.Uint64 // device or proxy client -> internet
	down atomic.Uint64 // internet -> device or proxy client
}

// meteredConn counts and remembers reads and writes.
type meteredConn struct {
	net.Conn
	reads, writes *atomic.Uint64
}

func (c *meteredConn) Read(p []byte) (int, error) {
	n, err := c.Conn.Read(p)
	if n > 0 {
		c.reads.Add(uint64(n))
	}
	return n, err
}

func (c *meteredConn) Write(p []byte) (int, error) {
	n, err := c.Conn.Write(p)
	if n > 0 {
		c.writes.Add(uint64(n))
	}
	return n, err
}

func (c *meteredConn) CloseWrite() error {
	if cw, ok := c.Conn.(interface{ CloseWrite() error }); ok {
		return cw.CloseWrite()
	}
	return nil
}

// bufferedConn is a net.Conn whose reads may come from a bufio.Reader that
// already read ahead of the handshake.
type bufferedConn struct {
	net.Conn
	r io.Reader
}

func (c *bufferedConn) Read(p []byte) (int, error) { return c.r.Read(p) }

func (c *bufferedConn) CloseWrite() error {
	if cw, ok := c.Conn.(interface{ CloseWrite() error }); ok {
		return cw.CloseWrite()
	}
	return nil
}

func closeWrite(c net.Conn) {
	if cw, ok := c.(interface{ CloseWrite() error }); ok {
		_ = cw.CloseWrite()
	}
}

// relay copies between a (the client side) and b (the internet side) until
// both directions are done, then closes both. Bytes read from a count as up,
// bytes read from b as down.
func relay(a, b net.Conn, tr *traffic) {
	ca := &meteredConn{Conn: a, reads: &tr.up, writes: &tr.down}
	cb := &meteredConn{Conn: b, reads: &tr.down, writes: &tr.up}
	var wg sync.WaitGroup
	wg.Add(2)
	go func() {
		defer wg.Done()
		_, _ = io.CopyBuffer(ca, cb, make([]byte, relayBuf))
		closeWrite(ca)
	}()
	go func() {
		defer wg.Done()
		_, _ = io.CopyBuffer(cb, ca, make([]byte, relayBuf))
		closeWrite(cb)
	}()
	wg.Wait()
}

// socketControl asks for larger socket buffers on outbound connections. A
// failure is ignored: the defaults still work, just with less headroom on a
// fast cellular link.
func socketControl(network, _ string, c syscall.RawConn) error {
	_ = c.Control(func(fd uintptr) {
		_ = syscall.SetsockoptInt(int(fd), syscall.SOL_SOCKET, syscall.SO_RCVBUF, socketBuffer)
		_ = syscall.SetsockoptInt(int(fd), syscall.SOL_SOCKET, syscall.SO_SNDBUF, socketBuffer)
		if strings.HasPrefix(network, "tcp") {
			_ = syscall.SetsockoptInt(int(fd), syscall.IPPROTO_TCP, syscall.TCP_NODELAY, 1)
		}
	})
	return nil
}

// Server is one running instance of the engine: WireGuard + userspace TCP/IP
// stack + optional HTTP/SOCKS5 proxy.
type Server struct {
	cfg     parsedConfig
	ctx     context.Context
	cancel  context.CancelFunc
	started time.Time
	tr      traffic

	stack  *stack.Stack
	linkEP *channel.Endpoint
	tun    *stackTun
	bind   *hostBind
	dev    *device.Device
	proxy  *proxyServer

	// dial makes the iPhone-side network connection. Tests swap it.
	dial func(ctx context.Context, network, address string) (net.Conn, error)

	mu        sync.Mutex
	closed    bool
	conns     map[io.Closer]struct{}
	peerNames map[string]string // hex public key -> device name
	wg        sync.WaitGroup

	runDone chan struct{}
}

// Start brings up the WireGuard server and the proxy.
func Start(c Config) (*Server, error) {
	pc, err := parseConfig(c)
	if err != nil {
		return nil, err
	}
	ctx, cancel := context.WithCancel(context.Background())
	s := &Server{
		cfg:       pc,
		ctx:       ctx,
		cancel:    cancel,
		started:   time.Now(),
		conns:     map[io.Closer]struct{}{},
		peerNames: map[string]string{},
		runDone:   make(chan struct{}),
	}
	s.dial = func(ctx context.Context, network, address string) (net.Conn, error) {
		d := net.Dialer{Timeout: dialTimeout, KeepAlive: 30 * time.Second, Control: socketControl}
		return d.DialContext(ctx, network, address)
	}
	for _, p := range pc.peers {
		s.peerNames[hex.EncodeToString(p.publicKey[:])] = p.name
	}

	if err := s.startStack(); err != nil {
		cancel()
		return nil, err
	}
	if err := s.startWireGuard(); err != nil {
		_ = s.Close()
		return nil, err
	}
	if pc.proxyPort != 0 {
		px, err := startProxy(s, pc.hosts, pc.proxyPort, pc.allowAny)
		if err != nil {
			_ = s.Close()
			return nil, fmt.Errorf("proxy: %w", err)
		}
		s.proxy = px
	}
	return s, nil
}

func tcpipErr(err tcpip.Error) error {
	if err == nil {
		return nil
	}
	return errors.New(err.String())
}

func (s *Server) startStack() error {
	st := stack.New(stack.Options{
		NetworkProtocols:   []stack.NetworkProtocolFactory{ipv4.NewProtocol, ipv6.NewProtocol},
		TransportProtocols: []stack.TransportProtocolFactory{tcp.NewProtocol, udp.NewProtocol},
	})

	// Bigger windows and SACK keep a single TCP stream fast on a high-latency
	// cellular link; Nagle is off because the client's own stack already
	// batches, and the forwarder adds a second hop.
	sack := tcpip.TCPSACKEnabled(true)
	_ = st.SetTransportProtocolOption(tcp.ProtocolNumber, &sack)
	cubic := tcpip.CongestionControlOption("cubic")
	_ = st.SetTransportProtocolOption(tcp.ProtocolNumber, &cubic)
	moderate := tcpip.TCPModerateReceiveBufferOption(true)
	_ = st.SetTransportProtocolOption(tcp.ProtocolNumber, &moderate)
	delay := tcpip.TCPDelayEnabled(false)
	_ = st.SetTransportProtocolOption(tcp.ProtocolNumber, &delay)
	_ = st.SetTransportProtocolOption(tcp.ProtocolNumber, &tcpip.TCPSendBufferSizeRangeOption{
		Min: 4 << 10, Default: 256 << 10, Max: 4 << 20,
	})
	_ = st.SetTransportProtocolOption(tcp.ProtocolNumber, &tcpip.TCPReceiveBufferSizeRangeOption{
		Min: 4 << 10, Default: 256 << 10, Max: 4 << 20,
	})

	linkEP := channel.New(queueLen, MTU, "")
	if err := tcpipErr(st.CreateNIC(nicID, linkEP)); err != nil {
		return fmt.Errorf("netstack nic: %w", err)
	}
	for _, prefix := range s.cfg.addresses {
		addr := prefix.Addr().Unmap()
		proto := header.IPv4ProtocolNumber
		if addr.Is6() {
			proto = header.IPv6ProtocolNumber
		}
		pa := tcpip.ProtocolAddress{
			Protocol: proto,
			AddressWithPrefix: tcpip.AddressWithPrefix{
				Address:   tcpip.AddrFromSlice(addr.AsSlice()),
				PrefixLen: prefix.Bits(),
			},
		}
		if err := tcpipErr(st.AddProtocolAddress(nicID, pa, stack.AddressProperties{})); err != nil {
			return fmt.Errorf("netstack address %s: %w", prefix, err)
		}
	}
	st.SetRouteTable([]tcpip.Route{
		{Destination: header.IPv4EmptySubnet, NIC: nicID},
		{Destination: header.IPv6EmptySubnet, NIC: nicID},
	})
	// The devices send packets for arbitrary internet addresses. Spoofing lets
	// the stack accept them and lets the forwarders bind endpoints to them.
	_ = st.SetSpoofing(nicID, true)
	_ = st.SetPromiscuousMode(nicID, true)

	tcpFwd := tcp.NewForwarder(st, 0, maxInFlight, s.handleTCP)
	st.SetTransportProtocolHandler(tcp.ProtocolNumber, tcpFwd.HandlePacket)
	udpFwd := udp.NewForwarder(st, s.handleUDP)
	st.SetTransportProtocolHandler(udp.ProtocolNumber, udpFwd.HandlePacket)

	s.stack = st
	s.linkEP = linkEP
	s.tun = newStackTun(linkEP)
	return nil
}

func (s *Server) deviceUAPI(peers []parsedPeer) string {
	var b strings.Builder
	fmt.Fprintf(&b, "private_key=%s\n", hex.EncodeToString(s.cfg.privateKey[:]))
	fmt.Fprintf(&b, "listen_port=%d\n", s.cfg.listenPort)
	b.WriteString(s.peersUAPI(peers))
	return b.String()
}

func (s *Server) peersUAPI(peers []parsedPeer) string {
	var b strings.Builder
	b.WriteString("replace_peers=true\n")
	for _, p := range peers {
		fmt.Fprintf(&b, "public_key=%s\n", hex.EncodeToString(p.publicKey[:]))
		if p.hasPreshared {
			fmt.Fprintf(&b, "preshared_key=%s\n", hex.EncodeToString(p.preshared[:]))
		}
		for _, ip := range p.allowed {
			fmt.Fprintf(&b, "allowed_ip=%s\n", ip.String())
		}
	}
	return b.String()
}

func (s *Server) startWireGuard() error {
	s.bind = newHostBind(s.cfg.hosts)
	logger := device.NewLogger(device.LogLevelError, "lanyard: ")
	s.dev = device.NewDevice(s.tun, s.bind, logger)
	if err := s.dev.IpcSet(s.deviceUAPI(s.cfg.peers)); err != nil {
		return fmt.Errorf("wireguard: %w", err)
	}
	if err := s.dev.Up(); err != nil {
		return fmt.Errorf("wireguard: %w", err)
	}
	return nil
}

// SetPeers replaces the list of allowed devices without dropping the server.
// Existing sessions of peers that stay are kept by wireguard-go where it can.
func (s *Server) SetPeers(peers []Peer) error {
	pp, err := parsePeers(peers)
	if err != nil {
		return err
	}
	s.mu.Lock()
	if s.closed {
		s.mu.Unlock()
		return net.ErrClosed
	}
	dev := s.dev
	s.mu.Unlock()
	if dev == nil {
		return errors.New("server is not running")
	}
	if err := dev.IpcSet(s.peersUAPI(pp)); err != nil {
		return fmt.Errorf("wireguard: %w", err)
	}
	names := make(map[string]string, len(pp))
	for _, p := range pp {
		names[hex.EncodeToString(p.publicKey[:])] = p.name
	}
	s.mu.Lock()
	s.cfg.peers = pp
	s.peerNames = names
	s.mu.Unlock()
	return nil
}

// track registers a connection or socket to close on shutdown. It returns
// false once the server is closing, and the caller must not use c.
func (s *Server) track(c io.Closer) bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.closed {
		return false
	}
	s.conns[c] = struct{}{}
	s.wg.Add(1)
	return true
}

func (s *Server) untrack(c io.Closer) {
	s.mu.Lock()
	if _, ok := s.conns[c]; ok {
		delete(s.conns, c)
	}
	s.mu.Unlock()
	s.wg.Done()
}

// Close stops the proxy, the WireGuard device and the userspace stack, and
// unblocks every relay still running.
func (s *Server) Close() error {
	s.cancel()
	s.mu.Lock()
	if s.closed {
		s.mu.Unlock()
		return nil
	}
	s.closed = true
	conns := make([]io.Closer, 0, len(s.conns))
	for c := range s.conns {
		conns = append(conns, c)
	}
	s.mu.Unlock()

	for _, c := range conns {
		_ = c.Close()
	}
	if s.proxy != nil {
		s.proxy.Close()
	}
	if s.dev != nil {
		s.dev.Close()
	}
	if s.stack != nil {
		s.stack.Close()
	}
	s.wg.Wait()
	s.closeDone()
	return nil
}

// Wait blocks until Close has finished. It is handy for the command-line
// driver.
func (s *Server) Wait() { <-s.runDone }

// Done is closed when the server has been closed.
func (s *Server) Done() <-chan struct{} { return s.runDone }

func (s *Server) closeDone() {
	select {
	case <-s.runDone:
	default:
		close(s.runDone)
	}
}

func addrFromTcpip(a tcpip.Address) netip.Addr {
	addr, _ := netip.AddrFromSlice(a.AsSlice())
	return addr.Unmap()
}

func (s *Server) handleTCP(r *tcp.ForwarderRequest) {
	id := r.ID()
	target := netip.AddrPortFrom(addrFromTcpip(id.LocalAddress), id.LocalPort)
	if !target.IsValid() || target.Port() == 0 {
		r.Complete(true)
		return
	}
	var wq waiter.Queue
	ep, err := r.CreateEndpoint(&wq)
	if err != nil {
		r.Complete(true)
		return
	}
	r.Complete(false) // SYN-ACK goes back now; the dial runs while it travels
	client := gonet.NewTCPConn(&wq, ep)
	if !s.track(client) {
		_ = client.Close()
		return
	}
	defer s.untrack(client)

	ctx, cancel := context.WithTimeout(s.ctx, dialTimeout)
	out, derr := s.dial(ctx, "tcp", target.String())
	cancel()
	if derr != nil {
		_ = client.Close()
		return
	}
	if !s.track(out) {
		_ = out.Close()
		_ = client.Close()
		return
	}
	defer s.untrack(out)
	relay(client, out, &s.tr)
	_ = out.Close()
	_ = client.Close()
}

// handleUDP runs on the stack's packet path, so it only creates the endpoint
// and hands the flow to a goroutine.
func (s *Server) handleUDP(r *udp.ForwarderRequest) bool {
	id := r.ID()
	target := netip.AddrPortFrom(addrFromTcpip(id.LocalAddress), id.LocalPort)
	if !target.IsValid() || target.Port() == 0 {
		return false
	}
	var wq waiter.Queue
	ep, err := r.CreateEndpoint(&wq)
	if err != nil {
		return false
	}
	client := gonet.NewUDPConn(&wq, ep)
	if !s.track(client) {
		_ = client.Close()
		return true
	}
	go func() {
		defer s.untrack(client)
		defer client.Close()

		ctx, cancel := context.WithTimeout(s.ctx, dialTimeout)
		d := net.Dialer{Control: socketControl}
		out, derr := d.DialContext(ctx, "udp", target.String())
		cancel()
		if derr != nil {
			return
		}
		defer out.Close()
		if !s.track(out) {
			return
		}
		defer s.untrack(out)

		done := make(chan struct{}, 2)
		go func() {
			buf := make([]byte, 64<<10)
			for {
				_ = client.SetReadDeadline(time.Now().Add(udpIdle))
				n, rerr := client.Read(buf)
				if rerr != nil {
					done <- struct{}{}
					return
				}
				if _, werr := out.Write(buf[:n]); werr != nil {
					done <- struct{}{}
					return
				}
				s.tr.up.Add(uint64(n))
			}
		}()
		go func() {
			buf := make([]byte, 64<<10)
			for {
				_ = out.SetReadDeadline(time.Now().Add(udpIdle))
				n, rerr := out.Read(buf)
				if rerr != nil {
					done <- struct{}{}
					return
				}
				if _, werr := client.Write(buf[:n]); werr != nil {
					done <- struct{}{}
					return
				}
				s.tr.down.Add(uint64(n))
			}
		}()
		<-done
		_ = client.Close()
		_ = out.Close()
		<-done
	}()
	return true
}

// PeerStats is one configured device as the WireGuard device reports it.
type PeerStats struct {
	Key       string `json:"key"`
	Name      string `json:"name,omitempty"`
	Rx        uint64 `json:"rx"`
	Tx        uint64 `json:"tx"`
	Handshake int64  `json:"handshake"`
}

// Stats is what the app polls each second.
type Stats struct {
	Up    uint64      `json:"up"`
	Down  uint64      `json:"down"`
	Since int64       `json:"since"`
	Peers []PeerStats `json:"peers"`
	Proxy bool        `json:"proxy"`
}

func (s *Server) Stats() Stats {
	st := Stats{
		Up:    s.tr.up.Load(),
		Down:  s.tr.down.Load(),
		Since: s.started.Unix(),
		Peers: []PeerStats{},
		Proxy: s.proxy != nil,
	}
	s.mu.Lock()
	dev := s.dev
	names := make(map[string]string, len(s.peerNames))
	for k, v := range s.peerNames {
		names[k] = v
	}
	s.mu.Unlock()
	if dev == nil {
		return st
	}
	raw, err := dev.IpcGet()
	if err != nil {
		return st
	}
	var cur *PeerStats
	for _, line := range strings.Split(raw, "\n") {
		k, v, ok := strings.Cut(line, "=")
		if !ok {
			continue
		}
		switch k {
		case "public_key":
			st.Peers = append(st.Peers, PeerStats{Key: v, Name: names[v]})
			cur = &st.Peers[len(st.Peers)-1]
		case "rx_bytes":
			if cur != nil {
				cur.Rx, _ = strconv.ParseUint(v, 10, 64)
			}
		case "tx_bytes":
			if cur != nil {
				cur.Tx, _ = strconv.ParseUint(v, 10, 64)
			}
		case "last_handshake_time_sec":
			if cur != nil {
				cur.Handshake, _ = strconv.ParseInt(v, 10, 64)
			}
		}
	}
	return st
}

// Version is reported through the C API so the app can show it.
const Version = "0.1.0"
