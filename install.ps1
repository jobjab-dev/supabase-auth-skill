<#
.SYNOPSIS
    Supabase Auth Skill Installer (Windows PowerShell 5.1+ / 7+)
.DESCRIPTION
    Installs the supabase-auth skill and IDE/agent adapters into a target project directory.
    Supports both PowerShell flags (-Claude, -Cursor, -All) and GNU-style flags (--claude, --cursor, --all).
#>

[CmdletBinding()]
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$RawArgs
)

$ErrorActionPreference = 'Stop'

$TargetDir = '.'
$RepoSlug = if ($env:SUPABASE_AUTH_REPO) { $env:SUPABASE_AUTH_REPO } else { 'jobjab-dev/supabase-auth-skill' }
$Branch = if ($env:SUPABASE_AUTH_BRANCH) { $env:SUPABASE_AUTH_BRANCH } else { 'main' }
$Force = $false
$DryRun = $false

$DoClaude = $false
$DoCursor = $false
$DoWindsurf = $false
$DoCopilot = $false
$DoAntigravity = $false
$DoCodex = $false
$DoCline = $false
$DoRoo = $false

$MarkerStart = '<!-- supabase-auth-skill:start -->'
$MarkerEnd = '<!-- supabase-auth-skill:end -->'

function Show-Usage {
    @'
Usage: install.ps1 [OPTIONS]

Install the supabase-auth-skill into your current project.

Agent / IDE Flags (PowerShell -Flag or GNU --flag syntax both work):
  --claude        Install into .claude/skills/supabase-auth/
  --cursor        Install into .cursor/rules/supabase-auth.mdc
  --windsurf      Install into .windsurf/rules/supabase-auth.md
  --copilot       Install into .github/copilot-instructions.md
  --antigravity   Install into .agents/skills/supabase-auth/ and AGENTS.md
  --codex         Install into .agents/skills/supabase-auth/ and AGENTS.md
  --cline         Install into .clinerules/supabase-auth.md
  --roo           Install into .roo/rules/supabase-auth.md
  --all           Install for all supported agents and IDEs

Options:
  --target <dir>  Target project directory (default: current directory ".")
  --repo <owner/repo>
                  GitHub repository slug for remote install when run outside
                  a local clone (or set $env:SUPABASE_AUTH_REPO)
  --branch <ref>  Git branch/tag for remote fetch (default: main)
  --force         Overwrite existing target files instead of marker-appending
  --dry-run       Print actions without writing files
  -h, --help      Show this help message

Examples:
  .\install.ps1 --claude --cursor
  .\install.ps1 -All -Target C:\Projects\my-app
'@ | Write-Output
}

if (-not $RawArgs -or $RawArgs.Count -eq 0) {
    Show-Usage
    exit 1
}

$i = 0
while ($i -lt $RawArgs.Count) {
    $arg = $RawArgs[$i].ToLowerInvariant()
    switch -Regex ($arg) {
        '^--?claude$'      { $DoClaude = $true }
        '^--?cursor$'      { $DoCursor = $true }
        '^--?windsurf$'    { $DoWindsurf = $true }
        '^--?copilot$'     { $DoCopilot = $true }
        '^--?antigravity$' { $DoAntigravity = $true }
        '^--?codex$'       { $DoCodex = $true }
        '^--?cline$'       { $DoCline = $true }
        '^--?roo$'         { $DoRoo = $true }
        '^--?all$' {
            $DoClaude = $true
            $DoCursor = $true
            $DoWindsurf = $true
            $DoCopilot = $true
            $DoAntigravity = $true
            $DoCodex = $true
            $DoCline = $true
            $DoRoo = $true
        }
        '^--?target$' {
            $i++
            if ($i -ge $RawArgs.Count) { throw '--target requires a directory path' }
            $TargetDir = $RawArgs[$i]
        }
        '^--?repo$' {
            $i++
            if ($i -ge $RawArgs.Count) { throw '--repo requires an <owner>/<repo> slug' }
            $RepoSlug = $RawArgs[$i]
        }
        '^--?branch$' {
            $i++
            if ($i -ge $RawArgs.Count) { throw '--branch requires a branch or tag name' }
            $Branch = $RawArgs[$i]
        }
        '^--?force$'   { $Force = $true }
        '^--?dry-?run$' { $DryRun = $true }
        '^(-h|--?help)$' {
            Show-Usage
            exit 0
        }
        default {
            throw "Unknown option: $($RawArgs[$i]). Run with --help for usage."
        }
    }
    $i++
}

