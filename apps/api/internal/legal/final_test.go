package legal_test

import (
	"encoding/json"
	"os"
	"strings"
	"testing"

	"lookly/internal/contracttest"
	"lookly/internal/legal"
)

// finalBundle is a GET /api/v1/legal body shaped as the real one, with texts
// written for this test only (no real legal text): final unless changed.
type finalBundle struct {
	Version       string     `json:"version"`
	EffectiveDate string     `json:"effectiveDate"`
	Draft         bool       `json:"draft"`
	Documents     []document `json:"documents"`
}

type document struct {
	ID       string    `json:"id"`
	Title    string    `json:"title"`
	Sections []section `json:"sections"`
}

type section struct {
	Heading    string   `json:"heading"`
	Paragraphs []string `json:"paragraphs"`
}

const fixtureVersion = "2027-01-10.1"

func clean() finalBundle {
	return finalBundle{
		Version: fixtureVersion, EffectiveDate: "2027-01-10", Draft: false,
		Documents: []document{
			{ID: "privacy", Title: "Fixture policy", Sections: []section{
				{Heading: "First", Paragraphs: []string{"Plain text (with parentheses).", "• A list item."}},
				{Heading: "Second", Paragraphs: []string{"More plain text."}},
			}},
			{ID: "terms", Title: "Fixture terms", Sections: []section{
				{Heading: "Only", Paragraphs: []string{"See [the website](https://example.com/terms) for details."}},
			}},
		},
	}
}

func (b finalBundle) texts(t *testing.T) legal.Texts {
	t.Helper()
	raw, err := json.Marshal(b)
	if err != nil {
		t.Fatal(err)
	}
	return legal.Texts{Version: b.Version, Documents: raw}
}

func TestFinalTextsAreFinal(t *testing.T) {
	t.Parallel()
	if err := clean().texts(t).CheckFinal(); err != nil {
		t.Fatalf("clean texts: %v", err)
	}
}

func TestADraftVersionIsNotFinal(t *testing.T) {
	t.Parallel()
	for _, version := range []string{"2027-01-10.1-draft", "2027-01-10.1-DRAFT", "draft", "2027-01-10.1-Draft2"} {
		b := clean()
		b.Version = version
		err := b.texts(t).CheckFinal()
		if err == nil || !strings.Contains(err.Error(), "version") || !strings.Contains(err.Error(), version) {
			t.Errorf("version %q: %v", version, err)
		}
	}
}

func TestTextsMarkedDraftAreNotFinal(t *testing.T) {
	t.Parallel()
	b := clean()
	b.Draft = true
	if err := b.texts(t).CheckFinal(); err == nil || !strings.Contains(err.Error(), "marked as a draft") {
		t.Fatalf("draft: true: %v", err)
	}
}

// The server takes consent for Version: texts of another version are not
// the ones it records consent to.
func TestTextsOfAnotherVersionAreNotFinal(t *testing.T) {
	t.Parallel()
	texts := clean().texts(t)
	texts.Version = "2027-01-11.1"
	if err := texts.CheckFinal(); err == nil || !strings.Contains(err.Error(), `"2027-01-10.1"`) || !strings.Contains(err.Error(), `"2027-01-11.1"`) {
		t.Fatalf("version mismatch: %v", err)
	}
}

func TestAPlaceholderAnywhereIsFound(t *testing.T) {
	t.Parallel()
	for name, c := range map[string]struct {
		edit func(*finalBundle)
		path string
	}{
		"title":           {func(b *finalBundle) { b.Documents[1].Title = "[Title]" }, "documents[1].title"},
		"heading":         {func(b *finalBundle) { b.Documents[0].Sections[1].Heading = "About [Kompaniya nomi]" }, "documents[0].sections[1].heading"},
		"first paragraph": {func(b *finalBundle) { b.Documents[0].Sections[0].Paragraphs[0] = "[Kompaniya nomi] provides it." }, "documents[0].sections[0].paragraphs[0]"},
		"last paragraph":  {func(b *finalBundle) { b.Documents[1].Sections[0].Paragraphs[0] = "Write to [aloqa email manzili]" }, "documents[1].sections[0].paragraphs[0]"},
		"effective date":  {func(b *finalBundle) { b.EffectiveDate = "[date]" }, "effectiveDate"},
		"document id":     {func(b *finalBundle) { b.Documents[0].ID = "[id]" }, "documents[0].id"},
	} {
		b := clean()
		c.edit(&b)
		err := b.texts(t).CheckFinal()
		if err == nil || !strings.Contains(err.Error(), "placeholder") || !strings.Contains(err.Error(), c.path) {
			t.Errorf("%s: %v", name, err)
		}
	}
	// The texts with a placeholder are counted; the first is named.
	b := clean()
	b.Documents[0].Sections[0].Paragraphs = []string{"Text before [one] and [two]", "[three]"}
	b.Documents[1].Sections[0].Paragraphs = []string{"Unclosed [four"}
	err := b.texts(t).CheckFinal()
	if err == nil || !strings.Contains(err.Error(), "a placeholder in 3 texts") || !strings.Contains(err.Error(), `"[one]" at documents[0].sections[0].paragraphs[0]`) {
		t.Errorf("three texts with placeholders: %v", err)
	}
}

