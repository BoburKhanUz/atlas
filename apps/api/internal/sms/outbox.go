package sms

import (
	"bytes"
	"context"
	"crypto/rand"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"time"
)

// Outbox writes each message to a file instead of sending it: development
// and tests only (configuration refuses it in production). The files hold
// codes that sign their reader in, so they are readable by the owner only.
type Outbox struct {
	Dir string
}

// outboxRecord is one file.
type outboxRecord struct {
	Phone     string `json:"phone"`
	Text      string `json:"text"`
	CreatedAt string `json:"createdAt"`
}

// Send writes the message to a new file named by the time and a random id,
// so that names sort by time and never collide. Until the file is created
// nothing is sent (ErrNotSent); a write or close that fails after that
// leaves the outcome unknown, as a provider that does not answer does.
func (o *Outbox) Send(_ context.Context, phone, text string) error {
	if err := checkNumber(phone); err != nil {
		return err
	}
	if err := os.MkdirAll(o.Dir, 0o700); err != nil {
		return notSent(fmt.Errorf("sms: outbox directory: %w", err))
	}
	now := time.Now().UTC()
	content, err := json.MarshalIndent(outboxRecord{Phone: phone, Text: text, CreatedAt: now.Format("2006-01-02T15:04:05.000Z")}, "", "  ")
	if err != nil {
		return notSent(fmt.Errorf("sms: outbox record: %w", err))
	}
	id := make([]byte, 8)
	if _, err := rand.Read(id); err != nil {
		return notSent(fmt.Errorf("sms: outbox file name: %w", err))
	}
	name := fmt.Sprintf("%d-%x.json", now.UnixMilli(), id)
	// Created exclusively and written in one call: a reader sees the whole
	// record or (for an instant) an empty file, never half of one.
	f, err := os.OpenFile(filepath.Join(o.Dir, name), os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0o600)
	if err != nil {
		return notSent(fmt.Errorf("sms: outbox file: %w", err))
	}
	if _, err := f.Write(bytes.TrimRight(content, "\n")); err != nil {
		return fmt.Errorf("sms: outbox file: %w", errors.Join(err, f.Close()))
	}
	if err := f.Close(); err != nil {
		return fmt.Errorf("sms: outbox file: %w", err)
	}
	return nil
}
