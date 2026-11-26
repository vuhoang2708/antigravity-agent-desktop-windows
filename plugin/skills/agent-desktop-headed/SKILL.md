---
name: agent-desktop-headed
description: >-
  Điều khiển ứng dụng Windows Desktop ở chế độ --headed (chuột và bàn phím vật lý qua SendInput) với agent-desktop MCP.
  Sử dụng CHỈ KHI chế độ headless mặc định (skill agent-desktop) bị POLICY_DENIED hoặc không bấm được phần tử:
  cần desktop_mouse_click theo tọa độ bounds, desktop_type, double-click, triple-click, right-click, hover, drag, focus,
  chọn radiobutton trong popup Electron (ví dụ đổi mô hình theo tên User chỉ định trên ChatGPT.exe), hoặc bấm nút toolbar Electron không nhận UIA DoDefaultAction.
---

# Kỹ năng Toàn cục: `agent-desktop-headed` (Chế độ `--headed` Vật lý)

> Verified: 2026-11-26 | Package: `agent-desktop@1.3.1` | OS: Windows 11 x64 | Mode: MCP `--headed` (`"args": ["mcp", "--headed"]`)

## 1. Khi nào dùng `agent-desktop-headed` (và khi nào KHÔNG dùng)

- **Dùng khi bắt buộc thao tác vật lý (`headless` không làm được):**
  - Các lệnh bị `POLICY_DENIED` ở `headless`: `mouse-click --xy`, `mouse-move`, `hover`, `drag`, `type`, `double-click`, `triple-click`, `right-click`, `focus`, đọc/bấm notification khi Action Center đang đóng.
  - Popup/Menu Electron từ chối `Click`/`Select` ngữ nghĩa ở `headless`: điển hình là chọn `radiobutton` trong menu `"Chọn mô hình"` của `ChatGPT.exe` (theo đúng tên mô hình User yêu cầu), hoặc bấm `More actions` / `Toggle Sidebar` trên `Antigravity.exe`.
  - Vùng giao diện tự vẽ (`custom-rendered`) cần click theo tọa độ ảnh chụp (khi đã có User approval Cấp độ 3).
- **KHÔNG dùng khi `headless` đã làm được:**
  - Nếu chỉ đọc cây `UIA`, chụp `screenshot`, `restore`, `minimize`, điền text vào `textfield` hỗ trợ `ValuePattern` (`ChatGPT.exe` `"Làm việc với Codex"`), hay bấm nút Ribbon chuẩn -> dùng kỹ năng **`agent-desktop`** (`headless`) để không cướp chuột của người dùng.

## 2. Điều kiện Tiên quyết & Cách Kiểm tra Tiến trình `--headed`

1. **Kiểm tra tiến trình MCP đang chạy đã có `--headed` chưa (chỉ-đọc):**
   ```powershell
   Get-CimInstance Win32_Process -Filter "Name='agent-desktop-win32-x64.exe'" | Select-Object ProcessId, CreationDate, CommandLine
   ```
   - Nếu `CommandLine` kết thúc bằng `mcp --headed` -> sẵn sàng chạy lệnh vật lý.
   - Nếu `CommandLine` chỉ là `mcp` -> cần sao lưu cấu hình + **User approval Cấp độ 3**, chạy `.\switch-mode.ps1 -Mode headed`, sau đó hướng dẫn User bấm Refresh trong `Customizations > Installed > MCP Servers` (hoặc tắt/bật lại Plugin) và kiểm chứng lại `CommandLine` mới vì tiến trình MCP đang chạy không tự nạp lại khi chỉ sửa tệp cấu hình.

## 3. Quy trình Chuẩn Bấm Chuột theo Tọa độ (`Bounds-to-MouseClick`)

Thay vì đoán pixel trên ảnh, luôn kết hợp cây `UIA` có tọa độ với chuột vật lý để đạt độ chính xác cao:

