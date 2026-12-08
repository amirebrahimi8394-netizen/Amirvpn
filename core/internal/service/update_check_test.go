package service

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/amirvpn/amirvpn/core/internal/version"
)

func TestCheckLatestRelease(t *testing.T) {
	prev := version.Current
	version.Current = "0.1.0"
	defer func() { version.Current = prev }()

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(map[string]any{
			"tag_name":     "v0.2.0",
			"name":         "Amirvpn v0.2.0",
			"body":         "New UI and TUN improvements",
			"html_url":     "https://github.com/amirebrahimi8394-netizen/Amirvpn/releases/tag/v0.2.0",
			"published_at": "2026-12-08T10:00:00Z",
			"assets": []map[string]any{
				{
					"name":                 "Amirvpn-0.2.0-Windows-x64.zip",
					"browser_download_url": "https://github.com/amirebrahimi8394-netizen/Amirvpn/releases/download/v0.2.0/Amirvpn-0.2.0-Windows-x64.zip",
				},
				{
					"name":                 "Amirvpn-0.2.0-Linux-x64.tar.gz",
					"browser_download_url": "https://github.com/amirebrahimi8394-netizen/Amirvpn/releases/download/v0.2.0/Amirvpn-0.2.0-Linux-x64.tar.gz",
				},
				{
					"name":                 "Amirvpn-0.2.0-Android-arm64-v8a.apk",
					"browser_download_url": "https://github.com/amirebrahimi8394-netizen/Amirvpn/releases/download/v0.2.0/Amirvpn-0.2.0-Android-arm64-v8a.apk",
				},
			},
		})
	}))
	defer srv.Close()

	t.Setenv(updateAPIURLEnv, srv.URL)
	d := &Daemon{}
	got, err := d.CheckLatestRelease(context.Background())
	if err != nil {
		t.Fatalf("CheckLatestRelease failed: %v", err)
	}
	if !got.UpdateAvailable {
		t.Fatalf("expected UpdateAvailable=true for 0.2.0 > 0.1.0, got %+v", got)
	}
	if got.LatestVersion != "0.2.0" || got.TagName != "v0.2.0" {
		t.Fatalf("unexpected version fields: %+v", got)
	}
	if got.AssetName == "" || got.DownloadURL == "" {
		t.Fatalf("expected matched platform asset, got %+v", got)
	}
}

func TestCheckLatestReleaseUpToDate(t *testing.T) {
	prev := version.Current
	version.Current = "0.2.0"
	defer func() { version.Current = prev }()

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(map[string]any{
			"tag_name": "v0.2.0",
			"name":     "Amirvpn v0.2.0",
			"html_url": "https://github.com/amirebrahimi8394-netizen/Amirvpn/releases/tag/v0.2.0",
		})
	}))
	defer srv.Close()

	t.Setenv(updateAPIURLEnv, srv.URL)
	d := &Daemon{}
	got, err := d.CheckLatestRelease(context.Background())
	if err != nil {
		t.Fatalf("CheckLatestRelease failed: %v", err)
	}
	if got.UpdateAvailable {
		t.Fatalf("expected UpdateAvailable=false when versions match, got %+v", got)
	}
}
