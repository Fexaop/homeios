package lanyard

import (
	"bufio"
	"encoding/binary"
	"encoding/hex"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"strings"
	"testing"
	"time"
)

func testKey(seed byte) string {
	var k [32]byte
	for i := range k {
		k[i] = seed + byte(i*7+1)
	}
	return hex.EncodeToString(k[:])
}

func freePort(t *testing.T, network string) int {
	t.Helper()
	if network == "udp" {
		pc, err := net.ListenPacket("udp4", "127.0.0.1:0")
		if err != nil {
			t.Fatal(err)
		}
		port := pc.LocalAddr().(*net.UDPAddr).Port
		pc.Close()
		return port
	}
	ln, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	port := ln.Addr().(*net.TCPAddr).Port
	ln.Close()
	return port
}

func TestParseConfigDefaults(t *testing.T) {
	pc, err := parseConfig(Config{
		PrivateKey: testKey(1),
		Hosts:      []string{"172.20.10.1", "172.20.10.1"},
		Peers: []Peer{{
			PublicKey:  testKey(2),
			AllowedIPs: []string{"10.66.66.2/32"},
			Name:       " iPad ",
		}},
	})
	if err != nil {
		t.Fatal(err)
	}
	if pc.listenPort != DefaultListenPort || pc.proxyPort != DefaultProxyPort {
		t.Fatalf("ports = %d/%d", pc.listenPort, pc.proxyPort)
	}
	if len(pc.hosts) != 1 || pc.hosts[0].String() != "172.20.10.1" {
		t.Fatalf("hosts = %v", pc.hosts)
	}
	if got := pc.addresses[0].String(); got != DefaultAddress {
		t.Fatalf("address = %s", got)
	}
	if len(pc.peers) != 1 || pc.peers[0].name != "iPad" {
		t.Fatalf("peers = %+v", pc.peers)
	}
}

func TestParseConfigErrors(t *testing.T) {
	good := Config{PrivateKey: testKey(1), Hosts: []string{"172.20.10.1"}}
	cases := map[string]func(*Config){
		"bad key":        func(c *Config) { c.PrivateKey = "abc" },
		"no hosts":       func(c *Config) { c.Hosts = nil },
		"bad host":       func(c *Config) { c.Hosts = []string{"nope"} },
		"bad port":       func(c *Config) { c.ListenPort = 70000 },
		"bad proxy port": func(c *Config) { c.ProxyPort = 70000 },
		"bad address":    func(c *Config) { c.Addresses = []string{"10.0.0.1/99"} },
		"no allowed IPs": func(c *Config) { c.Peers = []Peer{{PublicKey: testKey(2)}} },
		"bad peer key":   func(c *Config) { c.Peers = []Peer{{PublicKey: "zz", AllowedIPs: []string{"10.66.66.2/32"}}} },
		"duplicate peer": func(c *Config) {
			c.Peers = []Peer{
				{PublicKey: testKey(2), AllowedIPs: []string{"10.66.66.2/32"}},
				{PublicKey: testKey(2), AllowedIPs: []string{"10.66.66.3/32"}},
			}
		},
	}
	for name, mutate := range cases {
		c := good
		mutate(&c)
		if _, err := parseConfig(c); err == nil {
			t.Errorf("%s: expected an error", name)
		}
	}
}

func TestStartStopAndSetPeers(t *testing.T) {
	cfg := Config{
		PrivateKey:     testKey(1),
		Hosts:          []string{"127.0.0.1"},
		ListenPort:     freePort(t, "udp"),
		ProxyPort:      -1,
		AllowAnyClient: true,
		Peers: []Peer{{
			PublicKey:  testKey(2),
			AllowedIPs: []string{"10.66.66.2/32"},
			Name:       "first",
		}},
	}
	srv, err := Start(cfg)
	if err != nil {
		t.Fatal(err)
	}
	defer srv.Close()

	st := srv.Stats()
	if st.Proxy || len(st.Peers) != 1 || st.Peers[0].Name != "first" {
		t.Fatalf("stats after start = %+v", st)
	}
	pub3, _ := parseKey(testKey(3))
	if err := srv.SetPeers([]Peer{{
		PublicKey:  hex.EncodeToString(pub3[:]),
		AllowedIPs: []string{"10.66.66.3/32"},
		Name:       "second",
	}}); err != nil {
		t.Fatal(err)
	}
	st = srv.Stats()
	if len(st.Peers) != 1 || st.Peers[0].Key != hex.EncodeToString(pub3[:]) || st.Peers[0].Name != "second" {
		t.Fatalf("stats after SetPeers = %+v", st)
	}
	if err := srv.Close(); err != nil {
		t.Fatal(err)
	}
	if err := srv.SetPeers(nil); err == nil {
		t.Fatal("SetPeers after Close should fail")
	}
}