if (-not ($DoClaude -or $DoCursor -or $DoWindsurf -or $DoCopilot -or $DoAntigravity -or $DoCodex -or $DoCline -or $DoRoo)) {
    throw 'Select at least one target flag (e.g. --claude, --cursor, --all).'
}

$ScriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$LocalSkillFile = Join-Path $ScriptDir 'skills\supabase-auth\SKILL.md'
$TempDir = $null
$SourceRoot = $null

try {
    if (Test-Path -LiteralPath $LocalSkillFile) {
        $SourceRoot = $ScriptDir
    } else {
        if ([string]::IsNullOrWhiteSpace($RepoSlug)) {
            throw 'Not running inside the skill repository. Pass --repo <owner>/<repo> to fetch remotely.'
        }
        $TempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("supabase-auth-" + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $TempDir -Force | Out-Null
        $SourceRoot = $TempDir
        $RawBase = "https://raw.githubusercontent.com/$RepoSlug/$Branch"

        $SkillFiles = @(
            'skills/supabase-auth/SKILL.md',
            'skills/supabase-auth/references/email-password.md',
            'skills/supabase-auth/references/oauth-social.md',
            'skills/supabase-auth/references/phone-otp.md',
            'skills/supabase-auth/references/mfa-totp.md',
            'skills/supabase-auth/references/user-security-settings.md',
            'adapters/cursor/supabase-auth.mdc',
            'adapters/copilot/copilot-instructions.md',
            'AGENTS.md'
        )

        Write-Output "Fetching skill files from $RepoSlug@$Branch..."
        foreach ($rel in $SkillFiles) {
            $destTemp = Join-Path $SourceRoot ($rel -replace '/', [System.IO.Path]::DirectorySeparatorChar)
            $parentTemp = Split-Path -Parent $destTemp
            if (-not (Test-Path -LiteralPath $parentTemp)) {
                New-Item -ItemType Directory -Path $parentTemp -Force | Out-Null
            }
            Invoke-WebRequest -Uri "$RawBase/$rel" -OutFile $destTemp -UseBasicParsing
        }
    }

    if (-not (Test-Path -LiteralPath $TargetDir)) {
        if ($DryRun) {
            Write-Output "[dry-run] New-Item -ItemType Directory -Path $TargetDir"
        } else {
            New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
        }
    }

    $TargetAbs = if (Test-Path -LiteralPath $TargetDir) {
        (Resolve-Path -LiteralPath $TargetDir).Path
    } else {
        $TargetDir
    }

    $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

    function Copy-SkillFile {
        param([string]$SrcRel, [string]$DestRel)
        $src = Join-Path $SourceRoot ($SrcRel -replace '/', [System.IO.Path]::DirectorySeparatorChar)
        $dest = Join-Path $TargetAbs ($DestRel -replace '/', [System.IO.Path]::DirectorySeparatorChar)

        if (-not (Test-Path -LiteralPath $src)) {
            throw "Missing source file: $src"
        }
        if ($DryRun) {
            Write-Output "[dry-run] install -> $DestRel"
            return
        }
        $parent = Split-Path -Parent $dest
        if (-not (Test-Path -LiteralPath $parent)) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }
        Copy-Item -LiteralPath $src -Destination $dest -Force
        Write-Output "  [installed] $DestRel"
    }

    function Merge-MarkedFile {
        param([string]$SrcRel, [string]$DestRel)
        $src = Join-Path $SourceRoot ($SrcRel -replace '/', [System.IO.Path]::DirectorySeparatorChar)
        $dest = Join-Path $TargetAbs ($DestRel -replace '/', [System.IO.Path]::DirectorySeparatorChar)

        if (-not (Test-Path -LiteralPath $src)) {
            throw "Missing source file: $src"
        }

        $srcContent = [System.IO.File]::ReadAllText($src, [System.Text.Encoding]::UTF8).TrimEnd("`r", "`n")
        $block = "$MarkerStart`n$srcContent`n$MarkerEnd`n"

        if ($Force -or -not (Test-Path -LiteralPath $dest)) {
            if ($DryRun) {
                Write-Output "[dry-run] write -> $DestRel"
                return
            }
            $parent = Split-Path -Parent $dest
            if (-not (Test-Path -LiteralPath $parent)) {
                New-Item -ItemType Directory -Path $parent -Force | Out-Null
            }
            [System.IO.File]::WriteAllText($dest, $block, $Utf8NoBom)
            Write-Output "  [installed] $DestRel"
            return
        }

        if ($DryRun) {
            Write-Output "[dry-run] update marked block in $DestRel"
            return
        }

        $existing = [System.IO.File]::ReadAllText($dest, [System.Text.Encoding]::UTF8)
        $pattern = "(?s)$([regex]::Escape($MarkerStart)).*?$([regex]::Escape($MarkerEnd))\r?\n?"
        $cleaned = [regex]::Replace($existing, $pattern, '').TrimEnd("`r", "`n")

        $finalContent = if ([string]::IsNullOrWhiteSpace($cleaned)) {
            $block
        } else {
            "$cleaned`n`n$block"
        }

        [System.IO.File]::WriteAllText($dest, $finalContent, $Utf8NoBom)
        Write-Output "  [updated]   $DestRel (preserved existing instructions)"
    }

    function Install-SkillBundle {
        param([string]$BaseRel)
        Copy-SkillFile 'skills/supabase-auth/SKILL.md' "$BaseRel/SKILL.md"
        Copy-SkillFile 'skills/supabase-auth/references/email-password.md' "$BaseRel/references/email-password.md"
        Copy-SkillFile 'skills/supabase-auth/references/oauth-social.md' "$BaseRel/references/oauth-social.md"
        Copy-SkillFile 'skills/supabase-auth/references/phone-otp.md' "$BaseRel/references/phone-otp.md"
        Copy-SkillFile 'skills/supabase-auth/references/mfa-totp.md' "$BaseRel/references/mfa-totp.md"
        Copy-SkillFile 'skills/supabase-auth/references/user-security-settings.md' "$BaseRel/references/user-security-settings.md"
    }

    Write-Output "Installing Supabase Auth Skill into: $TargetAbs"

    $AgentsSkillInstalled = $false
    $AgentsMdInstalled = $false

    if ($DoClaude) {
        Write-Output '-> Claude Code'
        Install-SkillBundle '.claude/skills/supabase-auth'
    }

    if ($DoAntigravity -or $DoCodex) {
        Write-Output '-> Antigravity / Codex'
        if (-not $AgentsSkillInstalled) {
            Install-SkillBundle '.agents/skills/supabase-auth'
            $AgentsSkillInstalled = $true
        }
        if (-not $AgentsMdInstalled) {
            Merge-MarkedFile 'AGENTS.md' 'AGENTS.md'
            $AgentsMdInstalled = $true
        }
    }

    if ($DoCursor) {
        Write-Output '-> Cursor'
        Copy-SkillFile 'adapters/cursor/supabase-auth.mdc' '.cursor/rules/supabase-auth.mdc'
    }

    if ($DoWindsurf) {
        Write-Output '-> Windsurf'
        Copy-SkillFile 'AGENTS.md' '.windsurf/rules/supabase-auth.md'
    }

    if ($DoCopilot) {
        Write-Output '-> GitHub Copilot'
        Merge-MarkedFile 'adapters/copilot/copilot-instructions.md' '.github/copilot-instructions.md'
    }

    if ($DoCline) {
        Write-Output '-> Cline'
        Copy-SkillFile 'AGENTS.md' '.clinerules/supabase-auth.md'
    }

    if ($DoRoo) {
        Write-Output '-> Roo Code'
        Copy-SkillFile 'AGENTS.md' '.roo/rules/supabase-auth.md'
    }

    Write-Output ''
    Write-Output 'Done! Try prompting your AI agent with:'
    Write-Output '  "Audit our Supabase Auth setup using supabase-auth (check getUser vs getSession, Turnstile, open redirects, and aal2 RLS)."'
}
finally {
    if ($TempDir -and (Test-Path -LiteralPath $TempDir)) {
        Remove-Item -LiteralPath $TempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
