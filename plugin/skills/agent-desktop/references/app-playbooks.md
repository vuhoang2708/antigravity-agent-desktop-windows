# Quy trình Thực chiến `headless` Theo Ứng dụng (`App Playbooks`)

> Verified: 2026-11-26 | Phạm vi: Chế độ `headless` (không cướp chuột) trên `WinSta0\Default`

---

## Playbook A — `ChatGPT.exe` (OpenAI Codex / Electron) Relay (`Antigravity ↔ Codex`)

Áp dụng khi chuyển prompt từ Antigravity sang một cuộc hội thoại chỉ định trong `ChatGPT.exe`, theo dõi tiến độ/xin cấp quyền và thu phản hồi về Antigravity ở chế độ `headless`.

1. **Lấy `window_id` tươi & hiển thị cửa sổ:**
   - Gọi `desktop_list_windows(app="ChatGPT.exe")` để lấy `window_id` (`w-*`) mới nhất.
   - Nếu `minimized: true`, gọi `desktop_restore(window_id=...)`.
2. **Mở khóa cây `UIA` của Electron (`Mẹo bắt buộc`):**
   - Gọi `desktop_snapshot(window_id=..., skeleton=true, interactive_only=false, compact=true, timeout_ms=15000)` để lộ nút gốc **`RootWebArea`** (`@<snap>:e2`).
3. **Khoan sâu `RootWebArea` & chọn đúng cuộc hội thoại đích (Xử lý trùng tên sidebar):**
   - Gọi `desktop_snapshot(window_id=..., root="<RootWebArea_ref>", compact=true, max_depth=15, timeout_ms=20000)`.
   - Nếu cuộc hội thoại đích nằm ở cả nhóm dự án (ví dụ một thư mục dự án) lẫn danh sách `Gần đây` gây `AMBIGUOUS_TARGET` khi bấm, gọi `desktop_collapse` lên `menubutton` nhóm dự án trước rồi `desktop_snapshot` lại để chỉ còn duy nhất 1 mục và bấm `desktop_click`.
4. **Kiểm tra mô hình hiện tại (CHỈ đổi khi User yêu cầu chỉ định cụ thể):**
   - Kiểm tra `menubutton` góc dưới phải ô nhập.
   - Giữ nguyên mô hình hiện hành nếu User không yêu cầu đổi. Ở `headless`, chỉ mở được tới menu danh sách (`desktop_expand` lên nút mô hình -> `desktop_click` lên `"Chọn mô hình"`), còn bấm chọn `radiobutton` bên trong popup Electron sẽ bị `preflight` từ chối. Nếu User yêu cầu đổi sang một mô hình cụ thể, chuyển sang dùng kỹ năng **`agent-desktop-headed`**.
5. **Điền prompt & gửi (Chỉ thực hiện khi có phê duyệt Cấp độ 3 cho đúng cuộc hội thoại đích):**
   - Tìm ô nhập `"Làm việc với Codex"` (`role: "textfield"`), gọi `desktop_set_value(ref_id=..., value=...)` (`ValuePattern.SetValue` hỗ trợ tiếng Việt mượt ở `headless`).
   - Chụp `desktop_snapshot` kiểm tra nút `"Gửi"` đã bật sáng, rồi gọi `desktop_click` đúng 1 lần.
6. **Theo dõi tiến độ bất đồng bộ (`schedule`, KHÔNG dùng `sleep` shell):**
   - Kiểm tra định kỳ bằng `desktop_snapshot` trên `RootWebArea`:
     - **Đang chạy:** còn nút `"Ngừng"` hoặc `"Đang suy nghĩ"` / `"Đã chạy các lệnh"`.
     - **Đang hỏi cấp quyền (`STOP CONDITION`):** xuất hiện nút duyệt/từ chối (`Approve`, `Allow`, `Run`) -> **DỪNG NGAY, chụp ảnh bằng chứng và báo nguyên văn cho User; nghiêm cấm tự bấm đồng ý.**
     - **Hoàn tất:** nút `"Ngừng"` biến mất, hiện nút `"Sao chép"`.
7. **Thu phản hồi an toàn & chống `AMBIGUOUS_TARGET`:**
   - Gọi `desktop_screenshot` để kiểm chứng thị giác.
   - Nếu nút `"Sao chép"` trả `AMBIGUOUS_TARGET` do nhiều tin nhắn cũ trùng nhãn, lấy nguyên văn phản hồi mới nhất từ tệp rollout cục bộ của Codex (`%USERPROFILE%\.codex\state_5.sqlite` trỏ tới `.jsonl` / `.jsonl.zst`).

---

## Playbook B — `AnyDesk.exe` Portable (Kiểm tra Kết nối Chỉ-đọc)

1. **Xác minh mức quyền:** Đảm bảo `AnyDesk.exe` hiện trong `desktop_list_windows` (`Medium Integrity`, không bị `UIPI` chặn).
2. **Khôi phục & đọc `tab` qua `UIA`:** `desktop_restore` (nếu `minimized: true`) -> `desktop_snapshot(skeleton=true, compact=true, timeout_ms=10000)` kiểm tra các `tab` (`New Session`, `Settings`, hoặc tab phiên remote thứ 3).
3. **Kiểm chứng trạng thái mạng bằng thị giác:** Thân AnyDesk là giao diện tự vẽ (`custom-rendered`) -> chụp `desktop_screenshot` và đọc lại ảnh xác nhận dấu tích xanh lá (`Ready / Online`) hay cảnh báo đỏ/cam. Không ghi số ID AnyDesk ra báo cáo công khai.

---

## Playbook C — New Outlook (`olk.exe`), Microsoft Office & File Explorer

1. **Chống `AMBIGUOUS_TARGET` cấp cửa sổ:** Luôn lấy `window_id` cụ thể từ `desktop_list_windows` khi có nhiều cửa sổ cùng tên (`olk.exe`, `explorer.exe`) và bỏ qua tuyệt đối các cửa sổ chứa thông tin nhạy cảm khi chưa được duyệt.
2. **Độ sâu & Timeout riêng cho New Outlook (`olk.exe` — WebView2):**
   - `desktop_restore` cửa sổ Mail chính nặng DOM có thể chạm `TIMEOUT` lần 1 (`retry: "safe"`) -> kiểm tra `desktop_list_windows` và gọi lại lần 2.
   - Cây `UIA` của New Outlook rất sâu (`18–25` tầng): luôn khoan từ node **`RootWebArea`** (không khoan từ container `group` trùng tên như `RibbonRoot`) với `max_depth: 22–25`, `timeout_ms: 20000–25000`.
3. **Chuẩn bằng chứng UAT:** Mọi phiên kiểm thử phải chụp `desktop_screenshot`, đọc lại ảnh bằng thị giác và ẩn/không trích `PII` hay nội dung email nhạy cảm.
