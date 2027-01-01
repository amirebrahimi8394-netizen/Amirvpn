package dnstt

import (
	"crypto/hmac"
	"crypto/rand"
	"encoding/binary"
	"fmt"
	"hash"
	"sync"

	"golang.org/x/crypto/blake2s"
	"golang.org/x/crypto/chacha20poly1305"
	"golang.org/x/crypto/curve25519"
)

const noiseProtocolName = "Noise_NK_25519_ChaChaPoly_BLAKE2s"

// NoiseCipher provides authenticated ChaCha20-Poly1305 transport encryption
// with an incrementing 64-bit little-endian nonce.
type NoiseCipher struct {
	mu    sync.Mutex
	key   [32]byte
	nonce uint64
}

func newNoiseCipher(key [32]byte) *NoiseCipher {
	return &NoiseCipher{key: key}
}

func (c *NoiseCipher) Encrypt(ad, plaintext []byte) ([]byte, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	aead, err := chacha20poly1305.New(c.key[:])
	if err != nil {
		return nil, err
	}
	var nonce [chacha20poly1305.NonceSize]byte
	binary.LittleEndian.PutUint64(nonce[4:], c.nonce)
	c.nonce++
	return aead.Seal(nil, nonce[:], plaintext, ad), nil
}

func (c *NoiseCipher) Decrypt(ad, ciphertext []byte) ([]byte, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	aead, err := chacha20poly1305.New(c.key[:])
	if err != nil {
		return nil, err
	}
	var nonce [chacha20poly1305.NonceSize]byte
	binary.LittleEndian.PutUint64(nonce[4:], c.nonce)
	c.nonce++
	return aead.Open(nil, nonce[:], ciphertext, ad)
}

// NoiseInitiator implements the client side of Noise_NK_25519_ChaChaPoly_BLAKE2s
// matching the DNSTT Noise handshake:
//
//	<- s (pre-message: server static public key)
//	...
//	-> e, es
//	<- e, ee
type NoiseInitiator struct {
	ck     [32]byte
	h      [32]byte
	k      [32]byte
	hasKey bool
	nonce  uint64

	ePriv [32]byte
	ePub  [32]byte
	rs    [32]byte
}

// NewNoiseInitiator initializes a Noise_NK initiator with the 32-byte server
// static public key.
func NewNoiseInitiator(serverPubKey []byte) (*NoiseInitiator, error) {
	if len(serverPubKey) != 32 {
		return nil, fmt.Errorf("server public key must be 32 bytes")
	}
	n := &NoiseInitiator{}
	copy(n.rs[:], serverPubKey)

	// InitializeSymmetric(protocol_name): len > 32 -> HASH(protocol_name).
	n.h = blake2s.Sum256([]byte(noiseProtocolName))
	n.ck = n.h
	// MixHash(prologue = empty)
	n.mixHash(nil)
	// Pre-message: <- s
	n.mixHash(n.rs[:])
	return n, nil
}

// WriteMessage1 generates the first Noise_NK handshake message (-> e, es).
func (n *NoiseInitiator) WriteMessage1(payload []byte) ([]byte, error) {
	if _, err := rand.Read(n.ePriv[:]); err != nil {
		return nil, fmt.Errorf("generate ephemeral key: %w", err)
	}
	pub, err := curve25519.X25519(n.ePriv[:], curve25519.Basepoint)
	if err != nil {
		return nil, fmt.Errorf("derive ephemeral pubkey: %w", err)
	}
	copy(n.ePub[:], pub)

	// e
	n.mixHash(n.ePub[:])
	// es = DH(e, rs)
	es, err := curve25519.X25519(n.ePriv[:], n.rs[:])
	if err != nil {
		return nil, fmt.Errorf("noise es DH: %w", err)
	}
	n.mixKey(es)

	ct, err := n.encryptAndHash(payload)
	if err != nil {
		return nil, err
	}
	out := make([]byte, 0, len(n.ePub)+len(ct))
	out = append(out, n.ePub[:]...)
	out = append(out, ct...)
	return out, nil
}

// ReadMessage2 processes the server's handshake response (<- e, ee) and returns
// the split send and receive transport ciphers.
func (n *NoiseInitiator) ReadMessage2(msg []byte) (send, recv *NoiseCipher, payload []byte, err error) {
	if len(msg) < 32+chacha20poly1305.Overhead {
		return nil, nil, nil, fmt.Errorf("noise message 2 too short (%d bytes)", len(msg))
	}
	re := msg[:32]
	rest := msg[32:]

	// e
	n.mixHash(re)
	// ee = DH(e, re)
	ee, err := curve25519.X25519(n.ePriv[:], re)
	if err != nil {
		return nil, nil, nil, fmt.Errorf("noise ee DH: %w", err)
	}
	n.mixKey(ee)

	pt, err := n.decryptAndHash(rest)
	if err != nil {
		return nil, nil, nil, fmt.Errorf("noise decrypt message 2: %w", err)
	}
	k1, k2 := hkdf2(n.ck[:], nil)
	return newNoiseCipher(k1), newNoiseCipher(k2), pt, nil
}

func (n *NoiseInitiator) mixHash(data []byte) {
	h, _ := blake2s.New256(nil)
	_, _ = h.Write(n.h[:])
	_, _ = h.Write(data)
	copy(n.h[:], h.Sum(nil))
}

func (n *NoiseInitiator) mixKey(ikm []byte) {
	ck, tempK := hkdf2(n.ck[:], ikm)
	n.ck = ck
	n.k = tempK
	n.hasKey = true
	n.nonce = 0
}

func (n *NoiseInitiator) encryptAndHash(plaintext []byte) ([]byte, error) {
	if !n.hasKey {
		n.mixHash(plaintext)
		return append([]byte(nil), plaintext...), nil
	}
	aead, err := chacha20poly1305.New(n.k[:])
	if err != nil {
		return nil, err
	}
	var nonce [chacha20poly1305.NonceSize]byte
	binary.LittleEndian.PutUint64(nonce[4:], n.nonce)
	n.nonce++
	ct := aead.Seal(nil, nonce[:], plaintext, n.h[:])
	n.mixHash(ct)
	return ct, nil
}

func (n *NoiseInitiator) decryptAndHash(ciphertext []byte) ([]byte, error) {
	if !n.hasKey {
		n.mixHash(ciphertext)
		return append([]byte(nil), ciphertext...), nil
	}
	aead, err := chacha20poly1305.New(n.k[:])
	if err != nil {
		return nil, err
	}
	var nonce [chacha20poly1305.NonceSize]byte
	binary.LittleEndian.PutUint64(nonce[4:], n.nonce)
	n.nonce++
	pt, err := aead.Open(nil, nonce[:], ciphertext, n.h[:])
	if err != nil {
		return nil, err
	}
	n.mixHash(ciphertext)
	return pt, nil
}

func hmacBLAKE2s(key, data []byte) [32]byte {
	mac := hmac.New(func() hash.Hash {
		h, _ := blake2s.New256(nil)
		return h
	}, key)
	_, _ = mac.Write(data)
	var out [32]byte
	copy(out[:], mac.Sum(nil))
	return out
}

func hkdf2(chainingKey, inputKeyMaterial []byte) (out1, out2 [32]byte) {
	tempKey := hmacBLAKE2s(chainingKey, inputKeyMaterial)
	out1 = hmacBLAKE2s(tempKey[:], []byte{0x01})
	buf := make([]byte, 33)
	copy(buf, out1[:])
	buf[32] = 0x02
	out2 = hmacBLAKE2s(tempKey[:], buf)
	return out1, out2
}