func startProxyForTest(t *testing.T) (proxyAddr string, srv *Server) {
	t.Helper()
	proxyPort := freePort(t, "tcp")
	srv, err := Start(Config{
		PrivateKey:     testKey(9),
		Hosts:          []string{"127.0.0.1"},
		ListenPort:     freePort(t, "udp"),
		ProxyPort:      proxyPort,
		AllowAnyClient: true,
	})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { srv.Close() })
	return fmt.Sprintf("127.0.0.1:%d", proxyPort), srv
}

func dialSOCKS(t *testing.T, proxyAddr, host string, port int) net.Conn {
	t.Helper()
	c, err := net.DialTimeout("tcp", proxyAddr, 2*time.Second)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { c.Close() })
	_ = c.SetDeadline(time.Now().Add(5 * time.Second))
	if _, err := c.Write([]byte{5, 1, 0}); err != nil {
		t.Fatal(err)
	}
	var greeting [2]byte
	if _, err := io.ReadFull(c, greeting[:]); err != nil || greeting != [2]byte{5, 0} {
		t.Fatalf("greeting = %v, %v", greeting, err)
	}
	req := []byte{5, 1, 0}
	if ip, err := netip.ParseAddr(host); err == nil && ip.Is4() {
		a := ip.As4()
		req = append(req, atypIPv4)
		req = append(req, a[:]...)
	} else {
		req = append(req, atypName, byte(len(host)))
		req = append(req, host...)
	}
	req = binary.BigEndian.AppendUint16(req, uint16(port))
	if _, err := c.Write(req); err != nil {
		t.Fatal(err)
	}
	var rep [10]byte
	if _, err := io.ReadFull(c, rep[:]); err != nil {
		t.Fatal(err)
	}
	if rep[0] != 5 || rep[1] != 0 || rep[3] != atypIPv4 {
		t.Fatalf("SOCKS reply = %v", rep)
	}
	return c
}

