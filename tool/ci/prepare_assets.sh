#!/usr/bin/env bash
set -euo pipefail

# ينشئ ملفات الأصول الثنائية المفقودة من المستودع حتى يكتمل البناء:
# الخطوط تُنزّل من Google Fonts (Cairo و Amiri Quran) والصور تُوضع كصور 1x1 مؤقتة
# إن لم تكن موجودة. أي ملف موجود فعلاً لا يُلمس.

mkdir -p assets/fonts assets/images assets/icons

fetch_font() {
  local url="$1"
  local dest="$2"
  if [ -s "$dest" ]; then echo "keep $dest"; return 0; fi
  if curl -fsSL --retry 3 -o "$dest" "$url"; then
    echo "downloaded $dest"
  else
    echo "WARN: could not download $dest"
    : > "$dest"
  fi
}

fetch_font "https://raw.githubusercontent.com/google/fonts/main/ofl/cairo/Cairo%5Bslnt%2Cwght%5D.ttf" "assets/fonts/Cairo-Regular.ttf"
[ -s "assets/fonts/Cairo-Bold.ttf" ] || cp "assets/fonts/Cairo-Regular.ttf" "assets/fonts/Cairo-Bold.ttf"
fetch_font "https://raw.githubusercontent.com/google/fonts/main/ofl/amiriquran/AmiriQuran-Regular.ttf" "assets/fonts/AmiriQuran-Regular.ttf"
[ -s "assets/fonts/Al Majeel.ttf" ] || cp "assets/fonts/AmiriQuran-Regular.ttf" "assets/fonts/Al Majeel.ttf"

PNG_1X1="iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
for f in assets/images/logo.png assets/images/splash.png assets/icons/add_icon.png assets/icons/delete_icon.png; do
  if [ ! -s "$f" ]; then
    printf '%s' "$PNG_1X1" | base64 -d > "$f"
    echo "placeholder $f"
  fi
done

echo "assets ready:"
find assets -type f | sort
