<#
.SYNOPSIS
    Cài đặt cô lập agent-desktop (Windows UI Automation MCP) cho Antigravity trên Windows 11 (không cần Admin).
#>
[CmdletBinding()]
param(
    [ValidateSet('Plugin', 'Legacy')]
    [string]$InstallMode = 'Plugin',

    [string]$RuntimeDir = (Join-Path $env:USERPROFILE '.agent-desktop-runtime'),

    [string]$ServerName = 'agent-desktop',

    [string]$Version = '1.3.1',

    [switch]$DryRun,

    [switch]$Force
)

$ErrorActionPreference = 'Continue'

function Write-Utf8NoBom {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Content
    )
    $parent = Split-Path -Parent $Path
    if ($parent -and -not (Test-Path $parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }
    $enc = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Content, $enc)
}

function Write-Step {
    param([string]$Message)
    Write-Host "[agent-desktop-kit] $Message" -ForegroundColor Cyan
}

Write-Host '=== Cài đặt Antigravity Agent Desktop Windows Kit (Mặc định: headless) ===' -ForegroundColor Green
if ($DryRun) {
    Write-Host '[DRY-RUN] Chế độ chạy thử: KHÔNG ghi tệp hay thay đổi hệ thống.' -ForegroundColor Yellow
}

# 1. Preflight checks
Write-Step 'Bước 1/4: Kiểm tra điều kiện môi trường Windows x64, Node.js >= 18 và Antigravity...'
if (-not [Environment]::Is64BitOperatingSystem) {
    Write-Error 'Chỉ hỗ trợ Windows 64-bit (x64).'
    exit 1
}

$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
$npmCmd = Get-Command npm -ErrorAction SilentlyContinue
if (-not $nodeCmd -or -not $npmCmd) {
    Write-Error 'Không tìm thấy Node.js / npm trong PATH. Vui lòng cài Node.js >= 18 rồi chạy lại.'
    exit 1
}

$nodeVersionRaw = (& node -v).Trim()
if ($nodeVersionRaw -match '^v?(\d+)\.') {
    $nodeMajor = [int]$Matches[1]
    if ($nodeMajor -lt 18) {
        Write-Error "Phát hiện Node $nodeVersionRaw. Yêu cầu tối thiểu Node.js >= 18."
        exit 1
    }
} else {
    Write-Error "Không đọc được phiên bản Node.js từ: $nodeVersionRaw"
    exit 1
}
Write-Host "  - Node.js: $nodeVersionRaw (Đạt >= 18)"

$RepoRoot = $PSScriptRoot
$PluginSource = Join-Path $RepoRoot 'plugin'
if (-not (Test-Path (Join-Path $PluginSource 'plugin.json'))) {
    Write-Error "Không tìm thấy thư mục nguồn plugin tại: $PluginSource"
    exit 1
}

$GeminiRoot = Join-Path $env:USERPROFILE '.gemini'
$GeminiConfig = Join-Path $GeminiRoot 'config'
if (-not (Test-Path $GeminiConfig)) {
    Write-Warning "Chưa thấy thư mục $GeminiConfig (có thể bạn chưa mở Antigravity lần đầu)."
    if ($DryRun) {
        Write-Host "  [DRY-RUN] Sẽ tạo thư mục cấu hình: $GeminiConfig"
    } else {
        New-Item -ItemType Directory -Force -Path $GeminiConfig | Out-Null
    }
}

# 2. Isolated runtime install + NTFS DACL hardening
$HomeDir = Join-Path $RuntimeDir 'home'
$BinaryPath = Join-Path $RuntimeDir 'node_modules\agent-desktop\bin\agent-desktop-win32-x64.exe'
$CurrentPrincipal = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name