1. **Đưa cửa sổ đích lên mặt tiền & không bị che khuất:**
   - Gọi `desktop_restore` (nếu `minimized: true`) rồi `desktop_focus_window(window_id=...)`.
   - Gọi `desktop_list_windows` kiểm tra cửa sổ đích đang `is_focused: true` và ghi nhận khung `bounds` cửa sổ (`x, y, width, height`).
   - *Chú ý:* Nếu `focus-window` báo `"Window focus did not settle"` nhưng `desktop_list_windows` vẫn thấy cửa sổ đích đứng đầu (`is_focused: true`), có thể tiếp tục; nếu có cửa sổ khác đang đè lên tọa độ đích, **DỪNG NGAY**.
2. **Đo `bounds` chính xác của phần tử cần bấm:**
   - Gọi `desktop_snapshot(window_id=..., root="<RootWebArea_ref>", max_depth=15, compact=true, include_bounds=true, timeout_ms=15000)`.
   - Tính tâm phần tử: `cx = round(x + width / 2)`, `cy = round(y + height / 2)`.
   - Xác minh `(cx, cy)` nằm hoàn toàn bên trong `bounds` cửa sổ đích.
3. **Thực thi & Đóng popup gọn gàng:**
   - Gọi `desktop_mouse_click(xy="<cx>,<cy>")`.
   - Nếu cần đóng menu/popover sau khi chọn, gọi `desktop_press(window_id=..., combo="escape")`.
4. **Hậu kiểm kép (`UIA` + Thị giác):**
   - Gọi `desktop_snapshot` xác nhận nhãn/trạng thái đã thay đổi đúng ý.
   - Gọi `desktop_screenshot` và đọc lại ảnh để chứng minh kết quả nhìn thấy được.

## 4. Bốn Rủi ro Thực tế & Chốt Chặn An toàn Bắt buộc (`Guardrails`)

| STT | Rủi ro khi bật `--headed` | Biện pháp phòng vệ bắt buộc |
| :--- | :--- | :--- |
| 1 | **Cướp chuột & tiêu điểm (`Focus/Cursor Stealing`)** khi người dùng đang thao tác máy | Chỉ chạy chuỗi lệnh `--headed` khi được User xác nhận/yêu cầu; hạn chế bấm lặp; khi không cần nữa đề xuất quay về `headless`. |
| 2 | **Bấm nhầm do cửa sổ/popup nhảy đè (`Occluded Window`)** vì `mouse-click` dùng tọa độ màn hình tuyệt đối | Luôn kiểm tra `desktop_list_windows` ngay trước khi bấm và đo `include_bounds: true` tươi ngay trước `desktop_mouse_click`; không dùng lại tọa độ cũ qua nhiều bước. |
| 3 | **Gõ nhầm cửa sổ khi dùng `type` / `press`** qua hàng đợi bàn phím hệ thống | Xác minh `is_focused: true` đúng cửa sổ đích trước khi gửi phím; giữ nguyên danh sách phím tắt bị chặn mặc định (`alt+f4`, `win+l`, `win+d`, `alt+tab`, `win+r`, `win+x`, `win+e`, `ctrl+shift+esc`). |
| 4 | **Quên quay lại chế độ `headless` an toàn** sau khi hoàn tất tác vụ đặc thù | Luôn giữ bản sao lưu `.bak` (do `switch-mode.ps1` tự tạo) và chạy `.\switch-mode.ps1 -Mode headless` ngay khi hoàn tất tác vụ vật lý. |

## 5. Tài liệu Tham chiếu & Quay lui

- [headed-playbooks.md](./references/headed-playbooks.md) — Kịch bản thực chiến `--headed` đã kiểm chứng (đổi mô hình theo chỉ định trên `ChatGPT.exe`, thao tác tọa độ `bounds`, quy trình chuyển đổi `--headed` <-> `headless`).
- **Quay lui về `headless` an toàn (sau đó Refresh MCP trong Antigravity):**
  ```powershell
  .\switch-mode.ps1 -Mode headless
  ```