func TestProxyHTTPAndSOCKS(t *testing.T) {
	origin := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		fmt.Fprint(w, "hello from origin")
	}))
	defer origin.Close()
	originHostPort := strings.TrimPrefix(origin.URL, "http://")
	originHost, originPortStr, _ := net.SplitHostPort(originHostPort)
	var originPort int
	fmt.Sscanf(originPortStr, "%d", &originPort)

	proxyAddr, srv := startProxyForTest(t)

	t.Run("socks5 connect ip", func(t *testing.T) {
		c := dialSOCKS(t, proxyAddr, originHost, originPort)
		fmt.Fprintf(c, "GET / HTTP/1.1\r\nHost: %s\r\nConnection: close\r\n\r\n", originHostPort)
		resp, err := http.ReadResponse(bufio.NewReader(c), nil)
		if err != nil {
			t.Fatal(err)
		}
		body, _ := io.ReadAll(resp.Body)
		if string(body) != "hello from origin" {
			t.Fatalf("body = %q", body)
		}
	})

	t.Run("socks5 connect domain", func(t *testing.T) {
		c := dialSOCKS(t, proxyAddr, "localhost", originPort)
		fmt.Fprintf(c, "GET / HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")
		resp, err := http.ReadResponse(bufio.NewReader(c), nil)
		if err != nil {
			t.Fatal(err)
		}
		body, _ := io.ReadAll(resp.Body)
		if string(body) != "hello from origin" {
			t.Fatalf("body = %q", body)
		}
	})

	t.Run("http proxy", func(t *testing.T) {
		c, err := net.DialTimeout("tcp", proxyAddr, 2*time.Second)
		if err != nil {
			t.Fatal(err)
		}
		defer c.Close()
		_ = c.SetDeadline(time.Now().Add(5 * time.Second))
		fmt.Fprintf(c, "GET %s/ HTTP/1.1\r\nHost: %s\r\nProxy-Connection: keep-alive\r\n\r\n", origin.URL, originHostPort)
		resp, err := http.ReadResponse(bufio.NewReader(c), nil)
		if err != nil {
			t.Fatal(err)
		}
		body, _ := io.ReadAll(resp.Body)
		if string(body) != "hello from origin" {
			t.Fatalf("body = %q", body)
		}
	})

	t.Run("http connect", func(t *testing.T) {
		c, err := net.DialTimeout("tcp", proxyAddr, 2*time.Second)
		if err != nil {
			t.Fatal(err)
		}
		defer c.Close()
		_ = c.SetDeadline(time.Now().Add(5 * time.Second))
		fmt.Fprintf(c, "CONNECT %s HTTP/1.1\r\nHost: %s\r\n\r\n", originHostPort, originHostPort)
		br := bufio.NewReader(c)
		resp, err := http.ReadResponse(br, &http.Request{Method: http.MethodConnect})
		if err != nil || resp.StatusCode != 200 {
			t.Fatalf("CONNECT response = %v, %v", resp, err)
		}
		fmt.Fprintf(c, "GET / HTTP/1.1\r\nHost: %s\r\nConnection: close\r\n\r\n", originHostPort)
		resp, err = http.ReadResponse(br, nil)
		if err != nil {
			t.Fatal(err)
		}
		body, _ := io.ReadAll(resp.Body)
		if string(body) != "hello from origin" {
			t.Fatalf("body = %q", body)
		}
	})

	t.Run("socks5 udp associate", func(t *testing.T) {
		echo, err := net.ListenUDP("udp4", &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1)})
		if err != nil {
			t.Fatal(err)
		}
		defer echo.Close()
		go func() {
			buf := make([]byte, 2048)
			for {
				n, from, err := echo.ReadFromUDP(buf)
				if err != nil {
					return
				}
				_, _ = echo.WriteToUDP(append([]byte("echo:"), buf[:n]...), from)
			}
		}()

		c, err := net.DialTimeout("tcp", proxyAddr, 2*time.Second)
		if err != nil {
			t.Fatal(err)
		}
		defer c.Close()
		_ = c.SetDeadline(time.Now().Add(5 * time.Second))
		c.Write([]byte{5, 1, 0})
		var greeting [2]byte
		io.ReadFull(c, greeting[:])
		c.Write([]byte{5, 3, 0, 1, 0, 0, 0, 0, 0, 0})
		var rep [10]byte
		if _, err := io.ReadFull(c, rep[:]); err != nil {
			t.Fatal(err)
		}
		if rep[1] != 0 {
			t.Fatalf("associate reply = %v", rep)
		}
		relay := &net.UDPAddr{IP: net.IP(rep[4:8]), Port: int(binary.BigEndian.Uint16(rep[8:10]))}
		u, err := net.DialUDP("udp4", nil, relay)
		if err != nil {
			t.Fatal(err)
		}
		defer u.Close()
		_ = u.SetDeadline(time.Now().Add(5 * time.Second))
		echoAddr := echo.LocalAddr().(*net.UDPAddr)
		hdr := []byte{0, 0, 0, 1, 127, 0, 0, 1}
		var p [2]byte
		binary.BigEndian.PutUint16(p[:], uint16(echoAddr.Port))
		hdr = append(hdr, p[:]...)
		u.Write(append(hdr, []byte("ping")...))
		buf := make([]byte, 2048)
		n, err := u.Read(buf)
		if err != nil {
			t.Fatal(err)
		}
		if got := string(buf[10:n]); got != "echo:ping" {
			t.Fatalf("udp reply = %q (packet %v)", got, buf[:n])
		}
	})

	t.Run("non hotspot client refused", func(t *testing.T) {
		// allowAny is false by default, and 127.0.0.1 isn't in 172.20.10.0/28,
		// so the proxy must hang up on us without serving anything.
		if isHotspotClient(&net.TCPAddr{IP: net.IPv4(127, 0, 0, 1), Port: 1}) {
			t.Fatal("loopback must not count as a hotspot client")
		}
		if !isHotspotClient(&net.TCPAddr{IP: net.IPv4(172, 20, 10, 2), Port: 1}) {
			t.Fatal("a hotspot client must be allowed")
		}
		port := freePort(t, "tcp")
		other, err := Start(Config{
			PrivateKey: testKey(10),
			Hosts:      []string{"127.0.0.1"},
			ListenPort: freePort(t, "udp"),
			ProxyPort:  port,
		})
		if err != nil {
			t.Fatal(err)
		}
		defer other.Close()
		c, err := net.DialTimeout("tcp", fmt.Sprintf("127.0.0.1:%d", port), 2*time.Second)
		if err != nil {
			return // refused at the door is fine too
		}
		defer c.Close()
		_ = c.SetDeadline(time.Now().Add(2 * time.Second))
		_, _ = c.Write([]byte{5, 1, 0})
		var b [1]byte
		if _, err := c.Read(b[:]); err == nil {
			t.Fatal("proxy answered a non-hotspot client")
		}
	})

	st := srv.Stats()
	if !st.Proxy || st.Up == 0 || st.Down == 0 {
		t.Fatalf("stats = %+v", st)
	}
}