Write-Step "Bước 2/4: Cài runtime agent-desktop@$Version tại $RuntimeDir và khóa NTFS DACL..."
if ($DryRun) {
    Write-Host "  [DRY-RUN] Sẽ tạo thư mục: $RuntimeDir và $HomeDir"
    Write-Host "  [DRY-RUN] Sẽ chạy: npm init -y (nếu thiếu package.json) & npm install agent-desktop@$Version"
    Write-Host "  [DRY-RUN] Sẽ khóa quyền icacls '$HomeDir' /inheritance:r cho 3 chủ thể: $CurrentPrincipal, NT AUTHORITY\SYSTEM, BUILTIN\Administrators"
} else {
    New-Item -ItemType Directory -Force -Path $RuntimeDir, $HomeDir | Out-Null
    Push-Location $RuntimeDir
    try {
        if (-not (Test-Path (Join-Path $RuntimeDir 'package.json'))) {
            & npm init -y | Out-Host
            if ($LASTEXITCODE -ne 0) {
                Write-Error "npm init thất bại với mã lỗi $LASTEXITCODE"
                exit 1
            }
        }
        & npm install "agent-desktop@$Version" | Out-Host
        if ($LASTEXITCODE -ne 0) {
            Write-Error "npm install agent-desktop@$Version thất bại với mã lỗi $LASTEXITCODE"
            exit 1
        }
    } finally {
        Pop-Location
    }

    if (-not (Test-Path $BinaryPath)) {
        Write-Error "Không tìm thấy binary sau khi cài tại: $BinaryPath"
        exit 1
    }

    & icacls $HomeDir /inheritance:r /grant:r "${CurrentPrincipal}:(OI)(CI)F" 'NT AUTHORITY\SYSTEM:(OI)(CI)F' 'BUILTIN\Administrators:(OI)(CI)F' | Out-Host
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Khóa NTFS DACL bằng icacls thất bại (mã lỗi $LASTEXITCODE)."
        exit 1
    }
}

# 3. Collision check on global mcp_config.json
Write-Step 'Bước 3/4: Kiểm tra xung đột tên MCP Server trong cấu hình toàn cục...'
$GlobalMcpPath = Join-Path $GeminiConfig 'mcp_config.json'
if (Test-Path $GlobalMcpPath) {
    try {
        $existingCfg = (Get-Content -Raw -Encoding UTF8 $GlobalMcpPath) | ConvertFrom-Json
        if ($existingCfg.mcpServers -and ($existingCfg.mcpServers.PSObject.Properties.Name -contains $ServerName)) {
            if ($InstallMode -eq 'Plugin') {
                Write-Warning "Phát hiện khóa '$ServerName' đã có sẵn trong $GlobalMcpPath. Ở chế độ Plugin, Antigravity tự thêm tiền tố 'agent-desktop-windows_$ServerName' nên không ghi đè cấu hình cũ."
            } elseif (-not $Force -and -not $DryRun) {
                Write-Error "Khóa '$ServerName' đã tồn tại trong $GlobalMcpPath. Dùng -ServerName khác hoặc truyền -Force để ghi đè (có sao lưu .bak)."
                exit 1
            } else {
                Write-Warning "Khóa '$ServerName' đã tồn tại trong $GlobalMcpPath (sẽ sao lưu .bak trước khi cập nhật khi chạy Legacy)."
            }
        }
    } catch {
        Write-Warning "Không phân tích được $GlobalMcpPath hiện tại: $($_.Exception.Message)"
    }
}

# 4. Install Plugin or Legacy mode
Write-Step "Bước 4/4: Triển khai chế độ $InstallMode (mặc định headless: args=['mcp'])..."
$McpServerObj = [ordered]@{
    command = $BinaryPath
    args    = @('mcp')
    env     = [ordered]@{
        AGENT_DESKTOP_HOME = $HomeDir
    }
}

