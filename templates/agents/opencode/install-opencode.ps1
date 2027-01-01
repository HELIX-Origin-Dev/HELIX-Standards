[CmdletBinding()]
param(
  [string]$ConfigDir = $(if ($env:OPENCODE_CONFIG_DIR) { $env:OPENCODE_CONFIG_DIR } elseif ($env:XDG_CONFIG_HOME) { Join-Path $env:XDG_CONFIG_HOME 'opencode' } else { Join-Path $HOME '.config\opencode' }),
  [string]$StandardsPath = '',
  [string]$WorkspaceAgentsPath = '',
  [switch]$LinkCheckout,
  [switch]$NoDefaultPermissions,
  [switch]$DryRun
)

# OpenCode v2 installation support: install HELIX Origin AGENTS.md,
# canonical rules, skills, and OpenCode v2 JSON config entries
# (`instructions`, `skills`, and ordered `permissions` rules).
#
# By default, copies rules and skills into the global OpenCode config
# directory so OpenCode stays self-contained even if the checkout moves.
# Pass -LinkCheckout to reference the live checkout paths instead.
# Existing files are backed up (.bak-<timestamp>) before edits.

$ErrorActionPreference = 'Stop'

$ScriptDir = $PSScriptRoot
$RepoRoot = (Resolve-Path (Join-Path $ScriptDir '..\..\..')).Path
if ($StandardsPath) {
  $RepoRoot = (Resolve-Path $StandardsPath).Path
}
$HelperScript = Join-Path $ScriptDir 'update-opencode-config.mjs'
$RulesSrc = Join-Path $RepoRoot 'rules\helix-standards.md'
$SkillsSrc = Join-Path $RepoRoot 'skills'
$TemplateAgents = Join-Path $RepoRoot 'templates\agents\AGENTS.md'

if (-not (Test-Path -LiteralPath $HelperScript)) {
  throw "OpenCode config helper not found: $HelperScript"
}
if (-not (Test-Path -LiteralPath $RulesSrc)) {
  throw "helix-standards rules not found: $RulesSrc"
}
if (-not (Test-Path -LiteralPath $SkillsSrc)) {
  throw "helix-standards skills directory not found: $SkillsSrc"
}
if (-not (Test-Path -LiteralPath $TemplateAgents)) {
  throw "AGENTS.md template not found: $TemplateAgents"
}
if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
  throw 'node is required to update OpenCode v2 JSON config files.'
}

function Backup-Once([string]$Path) {
  if (Test-Path -LiteralPath $Path) {
    $stamp = Get-Date -Format 'yyyyMMddHHmmss'
    $backup = "$Path.bak-$stamp"
    if ($DryRun) {
      Write-Host "[dry-run] backup $Path -> $backup"
    } else {
      Copy-Item -LiteralPath $Path -Destination $backup -Force
      Write-Host "[OK] backup $Path -> $backup"
    }
  }
}

function Find-ConfigFile([string]$Dir) {
  foreach ($candidate in @('opencode.jsonc', 'opencode.json')) {
    $candidatePath = Join-Path $Dir $candidate
    if (Test-Path -LiteralPath $candidatePath) { return $candidatePath }
  }
  return $null
}

Write-Host "ConfigDir:       $ConfigDir"
Write-Host "Standards root:  $RepoRoot"
Write-Host "Install mode:    $(if ($LinkCheckout) { 'link-checkout' } else { 'copy' })"
Write-Host "Workspace AGENTS: $(if ($WorkspaceAgentsPath) { $WorkspaceAgentsPath } else { '(not added)' })"

# 1. Global AGENTS.md (universal template).
$targetAgents = Join-Path $ConfigDir 'AGENTS.md'
$agentsSame = $false
if (Test-Path -LiteralPath $targetAgents) {
  $agentsSame = ((Get-FileHash -LiteralPath $targetAgents).Hash -eq (Get-FileHash -LiteralPath $TemplateAgents).Hash)
}
if ($agentsSame) {
  Write-Host '[OK] global AGENTS.md already matches the template'
} else {
  Backup-Once $targetAgents
  if ($DryRun) {
    Write-Host "[dry-run] copy $TemplateAgents -> $targetAgents"
  } else {
    New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null
    Copy-Item -LiteralPath $TemplateAgents -Destination $targetAgents -Force
    Write-Host "[OK] installed global AGENTS.md -> $targetAgents"
  }
}

