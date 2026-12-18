package cli

import (
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"

	"github.com/Matkurban/fpack/go/internal/version"
)

// pinnedDocs contain CI snippets that pin the fpack version and GitHub Actions.
var pinnedDocs = []string{
	filepath.Join("website", "content", "ci.md"),
	filepath.Join("website", "content", "ci.zh.md"),
	filepath.Join("skills", "fpack-cli", "SKILL.md"),
}

var (
	// CI steps (`run: dart install fpack…`) and already pinned mentions;
	// plain install instructions keep installing the latest version.
	installPin        = regexp.MustCompile(`(run: dart install fpack|dart install fpack@\d+\.\d+\.\d+)(?:@\d+\.\d+\.\d+)?`)
	legacyActivatePin = regexp.MustCompile(`dart pub global activate fpack \d+\.\d+\.\d+`)
	usesPin           = regexp.MustCompile(`(uses: )([\w.-]+/[\w.-]+)@(v\d+)`)
)

// workflowActions maps every action used by this repository's own workflows to
// its major version, so the documented snippets follow the versions CI really runs.
func workflowActions(t *testing.T, root string) map[string]string {
	t.Helper()
	files, _ := filepath.Glob(filepath.Join(root, ".github", "workflows", "*.yml"))
	m := map[string]string{}
	for _, f := range files {
		b, err := os.ReadFile(f)
		if err != nil {
			t.Fatal(err)
		}
		for _, s := range usesPin.FindAllStringSubmatch(string(b), -1) {
			m[s[2]] = s[3]
		}
	}
	if len(m) == 0 {
		t.Skip("no workflows")
	}
	return m
}

// pinDocs rewrites CI snippets: `dart install fpack` (and legacy pinned
// `dart pub global activate fpack <ver>` notes) pins the current version,
// and every action uses the major version of our own workflows.
func pinDocs(s string, actions map[string]string) string {
	s = installPin.ReplaceAllStringFunc(s, func(m string) string {
		g := installPin.FindStringSubmatch(m)
		base := strings.TrimRight(g[1], "0123456789.")
		base = strings.TrimSuffix(base, "@")
		return base + "@" + version.Version
	})
	s = legacyActivatePin.ReplaceAllString(s, "dart pub global activate fpack "+version.Version)
	return usesPin.ReplaceAllStringFunc(s, func(m string) string {
		g := usesPin.FindStringSubmatch(m)
		if v, ok := actions[g[2]]; ok {
			return g[1] + g[2] + "@" + v
		}
		return m
	})
}

// TestDocsPinsUpToDate keeps the fpack version and action versions in the CI
// examples current. FPACK_UPDATE=1 rewrites them.
func TestDocsPinsUpToDate(t *testing.T) {
	root := filepath.Join("..", "..", "..")
	actions := workflowActions(t, root)
	for _, rel := range pinnedDocs {
		p := filepath.Join(root, rel)
		b, err := os.ReadFile(p)
		if err != nil {
			t.Fatal(err)
		}
		old := strings.ReplaceAll(string(b), "\r\n", "\n")
		want := pinDocs(old, actions)
		if !strings.Contains(want, "dart install fpack@"+version.Version) {
			t.Errorf("%s: no pinned `dart install fpack@%s`", rel, version.Version)
		}
		if want == old {
			continue
		}
		if os.Getenv("FPACK_UPDATE") == "1" {
			if err := os.WriteFile(p, []byte(want), 0o644); err != nil {
				t.Fatal(err)
			}
			continue
		}
		t.Errorf("%s: outdated fpack/action version pins; run FPACK_UPDATE=1 go test ./internal/cli -run TestDocsPinsUpToDate", rel)
	}
}

func TestPinDocs(t *testing.T) {
	a := map[string]string{"actions/checkout": "v7"}
	in := "- uses: actions/checkout@v4\n- uses: other/x@v1\n- run: dart install fpack && echo\n`dart install fpack@1.0.0` pins (`dart pub global activate fpack 1.0.0`)\n"
	want := "- uses: actions/checkout@v7\n- uses: other/x@v1\n- run: dart install fpack@" + version.Version + " && echo\n`dart install fpack@" + version.Version + "` pins (`dart pub global activate fpack " + version.Version + "`)\n"
	if got := pinDocs(in, a); got != want {
		t.Errorf("got\n%s\nwant\n%s", got, want)
	}
}
