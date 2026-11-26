# Quy tắc An toàn Agent Desktop Windows

- Mặc định luôn dùng kỹ năng `agent-desktop` ở chế độ `headless` (không cướp chuột/bàn phím); chỉ chuyển sang `agent-desktop-headed` khi gặp `POLICY_DENIED` hoặc popup Electron không nhận UIA và có xác nhận của người dùng.
- Luôn gọi bộ công cụ MCP `desktop_*` (chạy trên `WinSta0\Default`); không gọi CLI qua shell cô lập (`WinSta0\exebox-*`).
- Tín hiệu `succeeded` của UIA/Accessibility không tự chứng minh giao diện đã mở hoặc đổi trạng thái: luôn hậu kiểm bằng `desktop_snapshot` hoặc `desktop_screenshot`.
- Chốt chặn cứng: tuyệt đối không tự bấm nút `Approve` / `Allow` / `Run` trên hộp thoại xin quyền của ChatGPT/Codex hoặc ứng dụng; không vượt quyền `UIPI` (Admin), `UAC` hay `Lock Screen`.
