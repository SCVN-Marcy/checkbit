#!/bin/bash
# Tạo ~/Desktop/Checkbit.zip để gửi cho người khác.
# Chỉ gồm những file cần để cài (không có dữ liệu, token, .DS_Store hay .claude).
#   bash make-share-zip.sh            → ~/Desktop/Checkbit.zip
#   bash make-share-zip.sh <đường-dẫn.zip>
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="${1:-$HOME/Desktop/Checkbit.zip}"
FILES=(install.sh README.md index.html notion-proxy.py service-intro.html
       desktop-app/main.swift desktop-app/build.sh desktop-app/AppIcon.png desktop-app/AppIcon.svg)

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/Checkbit/desktop-app"
for f in "${FILES[@]}"; do
  [ -f "$HERE/$f" ] || { echo "Thiếu file: $f"; exit 1; }
  cp "$HERE/$f" "$TMP/Checkbit/$f"
done
chmod +x "$TMP/Checkbit/install.sh" "$TMP/Checkbit/desktop-app/build.sh"

# chặn lỡ tay gửi kèm token
if grep -rqE "xox[pbae]-[0-9A-Za-z-]{10,}|ntn_[0-9A-Za-z]{20,}|secret_[0-9A-Za-z]{20,}" "$TMP/Checkbit"; then
  echo "Dừng: có file chứa thứ trông giống token Slack/Notion."; exit 1
fi

rm -f "$OUT"
(cd "$TMP" && /usr/bin/zip -qrX "$OUT" Checkbit)
echo "Đã tạo $OUT ($(du -h "$OUT" | cut -f1))"
echo "Người nhận: giải nén rồi chạy  bash ~/Downloads/Checkbit/install.sh  (xem README.md)"
