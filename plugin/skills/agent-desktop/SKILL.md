---
name: agent-desktop
description: >-
  Điều khiển và kiểm chứng ứng dụng Windows Desktop ở chế độ headless an toàn chạy nền qua máy chủ MCP agent-desktop (Windows UI Automation - UIA).
  Sử dụng khi cần đọc cây giao diện app Windows (Office, New Outlook, File Explorer, Settings, Electron, ChatGPT/OpenAI Codex, AnyDesk),
  chụp ảnh kiểm chứng, chuyển tiếp prompt Antigravity <-> ChatGPT/Codex (desktop_set_value / desktop_click), kiểm tra kết nối AnyDesk chỉ-đọc,
  hoặc xử lý lỗi WinSta0\exebox, NTFS DACL, UIPI, TIMEOUT, STALE_REF và AMBIGUOUS_TARGET. Nếu cần chuột/phím vật lý (--headed), dùng skill agent-desktop-headed.
---

# Kỹ năng Toàn cục: `agent-desktop` (Chế độ `headless` Mặc định)

> Verified: 2026-11-26 | Package: `agent-desktop@1.3.1` (Apache-2.0) | OS: Windows 11 x64 | Scope: `headless` (không cướp chuột)

## 1. Phạm vi `headless` vs. Khi nào chuyển sang `agent-desktop-headed`

- **Kỹ năng này (`agent-desktop`):** Dành cho mọi tác vụ **quan sát (`UIA` / `screenshot`) và tương tác ngữ nghĩa không cướp chuột**:
  `status`, `list-windows`, `list-apps`, `list-displays`, `list-surfaces`, `snapshot`, `find`, `get`, `is`, `screenshot`, `click`, `set-value`, `clear`, `select`, `toggle`, `check`, `uncheck`, `expand`, `collapse`, `scroll`, `scroll-to`, `restore`, `minimize`, `maximize`, `clipboard-*`, `wait`.
- **Chuyển sang kỹ năng `agent-desktop-headed`** nếu gặp một trong các nhu cầu sau (sẽ báo `POLICY_DENIED` hoặc không kích hoạt UI ở `headless`):
  - Thao tác chuột/phím vật lý: `mouse-click --xy`, `mouse-move`, `hover`, `drag`, `type`, `double-click`, `triple-click`, `right-click`, `focus`.
  - Chọn `radiobutton` trong popup Electron (như đổi mô hình trong menu `"Chọn mô hình"` của `ChatGPT.exe`), bấm nút toolbar Electron bỏ qua `DoDefaultAction`, hoặc bấm vùng tự vẽ (`custom-rendered`).

## 2. Nguyên tắc Cốt lõi & Vòng lặp Quan sát–Hành động (`Observe-Act-Verify`)

1. **Luôn gọi qua MCP Server (`desktop_*`), KHÔNG chạy CLI qua `run_command`:**
   - CLI trong `run_command` của IDE bị cô lập trong `WinSta0\exebox-*`, khiến `EnumWindows` thất bại (`0` cửa sổ thật).
   - Máy chủ MCP `agent-desktop` bám trực tiếp trên màn hình thật **`WinSta0\Default`**.
   - Tra cứu tài liệu gốc trong binary khi cần: `desktop_skills_get(name="desktop")` và `desktop_skills_get(name="platform")`.
2. **Vòng lặp 4 bước chuẩn:**
   - **Quan sát:** `desktop_status` -> `desktop_list_windows` lấy `window_id` (`w-*`) mới nhất.
   - **Hiện cửa sổ khi cần:** Nếu `minimized: true`, gọi `desktop_restore(window_id=...)` (tránh lạm dụng `desktop_focus_window` khi không cần).
   - **Đọc cây `UIA` & nhận `@ref`:** Gọi `desktop_snapshot(window_id=..., skeleton=true, compact=true, timeout_ms=15000)` để khảo sát vỏ ngoài, rồi khoan sâu bằng `root=<@ref>`.
   - **Tác động ngữ nghĩa & Xác minh:** Dùng `desktop_click`, `desktop_set_value`, `desktop_wait`, `desktop_screenshot` rồi đọc lại trạng thái/ảnh (không chỉ dựa vào tín hiệu `succeeded`).
3. **Quy tắc mã tham chiếu `@ref` & lỗi:**
   - Khi gặp `STALE_REF` hoặc `AMBIGUOUS_TARGET`, bắt buộc `desktop_snapshot` lại; không đoán `@ref` cũ.
   - Chỉ lặp lại hành động khi `disposition.retry == "safe"`. Với `ACTION_FAILED` (`details.kind: "post_action_verification"`), đọc `details.post_state` trước (không retry mù).
   - Khi thao tác PowerShell CLI trên `WinSta0\Default`, bọc `@ref` trong nháy đơn (`'@s8f3k2p9:e1'`).

