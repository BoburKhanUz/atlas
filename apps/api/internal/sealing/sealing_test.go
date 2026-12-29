package sealing_test

import (
	"bytes"
	"strings"
	"testing"

	"lookly/internal/sealing"
)

func key(b byte) []byte {
	k := make([]byte, 32)
	for i := range k {
		k[i] = b
	}
	return k
}

func TestAValueOpensOnlyInItsPlaceAndUnderItsLabel(t *testing.T) {
	t.Parallel()
	box := sealing.New("label a", sealing.Keys{Active: key(1)})
	sealed := box.Seal([]byte("secret"), "place 1")
	if bytes.Contains(sealed, []byte("secret")) || !strings.HasPrefix(string(sealed), "v1.") {
		t.Fatalf("sealed: %s", sealed)
	}
	if got, stale, ok := box.Open(sealed, "place 1"); !ok || stale || string(got) != "secret" {
		t.Fatalf("opened %q, stale %v, ok %v", got, stale, ok)
	}
	if again := box.Seal([]byte("secret"), "place 1"); bytes.Equal(again, sealed) {
		t.Error("the same secret was sealed to the same bytes twice")
	}
	changed := append([]byte(nil), sealed...)
	if changed[len(changed)-2] == 'A' {
		changed[len(changed)-2] = 'B'
	} else {
		changed[len(changed)-2] = 'A'
	}
	for name, open := range map[string]func() ([]byte, bool, bool){
		"another place": func() ([]byte, bool, bool) { return box.Open(sealed, "place 2") },
		"another label": func() ([]byte, bool, bool) {
			return sealing.New("label b", sealing.Keys{Active: key(1)}).Open(sealed, "place 1")
		},
		"another key": func() ([]byte, bool, bool) {
			return sealing.New("label a", sealing.Keys{Active: key(2)}).Open(sealed, "place 1")
		},
		"a changed value": func() ([]byte, bool, bool) { return box.Open(changed, "place 1") },
		"an empty value":  func() ([]byte, bool, bool) { return box.Open(nil, "place 1") },
		"no value at all": func() ([]byte, bool, bool) { return box.Open([]byte("v1..."), "place 1") },
	} {
		if got, _, ok := open(); ok || got != nil {
			t.Errorf("%s: opened %q", name, got)
		}
	}
}

func TestAValueUnderARetiredKeyOpensAsStale(t *testing.T) {
	t.Parallel()
	sealed := sealing.New("label", sealing.Keys{Active: key(1)}).Seal([]byte("secret"), "place")
	rotated := sealing.New("label", sealing.Keys{Active: key(2), DecryptOnly: [][]byte{key(1)}})
	if got, stale, ok := rotated.Open(sealed, "place"); !ok || !stale || string(got) != "secret" {
		t.Fatalf("opened %q, stale %v, ok %v", got, stale, ok)
	}
}

// The authenticator secrets in the databases were sealed before this package
// existed (internal/admin/secret.go): this value was written by that code,
// and must open.
func TestAnAuthenticatorSecretSealedBeforeThisPackageOpens(t *testing.T) {
	t.Parallel()
	const old = "v1.5d7c52dc.53fSAUsoLhvwxaLf.YcJ6c-e9kQIrV5UaU9dR0eetChyW1NX7vHxsQDoqL0z2J7r2"
	box := sealing.New("lookly admin totp secret v1", sealing.Keys{Active: key(1)})
	if got, stale, ok := box.Open([]byte(old), "admin-totp|a1"); !ok || stale || string(got) != "12345678901234567890" {
		t.Fatalf("opened %q, stale %v, ok %v", got, stale, ok)
	}
}
