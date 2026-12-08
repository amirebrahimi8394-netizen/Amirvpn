package warp

import (
	"context"
	"crypto/rand"
	"crypto/tls"
	encbinary "encoding/binary"
	"errors"
	"fmt"
	"net"
	"net/netip"
	"sort"
	"sync"
	"time"

	"github.com/quic-go/quic-go"

	"github.com/amirvpn/amirvpn/core/internal/egress"
)

// MasqueServerName is the TLS SNI used by Cloudflare WARP MASQUE endpoints.
const MasqueServerName = "consumer-masque.cloudflareclient.com"

// DefaultCloudflareCIDRs are Cloudflare WARP/MASQUE edge IPv4 ranges.
var DefaultCloudflareCIDRs = []string{
	"162.159.192.0/24",
	"162.159.193.0/24",
	"162.159.195.0/24",
	"162.159.198.0/24",
	"188.114.96.0/24",
	"188.114.97.0/24",
	"188.114.98.0/24",
	"188.114.99.0/24",
}

// DefaultMasquePorts are UDP ports commonly reachable for Cloudflare WARP/MASQUE.
var DefaultMasquePorts = []uint16{443, 500, 1701, 2408, 4500}

// ScanResult reports the probe outcome for one Cloudflare endpoint.
type ScanResult struct {
	Endpoint  string `json:"endpoint"`
	LatencyMS int64  `json:"latency_ms,omitempty"`
	OK        bool   `json:"ok"`
	Error     string `json:"error,omitempty"`
}

// ScanOptions configures ScanEndpoints.
type ScanOptions struct {
	// Candidates overrides the default sampled endpoints when non-empty.
	Candidates []string
	// Pinned is always tested first when non-empty.
	Pinned string
	// Sample is how many random endpoints to test when Candidates is empty (default 12).
	Sample int
	// Concurrency bounds parallel probes (default 6).
	Concurrency int
	// Timeout bounds each individual endpoint probe (default 2.5s).
	Timeout time.Duration
	// Noise controls UDP noise injection during probing.
	Noise egress.NoiseConfig
	// Probe overrides the QUIC probe function (used in unit tests).
	Probe func(ctx context.Context, endpoint string, noise egress.NoiseConfig) (time.Duration, error)
}

// DefaultCandidateEndpoints generates up to sample deduplicated Cloudflare
// endpoint candidates spread across DefaultCloudflareCIDRs.
func DefaultCandidateEndpoints(sample int) []string {
	if sample <= 0 {
		sample = 12
	}
	seeds := []string{
		"162.159.198.1:443",
		"162.159.198.2:443",
		"162.159.192.1:443",
		"188.114.96.1:443",
	}
	seen := make(map[string]bool, sample)
	out := make([]string, 0, sample)
	for _, s := range seeds {
		if len(out) >= sample {
			break
		}
		seen[s] = true
		out = append(out, s)
	}
	var prefixes []netip.Prefix
	for _, cidr := range DefaultCloudflareCIDRs {
		if p, err := netip.ParsePrefix(cidr); err == nil {
			prefixes = append(prefixes, p)
		}
	}
	if len(prefixes) == 0 {
		return out
	}
	for attempts := 0; len(out) < sample && attempts < sample*6; attempts++ {
		p := prefixes[int(scanRandUint32())%len(prefixes)]
		base := p.Addr().As4()
		hostByte := byte(1 + scanRandUint32()%254)
		ip := netip.AddrFrom4([4]byte{base[0], base[1], base[2], hostByte})
		// Favor port 443 (MASQUE) while also sampling alternate ports.
		port := uint16(443)
		if attempts%3 == 2 {
			port = DefaultMasquePorts[int(scanRandUint32())%len(DefaultMasquePorts)]
		}
		ep := netip.AddrPortFrom(ip, port).String()
		if !seen[ep] {
			seen[ep] = true
			out = append(out, ep)
		}
	}
	return out
}

