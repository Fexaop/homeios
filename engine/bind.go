package lanyard

// hostBind is a wireguard-go conn.Bind that listens only on the addresses it is
// given: the iPhone's Personal Hotspot address. It never listens on cellular or
// on a Wi-Fi network the phone happens to be on. The shape follows Tether's
// bind.go (MIT), trimmed down to the essentials.

import (
	"context"
	"errors"
	"net"
	"net/netip"
	"sync"
	"syscall"

	"golang.zx2c4.com/wireguard/conn"
)

type endpoint struct{ netip.AddrPort }

func (e endpoint) ClearSrc()           {}
func (e endpoint) SrcToString() string { return "" }
func (e endpoint) DstToString() string { return e.AddrPort.String() }
func (e endpoint) DstToBytes() []byte  { b, _ := e.AddrPort.MarshalBinary(); return b }
func (e endpoint) DstIP() netip.Addr   { return e.AddrPort.Addr() }
func (e endpoint) SrcIP() netip.Addr   { return netip.Addr{} }

type hostBind struct {
	hosts []netip.Addr

	mu    sync.Mutex
	conns []*net.UDPConn
}

func newHostBind(hosts []netip.Addr) *hostBind {
	return &hostBind{hosts: hosts}
}

func reuseAddrControl(_, _ string, c syscall.RawConn) error {
	var serr error
	if err := c.Control(func(fd uintptr) {
		serr = syscall.SetsockoptInt(int(fd), syscall.SOL_SOCKET, syscall.SO_REUSEADDR, 1)
	}); err != nil {
		return err
	}
	return serr
}

// Open listens on every host, all on port. Port 0 picks a free one.
func (b *hostBind) Open(port uint16) ([]conn.ReceiveFunc, uint16, error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	if len(b.conns) > 0 {
		return nil, 0, conn.ErrBindAlreadyOpen
	}
	lc := net.ListenConfig{Control: reuseAddrControl}
	var fns []conn.ReceiveFunc
	var opened []*net.UDPConn
	fail := func(err error) ([]conn.ReceiveFunc, uint16, error) {
		for _, c := range opened {
			c.Close()
		}
		return nil, 0, err
	}
	for _, host := range b.hosts {
		pc, err := lc.ListenPacket(context.Background(), "udp", netip.AddrPortFrom(host, port).String())
		if err != nil {
			return fail(err)
		}
		c := pc.(*net.UDPConn)
		if port == 0 {
			port = uint16(c.LocalAddr().(*net.UDPAddr).Port)
		}
		opened = append(opened, c)
		fns = append(fns, b.receiveOn(c))
	}
	b.conns = opened
	return fns, port, nil
}

func (b *hostBind) receiveOn(c *net.UDPConn) conn.ReceiveFunc {
	return func(packets [][]byte, sizes []int, eps []conn.Endpoint) (int, error) {
		n, from, err := c.ReadFromUDPAddrPort(packets[0])
		if err != nil {
			return 0, err
		}
		sizes[0] = n
		eps[0] = endpoint{netip.AddrPortFrom(from.Addr().Unmap(), from.Port())}
		return 1, nil
	}
}

// Close is called by wireguard-go before every rebind, not just at shutdown,
// so it only closes the sockets and leaves the bind usable for Open.
func (b *hostBind) Close() error {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.closeAll()
}

func (b *hostBind) closeAll() error {
	var err error
	for _, c := range b.conns {
		if e := c.Close(); e != nil && !errors.Is(e, net.ErrClosed) {
			err = errors.Join(err, e)
		}
	}
	b.conns = nil
	return err
}

func (b *hostBind) Send(bufs [][]byte, ep conn.Endpoint) error {
	e, ok := ep.(endpoint)
	if !ok {
		return conn.ErrWrongEndpointType
	}
	b.mu.Lock()
	if len(b.conns) == 0 {
		b.mu.Unlock()
		return net.ErrClosed
	}
	var c *net.UDPConn
	for _, cand := range b.conns {
		la := cand.LocalAddr().(*net.UDPAddr).AddrPort()
		if la.Addr().Is4() == e.Addr().Is4() {
			c = cand
			break
		}
	}
	if c == nil {
		c = b.conns[0]
	}
	b.mu.Unlock()
	for _, buf := range bufs {
		if _, err := c.WriteToUDPAddrPort(buf, e.AddrPort); err != nil {
			return err
		}
	}
	return nil
}

func (b *hostBind) ParseEndpoint(s string) (conn.Endpoint, error) {
	ap, err := netip.ParseAddrPort(s)
	if err != nil {
		return nil, err
	}
	return endpoint{ap}, nil
}

func (b *hostBind) SetMark(uint32) error { return nil }
func (b *hostBind) BatchSize() int       { return 1 }
