package legal

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"unicode/utf8"
)

// Texts are legal texts as this server serves them: the version it records
// consent to and the GET /api/v1/legal body (documents.json).
type Texts struct {
	Version   string
	Documents []byte
}

// Current is the texts this server is built with.
func Current() Texts { return Texts{Version: Version, Documents: Documents()} }

// IsDraft reports whether the texts this server is built with are not yet
// the lawyer's final texts (CheckFinal says why). A production server
// refuses to start while it is true (docs/release/legal-update.md).
func IsDraft() bool { return Current().CheckFinal() != nil }

// markdownLink is a Markdown link: a text of one or more characters without
// square brackets, then at once a target of one or more characters without
// parentheses or ASCII white space (as the website's check, which spells the
// white space out: JavaScript's \s is wider).
var markdownLink = regexp.MustCompile(`\[[^\[\]]+\]\([^()\t\n\f\r ]+\)`)

// HasPlaceholder reports whether text holds a placeholder for counsel to
// fill in, such as "[Kompaniya nomi]": with every Markdown link set aside, a
// square bracket ("[" or "]") is left. An unclosed bracket counts too, so a
// half-edited placeholder is never taken for final text. Final legal texts
// use parentheses, never square brackets, outside links.
func HasPlaceholder(text string) bool {
	if !strings.ContainsAny(text, "[]") {
		return false
	}
	return strings.ContainsAny(markdownLink.ReplaceAllString(text, ""), "[]")
}

// bracketed and aroundBracket show a placeholder in a reason: the bracketed
// text, or for a bracket that is not closed, the text around it.
var (
	bracketed     = regexp.MustCompile(`\[[^\[\]]*\]`)
	aroundBracket = regexp.MustCompile(`.{0,20}[\[\]].{0,20}`)
)

func placeholderIn(text string) string {
	text = markdownLink.ReplaceAllString(text, "")
	if m := bracketed.FindString(text); m != "" {
		return m
	}
	return aroundBracket.FindString(text)
}

// CheckFinal returns nil when the texts are final, and otherwise every reason
// they are not, in one error: the version or the texts are marked as a draft,
// the texts are of another version than the one consent is recorded to, or a
// text holds a placeholder (HasPlaceholder) anywhere: in a title, a heading,
// a paragraph or any other field. Texts that cannot be read are never final.
func (t Texts) CheckFinal() error {
	var reasons []string
	if strings.Contains(strings.ToLower(t.Version), "draft") {
		reasons = append(reasons, fmt.Sprintf("the version %q is a draft", t.Version))
	}
	head, err := readTexts(t.Documents)
	if err != nil {
		return fmt.Errorf("the legal texts cannot be read: %w", err)
	}
	if head.draft {
		reasons = append(reasons, "the texts are marked as a draft (draft: true)")
	}
	if head.version != t.Version {
		reasons = append(reasons, fmt.Sprintf("the texts are of version %q, consent is recorded to %q", head.version, t.Version))
	}
	texts, first := 0, ""
	walkStrings(head.all, "", func(path, s string) {
		if !HasPlaceholder(s) {
			return
		}
		if texts++; texts == 1 {
			first = fmt.Sprintf("%q at %s", placeholderIn(s), path)
		}
	})
	if texts > 0 {
		reasons = append(reasons, fmt.Sprintf("a placeholder in %d texts, the first %s", texts, first))
	}
	if len(reasons) > 0 {
		return errors.New("the legal texts are not final: " + strings.Join(reasons, "; "))
	}
	return nil
}

type textsHead struct {
	version string
	draft   bool
	all     any
}

// readTexts decodes the GET /api/v1/legal body: one JSON object with a
// version, a draft flag and at least one document.
func readTexts(raw []byte) (textsHead, error) {
	if !utf8.Valid(raw) {
		return textsHead{}, errors.New("not UTF-8")
	}
	dec := json.NewDecoder(bytes.NewReader(raw))
	dec.UseNumber()
	var all any
	if err := dec.Decode(&all); err != nil {
		return textsHead{}, fmt.Errorf("not JSON: %w", err)
	}
	if _, err := dec.Token(); !errors.Is(err, io.EOF) {
		return textsHead{}, errors.New("more after the JSON value")
	}
	object, ok := all.(map[string]any)
	if !ok {
		return textsHead{}, errors.New("not a JSON object")
	}
	version, ok := object["version"].(string)
	if !ok {
		return textsHead{}, errors.New("no version")
	}
	draft, ok := object["draft"].(bool)
	if !ok {
		return textsHead{}, errors.New("no draft flag")
	}
	if documents, ok := object["documents"].([]any); !ok || len(documents) == 0 {
		return textsHead{}, errors.New("no documents")
	}
	return textsHead{version: version, draft: draft, all: all}, nil
}

// walkStrings calls visit with every string in a decoded JSON value and its
// path (documents[0].sections[1].heading), objects' keys in sorted order.
func walkStrings(v any, path string, visit func(path, s string)) {
	switch v := v.(type) {
	case string:
		visit(path, v)
	case []any:
		for i, item := range v {
			walkStrings(item, path+"["+strconv.Itoa(i)+"]", visit)
		}
	case map[string]any:
		keys := make([]string, 0, len(v))
		for k := range v {
			keys = append(keys, k)
		}
		slices.Sort(keys)
		for _, k := range keys {
			next := k
			if path != "" {
				next = path + "." + k
			}
			walkStrings(v[k], next, visit)
		}
	}
}
