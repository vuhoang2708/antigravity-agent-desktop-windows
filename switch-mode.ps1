<#
.SYNOPSIS
    Chuyển đổi chế độ hoạt động của agent-desktop MCP giữa headless (mặc định an toàn) và --headed (chuột/phím vật lý).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('headless', 'headed')]
    [string]$Mode,

    [ValidateSet('Auto', 'Plugin', 'Legacy')]
    [string]$InstallMode = 'Auto',

    [string]$ServerName = 'agent-desktop',

    [switch]$ConfirmHeaded,

    [switch]$DryRun
)

$ErrorActionPreference = 'Continue'

function Write-Utf8NoBom {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Content
    )
    $enc = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Content, $enc)
}

$GeminiConfig = Join-Path $env:USERPROFILE '.gemini\config'
$PluginMcpPath = Join-Path $GeminiConfig 'plugins\agent-desktop-windows\mcp_config.json'
$LegacyMcpPath = Join-Path $GeminiConfig 'mcp_config.json'

$TargetPath = $null
if ($InstallMode -eq 'Plugin') {
    $TargetPath = $PluginMcpPath
} elseif ($InstallMode -eq 'Legacy') {
    $TargetPath = $LegacyMcpPath
} else {
    if (Test-Path $PluginMcpPath) {
        $TargetPath = $PluginMcpPath
    } elseif (Test-Path $LegacyMcpPath) {
        $TargetPath = $LegacyMcpPath
    } else {
        $TargetPath = $PluginMcpPath
    }
}

if (-not (Test-Path $TargetPath)) {
    if ($DryRun) {
        Write-Host "[DRY-RUN] Chưa phát hiện tệp cấu hình tại $TargetPath (bình thường nếu chưa cài thật). Khi có tệp, sẽ đổi '$ServerName' sang chế độ '$Mode'." -ForegroundColor Yellow
        exit 0
    }
    Write-Error "Không tìm thấy tệp cấu hình MCP tại: $TargetPath. Hãy chạy .\install.ps1 trước."
    exit 1
}

if ($Mode -eq 'headed' -and -not $ConfirmHeaded -and -not $DryRun) {
    Write-Host ''
    Write-Host '================ CẢNH BÁO AN TOÀN CHẾ ĐỘ --headed ================' -ForegroundColor Red
    Write-Host 'Chế độ --headed cho phép AI điều khiển CHUỘT và BÀN PHÍM VẬT LÝ (SendInput).' -ForegroundColor Red
    Write-Host '- Có thể cướp tiêu điểm/con trỏ nếu bạn đang gõ hoặc di chuột.' -ForegroundColor Yellow
    Write-Host '- Chỉ nên bật tạm thời cho popup Electron hoặc app không nhận UIA.' -ForegroundColor Yellow
    Write-Host '- Sau khi xong việc, chạy ngay: .\switch-mode.ps1 -Mode headless' -ForegroundColor Yellow
    Write-Host '====================================================================' -ForegroundColor Red
    $ack = Read-Host 'Gõ chính xác YES để bật --headed'
    if ($ack -cne 'YES') {
        Write-Host 'Đã hủy chuyển sang --headed. Cấu hình giữ nguyên.' -ForegroundColor Cyan
        exit 0
    }
}

$raw = Get-Content -Raw -Encoding UTF8 $TargetPath
$cfg = $raw | ConvertFrom-Json
if (-not $cfg.mcpServers -or -not ($cfg.mcpServers.PSObject.Properties.Name -contains $ServerName)) {
    if ($DryRun) {
        Write-Host "[DRY-RUN] Trong $TargetPath chưa thấy khóa '$ServerName' (sẽ bỏ qua hoặc yêu cầu -ServerName khớp)." -ForegroundColor Yellow
        exit 0
    }
    Write-Error "Không tìm thấy khóa '$ServerName' trong $TargetPath."
    exit 1
}

$newArgs = if ($Mode -eq 'headed') { @('mcp', '--headed') } else { @('mcp') }

if ($DryRun) {
    Write-Host "[DRY-RUN] Sẽ sao lưu $TargetPath sang .bak.<timestamp> và cập nhật $ServerName.args = $($newArgs -join ' ')." -ForegroundColor Yellow
    exit 0
}

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$bakPath = "$TargetPath.bak.$stamp"
Copy-Item -Force $TargetPath $bakPath

$cfg.mcpServers.$ServerName | Add-Member -NotePropertyName 'args' -NotePropertyValue $newArgs -Force
$jsonOut = $cfg | ConvertTo-Json -Depth 10
Write-Utf8NoBom -Path $TargetPath -Content ($jsonOut + "`n")

Write-Host "Đã chuyển $ServerName sang chế độ '$Mode' tại: $TargetPath" -ForegroundColor Green
Write-Host "Bản sao lưu: $bakPath"
Write-Host ''
Write-Host 'QUAN TRỌNG — BẮT BUỘC NẠP LẠI MCP (Sửa JSON không tự đổi tiến trình đang chạy):' -ForegroundColor Yellow
Write-Host '  1. Mở Antigravity -> Customizations -> tắt/bật lại Plugin hoặc bấm Refresh MCP Servers.'
Write-Host '  2. Kiểm chứng dòng lệnh tiến trình mới đã áp dụng cờ mới:'
Write-Host '     Get-CimInstance Win32_Process -Filter "Name=''agent-desktop-win32-x64.exe''" | Select-Object ProcessId, CommandLine'
exit 0
