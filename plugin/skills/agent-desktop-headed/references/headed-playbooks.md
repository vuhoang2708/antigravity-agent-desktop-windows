# Kịch bản Thực chiến `--headed` (`Headed Playbooks`)

> Verified: 2026-11-26 | Package: `agent-desktop@1.3.1` | Yêu cầu: Tiến trình MCP chạy với `mcp --headed`

---

## Playbook H1 — Đổi Mô hình trên `ChatGPT.exe` theo Tên Chỉ định

Kịch bản tổng quát khi User yêu cầu chuyển sang một mô hình cụ thể (đã kiểm chứng trên `ChatGPT.exe`). **Chỉ đổi mô hình khi User nêu rõ yêu cầu; không tự ý đổi mô hình mặc định.**

1. **Xác nhận tiến trình `--headed` & đưa `ChatGPT.exe` lên mặt tiền:**
   - Kiểm tra `CommandLine` chứa `mcp --headed`.
   - Gọi `desktop_list_windows(app="ChatGPT.exe")` lấy `window_id` (`w-*`) tươi; gọi `desktop_restore` (nếu `minimized: true`) + `desktop_focus_window`.
2. **Đo `bounds` của nút mô hình hiện tại & bấm mở popover chọn chế độ:**
   - Gọi `desktop_snapshot(skeleton=true, interactive_only=false, compact=true, timeout_ms=15000)` lấy `RootWebArea`.
   - Khoan sâu `desktop_snapshot(root="<RootWebArea_ref>", max_depth=15, compact=true, include_bounds=true, timeout_ms=20000)`.
   - Tìm `menubutton` mô hình hiện tại, tính tâm `(cx, cy)` từ `bounds` và gọi `desktop_mouse_click(xy="<cx>,<cy>")`.
3. **Bấm mở danh sách `"Chọn mô hình"`:**
   - Chụp lại `desktop_snapshot(root="<RootWebArea_ref>", max_depth=15, compact=true, include_bounds=true, timeout_ms=15000)`.
   - Tìm `menuitem` `"Chọn mô hình"`, tính tâm từ `bounds` và gọi `desktop_mouse_click(xy="<cx>,<cy>")`.
4. **Chọn đúng `radiobutton` theo `<Tên mô hình User yêu cầu>` & đóng popover:**
   - Chụp lại `desktop_snapshot(root="<RootWebArea_ref>", max_depth=15, compact=true, include_bounds=true, timeout_ms=15000)`.
   - Tìm `radiobutton` khớp chính xác tên mô hình User chỉ định (nếu không thấy tên khớp hoặc có nhiều biến thể mơ hồ thì dừng báo danh sách thực tế cho User, tuyệt đối không chọn bừa).
   - Tính tâm từ `bounds`, kiểm tra nằm gọn trong cửa sổ `ChatGPT.exe`, rồi gọi `desktop_mouse_click(xy="<cx>,<cy>")`.
   - Gọi `desktop_press(window_id=..., combo="escape")` để đóng popover.
5. **Xác minh kép:**
   - Chụp `desktop_snapshot` kiểm tra nhãn `menubutton` đã đổi đúng sang mô hình User yêu cầu.
   - Chụp `desktop_screenshot` và đọc lại ảnh để kiểm chứng thị giác.

---

## Playbook H2 — Các Tác vụ Vật lý Khác khi Bắt buộc `--headed`

1. **Menu/Popover của `Antigravity.exe` (`More actions`, `Toggle Sidebar`):**
   - Trong chế độ `headless`, React UI của `Antigravity.exe` bỏ qua `LegacyIAccessible.DoDefaultAction`. Khi ở `--headed`, áp dụng cùng mẫu `include_bounds: true` -> `desktop_mouse_click(xy="<cx>,<cy>")` (lưu ý `timeout_ms: 20000` cho các snapshot toàn cửa sổ Antigravity có nhiều `Chrome Legacy Window`).
2. **Thao tác `type`, `double-click`, `triple-click`, `right-click`, `drag`:**
   - Chỉ gọi khi `is_focused: true` đúng cửa sổ mục tiêu và đã xác minh không có hộp thoại khác che đè.
   - Sau `desktop_type`, luôn gọi `desktop_get` hoặc `desktop_snapshot` để xác minh chuỗi đã điền đúng (tránh `delivered_unverified`).

---

## Playbook H3 — Chuyển đổi An toàn giữa `headless` <-> `--headed`

1. **Bật `--headed`:** Chạy `.\switch-mode.ps1 -Mode headed` (tự sao lưu `.bak` và hỏi xác nhận) -> User bấm Refresh trong `Customizations > Installed > MCP Servers` (hoặc tắt/bật lại Plugin) -> kiểm tra `Win32_Process` xác nhận `CommandLine` có `--headed`.
2. **Quay về `headless`:** Chạy `.\switch-mode.ps1 -Mode headless` -> User Refresh MCP / tắt bật lại Plugin -> kiểm tra `Win32_Process` xác nhận `CommandLine` không còn `--headed`.
