param(
  [Parameter(Mandatory = $true, Position = 0)]
  [string]$State
)

$ErrorActionPreference = 'SilentlyContinue'

$normState = $State.Trim().ToLowerInvariant()
if ($normState -notin @('idle', 'running', 'waiting', 'done')) {
  $normState = 'idle'
}

$rawInput = ''
try {
  $rawInput = [Console]::In.ReadToEnd()
} catch {
  $rawInput = ''
}

$payload = $null
if (-not [string]::IsNullOrWhiteSpace($rawInput)) {
  try {
    $payload = $rawInput | ConvertFrom-Json
  } catch {
    $payload = $null
  }
}

$hookEventName = ''
if ($payload -and $payload.PSObject.Properties['hookEventName']) {
  $hookEventName = [string]$payload.hookEventName
}

$cwd = ''
if ($payload -and $payload.PSObject.Properties['cwd'] -and -not [string]::IsNullOrWhiteSpace([string]$payload.cwd)) {
  $cwd = [string]$payload.cwd
} elseif ($payload -and $payload.PSObject.Properties['workspacePaths'] -and $payload.workspacePaths -and $payload.workspacePaths.Count -gt 0) {
  $cwd = [string]$payload.workspacePaths[0]
} else {
  $cwd = (Get-Location).Path
}

$normCwd = $cwd.Replace('\', '/').TrimEnd('/').ToLowerInvariant()
if ([string]::IsNullOrWhiteSpace($normCwd)) {
  $normCwd = 'default'
}

$segments = $normCwd.Split('/', [System.StringSplitOptions]::RemoveEmptyEntries)
$projectName = if ($segments.Length -gt 0) { $segments[$segments.Length - 1] } else { 'agy' }

$convId = ''
if ($payload -and $payload.PSObject.Properties['conversationId']) {
  $convId = [string]$payload.conversationId
}

$stateDir = Join-Path $env:USERPROFILE '.gemini\config'
$stateFile = Join-Path $stateDir 'wezterm-agy-state.json'

try {
  if (-not (Test-Path -LiteralPath $stateDir)) {
    New-Item -ItemType Directory -Path $stateDir -Force | Out-Null
  }

  $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  $map = @{}

  if (Test-Path -LiteralPath $stateFile) {
    $existingText = [System.IO.File]::ReadAllText($stateFile, [System.Text.UTF8Encoding]::new($false))
    if (-not [string]::IsNullOrWhiteSpace($existingText)) {
      $existingObj = $existingText | ConvertFrom-Json
      if ($existingObj) {
        foreach ($prop in $existingObj.PSObject.Properties) {
          $entry = $prop.Value
          if ($entry) {
            $ts = 0L
            if ($entry.PSObject.Properties['updatedAt']) {
              $ts = [int64]$entry.updatedAt
            }
            if ($ts -eq 0 -or ($now - $ts) -le 86400) {
              $map[$prop.Name] = @{
                state          = [string]$entry.state
                name           = [string]$entry.name
                conversationId = [string]$entry.conversationId
                updatedAt      = $ts
              }
            }
          }
        }
      }
    }
  }

  $map[$normCwd] = @{
    state          = $normState
    name           = $projectName
    conversationId = $convId
    updatedAt      = $now
  }

  $jsonOut = $map | ConvertTo-Json -Depth 5
  $tmpFile = "$stateFile.$PID.tmp"
  [System.IO.File]::WriteAllText($tmpFile, $jsonOut, [System.Text.UTF8Encoding]::new($false))
  Move-Item -LiteralPath $tmpFile -Destination $stateFile -Force
} catch {
  # Fail open so hook I/O never blocks agy execution
}

if ($hookEventName -eq 'PreToolUse') {
  Write-Output '{"decision":"allow"}'
} else {
  Write-Output '{}'
}
exit 0
