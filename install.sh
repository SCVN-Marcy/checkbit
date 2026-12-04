#!/bin/bash
# Checkbit – cài đặt trên Mac chỉ bằng một lệnh.
#
#   bash install.sh               build Checkbit.app vào ~/Applications, bật proxy Notion,
#                                 tự mở Checkbit mỗi lần đăng nhập, rồi mở app
#   bash install.sh --no-notion   không cài proxy Notion (chỉ dùng Slack)
#   bash install.sh --no-login    không tự mở Checkbit khi đăng nhập
#   bash install.sh --uninstall   gỡ app, proxy và mục tự mở (giữ lại bản sao lưu dữ liệu)
#   bash install.sh --update      (Checkbit tự gọi khi bạn bấm Update) đợi app đóng, cài bản mới, mở lại
#
# Cần: macOS 13 trở lên và Xcode Command Line Tools (script sẽ nhắc cài nếu thiếu).
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$HOME/Applications"
APP="$APP_DIR/Checkbit.app"
SUPPORT="$HOME/Library/Application Support/Checkbit"
AGENTS="$HOME/Library/LaunchAgents"
PROXY_PLIST="$AGENTS/vn.checkbit.notion-proxy.plist"
APP_PLIST="$AGENTS/vn.checkbit.app.plist"
LOG="$HOME/Library/Logs/checkbit-notion-proxy.log"
GUI="gui/$(id -u)"

WITH_NOTION=1; WITH_LOGIN=1; UNINSTALL=0; UPDATE=0
for a in "$@"; do
  case "$a" in
    --no-notion) WITH_NOTION=0 ;;
    --no-login)  WITH_LOGIN=0 ;;
    --uninstall) UNINSTALL=1 ;;
    --update)    UPDATE=1 ;;
    -h|--help)   sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Không hiểu tuỳ chọn: $a  (xem: bash install.sh --help)"; exit 1 ;;
  esac
done

say()  { printf '\033[1;32m✓\033[0m %s\n' "$1"; }
step() { printf '\n\033[1m%s\033[0m\n' "$1"; }
stop_agent() { launchctl bootout "$GUI" "$1" >/dev/null 2>&1 || true; }
start_agent() { stop_agent "$1"; launchctl bootstrap "$GUI" "$1"; }

# ---------- gỡ cài đặt ----------
if [ "$UNINSTALL" = 1 ]; then
  step "Gỡ Checkbit"
  pkill -x Checkbit 2>/dev/null || true
  stop_agent "$APP_PLIST";   rm -f "$APP_PLIST";   say "Đã tắt tự mở khi đăng nhập"
  stop_agent "$PROXY_PLIST"; rm -f "$PROXY_PLIST"; rm -f "$SUPPORT/notion-proxy.py"; say "Đã gỡ proxy Notion"
  rm -rf "$APP"; say "Đã xoá $APP"
  echo
  echo "Giữ lại: bản sao lưu ở ~/Documents/Checkbit Backups và token trong Keychain (mục \"vn.checkbit.app\")."
  echo "Muốn xoá token: mở Keychain Access, tìm \"vn.checkbit.app\" và xoá."
  exit 0
fi

# ---------- cập nhật: đợi Checkbit đóng, giữ nguyên các lựa chọn lúc cài ----------
if [ "$UPDATE" = 1 ]; then
  echo; echo "=== Cập nhật Checkbit $(date '+%Y-%m-%d %H:%M') ==="
  for i in $(seq 1 30); do pgrep -x Checkbit >/dev/null || break; sleep 1; done
  pkill -x Checkbit 2>/dev/null || true
  [ -f "$PROXY_PLIST" ] || WITH_NOTION=0
  [ -f "$APP_PLIST" ] || WITH_LOGIN=0
fi
reopen_old() { [ -d "$APP" ] && open "$APP"; }

# ---------- kiểm tra máy ----------
step "1/4  Kiểm tra máy"
[ "$(uname)" = "Darwin" ] || { echo "Checkbit.app chỉ chạy trên macOS. Trên máy khác hãy mở index.html bằng Chrome/Edge."; exit 1; }
MAJOR="$(sw_vers -productVersion | cut -d. -f1)"
[ "$MAJOR" -ge 13 ] || { echo "Cần macOS 13 trở lên (máy đang là $(sw_vers -productVersion))."; exit 1; }
if ! xcode-select -p >/dev/null 2>&1 || ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Máy chưa có Xcode Command Line Tools (cần để build app)."
  echo "Một cửa sổ cài đặt sẽ hiện ra – bấm Install, đợi xong rồi chạy lại:  bash install.sh"
  xcode-select --install 2>/dev/null || true
  [ "$UPDATE" = 1 ] && reopen_old
  exit 1
