package version

import (
	"regexp"
	"strconv"
	"strings"
)

// EnvInstallMethod is passed by the Dart wrapper to identify whether fpack was
// installed via `dart install` ("dart-install") or legacy `dart pub global
// activate` ("pub-global").
const EnvInstallMethod = "FPACK_INSTALL_METHOD"

var dartMajorMinorRe = regexp.MustCompile(`^(\d+)\.(\d+)`)

// InstallCmd returns the recommended install/upgrade command for fpack.
//
// It prefers `dart install fpack[@<ver>]` when installed via `dart install`,
// when Dart is 3.12+, or when the environment cannot be determined. It uses
// `dart pub global activate fpack[ <ver>]` when explicitly running under a
// `pub-global` install or when Dart < 3.12 is detected.
func InstallCmd(ver, installMethod, dartVersion string) string {
	useLegacy := false
	switch strings.TrimSpace(installMethod) {
	case "dart-install":
		useLegacy = false
	case "pub-global":
		useLegacy = true
	default:
		if major, minor, ok := parseMajorMinor(dartVersion); ok {
			useLegacy = major < 3 || (major == 3 && minor < 12)
		}
	}

	if useLegacy {
		if ver == "" {
			return "dart pub global activate fpack"
		}
		return "dart pub global activate fpack " + ver
	}
	if ver == "" {
		return "dart install fpack"
	}
	return "dart install fpack@" + ver
}

func parseMajorMinor(v string) (int, int, bool) {
	m := dartMajorMinorRe.FindStringSubmatch(strings.TrimSpace(v))
	if m == nil {
		return 0, 0, false
	}
	major, err1 := strconv.Atoi(m[1])
	minor, err2 := strconv.Atoi(m[2])
	if err1 != nil || err2 != nil {
		return 0, 0, false
	}
	return major, minor, true
}
