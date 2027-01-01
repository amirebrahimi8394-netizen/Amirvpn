package dnstt

import (
	"context"
	"crypto/rand"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"net"
	"strconv"
	"sync"
	"sync/atomic"
	"time"
)

const (
	// Framed DNS tunnel packet types (prefixed with 8-byte ClientID).
	pktHandshake byte = 0x01
	pktData      byte = 0x02
	pktPoll      byte = 0x03

	// Lightweight stream commands inside the Noise-encrypted tunnel.
	cmdOpen  byte = 0x01
	cmdData  byte = 0x02
	cmdClose byte = 0x03

	maxDNSChunkPayload = 96
	pollInterval       = 150 * time.Millisecond
)

// Session implements proxy.TunnelOpenerCloser over an encrypted Noise_NK DNS
// TXT tunnel.
type Session struct {
	cfg      Config
	clientID [8]byte
	sendC    *NoiseCipher
	recvC    *NoiseCipher

	ctx    context.Context
	cancel context.CancelFunc

	mu       sync.Mutex
	streams  map[uint32]*tunnelStream
	nextSID  atomic.Uint32
	closed   bool
	sendCh  chan []byte
	closeCh chan struct{}
}

// Connect establishes a Noise_NK_25519_ChaChaPoly_BLAKE2s session over DNS TXT
// queries using cfg.
func Connect(ctx context.Context, cfg Config) (*Session, error) {
	n := cfg.Normalize()
	if err := n.Validate(); err != nil {
		return nil, err
	}
	pubKey, err := n.PubKeyBytes()
	if err != nil {
		return nil, err
	}
	initiator, err := NewNoiseInitiator(pubKey)
	if err != nil {
		return nil, err
	}
	var cid [8]byte
	if _, err := rand.Read(cid[:]); err != nil {
		return nil, fmt.Errorf("generate dnstt client ID: %w", err)
	}
	msg1, err := initiator.WriteMessage1(nil)
	if err != nil {
		return nil, err
	}
	wireReq := make([]byte, 9+len(msg1))
	copy(wireReq[:8], cid[:])
	wireReq[8] = pktHandshake
	copy(wireReq[9:], msg1)

	qname, err := EncodeQueryName(n.Domain, wireReq)
	if err != nil {
		return nil, err
	}
	query, err := BuildTXTQuery(randomQueryID(), qname, uint16(n.MTU))
	if err != nil {
		return nil, err
	}
	respWire, err := Exchange(ctx, n.Transport, n.Resolver, query, n.Timeout)
	if err != nil {
		return nil, fmt.Errorf("dnstt handshake exchange: %w", err)
	}
	respTXT, err := ParseTXTResponse(respWire)
	if err != nil {
		return nil, fmt.Errorf("dnstt handshake DNS response: %w", err)
	}
	sendC, recvC, _, err := initiator.ReadMessage2(respTXT)
	if err != nil {
		return nil, fmt.Errorf("dnstt noise handshake: %w", err)
	}

	sCtx, cancel := context.WithCancel(context.Background())
	s := &Session{
		cfg:      n,
		clientID: cid,
		sendC:    sendC,
		recvC:    recvC,
		ctx:      sCtx,
		cancel:   cancel,
		streams:  make(map[uint32]*tunnelStream),
		sendCh:   make(chan []byte, 64),
		closeCh:  make(chan struct{}),
	}
	go s.pumpLoop()
	return s, nil
}

// OpenTunnel opens a multiplexed stream to authority ("host:port") through the
// encrypted DNS tunnel.
func (s *Session) OpenTunnel(authority string) (net.Conn, error) {
	s.mu.Lock()
	if s.closed {
		s.mu.Unlock()
		return nil, errors.New("dnstt session closed")
	}
	sid := s.nextSID.Add(1)
	local, remote := net.Pipe()
	st := &tunnelStream{
		id:      sid,
		session: s,
		peer:    remote,
		closed:  make(chan struct{}),
	}
	s.streams[sid] = st
	s.mu.Unlock()

	host, portStr, err := net.SplitHostPort(authority)
	if err != nil {
		_ = local.Close()
		_ = remote.Close()
		s.removeStream(sid)
		return nil, fmt.Errorf("invalid target authority %q: %w", authority, err)
	}
	port, err := strconv.Atoi(portStr)
	if err != nil || port < 1 || port > 65535 {
		_ = local.Close()
		_ = remote.Close()
		s.removeStream(sid)
		return nil, fmt.Errorf("invalid target port %q", portStr)
	}

	openPayload := make([]byte, 2+len(host))
	binary.BigEndian.PutUint16(openPayload[:2], uint16(port))
	copy(openPayload[2:], host)
	if err := s.enqueueFrame(cmdOpen, sid, openPayload); err != nil {
		_ = local.Close()
		_ = remote.Close()
		s.removeStream(sid)
		return nil, err
	}
	go st.readLoop()
	return local, nil
}