fi
say "macOS $(sw_vers -productVersion), chip $(uname -m), đã có công cụ build"

# ---------- build app ----------
step "2/4  Build Checkbit.app"
pkill -x Checkbit 2>/dev/null || true
mkdir -p "$APP_DIR"
# build vào thư mục tạm trước; chỉ thay app cũ khi build thành công
NEW="$(mktemp -d)"
if ! bash "$HERE/desktop-app/build.sh" "$NEW"; then
  echo "✗ Build lỗi – giữ nguyên bản đang dùng."
  rm -rf "$NEW"; [ "$UPDATE" = 1 ] && reopen_old
  exit 1
fi
rm -rf "$APP"; mv "$NEW/Checkbit.app" "$APP"; rm -rf "$NEW"
xattr -dr com.apple.quarantine "$APP" 2>/dev/null || true
say "Đã cài $APP"

# ---------- proxy Notion ----------
step "3/4  Proxy Notion"
if [ "$WITH_NOTION" = 1 ]; then
  mkdir -p "$SUPPORT" "$AGENTS" "$(dirname "$LOG")"
  cp "$HERE/notion-proxy.py" "$SUPPORT/notion-proxy.py"
  cat > "$PROXY_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<!-- Checkbit: proxy Notion (127.0.0.1:8787), tự chạy khi đăng nhập. Gỡ: bash install.sh --uninstall -->
<plist version="1.0">
<dict>
  <key>Label</key><string>vn.checkbit.notion-proxy</string>
  <key>ProgramArguments</key>
  <array><string>/usr/bin/python3</string><string>$SUPPORT/notion-proxy.py</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ThrottleInterval</key><integer>30</integer>
  <key>StandardOutPath</key><string>$LOG</string>
  <key>StandardErrorPath</key><string>$LOG</string>
</dict>
</plist>
PLIST
  plutil -lint "$PROXY_PLIST" >/dev/null
  start_agent "$PROXY_PLIST"
  ok=0
  for i in 1 2 3 4 5 6 7 8 9 10; do
    if curl -s -o /dev/null -X OPTIONS "http://127.0.0.1:8787/https://api.notion.com/v1/users/me"; then ok=1; break; fi
    sleep 1
  done
  [ "$ok" = 1 ] && say "Proxy Notion đang chạy ở http://127.0.0.1:8787/" \
                || echo "⚠ Proxy chưa trả lời – xem log: $LOG"
else
  echo "Bỏ qua (--no-notion)"
fi

# ---------- tự mở khi đăng nhập ----------
step "4/4  Tự mở Checkbit khi đăng nhập"
if [ "$WITH_LOGIN" = 1 ]; then
  mkdir -p "$AGENTS"
  cat > "$APP_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<!-- Checkbit: mở Checkbit.app mỗi lần đăng nhập. Gỡ: bash install.sh --uninstall -->
<plist version="1.0">
<dict>
  <key>Label</key><string>vn.checkbit.app</string>
  <key>ProgramArguments</key>
  <array><string>/usr/bin/open</string><string>$APP</string></array>
  <key>RunAtLoad</key><true/>
</dict>
</plist>
PLIST
  plutil -lint "$APP_PLIST" >/dev/null
  start_agent "$APP_PLIST"          # RunAtLoad → mở app ngay bây giờ
  say "Checkbit sẽ tự mở mỗi lần đăng nhập"
else
  echo "Bỏ qua (--no-login)"
  open "$APP"
fi

if [ "$UPDATE" = 1 ]; then echo "✓ Đã cập nhật xong."; exit 0; fi

cat <<'DONE'

Xong! Bit đang ở góc màn hình. Việc tiếp theo:
  1. Bấm dấu ✓ trên thanh menu → "Mở bảng việc".
  2. "Cài đặt Slack": dán Slack token (xoxp-…) của bạn → "Kết nối & tải nhóm" → chọn kênh → "Lưu & lấy feedback".
  3. "Notion": dán Notion token → "Tải danh sách trang" → chọn trang chứa feedback → "Lưu".
Token được cất trong Keychain của Mac. Hướng dẫn đầy đủ: README.md
DONE
