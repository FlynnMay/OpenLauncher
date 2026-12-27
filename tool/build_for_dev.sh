#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

dart run tool/build_packs.dart
tool/build_editor.sh debug
cd apps/tv && flutter build apk --debug --target-platform android-arm
