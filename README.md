# Antigravity Agent Desktop Windows Kit

Bộ cài đặt **1 lệnh không cần quyền Administrator** đưa `vercel-labs/agent-desktop` (`v1.3.1`) lên **Antigravity 2.0 (Windows 11)** dưới dạng **Native Plugin** hoàn chỉnh: mặc định chạy nền **`headless` an toàn** (không cướp chuột/bàn phím), tách riêng kỹ năng **`--headed`** khi cần bấm popup Electron, và xử lý triệt để 2 bẫy đặc thù trên Windows doanh nghiệp.

---

## 1. Dành cho bạn đang dùng Codex: Vì sao nên mở thêm Antigravity với bộ này?

Nếu bạn đang dùng Codex hằng ngày trên Windows, hẳn bạn từng gặp hai rào cản khó chịu:
1. Chạy lệnh trong terminal sandbox (`WinSta0\exebox-*`) khiến công cụ tự động hóa không thấy cửa sổ thật của người dùng (`EnumWindows failed`).
2. Thư mục cấu hình dễ vướng lỗi quyền `NTFS DACL` (`private file DACL grants an untrusted principal` do kế thừa nhóm `CodexSandboxUsers`).

Bộ công cụ này giải quyết gọn cả hai vấn đề trong đúng 1 lần chạy:

| STT | Điểm vượt trội khi dùng trên Antigravity | Cơ chế giải quyết tích hợp sẵn |
| :--- | :--- | :--- |
| 1 | **Nhìn & điều khiển được cửa sổ thật (`WinSta0\Default`)** | Chạy qua **MCP Server** bám trực tiếp phiên làm việc người dùng, đọc được Settings, New Outlook (`olk.exe`), File Explorer, AnyDesk, và cả cửa sổ `ChatGPT.exe` / Codex. |
| 2 | **Tự trị dứt điểm lỗi `CodexSandboxUsers` DACL** | `install.ps1` cài runtime cô lập vào `%USERPROFILE%\.agent-desktop-runtime` và tự khóa quyền `icacls /inheritance:r` chỉ cho tài khoản hiện tại + `SYSTEM` + `Administrators`. |
| 3 | **Gọn trong 1 thẻ Plugin, không làm bẩn `mcp_config.json`** | Đóng gói chuẩn Antigravity Native Plugin (`Agent Desktop Windows`): bật/tắt 1 nút trong `Customizations`, kèm sẵn `3` câu lệnh mẫu chạy thử ngay và có thể điều phối chéo giữa Antigravity <-> Codex. |
| 4 | **Mặc định `headless` an toàn, tách riêng `--headed`** | Chạy nền không cướp chuột/bàn phím; chỉ khi gặp popup Electron từ chối UIA mới chủ động chuyển `--headed` qua `switch-mode.ps1` có cảnh báo xác nhận. |

---

## 2. Cài đặt nhanh trong 1 lệnh (`Quick Start`)

**Yêu cầu:** Windows 10/11 64-bit, `Node.js >= 18` + `npm`, đã cài Antigravity. Toàn bộ quá trình chạy 100% cục bộ ở quyền user thường, tải `agent-desktop@1.3.1` từ npm chính chủ và **không gửi dữ liệu ra ngoài**.

### Cách A — Khi máy đã có `Git`

