// Command fpack-core is the native core of fpack. Users normally run it
// through the `fpack` Dart wrapper (`dart install fpack`, or
// `dart pub global activate fpack` on Dart 3.8–3.11), which picks the right
// binary for the host and forwards arguments, stdio, signals and the exit code
// unchanged.
package main

import (
	"os"

	"github.com/Matkurban/fpack/go/internal/cli"
)

func main() {
	os.Exit(cli.Main(os.Args[1:], nil))
}
