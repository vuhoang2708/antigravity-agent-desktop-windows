# Cài đặt Cô lập, Cấu hình MCP (`headless`) & Khắc phục `NTFS DACL`

> Verified: 2026-11-26 | Package: `agent-desktop@1.3.1` | Host: Windows 11 x64 (`Medium Integrity`)

## 1. Kiến trúc Lưu trữ & Cấu hình MCP `headless` Chuẩn

Khi cài bằng `install.ps1` mặc định (`Plugin` mode), toàn bộ cấu hình được đặt gọn trong Plugin mà không chạm vào `mcp_config.json` gốc của bạn:

- **Thư mục runtime cô lập:** `%USERPROFILE%\.agent-desktop-runtime`
  - Binary thực thi: `%USERPROFILE%\.agent-desktop-runtime\node_modules\agent-desktop\bin\agent-desktop-win32-x64.exe`
  - Thư mục trạng thái (`AGENT_DESKTOP_HOME`): `%USERPROFILE%\.agent-desktop-runtime\home`
- **Thư mục Antigravity Plugin:** `%USERPROFILE%\.gemini\config\plugins\agent-desktop-windows\`
- **Mẫu cấu hình MCP chế độ `headless` chuẩn:**

```json
{
  "agent-desktop": {
    "command": "%USERPROFILE%\\.agent-desktop-runtime\\node_modules\\agent-desktop\\bin\\agent-desktop-win32-x64.exe",
    "args": [
      "mcp"
    ],
    "env": {
      "AGENT_DESKTOP_HOME": "%USERPROFILE%\\.agent-desktop-runtime\\home"
    }
  }
}
```

*Lưu ý khi cần chế độ `--headed` (chuột/bàn phím vật lý):* Chuyển sang kỹ năng **`agent-desktop-headed`**, dùng `.\switch-mode.ps1 -Mode headed` (có cảnh báo xác nhận) và bấm Refresh trong `Customizations > Installed > MCP Servers` của Antigravity.

---

## 2. Xử lý Bẫy `NTFS DACL` (Chống lỗi `CodexSandboxUsers`)

### Triệu chứng
- `desktop_status` và `desktop_list_windows` chạy thành công (`ok: true`), nhưng `desktop_snapshot` trả lỗi:
  `private file DACL grants an untrusted principal`
- **Nguyên nhân:** Thư mục trạng thái kế thừa quyền từ nhóm không tin cậy (thường gặp là `CodexSandboxUsers:(I)(OI)(CI)(RX)` trên máy có cài Codex). `agent-desktop` kiểm tra chặt `DACL` của tệp tham chiếu `@ref` trong `AGENT_DESKTOP_HOME` và chặn nếu thấy chủ thể lạ.

### Cách kiểm tra & khắc phục (`install.ps1` tự động chạy bước này)
1. Kiểm tra quyền hiện tại (chỉ-đọc):
   ```powershell
   icacls "$env:USERPROFILE\.agent-desktop-runtime\home"
   ```
2. Tắt kế thừa và chỉ giữ lại đúng 3 chủ thể tin cậy (`<DOMAIN>\<USER>` lấy động từ `[System.Security.Principal.WindowsIdentity]::GetCurrent().Name`):
   ```powershell
   $Me = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
   icacls "$env:USERPROFILE\.agent-desktop-runtime\home" /inheritance:r /grant:r "${Me}:(OI)(CI)F" "NT AUTHORITY\SYSTEM:(OI)(CI)F" "BUILTIN\Administrators:(OI)(CI)F"
   ```
3. Đọc lại xác minh chỉ còn 3 chủ thể tin cậy (`Administrators`, `SYSTEM`, và tài khoản hiện hành của bạn).

---

## 3. Kiểm tra Sức khỏe Nhanh (`Smoke Health Check` — Chỉ-đọc)

1. `desktop_status()`: kỳ vọng `"ok": true`, `"version": "1.3.1"`, `"platform": "windows"`, `"permissions.accessibility.state": "granted"`.
2. `desktop_list_windows(timeout_ms=5000)`: kỳ vọng `"ok": true`, thấy các cửa sổ thật trên `WinSta0\Default` (`"accessible": true`).
3. Kiểm tra dòng lệnh tiến trình hiện hành (`headless` hay `--headed`):
   ```powershell
   Get-CimInstance Win32_Process -Filter "Name='agent-desktop-win32-x64.exe'" | Select-Object ProcessId, CreationDate, CommandLine
   ```

---

## 4. Quy trình Quay lui (`Rollback`) & Gỡ bỏ

- **Quay về `headless` an toàn ngay lập tức:**
  ```powershell
  .\switch-mode.ps1 -Mode headless
  ```
- **Gỡ Plugin an toàn (lưu ý đóng/tắt Plugin trước nếu Windows giữ khóa `cwd` thư mục):**
  ```powershell
  .\uninstall.ps1
  ```
  *(Hoặc dùng `.\uninstall.ps1 -StopPluginProcess` để tự dừng đúng tiến trình runtime của bộ cài này trước khi xóa.)*
- **Khôi phục quyền kế thừa NTFS mặc định cho thư mục `home` (nếu cần):**
  ```powershell
  icacls "$env:USERPROFILE\.agent-desktop-runtime\home" /reset
  ```
