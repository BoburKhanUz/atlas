package app

import (
	"context"
	"io"

	"lookly/internal/legal"
)

// RunWithLegalTexts is Run with texts in place of the legal texts this
// server is built with, so tests can start production with final texts.
func RunWithLegalTexts(ctx context.Context, args []string, getenv func(string) (string, bool), texts legal.Texts, stdout, stderr io.Writer) int {
	return run(ctx, args, getenv, texts, stdout, stderr)
}
