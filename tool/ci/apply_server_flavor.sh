#!/usr/bin/env bash
# يجهّز نسخة «سيرفر الشبكة» لمنصة معيّنة قبل البناء (في CI بس، على نسخة البناء).
# الاستخدام: bash tool/ci/apply_server_flavor.sh <android|ios|windows|linux>
# أندرويد بيستخدم SERVER_APP=1 في build.gradle.kts، فمش محتاج تعديل ملفات.
set -euo pipefail
platform="${1:-}"
case "$platform" in
  ios)
    # معرّف مختلف عشان السيرفر يتثبت جنب التطبيق (LiveContainer أو أي طريقة تانية).
    sed -i.bak 's/PRODUCT_BUNDLE_IDENTIFIER = com.example.libraryManagement;/PRODUCT_BUNDLE_IDENTIFIER = com.example.libraryManagement.server;/' ios/Runner.xcodeproj/project.pbxproj
    /usr/libexec/PlistBuddy -c 'Set :CFBundleDisplayName سيرفر الشبكة' ios/Runner/Info.plist 2>/dev/null \
      || sed -i.bak 's#<string>Library Management</string>#<string>سيرفر الشبكة</string>#' ios/Runner/Info.plist
    ;;
  windows)
    sed -i.bak 's/window.Create(L"Library Manager", origin, size)/window.Create(L"Library Manager - Server", origin, size)/' windows/runner/main.cpp
    ;;
  linux)
    # GTK بيشغّل نسخة واحدة لكل معرّف، فالسيرفر لازم معرّف مختلف عشان يشتغلوا مع بعض.
    sed -i 's/set(APPLICATION_ID "com.example.library_management")/set(APPLICATION_ID "com.example.library_management.server")/' linux/CMakeLists.txt
    sed -i 's/set(BINARY_NAME "library_management")/set(BINARY_NAME "library_management_server")/' linux/CMakeLists.txt
    sed -i 's/"Library Manager"/"Library Manager - Server"/g' linux/runner/my_application.cc
    ;;
  android)
    ;;
  *)
    echo "usage: $0 <android|ios|windows|linux>" >&2
    exit 1
    ;;
esac
echo "server flavor applied for $platform"
