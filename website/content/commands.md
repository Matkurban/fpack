---
title: "Commands"
description: "Every fpack command and option, with examples."
---

```text
fpack build [targets…] [options] [-- args passed to flutter]
fpack doctor [targets…]      check the prerequisites of every target, with fixes
fpack list                   list all targets, their artifact formats and whether this machine can build them
fpack init                   write an fpack.yaml listing every key with English/Chinese comments
fpack schema                 print the JSON Schema of fpack.yaml
fpack notarize status|finish check or finish macOS notarization submissions
fpack clean                  remove fpack's temporary files (and optionally dist/ or flutter build output)
fpack version                version information (same as --version / -V)
fpack help <command>         help for a command
```

Aliases: `build` = `b`, `doctor` = `check`, `list` = `ls` / `targets`.

## Global options

These work with every command and go before or after it.

| Option | Description |
| --- | --- |
| `-C`, `--project DIR` | Flutter project directory (default: the current directory or a parent that has `pubspec.yaml`) |
| `--config FILE` | config file (default: `fpack.yaml` in the project; `FPACK_CONFIG`) |
| `--flutter SDK` | Flutter SDK root (default: FVM, `PATH`, `FLUTTER_ROOT` …; see [Which Flutter?](/guides/build-variants#which-flutter)) |
| `--lang zh\|en` | output language (default: from your OS language) |
| `-v`, `--verbose` | stream full tool output |
| `--json` | print a machine-readable JSON result to stdout ([format](/exit-codes#json)) |
| `--no-color` | disable colors |
| `-y`, `--yes` | assume yes / use defaults for questions |
| `-h`, `--help` | show help |
| `-V`, `--version` | print the version |
| `--wrapper-info` | launcher diagnostics: which native core is used and where it comes from ([Installation](/installation#launcher)) |

**Precedence**: command-line flags > `FPACK_*` environment variables > `fpack.yaml` > defaults.

## `fpack build`

Builds and packages targets into `dist/`. `fpack build apk aab`, `fpack build --all`, or without targets the list in `build.targets`.

### What to build and how

| Option | Description | Guide |
| --- | --- | --- |
| `-a`, `--all` | build every target this machine can build; skip the rest with a reason | [Many targets](/guides/many-targets) |
| `-n`, `--dry-run` | print the full plan and exact commands, run nothing | [Many targets](/guides/many-targets#rehearse-and-inspect) |
| `-m`, `--mode MODE`, `--release`, `--profile`, `--debug` | build mode (default `release`) | [Build variants](/guides/build-variants#build-mode) |
| `--flavor NAME` | Android productFlavor / Xcode scheme. An unknown name is an error (exit 3, with a suggestion); if no flavors are detected it is only a warning | [Flavors](/guides/build-variants#flavors) |
| `-t`, `--target FILE` | entry point, e.g. `lib/main_prod.dart` | [Entry point](/guides/build-variants#entry-point) |
| `--dart-define K=V` (repeatable), `--dart-define-from-file FILE` (repeatable) | compile-time variables | [Defines](/guides/build-variants#compile-time-variables) |
| `--build-name X.Y.Z`, `--build-number N` | override the pubspec version | [Versions](/guides/project-and-output#versions) |
| `--obfuscate`, `--split-debug-info DIR` | obfuscation; symbols default to `<output>/debug-info/<platform>` | [Obfuscation](/guides/build-variants#obfuscation-and-debug-symbols) |
| `-o`, `--output DIR`, `-f`, `--force` | output directory; allow overwriting | [Output](/guides/project-and-output#where-artifacts-go) |
| `-- …` | everything after `--` is passed to `flutter build`, e.g. `-- --no-tree-shake-icons` | [Flutter options](/guides/build-variants#icons-and-other-flutter-options) |

### Android

| Option | Description |
| --- | --- |
| `--split-per-abi[=true\|both]` | one APK per ABI; `both` also keeps the universal APK |
| `--abis LIST` | ABIs to build, e.g. `arm64-v8a,armeabi-v7a` |

See [Android](/platforms/android#apk-variants).

### iOS

| Option | Description |
| --- | --- |
| `--export-method M` | `app-store-connect`, `app-store`, `release-testing`, `ad-hoc`, `development`, `debugging`, `enterprise` |
| `--export-options-plist FILE` | use your own `ExportOptions.plist` |
| `--no-codesign` | build an unsigned IPA |

See [iOS](/platforms/ios#other-ways-to-distribute).

### macOS

| Option | Description |
| --- | --- |
| `--sign`, `--no-sign` | Developer ID sign the app / DMG; `--no-sign` also disables notarization |
| `--sign-identity ID` | codesign identity (Developer ID Application) |
| `--installer-identity ID` | `.pkg` signing identity (Developer ID Installer) |
| `--notarize`, `--no-notarize` | notarize and staple the zip / DMG / pkg, or skip it (faster local builds) |
| `--notarize-no-wait` | submit and finish without waiting (later: `fpack notarize finish`) |
| `--notary-profile NAME` | `notarytool` keychain profile |
| `--provisioning-profile FILE` | Developer ID provisioning profile to embed |
| `--smoke-test` | launch the signed app and check that it keeps running |
| `--dmg-tool T` | `auto`, `hdiutil` or `create-dmg` |

See [macOS](/platforms/macos#3-configure-signing-and-notarization) and [provisioning profiles](/platforms/macos-profiles).

### Web

| Option | Description |
| --- | --- |
| `--base-href PATH` | `<base href>`, e.g. `/app/` |
| `--wasm` | build with WebAssembly |

See [Web](/platforms/web).

### Examples

```bash
fpack build apk aab --flavor prod --dart-define-from-file env/prod.json
fpack build apk --split-per-abi=both
fpack build ipa --export-method ad-hoc
fpack build ipa --no-codesign                # unsigned IPA (Payload layout)
fpack build macos dmg                        # signs/notarizes per fpack.yaml macos.sign (unsigned if not configured)
fpack build dmg --no-notarize                # quick local package
fpack build dmg --notarize-no-wait           # submit and exit; later: fpack notarize finish
fpack build macos dmg pkg                    # zip + DMG + pkg installer from a single flutter build
fpack build --all --json > result.json
fpack -C apps/client build web --base-href /app/
```

## `fpack doctor`

```bash
fpack doctor                  # every target
fpack doctor apk ipa dmg      # only these
fpack doctor --json
```

Checks the prerequisites per target and shows how to fix what is missing: Flutter, Dart, the project, Android SDK, licenses and Java, signing setup and keystore, Xcode and CocoaPods, the iOS team and certificates, Developer ID identities, provisioning profiles and entitlements, Visual Studio, Inno Setup, `signtool`, Linux toolchain and packaging tools, snapcraft with LXD or Multipass. Exit code 1 when problems were found.

Also compares the installed package version with the latest on [pub.dev](https://pub.dev/packages/fpack) (about 2.5s timeout; offline/failure never fails doctor). When outdated, prints a tip to run `dart install fpack@<version>` (or `dart pub global activate fpack <version>` on Dart 3.8–3.11 / legacy `pub global` installs); when current, stays quiet unless `--verbose`. Set `FPACK_SKIP_UPDATE_CHECK=1` in CI to skip the check.

## `fpack list`

```bash
fpack list                    # also: fpack ls, fpack targets
fpack list --json
```

A table of every target with its platform, output extension and whether this machine can build it (and why not).

## `fpack init`

```bash
fpack init                    # interactive
fpack init --yes              # accept the detected defaults
fpack init --force            # overwrite an existing fpack.yaml
```

Writes a commented `fpack.yaml` that lists every key, pre-filled with detected values. If `fpack.yaml` exists, it writes `fpack.yaml.new` and shows a diff; `--force` overwrites. `-y` / `--yes` accepts defaults without asking.

## `fpack schema`

```bash
fpack schema                              # print to stdout
fpack schema -o .vscode/fpack.schema.json # write a file
```

Prints the JSON Schema of `fpack.yaml` ([JSON Schema](/schema)).

## `fpack notarize`

```bash
fpack notarize status                  # every submission in the newest notarization.json
fpack notarize status dist/1.2.0+5     # a specific output directory
fpack notarize status 2efe2717-52ef-…  # one submission id
fpack notarize finish                  # wait, staple accepted files, update SHA256SUMS
```

`status` asks Apple for the state of each submission recorded in `<output>/notarization.json` (written right after the upload). `finish` waits for pending submissions, staples accepted DMG/pkg/app zips, rewrites the checksum file and, for rejected ones, downloads and summarizes Apple's log. Credentials come from `macos.sign` (or the recorded keychain profile or API key; Apple ID submissions need `FPACK_NOTARY_PASSWORD`). See [macOS: waiting for notarization](/platforms/macos#5-waiting-for-notarization).

## `fpack clean`

```bash
fpack clean                   # remove build/fpack
fpack clean --dist --yes      # also delete dist/ without asking
fpack clean --all             # --dist + --flutter-clean
fpack clean --dry-run         # show what would be deleted
```

| Option | Description |
| --- | --- |
| `--dist` | also delete the output directory (asks first) |
| `--flutter-clean` | also run `flutter clean` |
| `--all` | `--dist` + `--flutter-clean` |
| `-n`, `--dry-run` | show what would be deleted |

## `fpack version` and `fpack help`

`fpack version` (or `fpack --version`) prints the fpack version and the core's platform and Go version (for example `… (core linux/amd64, go1.27.2)`). `fpack help <command>` prints the help below.

## Full help of every command

The output of `fpack help <command>` (generated from the CLI, always matches the released version).

<!-- BEGIN GENERATED HELP -->
### `fpack build`

```text
build and package targets into dist/

Usage:
  fpack build [targets...] [options] [-- extra flutter args]

Options:
  -a, --all                     build every target this machine can build (others are skipped with a reason)
  -n, --dry-run                 print the plan and exact commands, run nothing
  -m, --mode MODE               release (default) | profile | debug
  --release                     same as --mode release
  --profile                     same as --mode profile
  --debug                       same as --mode debug
  --flavor NAME                 build flavor (Android productFlavor / Xcode scheme)
  -t, --target FILE             entry point, e.g. lib/main_prod.dart
  --dart-define K=V             compile-time variable (repeatable)
  --dart-define-from-file FILE  JSON/.env file with defines (repeatable)
  --build-name X.Y.Z            override version name from pubspec.yaml
  --build-number N              override build number from pubspec.yaml
  --split-per-abi[=true|both]   APK: one file per ABI; =both also keeps the universal APK
  --abis LIST                   Android ABIs, e.g. arm64-v8a,armeabi-v7a
  --obfuscate                   obfuscate Dart code (symbols go to <output>/debug-info/<platform>)
  --split-debug-info DIR        where to store debug symbols
  -o, --output DIR              output directory (default dist/{version}{+build})
  -f, --force                   overwrite existing artifacts
  --export-method M             iOS: app-store | ad-hoc | development | enterprise …
  --export-options-plist FILE   iOS: ExportOptions.plist
  --no-codesign                 iOS: build an unsigned IPA
  --sign                        macOS: Developer ID sign the app/DMG
  --no-sign                     macOS: do not sign (also disables notarization)
  --sign-identity ID            macOS: codesign identity (Developer ID Application)
  --installer-identity ID       macOS: .pkg signing identity (Developer ID Installer)
  --notarize                    macOS: notarize + staple the zip/DMG/pkg
  --no-notarize                 macOS: skip notarization (faster local builds)
  --notarize-no-wait            macOS: submit for notarization and finish without waiting (later: fpack notarize finish)
  --provisioning-profile FILE   macOS: Developer ID provisioning profile to embed
  --smoke-test                  macOS: launch the signed app and check it keeps running
  --notary-profile NAME         macOS: notarytool keychain profile
  --dmg-tool T                  macOS: auto | hdiutil | create-dmg
  --base-href PATH              web: base href, e.g. /app/
  --wasm                        web: build with WebAssembly

Global options:
  -h, --help         show help
  -C, --project DIR  Flutter project directory (default: current directory or a parent)
  --config FILE      config file (default: fpack.yaml in the project)
  --flutter SDK      Flutter SDK root (default: FVM, PATH, FLUTTER_ROOT…)
  --lang zh|en       output language (default: from locale)
  -v, --verbose      stream full tool output
  --json             print a machine-readable JSON result to stdout
  --no-color         disable colors
  -y, --yes          assume yes / use defaults for questions

Examples:
  fpack build apk
  fpack build apk aab --flavor prod --dart-define-from-file env/prod.json
  fpack build apk --split-per-abi=both
  fpack build ipa --export-method ad-hoc
  fpack build ipa --no-codesign
  fpack build macos dmg                 # Developer ID signing/notarization from fpack.yaml macos.sign
  fpack build dmg --no-notarize
  fpack build macos dmg pkg             # one flutter build, three artifacts
  fpack build --all --json > result.json
  fpack build web --base-href /app/ -- --no-web-resources-cdn

Targets:
  apk       Android APK (universal and/or per-ABI)
  aab       Android App Bundle for Google Play
  ipa       iOS IPA (App Store / Ad Hoc / Enterprise / unsigned)
  macos     macOS .app, zipped with ditto (optionally Developer ID signed)
  dmg       macOS disk image (hdiutil or create-dmg, sign + notarize)
  pkg       macOS installer package (pkgbuild + productbuild, Developer ID Installer signing + notarization)
  windows   Windows portable app folder (zip)
  exe       Windows installer .exe (Inno Setup)
  msix      Windows MSIX package (needs the msix dev_dependency)
  linux     Linux app bundle (tar.gz)
  deb       Debian/Ubuntu package (dpkg-deb)
  rpm       Fedora/RHEL/openSUSE package (rpmbuild)
  appimage  Linux AppImage (appimagetool)
  snap      Snap package (snapcraft)
  web       Web build (zip of build/web, ready to deploy)
```

### `fpack doctor`

```text
check prerequisites per target and show how to fix what is missing

Usage:
  fpack doctor [targets...]

Global options:
  -h, --help         show help
  -C, --project DIR  Flutter project directory (default: current directory or a parent)
  --config FILE      config file (default: fpack.yaml in the project)
  --flutter SDK      Flutter SDK root (default: FVM, PATH, FLUTTER_ROOT…)
  --lang zh|en       output language (default: from locale)
  -v, --verbose      stream full tool output
  --json             print a machine-readable JSON result to stdout
  --no-color         disable colors
  -y, --yes          assume yes / use defaults for questions

Examples:
  fpack doctor
  fpack doctor apk ipa dmg
  fpack doctor --json
```

### `fpack list`

```text
list targets, output formats and what this machine can build

Usage:
  fpack list

Global options:
  -h, --help         show help
  -C, --project DIR  Flutter project directory (default: current directory or a parent)
  --config FILE      config file (default: fpack.yaml in the project)
  --flutter SDK      Flutter SDK root (default: FVM, PATH, FLUTTER_ROOT…)
  --lang zh|en       output language (default: from locale)
  -v, --verbose      stream full tool output
  --json             print a machine-readable JSON result to stdout
  --no-color         disable colors
  -y, --yes          assume yes / use defaults for questions

Examples:
  fpack list
  fpack list --json
```

### `fpack init`

```text
create a commented fpack.yaml for this project (interactive, or --yes for defaults)

Usage:
  fpack init [--yes] [--force]

Options:
  -f, --force  overwrite an existing fpack.yaml

Global options:
  -h, --help         show help
  -C, --project DIR  Flutter project directory (default: current directory or a parent)
  --config FILE      config file (default: fpack.yaml in the project)
  --flutter SDK      Flutter SDK root (default: FVM, PATH, FLUTTER_ROOT…)
  --lang zh|en       output language (default: from locale)
  -v, --verbose      stream full tool output
  --json             print a machine-readable JSON result to stdout
  --no-color         disable colors
  -y, --yes          assume yes / use defaults for questions

Examples:
  fpack init
  fpack init --yes
```

### `fpack schema`

```text
print the JSON schema of fpack.yaml (editor autocompletion and validation)

Usage:
  fpack schema [-o FILE]

Options:
  -o, --output FILE  write to FILE instead of stdout

Global options:
  -h, --help         show help
  -C, --project DIR  Flutter project directory (default: current directory or a parent)
  --config FILE      config file (default: fpack.yaml in the project)
  --flutter SDK      Flutter SDK root (default: FVM, PATH, FLUTTER_ROOT…)
  --lang zh|en       output language (default: from locale)
  -v, --verbose      stream full tool output
  --json             print a machine-readable JSON result to stdout
  --no-color         disable colors
  -y, --yes          assume yes / use defaults for questions

Examples:
  fpack schema -o .vscode/fpack.schema.json
  # fpack init adds this line so VS Code / IntelliJ (YAML plugin) use it automatically:
  # yaml-language-server: $schema=https://raw.githubusercontent.com/Matkurban/fpack/main/schema/fpack.schema.json
```

### `fpack notarize`

```text
check or finish macOS notarization submissions (after Ctrl-C or --notarize-no-wait)

Usage:
  fpack notarize status [DIR|ID]
  fpack notarize finish [DIR]

Global options:
  -h, --help         show help
  -C, --project DIR  Flutter project directory (default: current directory or a parent)
  --config FILE      config file (default: fpack.yaml in the project)
  --flutter SDK      Flutter SDK root (default: FVM, PATH, FLUTTER_ROOT…)
  --lang zh|en       output language (default: from locale)
  -v, --verbose      stream full tool output
  --json             print a machine-readable JSON result to stdout
  --no-color         disable colors
  -y, --yes          assume yes / use defaults for questions

Examples:
  fpack notarize status                  # every submission in the newest notarization.json
  fpack notarize status dist/1.2.0+5     # a specific output directory
  fpack notarize status 2efe2717-52ef-…  # one submission id
  fpack notarize finish                  # wait, staple accepted files, update SHA256SUMS

status asks Apple for the state of each submission recorded in
<output>/notarization.json (written by fpack build right after the upload).
finish waits for pending submissions, staples the ticket to accepted
DMG/pkg/app zips (the app is unzipped, stapled and zipped again), rewrites
the checksum file, and for rejected ones downloads and summarizes Apple's log.
Credentials come from fpack.yaml macos.sign (or the recorded keychain
profile / API key; Apple ID submissions need FPACK_NOTARY_PASSWORD).
```

### `fpack clean`

```text
remove fpack's temporary files (and optionally dist/ or flutter build output)

Usage:
  fpack clean [--dist] [--flutter-clean] [--all]

Options:
  --dist           also delete the output directory (asks first)
  --flutter-clean  also run `flutter clean`
  --all            --dist + --flutter-clean
  -n, --dry-run    show what would be deleted

Global options:
  -h, --help         show help
  -C, --project DIR  Flutter project directory (default: current directory or a parent)
  --config FILE      config file (default: fpack.yaml in the project)
  --flutter SDK      Flutter SDK root (default: FVM, PATH, FLUTTER_ROOT…)
  --lang zh|en       output language (default: from locale)
  -v, --verbose      stream full tool output
  --json             print a machine-readable JSON result to stdout
  --no-color         disable colors
  -y, --yes          assume yes / use defaults for questions

Examples:
  fpack clean
  fpack clean --dist --yes
  fpack clean --all
```

### `fpack version`

```text
print version information

Usage:
  fpack version

Global options:
  -h, --help         show help
  -C, --project DIR  Flutter project directory (default: current directory or a parent)
  --config FILE      config file (default: fpack.yaml in the project)
  --flutter SDK      Flutter SDK root (default: FVM, PATH, FLUTTER_ROOT…)
  --lang zh|en       output language (default: from locale)
  -v, --verbose      stream full tool output
  --json             print a machine-readable JSON result to stdout
  --no-color         disable colors
  -y, --yes          assume yes / use defaults for questions

Examples:
  fpack --version
```
<!-- END GENERATED HELP -->