```powershell
git clone https://github.com/vuhoang2708/antigravity-agent-desktop-windows.git
cd antigravity-agent-desktop-windows
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

### Cách B — Máy doanh nghiệp không cài `Git` (Tải ZIP minh bạch, không dùng `irm | iex`)

1. Trên trang GitHub repo, bấm **Code -> Download ZIP** rồi giải nén vào thư mục cá nhân (ví dụ `%USERPROFILE%\Downloads\antigravity-agent-desktop-windows`).
2. Mở PowerShell tại thư mục vừa giải nén và chạy:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

*(Tùy chọn hữu ích: thêm `-DryRun` để xem trước toàn bộ bước mà chưa ghi đĩa; thêm `-InstallMode Legacy` nếu muốn cài trực tiếp vào `~/.gemini/config/mcp_config.json` và `~/.gemini/config/skills/` thay vì Native Plugin.)*

### Kiểm chứng sau cài đặt (30 giây)
1. Mở Antigravity -> **Customizations -> Installed**, kiểm tra thẻ **Agent Desktop Windows** đang bật (hoặc bấm Refresh MCP Servers).
2. Bấm thử câu gợi ý đầu tiên trên thẻ Plugin: *"Kiểm tra trạng thái agent-desktop và liệt kê các cửa sổ Windows đang mở (headless)"*.
3. *(Tùy chọn)* Kiểm tra tiến trình đang chạy trong PowerShell:
```powershell
Get-CimInstance Win32_Process -Filter "Name='agent-desktop-win32-x64.exe'" | Select-Object ProcessId, CommandLine
```

---

## 3. Chế độ `headless` mặc định vs. `--headed` vật lý

| STT | Tiêu chí | `headless` (`args: ["mcp"]`) — Mặc định | `--headed` (`args: ["mcp", "--headed"]`) — Khi thật cần |
| :--- | :--- | :--- | :--- |
| 1 | Hành vi | Đọc cây `UIA`, chụp ảnh, điền ô chuẩn (`SetValue`), không cướp chuột/bàn phím. | Mở khóa `SendInput` (bấm chuột theo tọa độ `bounds`, gõ phím vật lý). |
| 2 | Kỹ năng sử dụng | `agent-desktop` | `agent-desktop-headed` |
| 3 | Khi nào dùng | 90% tác vụ đọc app, kiểm tra giao diện, gửi prompt vào ô chuẩn. | Popup/Menu Electron từ chối click ngữ nghĩa hoặc vùng tự vẽ (`custom-rendered`). |

- **Bật tạm `--headed`** (sẽ in cảnh báo đỏ, bắt gõ `YES` và tự tạo bản sao lưu `.bak`):
```powershell
powershell -ExecutionPolicy Bypass -File .\switch-mode.ps1 -Mode headed
```
- **Quay về `headless` an toàn ngay sau khi xong việc:**
```powershell
powershell -ExecutionPolicy Bypass -File .\switch-mode.ps1 -Mode headless
```
*(Lưu ý quan trọng: Sau khi chạy `switch-mode.ps1`, hãy tắt/bật lại Plugin hoặc bấm Refresh MCP trong Antigravity vì tiến trình MCP đang chạy không tự nạp lại file JSON.)*

- **Gỡ cài đặt hoàn toàn:**
```powershell
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```
*(Nếu Windows báo thư mục Plugin đang bị tiến trình MCP giữ khóa `cwd`, hãy tắt Plugin trong `Customizations` rồi chạy lại, hoặc thêm cờ `-StopPluginProcess`.)*

---

## 4. Giới hạn cứng Windows & Khắc phục sự cố

- **Lỗi `PERM_DENIED` (`UIPI`):** `agent-desktop` chạy ở `Medium Integrity`, không điều khiển được cửa sổ đang chạy quyền `Administrator`, `UAC` hay `Lock Screen`.
- **Ảnh chụp đen hoặc lỗi `"The handle is invalid"`:** Không gập nắp laptop ngắt màn hình hoặc khóa màn hình khi đang chụp ảnh.
- **Hộp thoại xin quyền (`Approve` / `Allow` / `Run`) trên ChatGPT/Codex:** Quy tắc an toàn của Plugin **cấm tuyệt đối AI tự bấm đồng ý** — Agent sẽ dừng lại báo bạn tự duyệt.
- **Máy chặn kết nối `npm` hoặc `ExecutionPolicy`:** Đảm bảo chạy đúng cờ `-ExecutionPolicy Bypass`; nếu mạng công ty chặn registry npm, kiểm tra cấu hình proxy nội bộ của `npm` trước khi chạy `install.ps1`.

---

## 5. Bản quyền & Ghi công (`Apache-2.0`)

- Phát hành theo giấy phép **Apache License 2.0** (`LICENSE`).
- Xây dựng quy trình Windows 11, hardening `NTFS DACL` và bộ kỹ năng Antigravity dựa trên mã nguồn mở xuất sắc [vercel-labs/agent-desktop](https://github.com/vercel-labs/agent-desktop) (`Apache-2.0`, xem tệp `NOTICE`). Kho này không đính kèm file `.exe`; `install.ps1` tải trực tiếp từ `npm`.
