package admin

import "lookly/internal/sealing"

// The authenticator's secret is stored encrypted (package sealing), so a
// copy of the database alone gives no admin's codes, and the admin panel
// needs no secret of its own to deploy. The value is bound to its admin:
// copied to another row it does not decrypt.

const secretInfo = "lookly admin totp secret v1"

// Keys are the session encryption keys (session.Keys' shape), 32 bytes each.
type Keys = sealing.Keys

func secretPlace(adminID string) string { return "admin-totp|" + adminID }

// sealSecret encrypts an admin's authenticator secret with the active key.
func sealSecret(secret []byte, adminID string, keys Keys) []byte {
	return sealing.New(secretInfo, keys).Seal(secret, secretPlace(adminID))
}

// openSecret decrypts a stored secret. stale is true when a decrypt-only key
// opened it (the caller re-seals it with the active key). ok is false for a
// value that is malformed, tampered with, bound to another admin or sealed
// with a key the server no longer has.
func openSecret(value []byte, adminID string, keys Keys) (secret []byte, stale, ok bool) {
	return sealing.New(secretInfo, keys).Open(value, secretPlace(adminID))
}
