// Package dnstt implements an emergency DNS tunnel client (DNSTT-compatible
// DNS TXT transport + Noise_NK_25519_ChaChaPoly_BLAKE2s encryption + resolver
// scanner) using only Go standard library and already-bundled crypto/net
// packages.
package dnstt

import (
	"encoding/hex"
	"fmt"
	"net"
	"net/url"
	"strconv"
	"strings"
	"time"
)

const (
	TransportUDP = "udp"
	TransportDoH = "doh"
	TransportDoT = "dot"

	DefaultMTU     = 1232
	MinMTU         = 512
	MaxMTU         = 1400
	DefaultTimeout = 12 * time.Second
)

// Config holds the user settings for an emergency DNSTT tunnel.
type Config struct {
	// Domain is the authoritative NS tunnel domain (e.g. "t.example.com").
	Domain string `json:"domain,omitempty"`
	// PubKey is the server's 32-byte Curve25519 public key in hex (64 hex chars).
	PubKey string `json:"pubkey,omitempty"`
	// Transport is "udp", "doh", or "dot". Empty defaults to "udp".
	Transport string `json:"transport,omitempty"`
	// Resolver is the DNS resolver address or URL:
	//   udp: "8.8.8.8:53" (or "8.8.8.8", port 53 assumed)
	//   doh: "https://1.1.1.1/dns-query"
	//   dot: "1.1.1.1:853" or "tls://1.1.1.1:853"
	Resolver string `json:"resolver,omitempty"`
	// MTU bounds the UDP/DNS packet payload size (default 1232).
	MTU int `json:"mtu,omitempty"`
	// Timeout bounds DNS exchanges and handshakes.
	Timeout time.Duration `json:"-"`
}

// Configured reports whether the minimum fields (Domain and PubKey) are set.
func (c Config) Configured() bool {
	return strings.TrimSpace(c.Domain) != "" && strings.TrimSpace(c.PubKey) != ""
}

// Normalize returns a cleaned copy of c with defaults applied.
func (c Config) Normalize() Config {
	out := c
	out.Domain = strings.TrimSuffix(strings.ToLower(strings.TrimSpace(c.Domain)), ".")
	out.PubKey = strings.ToLower(strings.TrimSpace(c.PubKey))
	out.Transport = normalizeTransport(c.Transport, c.Resolver)
	out.Resolver = normalizeResolver(out.Transport, c.Resolver)
	if out.MTU < MinMTU || out.MTU > MaxMTU {
		out.MTU = DefaultMTU
	}
	if out.Timeout <= 0 {
		out.Timeout = DefaultTimeout
	}
	return out
}

func normalizeTransport(t, resolver string) string {
	switch strings.ToLower(strings.TrimSpace(t)) {
	case TransportDoH:
		return TransportDoH
	case TransportDoT:
		return TransportDoT
	case TransportUDP:
		return TransportUDP
	default:
		r := strings.ToLower(strings.TrimSpace(resolver))
		switch {
		case strings.HasPrefix(r, "https://") || strings.HasPrefix(r, "http://"):
			return TransportDoH
		case strings.HasPrefix(r, "tls://"):
			return TransportDoT
		default:
			return TransportUDP
		}
	}
}

func normalizeResolver(transport, raw string) string {
	r := strings.TrimSpace(raw)
	switch transport {
	case TransportDoH:
		if r == "" {
			return "https://1.1.1.1/dns-query"
		}
		if !strings.HasPrefix(r, "https://") && !strings.HasPrefix(r, "http://") {
			return "https://" + r + "/dns-query"
		}
		return r
	case TransportDoT:
		r = strings.TrimPrefix(r, "tls://")
		if r == "" {
			return "1.1.1.1:853"
		}
		if _, _, err := net.SplitHostPort(r); err != nil {
			return net.JoinHostPort(r, "853")
		}
		return r
	default:
		if r == "" {
			return "8.8.8.8:53"
		}
		if _, _, err := net.SplitHostPort(r); err != nil {
			return net.JoinHostPort(r, "53")
		}
		return r
	}
}

