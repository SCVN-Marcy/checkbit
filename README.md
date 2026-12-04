# Checkbit

Checklist cá nhân từ feedback Slack & Notion, với trợ lý Bit trên màn hình Mac.
Your personal checklist from Slack & Notion feedback, with Bit on your Mac screen.
Slack·Notion 피드백으로 만드는 개인 체크리스트, Mac 화면 위의 비트와 함께.

[Tiếng Việt](#tiếng-việt) · [English](#english) · [한국어](#한국어)

---

## Tiếng Việt

### Cần có
- Mac chạy **macOS 13** trở lên (chip Apple hoặc Intel).
- **Xcode Command Line Tools**: nếu máy chưa có, script sẽ tự nhắc cài.
- Tài khoản Slack và/hoặc Notion của bạn.

### Cài đặt (một lệnh)
1. Giải nén `Checkbit.zip`, ví dụ vào thư mục Downloads.
2. Mở **Terminal** rồi chạy (đổi đường dẫn nếu bạn giải nén chỗ khác):
   ```bash
   bash ~/Downloads/Checkbit/install.sh
   ```
3. Nếu hiện cửa sổ cài Command Line Tools: bấm **Install**, đợi xong rồi chạy lại lệnh trên.

Script sẽ:
- build `Checkbit.app` vào `~/Applications`;
- bật proxy Notion chạy nền trên máy;
- cài để Checkbit tự mở mỗi lần đăng nhập;
- mở app.

Tuỳ chọn: `--no-notion` nếu chỉ dùng Slack, `--no-login` nếu không muốn tự mở khi đăng nhập.

Lần đầu macOS có thể hỏi quyền **Keychain** (nơi cất token) và thư mục **Documents** (để sao lưu). Chọn **Allow** / **Always Allow**.

### Kết nối lần đầu
Bấm dấu ✓ trên thanh menu → **Mở bảng việc**.

**Slack**
1. Lấy User token (`xoxp-…`) bằng một trong hai cách:
   - **Dùng app Slack sẵn có:** nhờ người quản lý app Slack "Checkbit" thêm bạn làm *Collaborator*. Vào api.slack.com/apps → Checkbit → **OAuth & Permissions** → **Install** → **Allow** → copy *User OAuth Token*.
   - **Tự tạo app:** api.slack.com/apps → **Create New App** → **From a manifest** → dán đoạn manifest ở cuối file này → **Install to workspace** → copy *User OAuth Token*.
2. Trong Checkbit: **Cài đặt Slack** → dán token → **Kết nối & tải nhóm**. Tích các kênh có feedback cho bạn → **Lưu & lấy feedback**.

**Notion** (tuỳ chọn)
1. Trong Notion: **Settings → Developer tools → Personal access tokens → New token** → copy token (`ntn_…`). Token chỉ hiện **một lần**, nên dán vào Checkbit ngay rồi mới copy thứ khác.
2. Trong Checkbit: **Notion** → dán token, giữ ô proxy là `http://127.0.0.1:8787/` → **Tải danh sách trang**. Chọn trang chứa feedback → **Lưu**.
3. Muốn chỉ lấy một mục, ghi tên mục vào ô lọc, ví dụ `Art Feedback`.

### Dùng hằng ngày
- **Mỗi sáng:** Bit hỏi *"Hôm nay mình sẽ làm gì?"*. Có feedback mới thì nhắc bạn xem trước; không có thì mở ô để ghi checklist trong ngày.
- **⌥Space** ở bất cứ app nào để thêm việc nhanh vào checklist hôm nay.
- **17:30:** Bit tổng kết ngày, chuyển việc dở sang ngày làm việc tiếp theo và mở daily report.
- **Chế độ tập trung:** Bit tự im khi bạn đang họp (Zoom, Meet, Teams) hoặc khi bạn bật nó trên thanh menu.
- **Nối Focus của Mac với Bit:** mở app **Phím tắt** (Shortcuts) → **Tự động hoá** → **Focus**. Khi bật: **Mở URL** `checkbit://focus/on`; khi tắt: `checkbit://focus/off`.

### Góp ý cho Checkbit
Gặp lỗi hoặc có ý tưởng? Bấm **Góp ý** trên bảng việc (hoặc dấu ✓ trên thanh menu → **Góp ý cho Checkbit…**, hoặc menu của Bit). Chọn loại (lỗi / ý tưởng / khác), viết vài dòng, dán ảnh chụp màn hình nếu có, rồi **Gửi góp ý**. Góp ý được gửi thành tin nhắn riêng trên Slack, từ tài khoản của bạn, tới người làm Checkbit. Ô "Kèm thông tin máy" thêm phiên bản Checkbit và macOS để dễ tìm lỗi; bỏ tick nếu không muốn. Chưa kết nối Slack thì bấm **Sao chép nội dung** rồi tự nhắn.

### Cập nhật
Khi có bản mới, nút **Update** màu xanh hiện trên bảng việc, Bit báo *"Có bản Checkbit mới"* và menu ✓ có mục **⬆ Cập nhật Checkbit lên …**. Bấm vào là Checkbit tự tải bản mới từ GitHub, build, rồi đóng và mở lại sau khoảng 1 phút. Dữ liệu và token giữ nguyên; nếu build lỗi thì vẫn giữ bản cũ (nhật ký: `~/Library/Logs/checkbit-update.log`). Checkbit tự kiểm tra lúc mở app và mỗi 3 giờ; muốn kiểm tra ngay: menu ✓ → **Kiểm tra cập nhật**.

### Gỡ cài đặt
```bash
bash ~/Downloads/Checkbit/install.sh --uninstall
```
Bản sao lưu (`~/Documents/Checkbit Backups`) và token trong Keychain được giữ lại.

### Không dùng Mac?
Mở `index.html` bằng Chrome hoặc Edge và dùng bản web. Bản web không có Bit nổi, ⌥Space, Keychain hay sao lưu tự động, và phải để tab mở thì Checkbit mới tự kiểm tra feedback.

### Riêng tư
- Token chỉ nằm trên máy bạn, trong Keychain, và chỉ gửi tới slack.com / api.notion.com.
- Bit chỉ biết app nào đang ở phía trước và bạn rời máy bao lâu. Mọi thứ ở lại trong Checkbit trên máy bạn.
- Proxy Notion chỉ nghe ở `127.0.0.1`, máy khác không truy cập được.

---

## English

### Requirements
- A Mac with **macOS 13** or later (Apple silicon or Intel).
- **Xcode Command Line Tools**: the script will prompt you to install them if they are missing.
- Your own Slack and/or Notion account.

### Install (one command)
1. Unzip `Checkbit.zip`, for example into Downloads.
2. Open **Terminal** and run (adjust the path if you unzipped elsewhere):
   ```bash
   bash ~/Downloads/Checkbit/install.sh
   ```
3. If a Command Line Tools window appears, click **Install**, wait for it to finish, then run the command again.

The script:
- builds `Checkbit.app` into `~/Applications`;
- starts the Notion proxy in the background;
- sets Checkbit to open at login;
- opens the app.

Options: `--no-notion` if you only use Slack, `--no-login` if you don't want Checkbit to open at login.

The first time, macOS may ask for **Keychain** access (where tokens are stored) and the **Documents** folder (for backups). Choose **Allow** / **Always Allow**.

### First-time connection
Click the ✓ in the menu bar → **Open board**.

**Slack**
1. Get a User token (`xoxp-…`) in one of two ways:
   - **Use the existing Slack app:** ask the owner of the "Checkbit" Slack app to add you as a *Collaborator*. Go to api.slack.com/apps → Checkbit → **OAuth & Permissions** → **Install** → **Allow** → copy the *User OAuth Token*.
   - **Create your own app:** api.slack.com/apps → **Create New App** → **From a manifest** → paste the manifest at the end of this file → **Install to workspace** → copy the *User OAuth Token*.
2. In Checkbit: **Slack settings** → paste the token → **Connect & load groups**. Tick the channels where you receive feedback → **Save & fetch feedback**.

**Notion** (optional)
1. In Notion: **Settings → Developer tools → Personal access tokens → New token** → copy the token (`ntn_…`). It is shown **only once**, so paste it into Checkbit before copying anything else.
2. In Checkbit: **Notion** → paste the token, keep the proxy as `http://127.0.0.1:8787/` → **Load pages**. Pick the pages that hold feedback → **Save**.
3. To read only one section, type its name in the filter box, e.g. `Art Feedback`.

### Every day
- **Each morning:** Bit asks *"What are we doing today?"*. If there's new feedback it points you there first; otherwise it opens a box for today's checklist.
- **⌥Space** from any app quick-adds a task to today's checklist.
- **17:30:** Bit wraps up the day, moves leftovers to the next working day and opens the daily report.
- **Focus mode:** Bit goes quiet during meetings (Zoom, Meet, Teams) or when you switch it on in the menu bar.
- **Link your Mac Focus to Bit:** open the **Shortcuts** app → **Automation** → **Focus**. When it turns on: **Open URLs** `checkbit://focus/on`; when it turns off: `checkbit://focus/off`.

### Send feedback on Checkbit
Found a bug or have an idea? Press **Feedback** on the board (or the ✓ in the menu bar → **Góp ý cho Checkbit…**, or Bit's menu). Pick a type (bug / idea / other), write a few lines, paste a screenshot if you have one, then **Send feedback**. It arrives as a Slack direct message from your account to the person who makes Checkbit. "Include device info" adds the Checkbit and macOS versions to help track bugs down; untick it if you prefer. No Slack connected? Press **Copy message** and send it yourself.

### Updates
When a new version is out, a green **Update** button appears on the board, Bit tells you *"A new Checkbit is out"* and the ✓ menu gets **⬆ Cập nhật Checkbit lên …**. Press it and Checkbit downloads the new version from GitHub, builds it, then closes and reopens in about a minute. Your data and tokens stay; if the build fails the old version is kept (log: `~/Library/Logs/checkbit-update.log`). Checkbit checks when it opens and every 3 hours; to check now: ✓ menu → **Kiểm tra cập nhật**.

### Uninstall
```bash
bash ~/Downloads/Checkbit/install.sh --uninstall
```
Backups (`~/Documents/Checkbit Backups`) and the Keychain tokens are kept.

### Not on a Mac?
Open `index.html` in Chrome or Edge to use the web version. It has no floating Bit, ⌥Space, Keychain or automatic backups, and the tab must stay open for Checkbit to check for feedback.

### Privacy
- Tokens stay on your Mac in the Keychain and are only sent to slack.com / api.notion.com.
- Bit only knows which app is in front and how long you've been away. That stays inside Checkbit on your Mac.
- The Notion proxy only listens on `127.0.0.1`, so other machines can't reach it.

---

## 한국어

### 필요한 것
- **macOS 13** 이상의 Mac (Apple 실리콘 또는 Intel).
- **Xcode Command Line Tools**: 없으면 스크립트가 설치하라고 알려 줘요.
- 내 Slack 그리고/또는 Notion 계정.

### 설치 (명령 한 줄)
1. `Checkbit.zip`을 예를 들어 다운로드 폴더에 압축 해제하세요.
2. **터미널**을 열고 실행하세요 (다른 곳에 풀었다면 경로를 바꾸세요):
   ```bash
   bash ~/Downloads/Checkbit/install.sh
   ```
3. Command Line Tools 설치 창이 나오면 **설치**를 누르고, 끝난 뒤 위 명령을 다시 실행하세요.

스크립트가 하는 일:
- `~/Applications`에 `Checkbit.app`을 빌드해요;
- Notion 프록시를 백그라운드에서 켜요;
- 로그인할 때 Checkbit이 열리도록 설정해요;
- 앱을 열어요.

옵션: Slack만 쓰면 `--no-notion`, 로그인 시 자동 실행을 원하지 않으면 `--no-login`.

처음에는 macOS가 **키체인**(토큰 저장 위치)과 **문서** 폴더(백업용) 접근을 물을 수 있어요. **허용** / **항상 허용**을 고르세요.

### 처음 연결하기
메뉴 막대의 ✓ → **보드 열기**.

**Slack**
1. 두 방법 중 하나로 User 토큰(`xoxp-…`)을 받으세요:
   - **기존 Slack 앱 사용:** "Checkbit" Slack 앱 관리자에게 *Collaborator*로 추가해 달라고 하세요. api.slack.com/apps → Checkbit → **OAuth & Permissions** → **Install** → **Allow** → *User OAuth Token* 복사.
   - **직접 앱 만들기:** api.slack.com/apps → **Create New App** → **From a manifest** → 이 파일 끝의 manifest 붙여넣기 → **Install to workspace** → *User OAuth Token* 복사.
2. Checkbit에서: **Slack 설정** → 토큰 붙여넣기 → **연결 및 그룹 불러오기**. 피드백을 받는 채널을 체크 → **저장 및 피드백 가져오기**.

**Notion** (선택)
1. Notion에서: **설정 → Developer tools → Personal access tokens → New token** → 토큰(`ntn_…`) 복사. **한 번만** 보이니 다른 걸 복사하기 전에 바로 Checkbit에 붙여 넣으세요.
2. Checkbit에서: **Notion** → 토큰 붙여넣기, 프록시는 `http://127.0.0.1:8787/` 그대로 → **페이지 불러오기**. 피드백이 있는 페이지 선택 → **저장**.
3. 한 섹션만 읽으려면 필터 칸에 이름을 적으세요. 예: `Art Feedback`.

### 매일 쓰기
- **매일 아침:** 비트가 *"오늘은 뭘 할까요?"*라고 물어요. 새 피드백이 있으면 먼저 보라고 하고, 없으면 오늘 체크리스트를 적을 칸을 열어요.
- 어느 앱에서든 **⌥Space**로 오늘 체크리스트에 빠르게 추가.
- **17:30:** 비트가 하루를 정리하고, 남은 일을 다음 근무일로 옮기고, 데일리 리포트를 열어요.
- **집중 모드:** 회의 중(Zoom, Meet, Teams)이거나 메뉴 막대에서 켜면 비트가 조용해져요.
- **Mac 집중 모드를 비트와 연결:** **단축어** 앱 → **자동화** → **집중 모드**. 켜질 때 **URL 열기** `checkbit://focus/on`, 꺼질 때 `checkbit://focus/off`.

### Checkbit 의견 보내기
버그를 찾았거나 아이디어가 있나요? 보드의 **의견** 버튼(또는 메뉴 막대 ✓ → **Góp ý cho Checkbit…**, 또는 비트 메뉴)을 누르세요. 종류(버그 / 아이디어 / 기타)를 고르고, 몇 줄 쓰고, 스크린샷이 있으면 붙여넣은 뒤 **의견 보내기**를 누르면 돼요. 내 계정에서 Checkbit 제작자에게 Slack 개인 메시지로 보내져요. "기기 정보 포함"은 Checkbit과 macOS 버전을 함께 보내 버그를 찾기 쉽게 해 줘요. 원하지 않으면 체크를 빼세요. Slack을 연결하지 않았다면 **내용 복사**를 눌러 직접 보내세요.

### 업데이트
새 버전이 나오면 보드에 초록색 **Update** 버튼이 생기고, 비트가 *"새 Checkbit이 나왔어요"*라고 알려 주고, ✓ 메뉴에 **⬆ Cập nhật Checkbit lên …** 항목이 생겨요. 누르면 Checkbit이 GitHub에서 새 버전을 받아 빌드한 뒤, 닫혔다가 1분쯤 후에 다시 열려요. 데이터와 토큰은 그대로이고, 빌드가 실패하면 이전 버전을 유지해요 (로그: `~/Library/Logs/checkbit-update.log`). Checkbit은 앱을 열 때와 3시간마다 확인해요. 바로 확인하려면 ✓ 메뉴 → **Kiểm tra cập nhật**.

### 제거
```bash
bash ~/Downloads/Checkbit/install.sh --uninstall
```
백업(`~/Documents/Checkbit Backups`)과 키체인의 토큰은 남아요.

### Mac이 아니라면?
Chrome이나 Edge로 `index.html`을 열어 웹 버전을 쓰세요. 떠 있는 비트, ⌥Space, 키체인, 자동 백업은 없고, 탭이 열려 있어야 Checkbit이 피드백을 확인해요.

### 개인정보
- 토큰은 내 Mac의 키체인에만 있고 slack.com / api.notion.com으로만 보내져요.
- 비트는 앞에 있는 앱과 자리를 비운 시간만 알아요. 그 정보는 내 Mac의 Checkbit 안에만 있어요.
- Notion 프록시는 `127.0.0.1`에서만 동작해서 다른 기기에서는 접근할 수 없어요.

---

## Phát hành bản mới (người giữ repo)
Sửa code trong thư mục này, rồi chạy:
```bash
bash release.sh "Bản này sửa gì"
```
Script tăng số phiên bản, ghi `version.json`, đẩy lên GitHub ([SCVN-Marcy/checkbit](https://github.com/SCVN-Marcy/checkbit)), build lại app trên máy bạn và tạo lại `~/Desktop/Checkbit.zip`. Checkbit của mọi người sẽ hiện nút Update.

---

## Slack app manifest

```json
{
  "display_information": { "name": "Checkbit" },
  "oauth_config": {
    "scopes": {
      "user": [
        "channels:read", "groups:read", "mpim:read", "im:read",
        "channels:history", "groups:history", "mpim:history", "im:history",
        "users:read", "files:read", "chat:write", "files:write"
      ]
    }
  },
  "settings": { "org_deploy_enabled": false, "socket_mode_enabled": false, "token_rotation_enabled": false }
}
```
