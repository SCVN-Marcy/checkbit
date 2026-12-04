#!/bin/bash
# Phát hành bản Checkbit mới cho mọi người (chỉ người giữ repo GitHub dùng).
#
#   bash release.sh "Bản này sửa gì"          tự tăng phiên bản (1.2 → 1.3)
#   bash release.sh "Bản này sửa gì" 2.0      đặt số phiên bản cụ thể
#
# Script sẽ: đổi CHECKBIT_VERSION trong index.html, ghi version.json, đẩy lên GitHub,
# build lại Checkbit.app trên máy bạn và tạo lại ~/Desktop/Checkbit.zip.
# Checkbit của mọi người kiểm tra GitHub mỗi 3 giờ (và lúc mở app), thấy bản mới thì hiện nút Update.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$HERE"

NOTES="${1:-}"
[ -n "$NOTES" ] || { echo 'Cách dùng: bash release.sh "Bản này sửa gì" [phiên-bản]'; exit 1; }
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "Thư mục này chưa nối với repo GitHub."; exit 1; }

CUR="$(grep -o "CHECKBIT_VERSION = '[0-9.]*'" index.html | head -1 | grep -o "[0-9][0-9.]*")"
NEW="${2:-}"
if [ -z "$NEW" ]; then
  MAJOR="${CUR%%.*}"; MINOR="${CUR#*.}"; MINOR="${MINOR%%.*}"
  NEW="$MAJOR.$((MINOR + 1))"
fi
echo "Checkbit $CUR → $NEW"

sed -i '' "s/CHECKBIT_VERSION = '$CUR'/CHECKBIT_VERSION = '$NEW'/" index.html
/usr/bin/python3 - "$NEW" "$NOTES" <<'PY'
import json, sys, datetime
json.dump({"version": sys.argv[1], "notes": sys.argv[2], "date": datetime.date.today().isoformat()},
          open("version.json", "w", encoding="utf-8"), ensure_ascii=False, indent=2)
PY

# chặn lỡ tay đẩy token lên GitHub
if git ls-files -co --exclude-standard | xargs grep -lE "xox[pbae]-[0-9A-Za-z-]{10,}|ntn_[0-9A-Za-z]{20,}|secret_[0-9A-Za-z]{20,}" 2>/dev/null; then
  echo "Dừng: các file trên có thứ trông giống token Slack/Notion."; exit 1
fi

git add -A
git commit -q -m "Checkbit $NEW: $NOTES"
git push -q
echo "✓ Đã đẩy Checkbit $NEW lên GitHub"

pkill -x Checkbit 2>/dev/null || true
bash desktop-app/build.sh
open "$HOME/Applications/Checkbit.app"
bash make-share-zip.sh
echo "✓ Xong. Checkbit của mọi người sẽ thấy nút Update trong vòng vài giờ (hoặc khi mở lại app)."