## 3. Năm Bẫy Thực chiến trên Windows 11 (Đã Kiểm chứng)

| STT | Hiện tượng / Lỗi | Nguyên nhân gốc (`VERIFIED`) | Cách xử lý chuẩn |
| :--- | :--- | :--- | :--- |
| 1 | `INTERNAL: EnumWindows failed to enumerate top-level windows` | Terminal `run_command` chạy trong `WinSta0\exebox-*`. | Chuyển sang gọi bộ công cụ MCP `desktop_*` trên `WinSta0\Default`. |
| 2 | `private file DACL grants an untrusted principal` | Thư mục `AGENT_DESKTOP_HOME` kế thừa quyền nhóm không tin cậy (như `CodexSandboxUsers`). | Tắt kế thừa quyền trên `home` bằng `icacls ... /inheritance:r` (xem [windows-setup-and-dacl.md](./references/windows-setup-and-dacl.md)). |
| 3 | Mọi phần tử trả `offscreen`, thao tác `@ref` thất bại | Cửa sổ đích đang `minimized: true`. | Gọi `desktop_restore(window_id=...)` rồi `desktop_snapshot` lại. |
| 4 | `TIMEOUT` (`3000ms`) hoặc cây chỉ hiện vỏ ngoài / thiếu ruột sâu | App UWP/Electron/WebView2 dựng cây chậm hoặc cây sâu (`New Outlook` `18–25` tầng). | Truyền `timeout_ms: 15000–30000`, `skeleton: true`, `compact: true`; với Electron/WebView2 truyền `interactive_only: false` để mở khóa `RootWebArea`, sau đó khoan từ `RootWebArea` với `max_depth: 15–25`. |
| 5 | Cây `UIA` chỉ lộ thanh tab, thân app trống (như `AnyDesk`) | Ứng dụng tự vẽ giao diện (`custom-rendered`). | Dùng `desktop_snapshot` đọc tab + `desktop_screenshot` rồi đọc ảnh kiểm chứng bằng thị giác. |

## 4. Giới hạn Cứng Windows & Chốt An toàn (`Guardrails`)

- **4 giới hạn cứng:** (1) Bị `UIPI` chặn nếu app đích chạy quyền Administrator (`PERM_DENIED`); (2) Không chạy trên `Secure Desktop` (`Lock Screen`, `UAC`), `Session 0`, hoặc laptop gập nắp ngắt xuất hình (`CopyFromScreen`: `"The handle is invalid"`); (3) Chặn phím tắt nguy hiểm (`alt+f4`, `win+l`, `win+d`, `alt+tab`, `win+r`, `win+x`, `win+e`, `ctrl+shift+esc`); (4) `desktop_sandbox_*` chưa hỗ trợ trên Windows.
- **Phân tầng phê duyệt:**
  - *Chỉ-đọc an toàn:* `desktop_status`, `desktop_list_windows`, `desktop_snapshot` trên cửa sổ đang mở sẵn.
  - *Cấp độ 2:* `desktop_restore`, `desktop_screenshot` lưu tệp kiểm chứng cục bộ, thử nghiệm không thay đổi dữ liệu thật.
  - *Cấp độ 3:* Sửa cấu hình MCP, siết `icacls`, gửi prompt vào `ChatGPT.exe`, bấm kết nối/chấp nhận `AnyDesk.exe`, hoặc gửi email/tin nhắn ra ngoài.
- **Chốt chặn tuyệt đối với `ChatGPT.exe` / Codex:** Nếu xuất hiện hộp thoại xin cấp quyền (`Approve` / `Allow` / `Run`), **DỪNG NGAY và báo nguyên văn cho User** — nghiêm cấm tự bấm đồng ý.
- **Bảo mật dữ liệu:** Không in số ID AnyDesk, secret, token hoặc nội dung email/chat riêng tư ra báo cáo công khai.

## 5. Tài liệu Tham chiếu (`references/`)

- [windows-setup-and-dacl.md](./references/windows-setup-and-dacl.md) — Cài đặt cô lập, cấu hình `headless`, khắc phục `NTFS DACL`, kiểm tra sức khỏe MCP và quay lui.
- [app-playbooks.md](./references/app-playbooks.md) — Quy trình `headless` cho `ChatGPT.exe`, `AnyDesk.exe`, `New Outlook` (`olk.exe`), Office và File Explorer.