// Close shuts down the DNS tunnel session and all active streams.
func (s *Session) Close() error {
	s.mu.Lock()
	if s.closed {
		s.mu.Unlock()
		return nil
	}
	s.closed = true
	s.cancel()
	close(s.closeCh)
	for _, st := range s.streams {
		st.closeLocal()
	}
	s.streams = nil
	s.mu.Unlock()
	return nil
}

func (s *Session) removeStream(sid uint32) {
	s.mu.Lock()
	delete(s.streams, sid)
	s.mu.Unlock()
}

func (s *Session) enqueueFrame(cmd byte, sid uint32, payload []byte) error {
	frame := make([]byte, 5+len(payload))
	frame[0] = cmd
	binary.BigEndian.PutUint32(frame[1:5], sid)
	copy(frame[5:], payload)

	ct, err := s.sendC.Encrypt(nil, frame)
	if err != nil {
		return err
	}
	select {
	case s.sendCh <- ct:
		return nil
	case <-s.closeCh:
		return errors.New("dnstt session closed")
	}
}

func (s *Session) pumpLoop() {
	ticker := time.NewTicker(pollInterval)
	defer ticker.Stop()

	for {
		var pktType byte
		var body []byte
		select {
		case <-s.closeCh:
			return
		case ct := <-s.sendCh:
			pktType = pktData
			body = ct
		case <-ticker.C:
			pktType = pktPoll
		}

		wireReq := make([]byte, 9+len(body))
		copy(wireReq[:8], s.clientID[:])
		wireReq[8] = pktType
		copy(wireReq[9:], body)

		qname, err := EncodeQueryName(s.cfg.Domain, wireReq)
		if err != nil {
			continue
		}
		query, err := BuildTXTQuery(randomQueryID(), qname, uint16(s.cfg.MTU))
		if err != nil {
			continue
		}
		respWire, err := Exchange(s.ctx, s.cfg.Transport, s.cfg.Resolver, query, s.cfg.Timeout)
		if err != nil {
			continue
		}
		respTXT, err := ParseTXTResponse(respWire)
		if err != nil || len(respTXT) == 0 {
			continue
		}
		pt, err := s.recvC.Decrypt(nil, respTXT)
		if err != nil || len(pt) < 5 {
			continue
		}
		s.dispatchFrame(pt[0], binary.BigEndian.Uint32(pt[1:5]), pt[5:])
	}
}

func (s *Session) dispatchFrame(cmd byte, sid uint32, payload []byte) {
	s.mu.Lock()
	st := s.streams[sid]
	s.mu.Unlock()
	if st == nil {
		return
	}
	switch cmd {
	case cmdData:
		if len(payload) > 0 {
			_, _ = st.peer.Write(payload)
		}
	case cmdClose:
		st.closeLocal()
		s.removeStream(sid)
	}
}

type tunnelStream struct {
	id        uint32
	session   *Session
	peer      net.Conn
	closeOnce sync.Once
	closed    chan struct{}
}

func (st *tunnelStream) closeLocal() {
	st.closeOnce.Do(func() {
		close(st.closed)
		_ = st.peer.Close()
	})
}

func (st *tunnelStream) readLoop() {
	defer func() {
		_ = st.session.enqueueFrame(cmdClose, st.id, nil)
		st.closeLocal()
		st.session.removeStream(st.id)
	}()
	buf := make([]byte, maxDNSChunkPayload)
	for {
		n, err := st.peer.Read(buf)
		if n > 0 {
			if sendErr := st.session.enqueueFrame(cmdData, st.id, buf[:n]); sendErr != nil {
				return
			}
		}
		if err != nil {
			if !errors.Is(err, io.EOF) {
				return
			}
			return
		}
	}
}
