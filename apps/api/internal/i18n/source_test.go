package i18n_test

import (
	"go/ast"
	"go/parser"
	"go/token"
	"io/fs"
	"path/filepath"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"testing"
)

// moduleRoot is apps/api, from this package's directory.
const moduleRoot = "../.."

// verb matches one of fmt's verbs (%% is not one).
var verb = regexp.MustCompile(`%[-+# 0]*(\d+|\*)?(\.(\d+|\*))?[a-zA-Z%]`)

func verbsOf(s string) []string {
	var out []string
	for _, v := range verb.FindAllString(s, -1) {
		if v != "%%" {
			out = append(out, v)
		}
	}
	return out
}

// TestEveryTextHasAllThreeLanguages reads every Go file of the module and
// checks each i18n.T and i18n.P call: its forms are string literals (so
// that this test sees them), none is empty or only spaces, and all have
// the same format verbs in the same order. A text written any other way
// fails here, so a missing translation cannot reach a user.
func TestEveryTextHasAllThreeLanguages(t *testing.T) {
	t.Parallel()
	fset := token.NewFileSet()
	texts, plurals := 0, 0
	err := filepath.WalkDir(moduleRoot, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() {
			if name := d.Name(); name == "testdata" || name == "node_modules" || strings.HasPrefix(name, ".") && path != moduleRoot {
				return filepath.SkipDir
			}
			return nil
		}
		if !strings.HasSuffix(path, ".go") {
			return nil
		}
		file, err := parser.ParseFile(fset, path, nil, parser.SkipObjectResolution)
		if err != nil {
			return err
		}
		ast.Inspect(file, func(n ast.Node) bool {
			call, ok := n.(*ast.CallExpr)
			if !ok {
				return true
			}
			sel, ok := call.Fun.(*ast.SelectorExpr)
			if !ok {
				return true
			}
			pkg, ok := sel.X.(*ast.Ident)
			if !ok || pkg.Name != "i18n" {
				return true
			}
			want := map[string]int{"T": 3, "P": 6}[sel.Sel.Name]
			if want == 0 {
				return true
			}
			at := fset.Position(call.Pos()).String()
			if len(call.Args) != want {
				t.Errorf("%s: i18n.%s with %d forms, want %d", at, sel.Sel.Name, len(call.Args), want)
				return true
			}
			forms := make([]string, 0, want)
			for _, arg := range call.Args {
				lit, ok := arg.(*ast.BasicLit)
				if !ok || lit.Kind != token.STRING {
					t.Errorf("%s: i18n.%s takes string literals only, so that every form is checked here", at, sel.Sel.Name)
					return true
				}
				s, err := strconv.Unquote(lit.Value)
				if err != nil {
					t.Errorf("%s: %v", at, err)
					return true
				}
				forms = append(forms, s)
			}
			for i, f := range forms {
				if strings.TrimSpace(f) == "" {
					t.Errorf("%s: form %d of i18n.%s is empty", at, i+1, sel.Sel.Name)
				}
				if !slices.Equal(verbsOf(f), verbsOf(forms[0])) {
					t.Errorf("%s: form %d has the verbs %v, the first %v", at, i+1, verbsOf(f), verbsOf(forms[0]))
				}
			}
			if sel.Sel.Name == "T" {
				texts++
			} else {
				plurals++
			}
			return true
		})
		return nil
	})
	if err != nil {
		t.Fatal(err)
	}
	// The error table alone has over forty texts: finding few means the
	// walk missed the source.
	if texts < 40 {
		t.Fatalf("found %d texts and %d plurals: the walk did not read the module", texts, plurals)
	}
}

// The check itself: a text whose forms differ in their verbs is caught.
func TestTheVerbCheck(t *testing.T) {
	t.Parallel()
	if !slices.Equal(verbsOf("a %d b %s %%"), []string{"%d", "%s"}) {
		t.Errorf("verbs: %v", verbsOf("a %d b %s %%"))
	}
	if slices.Equal(verbsOf("%d ta"), verbsOf("%s items")) {
		t.Error("two different verbs compared equal")
	}
	if !slices.Equal(verbsOf("<=%d"), verbsOf("не более %d")) {
		t.Error("the same verb compared different")
	}
}
