#Requires -Version 5.1
<#
.SYNOPSIS
  安装 BS / BSP / BUC Skills 到 Cursor（用户级 + 可选项目级）

.EXAMPLE
  .\install.ps1
  .\install.ps1 -Force
  .\install.ps1 -ProjectRoot "D:\gerrit\iot-server"
#>
param(
    [switch]$Force,
    [string]$ProjectRoot = "",
    [ValidateSet("cursor", "codebuddy")]
    [string]$Target = "cursor"
)

$ErrorActionPreference = "Stop"
$SourceRoot = $PSScriptRoot
$AgentDir = "." + $Target   # ~/.cursor 或 ~/.codebuddy

$SkillIds = @(
    "bsp-orchestrator",
    "buc-orchestrator",
    "code-review",
    "coder",
    "bsp-large-system",
    "ponytail",
    "ponytail-review",
    "ponytail-audit",
    "ponytail-debt",
    "ponytail-gain",
    "ponytail-help"
)

$CommandFiles = @(
    "bs.md",
    "bsp.md",
    "buc.md",
    "code-review.md",
    "coder.md",
    "cudec.md",
    "ponytail.md",
    "ponytail-review.md",
    "ponytail-audit.md",
    "ponytail-debt.md",
    "ponytail-gain.md",
    "ponytail-help.md"
)

# 源文件内统一写 ~/.cursor/，安装时按 Target 改写为对应 Agent 目录
function Copy-WithAgentPath {
    param([string]$Src, [string]$Dest)
    $text = [System.IO.File]::ReadAllText($Src, [System.Text.Encoding]::UTF8)
    if ($AgentDir -ne ".cursor") {
        $text = $text -replace '~/\.cursor/', "~/$AgentDir/"
    }
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Dest, $text, $utf8NoBom)
}

function Install-SkillsToTarget {
    param(
        [string]$SkillsRoot,
        [string]$CommandsRoot,
        [bool]$Overwrite
    )

    foreach ($id in $SkillIds) {
        $skillSrc  = Join-Path $SourceRoot "$id\SKILL.md"
        $skillDest = Join-Path $SkillsRoot $id
        $skillFile = Join-Path $skillDest "SKILL.md"

        if (-not (Test-Path $skillSrc)) { throw "Missing: $skillSrc" }

        New-Item -ItemType Directory -Force -Path $skillDest | Out-Null

        if ($Overwrite -or -not (Test-Path $skillFile)) {
            Copy-WithAgentPath -Src $skillSrc -Dest $skillFile
            Write-Host "[OK] Skill -> $skillFile"
        } else {
            Write-Host "[SKIP] Skill exists (use -Force): $skillFile"
        }
    }

    New-Item -ItemType Directory -Force -Path $CommandsRoot | Out-Null

    foreach ($cmd in $CommandFiles) {
        $cmdSrc  = Join-Path $SourceRoot "commands\$cmd"
        $cmdDest = Join-Path $CommandsRoot $cmd

        if (-not (Test-Path $cmdSrc)) { throw "Missing: $cmdSrc" }

        if ($Overwrite -or -not (Test-Path $cmdDest)) {
            Copy-WithAgentPath -Src $cmdSrc -Dest $cmdDest
            Write-Host "[OK] Command -> $cmdDest"
        } else {
            Write-Host "[SKIP] Command exists (use -Force): $cmdDest"
        }
    }
}

Write-Host "BS/BSP/BUC + Ponytail Skills install from: $SourceRoot"
Write-Host "Target agent dir: ~/$AgentDir"
Write-Host ""

$userSkills   = Join-Path $env:USERPROFILE "$AgentDir\skills"
$userCommands = Join-Path $env:USERPROFILE "$AgentDir\commands"
Install-SkillsToTarget -SkillsRoot $userSkills -CommandsRoot $userCommands -Overwrite:$Force

if ($ProjectRoot -ne "") {
    if (-not (Test-Path $ProjectRoot)) { throw "ProjectRoot not found: $ProjectRoot" }
    $projSkills   = Join-Path $ProjectRoot "$AgentDir\skills"
    $projCommands = Join-Path $ProjectRoot "$AgentDir\commands"
    Write-Host ""
    Write-Host "Project install: $ProjectRoot"
    Install-SkillsToTarget -SkillsRoot $projSkills -CommandsRoot $projCommands -Overwrite:$Force
}

Write-Host ""
Write-Host "Done. Restart the IDE (or new Agent session)."
Write-Host "Shortcuts: /bs /bsp /buc /code-review /coder /cudec /ponytail*"
Write-Host "Docs: $SourceRoot\QUICKSTART.md"