# 2. Rules & skills paths (copied into ConfigDir by default).
if ($LinkCheckout) {
  $effectiveRules = $RulesSrc
  $effectiveSkills = $SkillsSrc
} else {
  $effectiveRules = Join-Path $ConfigDir 'rules\helix-standards.md'
  $effectiveSkills = Join-Path $ConfigDir 'skills'

  $rulesSame = $false
  if (Test-Path -LiteralPath $effectiveRules) {
    $rulesSame = ((Get-FileHash -LiteralPath $effectiveRules).Hash -eq (Get-FileHash -LiteralPath $RulesSrc).Hash)
  }
  if ($rulesSame) {
    Write-Host '[OK] global rules\helix-standards.md already matches the checkout'
  } else {
    Backup-Once $effectiveRules
    if ($DryRun) {
      Write-Host "[dry-run] copy $RulesSrc -> $effectiveRules"
    } else {
      New-Item -ItemType Directory -Path (Split-Path -Parent $effectiveRules) -Force | Out-Null
      Copy-Item -LiteralPath $RulesSrc -Destination $effectiveRules -Force
      Write-Host "[OK] installed rules -> $effectiveRules"
    }
  }

  Get-ChildItem -LiteralPath $SkillsSrc -Directory | Where-Object {
    Test-Path -LiteralPath (Join-Path $_.FullName 'SKILL.md')
  } | ForEach-Object {
    $destDir = Join-Path $effectiveSkills $_.Name
    if ($DryRun) {
      Write-Host "[dry-run] sync skill $($_.FullName) -> $destDir"
    } else {
      New-Item -ItemType Directory -Path $effectiveSkills -Force | Out-Null
      if (Test-Path -LiteralPath $destDir) {
        Remove-Item -LiteralPath $destDir -Recurse -Force
      }
      Copy-Item -LiteralPath $_.FullName -Destination $destDir -Recurse -Force
      Write-Host "[OK] installed skill -> $destDir"
    }
  }
}

# 3. Wire instructions, skills, and permissions in OpenCode v2 config.
$globalConfig = Find-ConfigFile $ConfigDir
if (-not $globalConfig) { $globalConfig = Join-Path $ConfigDir 'opencode.jsonc' }

$nodeArgs = @(
  $HelperScript,
  '--config', $globalConfig,
  '--instructions', $effectiveRules,
  '--skills', $effectiveSkills,
  '--read-allow', $effectiveRules,
  '--read-allow', (Join-Path $effectiveSkills '**')
)

Get-ChildItem -LiteralPath $SkillsSrc -Directory | Where-Object {
  Test-Path -LiteralPath (Join-Path $_.FullName 'SKILL.md')
} | ForEach-Object {
  $nodeArgs += @('--allow-skill', $_.Name)
}

if (-not $NoDefaultPermissions) {
  $nodeArgs += '--include-default-permissions'
}
if ($DryRun) {
  $nodeArgs += '--dry-run'
}

& node @nodeArgs
if ($LASTEXITCODE -ne 0) {
  throw "OpenCode v2 config update failed with exit code $LASTEXITCODE"
}

# 4. Workspace-local wiring: <workspace>/.opencode/opencode.jsonc
if ($WorkspaceAgentsPath) {
  $resolvedWorkspaceAgents = (Resolve-Path $WorkspaceAgentsPath).Path
  $workspaceRoot = Split-Path -Parent $resolvedWorkspaceAgents
  $localDir = Join-Path $workspaceRoot '.opencode'
  $localConfig = Find-ConfigFile $localDir
  if (-not $localConfig) { $localConfig = Join-Path $localDir 'opencode.jsonc' }
  $localArgs = @(
    $HelperScript,
    '--config', $localConfig,
    '--instructions', $resolvedWorkspaceAgents
  )
  if ($DryRun) {
    $localArgs += '--dry-run'
  }
  & node @localArgs
  if ($LASTEXITCODE -ne 0) {
    throw "Workspace OpenCode v2 config update failed with exit code $LASTEXITCODE"
  }
}

Write-Host 'OpenCode reloads config live; use /reload only to force a full reload.'
