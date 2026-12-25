#!/usr/bin/env bash
# يجهّز ios/Flutter/Generated.xcconfig لبناء xcodebuild مباشرة (Codemagic):
# نقطة البداية، وتشويش كود Dart، ومفتاح التحقق من الاشتراكات.
# الاستخدام: bash tool/ci/ios_xcconfig.sh lib/main.dart
set -euo pipefail
target="${1:-lib/main.dart}"
cfg=ios/Flutter/Generated.xcconfig
symbols="${CM_BUILD_DIR:-$PWD}/build/symbols/ios"
mkdir -p "$symbols"
defines=$(printf 'LICENSE_PUBLIC_KEY=%s' "${LICENSE_PUBLIC_KEY:-}" | base64 | tr -d '\n')
sed -i.bak -e '/^FLUTTER_TARGET=/d' -e '/^DART_OBFUSCATION=/d' -e '/^SPLIT_DEBUG_INFO=/d' -e '/^DART_DEFINES=/d' "$cfg"
{
  echo "FLUTTER_TARGET=$target"
  echo "DART_OBFUSCATION=true"
  echo "SPLIT_DEBUG_INFO=$symbols"
  echo "DART_DEFINES=$defines"
} >> "$cfg"
[ -n "${LICENSE_PUBLIC_KEY:-}" ] || echo "warning: LICENSE_PUBLIC_KEY is empty, this build has subscriptions turned off"
grep -E '^(FLUTTER_TARGET|DART_OBFUSCATION|SPLIT_DEBUG_INFO)=' "$cfg"
