package service

import (
	"context"
	"crypto/tls"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"runtime"
	"strings"
	"time"

	"github.com/amirvpn/amirvpn/core/internal/controlplane"
	"github.com/amirvpn/amirvpn/core/internal/update"
	"github.com/amirvpn/amirvpn/core/internal/version"
)

const (
	// latestReleaseAPIURL is the GitHub Releases API endpoint for Amirvpn.
	latestReleaseAPIURL = "https://api.github.com/repos/amirebrahimi8394-netizen/Amirvpn/releases/latest"
	// updateAPIURLEnv lets tests point GET /api/update/check at a local server.
	updateAPIURLEnv = "AMIRVPN_UPDATE_API_URL"
	// maxReleaseAPIBody bounds the JSON response from GitHub's release API.
	maxReleaseAPIBody = 1 << 20
)

// UpdateCheckResult is returned by GET /api/update/check so the app can show
// an in-app update banner/section whenever a newer GitHub Release exists.
type UpdateCheckResult struct {
	CurrentVersion  string `json:"current_version"`
	LatestVersion   string `json:"latest_version"`
	UpdateAvailable bool   `json:"update_available"`
	TagName         string `json:"tag_name,omitempty"`
	ReleaseName     string `json:"release_name,omitempty"`
	ReleaseNotes    string `json:"release_notes,omitempty"`
	HTMLURL         string `json:"html_url,omitempty"`
	PublishedAt     string `json:"published_at,omitempty"`
	AssetName       string `json:"asset_name,omitempty"`
	DownloadURL     string `json:"download_url,omitempty"`
	CanSelfUpdate   bool   `json:"can_self_update"`
}

type githubRelease struct {
	TagName     string `json:"tag_name"`
	Name        string `json:"name"`
	Body        string `json:"body"`
	HTMLURL     string `json:"html_url"`
	PublishedAt string `json:"published_at"`
	Draft       bool   `json:"draft"`
	Prerelease  bool   `json:"prerelease"`
	Assets      []struct {
		Name               string `json:"name"`
		BrowserDownloadURL string `json:"browser_download_url"`
	} `json:"assets"`
}

// The desktop app's updates (internal/update): the app finds a newer
// release and asks its core to download it (POST /api/update/download) and,
// once downloaded, to install it (POST /api/update/install); the status
// carries the progress (StatusView.Update). Only the program on this
// computer may ask, with the local token.

// UpdateTransports are the ways an update downloads, in order: through the
// proxy while it is on, as the proxy's clients connect (waking it, and
// routed), since GitHub may be blocked; then directly.
func (d *Daemon) UpdateTransports() []http.RoundTripper {
	var out []http.RoundTripper
	if engine := d.currentEngine(); engine != nil {
		out = append(out, &http.Transport{
			Proxy: nil,
			DialContext: func(_ context.Context, _, address string) (net.Conn, error) {
				return engine.routed.OpenTunnel(address)
			},
			TLSClientConfig:     &tls.Config{MinVersion: tls.VersionTLS12},
			TLSHandshakeTimeout: 30 * time.Second,
			ForceAttemptHTTP2:   true,
		})
	}
	return append(out, controlplane.Transport())
}

