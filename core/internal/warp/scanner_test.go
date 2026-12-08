package warp

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/amirvpn/amirvpn/core/internal/egress"
)

func TestDefaultCandidateEndpoints(t *testing.T) {
	eps := DefaultCandidateEndpoints(10)
	if len(eps) != 10 {
		t.Fatalf("got %d endpoints, want 10", len(eps))
	}
	seen := make(map[string]bool)
	for _, ep := range eps {
		if seen[ep] {
			t.Fatalf("duplicate endpoint %q", ep)
		}
		seen[ep] = true
	}
}

func TestScanEndpointsSortsByLatency(t *testing.T) {
	latencies := map[string]time.Duration{
		"162.159.198.1:443": 180 * time.Millisecond,
		"162.159.198.2:443": 45 * time.Millisecond,
		"188.114.96.1:443":  95 * time.Millisecond,
	}
	results := ScanEndpoints(context.Background(), ScanOptions{
		Candidates: []string{
			"162.159.198.1:443",
			"162.159.192.99:443",
			"162.159.198.2:443",
			"188.114.96.1:443",
		},
		Concurrency: 4,
		Noise:       egress.DefaultNoiseConfig(),
		Probe: func(_ context.Context, endpoint string, _ egress.NoiseConfig) (time.Duration, error) {
			if d, ok := latencies[endpoint]; ok {
				return d, nil
			}
			return 0, errors.New("timeout")
		},
	})
	if len(results) != 4 {
		t.Fatalf("got %d results, want 4", len(results))
	}
	best, ok := BestEndpoint(results)
	if !ok {
		t.Fatal("expected a healthy best endpoint")
	}
	if best.Endpoint != "162.159.198.2:443" || best.LatencyMS != 45 {
		t.Fatalf("best = %+v, want 162.159.198.2:443 at 45ms", best)
	}
	if results[3].OK {
		t.Fatalf("expected failed endpoint last, got %+v", results[3])
	}
}
