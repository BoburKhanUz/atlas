// Package sealing encrypts the few secrets that live in the database (the
// admins' authenticator secrets; the Telegram bot's token, ADR 0026):
// AES-256-GCM under a key derived (HKDF-SHA-256) from the session encryption
// key the server already requires (SESSION_ENC_KEY, plus the decrypt-only
// keys of a staged rotation), so a copy of the database alone gives none of
// them, and no further secret has to be deployed. Each use derives its own
// key from its own label, and the additional data binds a value to its
// place: copied to another row it does not decrypt.
//
//	v1.<keyId>.<nonce>.<ciphertext+tag>   (unpadded base64url; keyId: 8 hex digits)
package sealing

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/hkdf"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"strings"
)

const version = "v1"

// Keys are the session encryption keys (session.Keys' shape), 32 bytes each.
type Keys struct {
	Active      []byte
	DecryptOnly [][]byte
}

// Box seals and opens the values of one use.
type Box struct {
	label string
	keys  Keys
}

// New is the Box of the use that label names. A label never changes: the
// values sealed under it would no longer open.
func New(label string, keys Keys) Box { return Box{label: label, keys: keys} }

func (b Box) derive(sessionKey []byte) []byte {
	key, err := hkdf.Key(sha256.New, sessionKey, nil, b.label, 32)
	if err != nil {
		panic("sealing: derive the key: " + err.Error()) // only for a length HKDF cannot give
	}
	return key
}

func keyTag(key []byte) string {
	sum := sha256.Sum256(key)
	return hex.EncodeToString(sum[:4])
}

func aead(key []byte) cipher.AEAD {
	block, err := aes.NewCipher(key)
	if err != nil {
		panic("sealing: " + err.Error()) // keys are 32 bytes (derived)
	}
	g, err := cipher.NewGCM(block)
	if err != nil {
		panic("sealing: " + err.Error())
	}
	return g
}

// Seal encrypts secret with the active key, bound to place.
func (b Box) Seal(secret []byte, place string) []byte {
	key := b.derive(b.keys.Active)
	g := aead(key)
	nonce := make([]byte, g.NonceSize())
	rand.Read(nonce) // never fails (crypto/rand aborts the program instead)
	enc := base64.RawURLEncoding
	return []byte(strings.Join([]string{
		version, keyTag(key), enc.EncodeToString(nonce), enc.EncodeToString(g.Seal(nil, nonce, secret, []byte(place))),
	}, "."))
}

// Open decrypts a stored value. stale is true when a decrypt-only key
// opened it (the caller seals it again with the active key). ok is false
// for a value that is malformed, tampered with, bound to another place or
// sealed with a key the server no longer has.
func (b Box) Open(value []byte, place string) (secret []byte, stale, ok bool) {
	parts := strings.Split(string(value), ".")
	if len(parts) != 4 || parts[0] != version {
		return nil, false, false
	}
	enc := base64.RawURLEncoding.Strict()
	nonce, err1 := enc.DecodeString(parts[2])
	sealed, err2 := enc.DecodeString(parts[3])
	if err1 != nil || err2 != nil {
		return nil, false, false
	}
	for i, sessionKey := range append([][]byte{b.keys.Active}, b.keys.DecryptOnly...) {
		key := b.derive(sessionKey)
		if keyTag(key) != parts[1] {
			continue
		}
		g := aead(key)
		if len(nonce) != g.NonceSize() {
			return nil, false, false
		}
		if plain, err := g.Open(nil, nonce, sealed, []byte(place)); err == nil {
			return plain, i > 0, true
		}
	}
	return nil, false, false
}