// handleUpdateCheck queries GitHub's latest release API (via proxy first when
// connected, then direct) and reports whether a newer version is available.
func (s *dashboardServer) handleUpdateCheck(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := context.WithTimeout(r.Context(), 20*time.Second)
	defer cancel()
	res, err := s.d.CheckLatestRelease(ctx)
	if err != nil {
		writeError(w, http.StatusBadGateway, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, res)
}

// CheckLatestRelease checks GitHub Releases for a version newer than version.Current.
func (d *Daemon) CheckLatestRelease(ctx context.Context) (UpdateCheckResult, error) {
	apiURL := strings.TrimSpace(os.Getenv(updateAPIURLEnv))
	if apiURL == "" {
		apiURL = latestReleaseAPIURL
	}
	rel, err := d.fetchLatestRelease(ctx, apiURL)
	if err != nil {
		return UpdateCheckResult{}, err
	}
	latest := strings.TrimPrefix(strings.TrimSpace(rel.TagName), "v")
	assetName, downloadURL := pickReleaseAsset(rel, runtime.GOOS, runtime.GOARCH)
	return UpdateCheckResult{
		CurrentVersion:  version.Current,
		LatestVersion:   latest,
		UpdateAvailable: latest != "" && version.Newer(latest, version.Current),
		TagName:         rel.TagName,
		ReleaseName:     rel.Name,
		ReleaseNotes:    rel.Body,
		HTMLURL:         rel.HTMLURL,
		PublishedAt:     rel.PublishedAt,
		AssetName:       assetName,
		DownloadURL:     downloadURL,
		CanSelfUpdate:   d.Updater != nil,
	}, nil
}

func (d *Daemon) fetchLatestRelease(ctx context.Context, apiURL string) (githubRelease, error) {
	var lastErr error
	for _, tr := range d.UpdateTransports() {
		client := &http.Client{Transport: tr, Timeout: 15 * time.Second}
		req, err := http.NewRequestWithContext(ctx, http.MethodGet, apiURL, nil)
		if err != nil {
			return githubRelease{}, err
		}
		req.Header.Set("Accept", "application/vnd.github+json")
		req.Header.Set("User-Agent", "Amirvpn/"+version.Current)
		resp, err := client.Do(req)
		if err != nil {
			lastErr = err
			continue
		}
		body, readErr := io.ReadAll(io.LimitReader(resp.Body, maxReleaseAPIBody))
		resp.Body.Close()
		if readErr != nil {
			lastErr = readErr
			continue
		}
		if resp.StatusCode == http.StatusNotFound {
			return githubRelease{}, nil
		}
		if resp.StatusCode != http.StatusOK {
			lastErr = fmt.Errorf("github releases API returned HTTP %d", resp.StatusCode)
			continue
		}
		var rel githubRelease
		if err := json.Unmarshal(body, &rel); err != nil {
			return githubRelease{}, fmt.Errorf("decoding release metadata: %w", err)
		}
		return rel, nil
	}
	if lastErr != nil {
		return githubRelease{}, lastErr
	}
	return githubRelease{}, fmt.Errorf("no transport available to check updates")
}

func pickReleaseAsset(rel githubRelease, goos, goarch string) (name, url string) {
	var want []string
	switch goos {
	case "windows":
		want = []string{"windows-setup-x64.exe", "windows-x64.zip", ".exe", ".zip"}
	case "android":
		want = []string{"android-arm64-v8a.apk", "android-universal.apk", ".apk"}
	case "linux":
		if goarch == "arm64" {
			want = []string{"linux-arm64.tar.gz", ".tar.gz"}
		} else {
			want = []string{"linux-x64.tar.gz", "linux-amd64.tar.gz", ".tar.gz"}
		}
	default:
		want = []string{".zip", ".tar.gz"}
	}
	for _, suffix := range want {
		for _, a := range rel.Assets {
			if strings.HasSuffix(strings.ToLower(a.Name), suffix) {
				return a.Name, a.BrowserDownloadURL
			}
		}
	}
	return "", ""
}

// handleUpdateDownload accepts a version and an optional manifest source.
func (s *dashboardServer) handleUpdateDownload(w http.ResponseWriter, r *http.Request) {
	m := s.updater(w, r)
	if m == nil {
		return
	}
	var in struct {
		Version string         `json:"version"`
		Source  *update.Source `json:"source,omitempty"`
	}
	if !readJSON(w, r, &in) {
		return
	}
	var err error
	if in.Source == nil {
		err = m.Download(in.Version)
	} else {
		err = m.DownloadFrom(in.Version, *in.Source)
	}
	if err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, m.Status())
}

// handleUpdateInstall installs the downloaded {"version": "1.2.3"}; "pid"
// is the app's process, which quits once this answers, and "args" are its
// arguments for the next start. The proxy comes back on after the update
// if it is on now.
func (s *dashboardServer) handleUpdateInstall(w http.ResponseWriter, r *http.Request) {
	m := s.updater(w, r)
	if m == nil {
		return
	}
	var in struct {
		Version string   `json:"version"`
		PID     int      `json:"pid"`
		Args    []string `json:"args"`
	}
	if !readJSON(w, r, &in) {
		return
	}
	if err := m.Install(update.InstallRequest{Version: in.Version, PID: in.PID, Args: in.Args, On: s.d.IsOn()}); err != nil {
		writeError(w, http.StatusConflict, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, m.Status())
}

// updater returns the daemon's updater, or answers why there is none.
func (s *dashboardServer) updater(w http.ResponseWriter, r *http.Request) *update.Manager {
	if !s.d.hasLocalToken(r) {
		writeError(w, http.StatusForbidden, "only the app on this computer can update it")
		return nil
	}
	if s.d.Updater == nil {
		writeError(w, http.StatusConflict, "this copy does not update itself; download the new version instead")
		return nil
	}
	return s.d.Updater
}
