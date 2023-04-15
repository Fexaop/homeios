package lanyard

import (
	"encoding/hex"
	"errors"
	"fmt"
	"net/netip"
	"strings"
)

const (
	DefaultListenPort = 51820
	DefaultProxyPort  = 8118
	DefaultAddress    = "10.66.66.1/24"
	// MTU matches the MTU in the client config the app writes. WireGuard adds at
	// most 80 bytes of overhead to the hotspot's 1500 byte MTU.
	MTU = 1420
)

// Peer is one WireGuard device the app lets in.
type Peer struct {
	PublicKey    string   `json:"publicKey"`
	PresharedKey string   `json:"presharedKey,omitempty"`
	AllowedIPs   []string `json:"allowedIPs"`
	Name         string   `json:"name,omitempty"`
}

// Config is what the iOS app hands the engine, as JSON.
type Config struct {
	PrivateKey string   `json:"privateKey"`
	Addresses  []string `json:"addresses,omitempty"`
	Hosts      []string `json:"hosts"`
	ListenPort int      `json:"listenPort,omitempty"`
	// ProxyPort is where the HTTP/SOCKS5 proxy listens. Zero means the default;
	// a negative value turns the proxy off.
	ProxyPort      int    `json:"proxyPort,omitempty"`
	Peers          []Peer `json:"peers,omitempty"`
	AllowAnyClient bool   `json:"allowAnyClient,omitempty"`
}

type parsedPeer struct {
	publicKey    [32]byte
	preshared    [32]byte
	hasPreshared bool
	allowed      []netip.Prefix
	name         string
}

type parsedConfig struct {
	privateKey [32]byte
	addresses  []netip.Prefix
	hosts      []netip.Addr
	listenPort int
	proxyPort  int // 0 means no proxy
	peers      []parsedPeer
	allowAny   bool
}

func parseKey(s string) ([32]byte, error) {
	var k [32]byte
	b, err := hex.DecodeString(strings.TrimSpace(s))
	if err != nil || len(b) != 32 {
		return k, errors.New("a WireGuard key must be 32 bytes of hex")
	}
	copy(k[:], b)
	return k, nil
}

func parsePeers(peers []Peer) ([]parsedPeer, error) {
	out := make([]parsedPeer, 0, len(peers))
	seen := make(map[[32]byte]bool, len(peers))
	for i, p := range peers {
		var pp parsedPeer
		key, err := parseKey(p.PublicKey)
		if err != nil {
			return nil, fmt.Errorf("peer %d: %w", i+1, err)
		}
		if seen[key] {
			return nil, fmt.Errorf("peer %d: duplicate public key", i+1)
		}
		seen[key] = true
		pp.publicKey = key
		if p.PresharedKey != "" {
			psk, err := parseKey(p.PresharedKey)
			if err != nil {
				return nil, fmt.Errorf("peer %d: preshared key: %w", i+1, err)
			}
			pp.preshared = psk
			pp.hasPreshared = true
		}
		if len(p.AllowedIPs) == 0 {
			return nil, fmt.Errorf("peer %d: no allowed IPs", i+1)
		}
		for _, s := range p.AllowedIPs {
			prefix, err := netip.ParsePrefix(strings.TrimSpace(s))
			if err != nil {
				return nil, fmt.Errorf("peer %d: allowed IP %q: %w", i+1, s, err)
			}
			pp.allowed = append(pp.allowed, prefix.Masked())
		}
		pp.name = strings.TrimSpace(p.Name)
		out = append(out, pp)
	}
	return out, nil
}

func parseConfig(c Config) (parsedConfig, error) {
	var pc parsedConfig
	key, err := parseKey(c.PrivateKey)
	if err != nil {
		return pc, fmt.Errorf("server private key: %w", err)
	}
	pc.privateKey = key

	addresses := c.Addresses
	if len(addresses) == 0 {
		addresses = []string{DefaultAddress}
	}
	for _, s := range addresses {
		prefix, err := netip.ParsePrefix(strings.TrimSpace(s))
		if err != nil {
			return pc, fmt.Errorf("tunnel address %q: %w", s, err)
		}
		// Keep the host bits: 10.66.66.1/24 is the address the stack assigns
		// itself, while the /24 is its on-link prefix.
		pc.addresses = append(pc.addresses, prefix)
	}

	seenHost := map[netip.Addr]bool{}
	for _, s := range c.Hosts {
		addr, err := netip.ParseAddr(strings.TrimSpace(s))
		if err != nil {
			return pc, fmt.Errorf("listen address %q: %w", s, err)
		}
		addr = addr.Unmap()
		if !seenHost[addr] {
			seenHost[addr] = true
			pc.hosts = append(pc.hosts, addr)
		}
	}
	if len(pc.hosts) == 0 {
		return pc, errors.New("no listen address: turn Personal Hotspot on first")
	}

	pc.listenPort = c.ListenPort
	if pc.listenPort == 0 {
		pc.listenPort = DefaultListenPort
	}
	if pc.listenPort < 1 || pc.listenPort > 65535 {
		return pc, fmt.Errorf("WireGuard port %d is out of range", pc.listenPort)
	}

	switch {
	case c.ProxyPort == 0:
		pc.proxyPort = DefaultProxyPort
	case c.ProxyPort < 0:
		pc.proxyPort = 0
	case c.ProxyPort > 65535:
		return pc, fmt.Errorf("proxy port %d is out of range", c.ProxyPort)
	default:
		pc.proxyPort = c.ProxyPort
	}

	peers, err := parsePeers(c.Peers)
	if err != nil {
		return pc, err
	}
	pc.peers = peers
	pc.allowAny = c.AllowAnyClient
	return pc, nil
}