if ($InstallMode -eq 'Plugin') {
    $PluginTarget = Join-Path $GeminiConfig 'plugins\agent-desktop-windows'
    $PluginMcpOut = Join-Path $PluginTarget 'mcp_config.json'
    if ($DryRun) {
        Write-Host "  [DRY-RUN] Sẽ sao chép plugin.json, rules\ và skills\ sang: $PluginTarget"
        Write-Host "  [DRY-RUN] Sẽ sinh tệp cấu hình UTF-8 không BOM: $PluginMcpOut (server='$ServerName', args=['mcp'])"
    } else {
        if ((Test-Path $PluginTarget) -and -not $Force) {
            Write-Warning "Thư mục Plugin đã tồn tại tại $PluginTarget — đang cập nhật đè cấu hình mới."
        }
        New-Item -ItemType Directory -Force -Path $PluginTarget | Out-Null
        foreach ($sub in @('plugin.json', 'rules', 'skills')) {
            $srcItem = Join-Path $PluginSource $sub
            if (Test-Path $srcItem) {
                Copy-Item -Path $srcItem -Destination $PluginTarget -Recurse -Force
            }
        }
        $pluginMcpDoc = [ordered]@{
            mcpServers = [ordered]@{
                $ServerName = $McpServerObj
            }
        }
        $jsonOut = $pluginMcpDoc | ConvertTo-Json -Depth 10
        Write-Utf8NoBom -Path $PluginMcpOut -Content ($jsonOut + "`n")
    }
} else {
    $SkillsTarget = Join-Path $GeminiConfig 'skills'
    if ($DryRun) {
        Write-Host "  [DRY-RUN] Sẽ sao lưu $GlobalMcpPath (nếu có) và trộn khóa '$ServerName' (args=['mcp'])"
        Write-Host "  [DRY-RUN] Sẽ sao chép 2 skill (agent-desktop, agent-desktop-headed) sang: $SkillsTarget"
    } else {
        if (Test-Path $GlobalMcpPath) {
            $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
            Copy-Item -Force $GlobalMcpPath "$GlobalMcpPath.bak.$stamp"
            $rootObj = (Get-Content -Raw -Encoding UTF8 $GlobalMcpPath) | ConvertFrom-Json
        } else {
            $rootObj = [PSCustomObject]@{}
        }
        if (-not ($rootObj.PSObject.Properties.Name -contains 'mcpServers') -or $null -eq $rootObj.mcpServers) {
            $rootObj | Add-Member -NotePropertyName 'mcpServers' -NotePropertyValue ([PSCustomObject]@{}) -Force
        }
        $rootObj.mcpServers | Add-Member -NotePropertyName $ServerName -NotePropertyValue ([PSCustomObject]$McpServerObj) -Force
        $jsonLegacy = $rootObj | ConvertTo-Json -Depth 10
        Write-Utf8NoBom -Path $GlobalMcpPath -Content ($jsonLegacy + "`n")

        New-Item -ItemType Directory -Force -Path $SkillsTarget | Out-Null
        foreach ($sk in @('agent-desktop', 'agent-desktop-headed')) {
            $skSrc = Join-Path $PluginSource "skills\$sk"
            $skDst = Join-Path $SkillsTarget $sk
            Copy-Item -Path $skSrc -Destination $SkillsTarget -Recurse -Force
        }
    }
}

Write-Host ''
Write-Host '=== HOÀN TẤT CHUẨN BỊ CÀI ĐẶT ===' -ForegroundColor Green
Write-Host '3 bước kiểm chứng trên Antigravity:' -ForegroundColor Yellow
Write-Host '  1. Mở Antigravity -> Customizations -> Installed để kiểm tra thẻ "Agent Desktop Windows" (hoặc Refresh MCP Servers).'
Write-Host '  2. Bấm thử prompt mẫu #1: "Kiểm tra trạng thái agent-desktop và liệt kê các cửa sổ Windows đang mở (headless)".'
Write-Host '  3. (Tùy chọn) Kiểm tra tiến trình sống bằng PowerShell:'
Write-Host '     Get-CimInstance Win32_Process -Filter "Name=''agent-desktop-win32-x64.exe''" | Select-Object ProcessId, CommandLine'
exit 0