// The cases are shared with the website's check (apps/web/src/lib/legal/final.ts).
func TestHasPlaceholder(t *testing.T) {
	t.Parallel()
	f, err := os.Open(contracttest.RepoPath("apps/api/testdata/golden/legal-placeholders.json"))
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	dec := json.NewDecoder(f)
	dec.DisallowUnknownFields()
	var golden struct {
		Note  string `json:"note"`
		Cases []struct {
			Text        string `json:"text"`
			Placeholder bool   `json:"placeholder"`
		} `json:"cases"`
	}
	if err := dec.Decode(&golden); err != nil {
		t.Fatal(err)
	}
	counts := map[bool]int{}
	for _, c := range golden.Cases {
		counts[c.Placeholder]++
		if got := legal.HasPlaceholder(c.Text); got != c.Placeholder {
			t.Errorf("HasPlaceholder(%q) = %v, want %v", c.Text, got, c.Placeholder)
		}
	}
	if counts[true] < 10 || counts[false] < 5 {
		t.Errorf("too few cases: %v", counts)
	}
}

// Texts that cannot be read are never taken as final.
func TestUnreadableTextsAreNotFinal(t *testing.T) {
	t.Parallel()
	noDocuments := clean()
	noDocuments.Documents = nil
	final := string(must(json.Marshal(clean())))
	for name, raw := range map[string]string{
		"a bracket after":      final + "]",
		"text after":           final + " x",
		"another object after": final + final,
		"nothing":              "",
		"white space":          "  \n",
		"not JSON":             "not json",
		"cut short":            `{"version":"2027-01-10.1","draft":false,"documents":[`,
		"two values":           `{"version":"2027-01-10.1","draft":false,"documents":[]} {}`,
		"an array":             `[]`,
		"no version":           `{"effectiveDate":"2027-01-10","draft":false,"documents":[{"id":"privacy"}]}`,
		"a number for version": `{"version":1,"effectiveDate":"2027-01-10","draft":false,"documents":[{"id":"privacy"}]}`,
		"no draft field":       `{"version":"2027-01-10.1","effectiveDate":"2027-01-10","documents":[{"id":"privacy"}]}`,
		"a string for draft":   `{"version":"2027-01-10.1","effectiveDate":"2027-01-10","draft":"false","documents":[{"id":"privacy"}]}`,
		"no documents":         string(must(json.Marshal(noDocuments))),
		"empty documents":      `{"version":"2027-01-10.1","effectiveDate":"2027-01-10","draft":false,"documents":[]}`,
		"invalid UTF-8":        "{\"version\":\"2027-01-10.1\",\"draft\":false,\"documents\":[{\"id\":\"\xff\"}]}",
	} {
		err := legal.Texts{Version: fixtureVersion, Documents: []byte(raw)}.CheckFinal()
		if err == nil || !strings.Contains(err.Error(), "cannot be read") {
			t.Errorf("%s: %v", name, err)
		}
	}
}

// The texts this server is built with are drafts today: counsel has not
// approved them. When the lawyer's final texts are put in
// (docs/release/legal-update.md), this test is changed with them.
func TestTheCurrentTextsAreDrafts(t *testing.T) {
	t.Parallel()
	if !legal.IsDraft() {
		t.Fatal("IsDraft() = false for the current texts")
	}
	err := legal.Current().CheckFinal()
	if err == nil {
		t.Fatal("the current texts are final")
	}
	for _, want := range []string{legal.Version, "marked as a draft", `"[Kompaniya nomi]" at documents[0].sections[0].paragraphs[0]`} {
		if !strings.Contains(err.Error(), want) {
			t.Errorf("the reason does not name %q: %v", want, err)
		}
	}
}

func FuzzHasPlaceholder(f *testing.F) {
	for _, s := range []string{"[x]", "[x](y)", "a [b](c) d", "[", "]", "[[x](y)]", "x"} {
		f.Add(s)
	}
	f.Fuzz(func(t *testing.T, s string) {
		got := legal.HasPlaceholder(s)
		if !strings.ContainsAny(s, "[]") && got {
			t.Fatalf("HasPlaceholder(%q) without a bracket", s)
		}
		// A placeholder stays one wherever it is put.
		if got && !legal.HasPlaceholder("text "+s+" text") {
			t.Fatalf("HasPlaceholder(%q) but not inside other text", s)
		}
	})
}

func must(b []byte, err error) []byte {
	if err != nil {
		panic(err)
	}
	return b
}
