#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

dart run tool/build_packs.dart
tool/build_editor.sh release
cd apps/tv && flutter build apk --release --target-platform android-arm,android-arm64
