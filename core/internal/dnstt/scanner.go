package dnstt

import (
	"context"
	"fmt"
	"sort"
	"strings"
	"sync"
	"time"
)

// ResolverCandidate describes a DNS resolver endpoint to probe.
type ResolverCandidate struct {
	Resolver  string `json:"resolver"`
	Transport string `json:"transport"`
	Label     string `json:"label,omitempty"`
}

// ScanResult is the latency probe outcome for one DNS resolver.
type ScanResult struct {
	Resolver  string `json:"resolver"`
	Transport string `json:"transport"`
	Label     string `json:"label,omitempty"`
	LatencyMS int64  `json:"latency_ms"`
	OK        bool   `json:"ok"`
	Error     string `json:"error,omitempty"`
}

// DefaultResolvers returns a curated set of UDP, DoH, and DoT resolvers
// commonly reachable on restricted networks.
func DefaultResolvers() []ResolverCandidate {
	return []ResolverCandidate{
		{Resolver: "1.1.1.1:53", Transport: TransportUDP, Label: "Cloudflare UDP"},
		{Resolver: "8.8.8.8:53", Transport: TransportUDP, Label: "Google UDP"},
		{Resolver: "9.9.9.9:53", Transport: TransportUDP, Label: "Quad9 UDP"},
		{Resolver: "4.2.2.4:53", Transport: TransportUDP, Label: "Level3 UDP"},
		{Resolver: "178.22.122.100:53", Transport: TransportUDP, Label: "Shecan UDP"},
		{Resolver: "185.51.200.2:53", Transport: TransportUDP, Label: "Shecan 2 UDP"},
		{Resolver: "https://1.1.1.1/dns-query", Transport: TransportDoH, Label: "Cloudflare DoH"},
		{Resolver: "https://8.8.8.8/dns-query", Transport: TransportDoH, Label: "Google DoH"},
		{Resolver: "https://dns.quad9.net/dns-query", Transport: TransportDoH, Label: "Quad9 DoH"},
		{Resolver: "1.1.1.1:853", Transport: TransportDoT, Label: "Cloudflare DoT"},
		{Resolver: "8.8.8.8:853", Transport: TransportDoT, Label: "Google DoT"},
	}
}

// ScanResolvers probes candidates in parallel and returns results sorted with
// reachable lowest-latency resolvers first.
func ScanResolvers(ctx context.Context, domain string, candidates []ResolverCandidate, timeout time.Duration) []ScanResult {
	if len(candidates) == 0 {
		candidates = DefaultResolvers()
	}
	if timeout <= 0 {
		timeout = 4 * time.Second
	}
	probeName := strings.TrimSuffix(strings.ToLower(strings.TrimSpace(domain)), ".")
	if probeName == "" {
		probeName = "example.com"
	}

	results := make([]ScanResult, len(candidates))
	var wg sync.WaitGroup
	for i, cand := range candidates {
		wg.Add(1)
		go func(idx int, c ResolverCandidate) {
			defer wg.Done()
			results[idx] = probeResolver(ctx, c, probeName, timeout)
		}(i, cand)
	}
	wg.Wait()

	sort.SliceStable(results, func(i, j int) bool {
		if results[i].OK != results[j].OK {
			return results[i].OK
		}
		if results[i].OK && results[i].LatencyMS != results[j].LatencyMS {
			return results[i].LatencyMS < results[j].LatencyMS
		}
		return i < j
	})
	return results
}

func probeResolver(ctx context.Context, cand ResolverCandidate, probeName string, timeout time.Duration) ScanResult {
	out := ScanResult{
		Resolver:  cand.Resolver,
		Transport: cand.Transport,
		Label:     cand.Label,
	}
	query, err := BuildAQuery(randomQueryID(), probeName)
	if err != nil {
		out.Error = err.Error()
		return out
	}
	start := time.Now()
	resp, err := Exchange(ctx, cand.Transport, cand.Resolver, query, timeout)
	out.LatencyMS = time.Since(start).Milliseconds()
	if err != nil {
		out.Error = err.Error()
		return out
	}
	if len(resp) < 12 {
		out.Error = "truncated DNS response"
		return out
	}
	out.OK = true
	return out
}

// BestResolver returns the fastest reachable resolver from results.
func BestResolver(results []ScanResult) (ScanResult, bool) {
	for _, r := range results {
		if r.OK {
			return r, true
		}
	}
	return ScanResult{}, false
}

// ProbeServer tests whether the configured DNSTT tunnel domain is reachable
// through the configured resolver and transport by sending a Noise_NK message1
// TXT query and measuring the round-trip latency.
func ProbeServer(ctx context.Context, cfg Config) (int64, error) {
	n := cfg.Normalize()
	if err := n.Validate(); err != nil {
		return 0, err
	}
	pubKey, err := n.PubKeyBytes()
	if err != nil {
		return 0, err
	}
	initiator, err := NewNoiseInitiator(pubKey)
	if err != nil {
		return 0, err
	}
	msg1, err := initiator.WriteMessage1(nil)
	if err != nil {
		return 0, err
	}
	qname, err := EncodeQueryName(n.Domain, msg1)
	if err != nil {
		return 0, err
	}
	query, err := BuildTXTQuery(randomQueryID(), qname, uint16(n.MTU))
	if err != nil {
		return 0, err
	}
	start := time.Now()
	resp, err := Exchange(ctx, n.Transport, n.Resolver, query, n.Timeout)
	ms := time.Since(start).Milliseconds()
	if err != nil {
		return ms, err
	}
	if _, err := ParseTXTResponse(resp); err != nil {
		return ms, fmt.Errorf("DNS tunnel response error: %w", err)
	}
	return ms, nil
}
