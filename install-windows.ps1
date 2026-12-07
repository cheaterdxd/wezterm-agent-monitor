param(
  [string]$SshUser = '',
  [string]$SshHost = '',
  [switch]$SkipAgy,
  [switch]$SkipPi,
  [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$RepoRoot = $PSScriptRoot
$HomeDir = $env:USERPROFILE
$MonitorDir = Join-Path $HomeDir '.config\wezterm-agent-monitor'

function Write-Action {
  param([string]$Message)
  if ($DryRun) {
    Write-Host "[DRY-RUN] $Message" -ForegroundColor Cyan
  } else {
    Write-Host "[INSTALL] $Message" -ForegroundColor Green
  }
}

function Ensure-Dir {
  param([string]$Path)
  if (-not (Test-Path -LiteralPath $Path)) {
    Write-Action "Tạo thư mục $Path"
    if (-not $DryRun) {
      New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }
  }
}

# 1. Backup ~/.wezterm.lua nếu đã tồn tại
$WeztermDest = Join-Path $HomeDir '.wezterm.lua'
if (Test-Path -LiteralPath $WeztermDest) {
  $BackupPath = Join-Path $HomeDir '.wezterm.lua.bak'
  if (Test-Path -LiteralPath $BackupPath) {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $BackupPath = Join-Path $HomeDir ".wezterm.lua.$stamp.bak"
  }
  Write-Action "Backup $WeztermDest -> $BackupPath"
  if (-not $DryRun) {
    Copy-Item -LiteralPath $WeztermDest -Destination $BackupPath -Force
  }
}

# 2. Cài đặt Agent Monitor Dashboard
Ensure-Dir $MonitorDir
$DashSrc = Join-Path $RepoRoot 'agent-dashboard\dashboard.mjs'
$DashDest = Join-Path $MonitorDir 'dashboard.mjs'
Write-Action "Copy $DashSrc -> $DashDest"
if (-not $DryRun) {
  Copy-Item -LiteralPath $DashSrc -Destination $DashDest -Force
}

# 3. Ghi local.lua nếu truyền -SshUser hoặc -SshHost
if (-not [string]::IsNullOrWhiteSpace($SshUser) -or -not [string]::IsNullOrWhiteSpace($SshHost)) {
  $LocalLuaPath = Join-Path $MonitorDir 'local.lua'
  $UserVal = if ([string]::IsNullOrWhiteSpace($SshUser)) { 'your-user' } else { $SshUser.Replace("'", "\'") }
  $HostVal = if ([string]::IsNullOrWhiteSpace($SshHost)) { 'your-linux-host' } else { $SshHost.Replace("'", "\'") }
  $LocalLuaContent = @"
return {
  ssh_user = '$UserVal',
  ssh_host = '$HostVal',
}
"@
  Write-Action "Ghi cấu hình SSH riêng vào $LocalLuaPath"
  if (-not $DryRun) {
    [System.IO.File]::WriteAllText($LocalLuaPath, $LocalLuaContent, [System.Text.UTF8Encoding]::new($false))
  }
}

# 4. Cài đặt ~/.wezterm.lua
$WeztermSrc = Join-Path $RepoRoot 'wezterm\.wezterm.lua'
Write-Action "Copy $WeztermSrc -> $WeztermDest"
if (-not $DryRun) {
  Copy-Item -LiteralPath $WeztermSrc -Destination $WeztermDest -Force
}

# 5. Cài đặt agy CLI hooks (tùy chọn)
if (-not $SkipAgy) {
  $GeminiConfigDir = Join-Path $HomeDir '.gemini\config'
  Ensure-Dir $GeminiConfigDir

  $AgyHookSrc = Join-Path $RepoRoot 'integrations\agy\wezterm-agy-hook.ps1'
  $AgyHookDest = Join-Path $GeminiConfigDir 'wezterm-agy-hook.ps1'
  Write-Action "Copy $AgyHookSrc -> $AgyHookDest"
  if (-not $DryRun) {
    Copy-Item -LiteralPath $AgyHookSrc -Destination $AgyHookDest -Force
  }

  $PkgHooksSrc = Join-Path $RepoRoot 'integrations\agy\hooks.json'
  $TargetHooksPath = Join-Path $GeminiConfigDir 'hooks.json'
  Write-Action "Cập nhật hook 'wezterm-agent-status' trong $TargetHooksPath"
  if (-not $DryRun) {
    $PkgObj = Get-Content -LiteralPath $PkgHooksSrc -Raw | ConvertFrom-Json
    $Merged = [ordered]@{}
    if (Test-Path -LiteralPath $TargetHooksPath) {
      $ExistingText = Get-Content -LiteralPath $TargetHooksPath -Raw
      if (-not [string]::IsNullOrWhiteSpace($ExistingText)) {
        $ExistingObj = $ExistingText | ConvertFrom-Json
        foreach ($prop in $ExistingObj.PSObject.Properties) {
          $Merged[$prop.Name] = $prop.Value
        }
      }
    }
    $Merged['wezterm-agent-status'] = $PkgObj.'wezterm-agent-status'
    $JsonOut = $Merged | ConvertTo-Json -Depth 10
    [System.IO.File]::WriteAllText($TargetHooksPath, $JsonOut, [System.Text.UTF8Encoding]::new($false))
  }
}

# 6. Cài đặt PI Agent extension (tùy chọn)
if (-not $SkipPi) {
  $PiExtDir = Join-Path $HomeDir '.pi\agent\extensions'
  Ensure-Dir $PiExtDir

  $PiSrc = Join-Path $RepoRoot 'integrations\pi\wezterm-agent-status.ts'
  $PiDest = Join-Path $PiExtDir 'wezterm-agent-status.ts'
  Write-Action "Copy $PiSrc -> $PiDest"
  if (-not $DryRun) {
    Copy-Item -LiteralPath $PiSrc -Destination $PiDest -Force
  }
}

# 7. Kiểm tra cấu hình WezTerm
if (-not $DryRun -and (Get-Command wezterm -ErrorAction SilentlyContinue)) {
  Write-Host "[VERIFY] Đang kiểm tra cú pháp .wezterm.lua..." -ForegroundColor Yellow
  & wezterm show-keys --lua | Out-Null
  if ($LASTEXITCODE -ne 0) {
    throw "wezterm show-keys --lua trả về mã lỗi $LASTEXITCODE"
  }
  Write-Host "[OK] Cấu hình WezTerm hợp lệ." -ForegroundColor Green
}

Write-Host ""
Write-Host "Hoàn tất cài đặt WezTerm Agent Monitor!" -ForegroundColor Cyan
Write-Host "  - Ctrl+Shift+D       : Mở sidebar Agent Monitor (30% bên phải)"
Write-Host "  - Ctrl+Shift+Space,d : Mở Agent Monitor trong tab riêng"
Write-Host "  - Ctrl+Shift+A       : Mở nhanh tab Agent SSH"