// Validate checks that c has a valid tunnel domain, 32-byte hex public key,
// transport, and resolver.
func (c Config) Validate() error {
	n := c.Normalize()
	if n.Domain == "" {
		return fmt.Errorf("dnstt domain is required")
	}
	if !isValidDomain(n.Domain) {
		return fmt.Errorf("invalid dnstt domain %q", n.Domain)
	}
	if _, err := n.PubKeyBytes(); err != nil {
		return err
	}
	switch n.Transport {
	case TransportUDP, TransportDoT:
		if _, _, err := net.SplitHostPort(n.Resolver); err != nil {
			return fmt.Errorf("invalid %s resolver %q: %w", n.Transport, n.Resolver, err)
		}
	case TransportDoH:
		u, err := url.Parse(n.Resolver)
		if err != nil || (u.Scheme != "https" && u.Scheme != "http") || u.Host == "" {
			return fmt.Errorf("invalid DoH resolver URL %q", n.Resolver)
		}
	default:
		return fmt.Errorf("invalid dnstt transport %q", n.Transport)
	}
	return nil
}

// PubKeyBytes decodes the 64-character hex Curve25519 public key.
func (c Config) PubKeyBytes() ([]byte, error) {
	raw := strings.TrimSpace(c.PubKey)
	if len(raw) != 64 {
		return nil, fmt.Errorf("dnstt public key must be 64 hex characters (got %d)", len(raw))
	}
	b, err := hex.DecodeString(raw)
	if err != nil || len(b) != 32 {
		return nil, fmt.Errorf("dnstt public key must be valid hex: %w", err)
	}
	return b, nil
}

// ParseURI parses a one-line DNSTT URI into Config:
//
//	dnstt://<64-hex-pubkey>@<domain>?transport=udp&resolver=8.8.8.8:53&mtu=1232
//	dnstt://<domain>?pubkey=<64-hex-pubkey>&transport=doh&resolver=https://1.1.1.1/dns-query
func ParseURI(raw string) (Config, error) {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return Config{}, fmt.Errorf("empty dnstt URI")
	}
	if !strings.HasPrefix(strings.ToLower(raw), "dnstt://") {
		return Config{}, fmt.Errorf("URI must start with dnstt://")
	}
	u, err := url.Parse(raw)
	if err != nil {
		return Config{}, fmt.Errorf("parse dnstt URI: %w", err)
	}
	q := u.Query()
	pubkey := ""
	if u.User != nil {
		pubkey = u.User.Username()
	}
	if pubkey == "" {
		pubkey = q.Get("pubkey")
	}
	if pubkey == "" {
		pubkey = q.Get("key")
	}
	domain := strings.TrimSpace(u.Hostname())
	if domain == "" {
		domain = strings.TrimSpace(q.Get("domain"))
	}
	transport := q.Get("transport")
	if transport == "" {
		transport = q.Get("type")
	}
	resolver := q.Get("resolver")
	if resolver == "" {
		resolver = q.Get("dns")
	}
	mtu := DefaultMTU
	if v := strings.TrimSpace(q.Get("mtu")); v != "" {
		if parsed, err := strconv.Atoi(v); err == nil {
			mtu = parsed
		}
	}
	cfg := Config{
		Domain:    domain,
		PubKey:    pubkey,
		Transport: transport,
		Resolver:  resolver,
		MTU:       mtu,
	}.Normalize()
	if err := cfg.Validate(); err != nil {
		return Config{}, err
	}
	return cfg, nil
}

func isValidDomain(d string) bool {
	if len(d) < 3 || len(d) > 200 || !strings.Contains(d, ".") {
		return false
	}
	labels := strings.Split(d, ".")
	for _, lbl := range labels {
		if len(lbl) == 0 || len(lbl) > 63 {
			return false
		}
		for i := 0; i < len(lbl); i++ {
			ch := lbl[i]
			ok := (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9') || ch == '-' || ch == '_'
			if !ok {
				return false
			}
		}
	}
	return true
}
