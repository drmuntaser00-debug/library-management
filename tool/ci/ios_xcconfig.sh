#!/usr/bin/env bash
# يجهّز ios/Flutter/Generated.xcconfig لبناء xcodebuild مباشرة (Codemagic):
# نقطة البداية وتشويش كود Dart (مفتاح الاشتراكات العام في license_public_key.dart).
# الاستخدام: bash tool/ci/ios_xcconfig.sh lib/main.dart
set -euo pipefail
target="${1:-lib/main.dart}"
cfg=ios/Flutter/Generated.xcconfig
symbols="${CM_BUILD_DIR:-$PWD}/build/symbols/ios"
mkdir -p "$symbols"
sed -i.bak -e '/^FLUTTER_TARGET=/d' -e '/^DART_OBFUSCATION=/d' -e '/^SPLIT_DEBUG_INFO=/d' "$cfg"
{
  echo "FLUTTER_TARGET=$target"
  echo "DART_OBFUSCATION=true"
  echo "SPLIT_DEBUG_INFO=$symbols"
} >> "$cfg"
grep -E '^(FLUTTER_TARGET|DART_OBFUSCATION|SPLIT_DEBUG_INFO)=' "$cfg"