// ScanEndpoints concurrently probes Cloudflare endpoints over QUIC/MASQUE
// (with optional UDP Noise) and returns results sorted with healthy lowest-RTT
// endpoints first.
func ScanEndpoints(ctx context.Context, opts ScanOptions) []ScanResult {
	sample := opts.Sample
	if sample <= 0 {
		sample = 12
	}
	concurrency := opts.Concurrency
	if concurrency <= 0 {
		concurrency = 6
	}
	timeout := opts.Timeout
	if timeout <= 0 {
		timeout = 2500 * time.Millisecond
	}
	probeFn := opts.Probe
	if probeFn == nil {
		probeFn = probeQUICEndpoint
	}

	var candidates []string
	seen := make(map[string]bool)
	if opts.Pinned != "" {
		candidates = append(candidates, opts.Pinned)
		seen[opts.Pinned] = true
	}
	list := opts.Candidates
	if len(list) == 0 {
		list = DefaultCandidateEndpoints(sample)
	}
	for _, ep := range list {
		if ep == "" || seen[ep] {
			continue
		}
		seen[ep] = true
		candidates = append(candidates, ep)
	}

	results := make([]ScanResult, len(candidates))
	sem := make(chan struct{}, concurrency)
	var wg sync.WaitGroup
	for i, ep := range candidates {
		wg.Add(1)
		go func(idx int, endpoint string) {
			defer wg.Done()
			select {
			case sem <- struct{}{}:
				defer func() { <-sem }()
			case <-ctx.Done():
				results[idx] = ScanResult{Endpoint: endpoint, Error: ctx.Err().Error()}
				return
			}
			pCtx, cancel := context.WithTimeout(ctx, timeout)
			defer cancel()
			rtt, err := probeFn(pCtx, endpoint, opts.Noise)
			if err != nil {
				results[idx] = ScanResult{Endpoint: endpoint, Error: err.Error()}
				return
			}
			ms := rtt.Milliseconds()
			if ms < 1 {
				ms = 1
			}
			results[idx] = ScanResult{Endpoint: endpoint, LatencyMS: ms, OK: true}
		}(i, ep)
	}
	wg.Wait()

	sort.SliceStable(results, func(i, j int) bool {
		if results[i].OK != results[j].OK {
			return results[i].OK
		}
		if results[i].OK && results[j].OK {
			return results[i].LatencyMS < results[j].LatencyMS
		}
		return false
	})
	return results
}

// BestEndpoint returns the fastest healthy endpoint from results.
func BestEndpoint(results []ScanResult) (ScanResult, bool) {
	for _, r := range results {
		if r.OK {
			return r, true
		}
	}
	return ScanResult{}, false
}

// probeQUICEndpoint dials a Cloudflare MASQUE endpoint with quic-go over an
// egress-bound UDP socket (with optional Noise packets) and measures RTT.
func probeQUICEndpoint(ctx context.Context, endpoint string, noise egress.NoiseConfig) (time.Duration, error) {
	ap, err := netip.ParseAddrPort(endpoint)
	if err != nil {
		return 0, fmt.Errorf("invalid endpoint %q: %w", endpoint, err)
	}
	pc, err := egress.ListenUDPWithNoise(ap.Addr(), noise)
	if err != nil {
		return 0, err
	}
	defer pc.Close()

	udpAddr := &net.UDPAddr{IP: ap.Addr().AsSlice(), Port: int(ap.Port()), Zone: ap.Addr().Zone()}
	tlsCfg := &tls.Config{
		ServerName: MasqueServerName,
		MinVersion: tls.VersionTLS13,
		NextProtos: []string{"h3"},
	}
	quicCfg := &quic.Config{
		InitialPacketSize: 1200,
		EnableDatagrams:   true,
	}
	start := time.Now()
	conn, err := quic.Dial(ctx, pc, udpAddr, tlsCfg, quicCfg)
	rtt := time.Since(start)
	if err != nil {
		// If the server responded with a TLS/certificate alert, the UDP/QUIC
		// path itself is reachable; timeouts or network errors mean unreachable.
		if errors.Is(err, context.DeadlineExceeded) || errors.Is(err, context.Canceled) {
			return 0, err
		}
		return 0, err
	}
	_ = conn.CloseWithError(0, "")
	return rtt, nil
}

func scanRandUint32() uint32 {
	var b [4]byte
	_, _ = rand.Read(b[:])
	return encbinary.BigEndian.Uint32(b[:])
}
