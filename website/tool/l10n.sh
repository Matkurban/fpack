#!/usr/bin/env bash
# Regenerates the localization code (standard package:intl workflow):
#   lib/l10n/app_localizations.dart --extract_to_arb--> lib/l10n/app_en.arb (template)
#   lib/l10n/app_*.arb --generate_from_arb--> lib/l10n/gen/messages_*.dart
# intl_translation runs from an isolated tool package (tool/l10n/) rather than
# website/pubspec.yaml (its analyzer version differs from jaspr_builder) and
# avoids deprecated `dart pub global run`.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOL_DIR="$ROOT/tool/l10n"
if [ ! -f "$TOOL_DIR/.dart_tool/package_config.json" ] || [ "$TOOL_DIR/pubspec.yaml" -nt "$TOOL_DIR/.dart_tool/package_config.json" ]; then
  (cd "$TOOL_DIR" && dart pub get >/dev/null)
fi
(cd "$TOOL_DIR" && dart run intl_translation:extract_to_arb \
  --output-dir="$ROOT/lib/l10n" --output-file=app_en.arb --locale=en \
  "$ROOT/lib/l10n/app_localizations.dart")
sed -i.bak '/"@@last_modified"/d' "$ROOT/lib/l10n/app_en.arb" && rm "$ROOT/lib/l10n/app_en.arb.bak"  # keep the output reproducible
rm -rf "$ROOT/lib/l10n/gen" && mkdir -p "$ROOT/lib/l10n/gen"
(cd "$TOOL_DIR" && dart run intl_translation:generate_from_arb \
  --output-dir="$ROOT/lib/l10n/gen" --no-use-deferred-loading \
  "$ROOT/lib/l10n/app_localizations.dart" "$ROOT"/lib/l10n/app_*.arb)
dart format "$ROOT/lib/l10n" >/dev/null
