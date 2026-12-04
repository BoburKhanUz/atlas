package admin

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

// The authenticator's secret is stored encrypted: AES-256-GCM under a key
// derived (HKDF-SHA-256) from the session encryption key the server already
// requires (SESSION_ENC_KEY, plus the decrypt-only keys of a staged
// rotation), so a copy of the database alone gives no admin's codes, and
// the admin panel needs no secret of its own to deploy. The additional data
// binds the value to its admin: copied to another row it does not decrypt.
//
//	v1.<keyId>.<nonce>.<ciphertext+tag>   (unpadded base64url; keyId: 8 hex digits)

const (
	secretVersion = "v1"
	secretInfo    = "lookly admin totp secret v1"
)

// Keys are the session encryption keys (session.Keys' shape), 32 bytes each.
type Keys struct {
	Active      []byte
	DecryptOnly [][]byte
}

func deriveKey(sessionKey []byte) []byte {
	key, err := hkdf.Key(sha256.New, sessionKey, nil, secretInfo, 32)
	if err != nil {
		panic("admin: derive the secret key: " + err.Error()) // only for a length HKDF cannot give
	}
	return key
}

func secretAAD(adminID string) []byte { return []byte("admin-totp|" + adminID) }

func keyTag(key []byte) string {
	sum := sha256.Sum256(key)
	return hex.EncodeToString(sum[:4])
}

func aead(key []byte) cipher.AEAD {
	block, err := aes.NewCipher(key)
	if err != nil {
		panic("admin: " + err.Error()) // keys are 32 bytes (derived)
	}
	g, err := cipher.NewGCM(block)
	if err != nil {
		panic("admin: " + err.Error())
	}
	return g
}

// sealSecret encrypts an admin's authenticator secret with the active key.
func sealSecret(secret []byte, adminID string, keys Keys) []byte {
	key := deriveKey(keys.Active)
	g := aead(key)
	nonce := make([]byte, g.NonceSize())
	rand.Read(nonce) // never fails (crypto/rand aborts the program instead)
	enc := base64.RawURLEncoding
	return []byte(strings.Join([]string{
		secretVersion, keyTag(key), enc.EncodeToString(nonce), enc.EncodeToString(g.Seal(nil, nonce, secret, secretAAD(adminID))),
	}, "."))
}

// openSecret decrypts a stored secret. stale is true when a decrypt-only key
// opened it (the caller re-seals it with the active key). ok is false for a
// value that is malformed, tampered with, bound to another admin or sealed
// with a key the server no longer has.
func openSecret(value []byte, adminID string, keys Keys) (secret []byte, stale, ok bool) {
	parts := strings.Split(string(value), ".")
	if len(parts) != 4 || parts[0] != secretVersion {
		return nil, false, false
	}
	enc := base64.RawURLEncoding.Strict()
	nonce, err1 := enc.DecodeString(parts[2])
	sealed, err2 := enc.DecodeString(parts[3])
	if err1 != nil || err2 != nil {
		return nil, false, false
	}
	for i, sessionKey := range append([][]byte{keys.Active}, keys.DecryptOnly...) {
		key := deriveKey(sessionKey)
		if keyTag(key) != parts[1] {
			continue
		}
		g := aead(key)
		if len(nonce) != g.NonceSize() {
			return nil, false, false
		}
		if plain, err := g.Open(nil, nonce, sealed, secretAAD(adminID)); err == nil {
			return plain, i > 0, true
		}
	}
	return nil, false, false
}
