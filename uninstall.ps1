<#
.SYNOPSIS
    Gỡ cài đặt an toàn Antigravity Agent Desktop Windows Kit (hỗ trợ xử lý khóa thư mục cwd của Windows).
#>
[CmdletBinding()]
param(
    [ValidateSet('Auto', 'Plugin', 'Legacy')]
    [string]$InstallMode = 'Auto',

    [string]$RuntimeDir = (Join-Path $env:USERPROFILE '.agent-desktop-runtime'),

    [string]$ServerName = 'agent-desktop',

    [switch]$KeepRuntime,

    [switch]$StopPluginProcess,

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
$PluginTarget = Join-Path $GeminiConfig 'plugins\agent-desktop-windows'
$LegacyMcpPath = Join-Path $GeminiConfig 'mcp_config.json'
$SkillsDir = Join-Path $GeminiConfig 'skills'

if ($DryRun) {
    Write-Host '[DRY-RUN] Chế độ chạy thử gỡ cài đặt: KHÔNG xóa hay sửa tệp nào.' -ForegroundColor Yellow
}

# Detect processes belonging strictly to this RuntimeDir
$matchingProcs = @()
try {
    $allProcs = Get-CimInstance Win32_Process -Filter "Name='agent-desktop-win32-x64.exe'" -ErrorAction SilentlyContinue
    foreach ($p in $allProcs) {
        if ($p.CommandLine -and $p.CommandLine.ToLowerInvariant().Contains($RuntimeDir.ToLowerInvariant())) {
            $matchingProcs += $p
        }
    }
} catch {
    # Ignore CIM query warning
}

if ($matchingProcs.Count -gt 0) {
    $pids = ($matchingProcs | ForEach-Object { $_.ProcessId }) -join ', '
    if ($DryRun) {
        Write-Host "  [DRY-RUN] Phát hiện tiến trình thuộc $RuntimeDir (PID: $pids). Dùng -StopPluginProcess để dừng trước khi xóa."
    } elseif ($StopPluginProcess) {
        Write-Host "Đang dừng tiến trình agent-desktop thuộc runtime này (PID: $pids) để nhả khóa thư mục Windows..." -ForegroundColor Cyan
        foreach ($p in $matchingProcs) {
            Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
        }
        Start-Sleep -Seconds 1
    } else {
        Write-Warning "Phát hiện tiến trình MCP thuộc $RuntimeDir đang chạy (PID: $pids). Windows có thể khóa thư mục gốc Plugin qua cwd!"
        Write-Warning 'Nếu xóa bị từ chối: hãy tắt Plugin trong Antigravity Customizations trước, hoặc chạy lại: .\uninstall.ps1 -StopPluginProcess'
    }
}

# Remove Plugin mode artifacts
if ($InstallMode -in @('Auto', 'Plugin')) {
    if (Test-Path $PluginTarget) {
        if ($DryRun) {
            Write-Host "  [DRY-RUN] Sẽ xóa thư mục Plugin: $PluginTarget"
        } else {
            try {
                Remove-Item -Recurse -Force -ErrorAction Stop $PluginTarget
                Write-Host "Đã xóa Plugin tại: $PluginTarget" -ForegroundColor Green
            } catch {
                Write-Error "Không xóa được hoàn toàn $PluginTarget vì tiến trình Antigravity/MCP vẫn giữ khóa cwd: $($_.Exception.Message)"
                Write-Host 'Cách xử lý: Tắt Plugin trong Antigravity -> Customizations, rồi chạy: .\uninstall.ps1 -StopPluginProcess' -ForegroundColor Yellow
                exit 1
            }
        }
    } else {
        Write-Host "Không thấy thư mục Plugin tại $PluginTarget (bỏ qua)."
    }
}

# Remove Legacy mode artifacts ONLY if explicitly Legacy or if Legacy entry matches RuntimeDir
if ($InstallMode -in @('Auto', 'Legacy')) {
    if (Test-Path $LegacyMcpPath) {
        try {
            $cfg = (Get-Content -Raw -Encoding UTF8 $LegacyMcpPath) | ConvertFrom-Json
            if ($cfg.mcpServers -and ($cfg.mcpServers.PSObject.Properties.Name -contains $ServerName)) {
                $entryCmd = [string]$cfg.mcpServers.$ServerName.command
                $belongsToRuntime = $entryCmd.ToLowerInvariant().Contains($RuntimeDir.ToLowerInvariant())
                if ($InstallMode -eq 'Legacy' -or $belongsToRuntime) {
                    if ($DryRun) {
                        Write-Host "  [DRY-RUN] Sẽ sao lưu $LegacyMcpPath và gỡ khóa '$ServerName' (giữ nguyên các MCP khác)."
                    } else {
                        $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
                        Copy-Item -Force $LegacyMcpPath "$LegacyMcpPath.bak.$stamp"
                        $cfg.mcpServers.PSObject.Properties.Remove($ServerName)
                        $jsonOut = $cfg | ConvertTo-Json -Depth 10
                        Write-Utf8NoBom -Path $LegacyMcpPath -Content ($jsonOut + "`n")
                        Write-Host "Đã gỡ khóa '$ServerName' khỏi $LegacyMcpPath (đã sao lưu .bak.$stamp)." -ForegroundColor Green
                    }
                } else {
                    Write-Host "Khóa '$ServerName' trong $LegacyMcpPath trỏ tới runtime khác ($entryCmd) -> giữ nguyên an toàn."
                }
            }
        } catch {
            Write-Warning "Không đọc được ${LegacyMcpPath}: $($_.Exception.Message)"
        }
    }

    if ($InstallMode -eq 'Legacy') {
        foreach ($sk in @('agent-desktop', 'agent-desktop-headed')) {
            $skPath = Join-Path $SkillsDir $sk
            if (Test-Path $skPath) {
                if ($DryRun) {
                    Write-Host "  [DRY-RUN] Sẽ xóa skill Legacy: $skPath"
                } else {
                    Remove-Item -Recurse -Force $skPath
                    Write-Host "Đã xóa skill Legacy: $skPath" -ForegroundColor Green
                }
            }
        }
    }
}

# Remove runtime folder unless -KeepRuntime
if (-not $KeepRuntime) {
    if (Test-Path $RuntimeDir) {
        if ($DryRun) {
            Write-Host "  [DRY-RUN] Sẽ xóa thư mục runtime: $RuntimeDir"
        } else {
            Remove-Item -Recurse -Force $RuntimeDir
            Write-Host "Đã xóa runtime: $RuntimeDir" -ForegroundColor Green
        }
    } else {
        Write-Host "Không thấy thư mục runtime tại $RuntimeDir (bỏ qua)."
    }
} else {
    Write-Host "Giữ nguyên thư mục runtime theo cờ -KeepRuntime: $RuntimeDir" -ForegroundColor Cyan
}

exit 0
