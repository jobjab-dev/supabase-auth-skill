#!/usr/bin/env bash
set -euo pipefail

# Supabase Auth Skill Installer (macOS / Linux)
# Installs the supabase-auth skill and IDE adapters into a target project directory.

DEFAULT_REPO="${SUPABASE_AUTH_REPO:-jobjab-dev/supabase-auth-skill}"
DEFAULT_BRANCH="${SUPABASE_AUTH_BRANCH:-main}"

TARGET_DIR="."
REPO_SLUG="$DEFAULT_REPO"
BRANCH="$DEFAULT_BRANCH"
FORCE=false
DRY_RUN=false

DO_CLAUDE=false
DO_CURSOR=false
DO_WINDSURF=false
DO_COPILOT=false
DO_ANTIGRAVITY=false
DO_CODEX=false
DO_CLINE=false
DO_ROO=false

MARKER_START="<!-- supabase-auth-skill:start -->"
MARKER_END="<!-- supabase-auth-skill:end -->"

usage() {
  cat <<'EOF'
Usage: install.sh [OPTIONS]

Install the supabase-auth-skill into your current project.

Agent / IDE Flags (choose one or more, or --all):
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
                  a local clone (or set SUPABASE_AUTH_REPO)
  --branch <ref>  Git branch/tag for remote fetch (default: main)
  --force         Overwrite existing target files instead of marker-appending
  --dry-run       Print actions without writing files
  -h, --help      Show this help message

Examples:
  ./install.sh --claude --cursor
  ./install.sh --all --target /path/to/my-app
  curl -fsSL https://raw.githubusercontent.com/jobjab-dev/supabase-auth-skill/main/install.sh | bash -s -- --all
EOF
}

log() {
  printf '%s\n' "$*"
}

die() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

if [[ $# -eq 0 ]]; then
  usage
  exit 1
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --claude) DO_CLAUDE=true ;;
    --cursor) DO_CURSOR=true ;;
    --windsurf) DO_WINDSURF=true ;;
    --copilot) DO_COPILOT=true ;;
    --antigravity) DO_ANTIGRAVITY=true ;;
    --codex) DO_CODEX=true ;;
    --cline) DO_CLINE=true ;;
    --roo) DO_ROO=true ;;
    --all)
      DO_CLAUDE=true
      DO_CURSOR=true
      DO_WINDSURF=true
      DO_COPILOT=true
      DO_ANTIGRAVITY=true
      DO_CODEX=true
      DO_CLINE=true
      DO_ROO=true
      ;;
    --target)
      shift
      [[ $# -gt 0 ]] || die "--target requires a directory path"
      TARGET_DIR="$1"
      ;;
    --repo)
      shift
      [[ $# -gt 0 ]] || die "--repo requires an <owner>/<repo> slug"
      REPO_SLUG="$1"
      ;;
    --branch)
      shift
      [[ $# -gt 0 ]] || die "--branch requires a branch or tag name"
      BRANCH="$1"
      ;;
    --force) FORCE=true ;;
    --dry-run) DRY_RUN=true ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "Unknown option: $1 (run with --help)"
      ;;
  esac
  shift
done

if ! $DO_CLAUDE && ! $DO_CURSOR && ! $DO_WINDSURF && ! $DO_COPILOT && \
   ! $DO_ANTIGRAVITY && ! $DO_CODEX && ! $DO_CLINE && ! $DO_ROO; then
  die "Select at least one target flag (e.g. --claude, --cursor, --all)."
fi

SCRIPT_DIR=""
if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi

SOURCE_ROOT=""
TMP_DIR=""
cleanup() {
  if [[ -n "$TMP_DIR" && -d "$TMP_DIR" ]]; then
    rm -rf "$TMP_DIR"
  fi
}
trap cleanup EXIT

if [[ -n "$SCRIPT_DIR" && -f "$SCRIPT_DIR/skills/supabase-auth/SKILL.md" ]]; then
  SOURCE_ROOT="$SCRIPT_DIR"
else
  [[ -n "$REPO_SLUG" ]] || die "Not running inside the skill repository. Pass --repo <owner>/<repo> to fetch remotely."
  command -v curl >/dev/null 2>&1 || die "curl is required for remote installation."
  TMP_DIR="$(mktemp -d)"
  SOURCE_ROOT="$TMP_DIR"
  RAW_BASE="https://raw.githubusercontent.com/${REPO_SLUG}/${BRANCH}"

  SKILL_FILES=(
    "skills/supabase-auth/SKILL.md"
    "skills/supabase-auth/references/email-password.md"
    "skills/supabase-auth/references/oauth-social.md"
    "skills/supabase-auth/references/phone-otp.md"
    "skills/supabase-auth/references/mfa-totp.md"
    "skills/supabase-auth/references/user-security-settings.md"
    "adapters/cursor/supabase-auth.mdc"
    "adapters/copilot/copilot-instructions.md"
    "AGENTS.md"
  )

  log "Fetching skill files from ${REPO_SLUG}@${BRANCH}..."
  for rel in "${SKILL_FILES[@]}"; do
    mkdir -p "${SOURCE_ROOT}/$(dirname "$rel")"
    curl -fsSL "${RAW_BASE}/${rel}" -o "${SOURCE_ROOT}/${rel}" || die "Failed to download ${rel}"
  done
fi

if [[ ! -d "$TARGET_DIR" ]]; then
  if $DRY_RUN; then
    log "[dry-run] mkdir -p $TARGET_DIR"
  else
    mkdir -p "$TARGET_DIR"
  fi
fi

TARGET_ABS="$(cd "$TARGET_DIR" 2>/dev/null && pwd || printf '%s' "$TARGET_DIR")"

copy_file() {
  local src_rel="$1"
  local dest_rel="$2"
  local src="${SOURCE_ROOT}/${src_rel}"
  local dest="${TARGET_ABS}/${dest_rel}"

  [[ -f "$src" ]] || die "Missing source file: $src"

  if $DRY_RUN; then
    log "[dry-run] install -> ${dest_rel}"
    return
  fi

  mkdir -p "$(dirname "$dest")"
  cp "$src" "$dest"
  log "  [installed] ${dest_rel}"
}

merge_marked_file() {
  local src_rel="$1"
  local dest_rel="$2"
  local src="${SOURCE_ROOT}/${src_rel}"
  local dest="${TARGET_ABS}/${dest_rel}"

  [[ -f "$src" ]] || die "Missing source file: $src"

  if $FORCE || [[ ! -f "$dest" ]]; then
    if $DRY_RUN; then
      log "[dry-run] write -> ${dest_rel}"
      return
    fi
    mkdir -p "$(dirname "$dest")"
    {
      printf '%s\n' "$MARKER_START"
      cat "$src"
      printf '\n%s\n' "$MARKER_END"
    } > "$dest"
    log "  [installed] ${dest_rel}"
    return
  fi

  if $DRY_RUN; then
    log "[dry-run] update marked block in ${dest_rel}"
    return
  fi

  local tmp_out
  tmp_out="$(mktemp)"
  awk -v start="$MARKER_START" -v end="$MARKER_END" '
    $0 == start { skip = 1; next }
    $0 == end { skip = 0; next }
    !skip { print }
  ' "$dest" > "$tmp_out"

  sed -e :a -e '/^\n*$/{$d;N;ba' -e '}' "$tmp_out" > "${tmp_out}.trimmed" 2>/dev/null || cp "$tmp_out" "${tmp_out}.trimmed"

  {
    if [[ -s "${tmp_out}.trimmed" ]]; then
      cat "${tmp_out}.trimmed"
      printf '\n\n'
    fi
    printf '%s\n' "$MARKER_START"
    cat "$src"
    printf '\n%s\n' "$MARKER_END"
  } > "$dest"

  rm -f "$tmp_out" "${tmp_out}.trimmed"
  log "  [updated]   ${dest_rel} (preserved existing instructions)"
}

install_skill_bundle() {
  local base_dir="$1"
  copy_file "skills/supabase-auth/SKILL.md" "${base_dir}/SKILL.md"
  copy_file "skills/supabase-auth/references/email-password.md" "${base_dir}/references/email-password.md"
  copy_file "skills/supabase-auth/references/oauth-social.md" "${base_dir}/references/oauth-social.md"
  copy_file "skills/supabase-auth/references/phone-otp.md" "${base_dir}/references/phone-otp.md"
  copy_file "skills/supabase-auth/references/mfa-totp.md" "${base_dir}/references/mfa-totp.md"
  copy_file "skills/supabase-auth/references/user-security-settings.md" "${base_dir}/references/user-security-settings.md"
}

log "Installing Supabase Auth Skill into: ${TARGET_ABS}"

AGENTS_SKILL_INSTALLED=false
AGENTS_MD_INSTALLED=false

if $DO_CLAUDE; then
  log "-> Claude Code"
  install_skill_bundle ".claude/skills/supabase-auth"
fi

if $DO_ANTIGRAVITY || $DO_CODEX; then
  log "-> Antigravity / Codex"
  if ! $AGENTS_SKILL_INSTALLED; then
    install_skill_bundle ".agents/skills/supabase-auth"
    AGENTS_SKILL_INSTALLED=true
  fi
  if ! $AGENTS_MD_INSTALLED; then
    merge_marked_file "AGENTS.md" "AGENTS.md"
    AGENTS_MD_INSTALLED=true
  fi
fi

if $DO_CURSOR; then
  log "-> Cursor"
  copy_file "adapters/cursor/supabase-auth.mdc" ".cursor/rules/supabase-auth.mdc"
fi

if $DO_WINDSURF; then
  log "-> Windsurf"
  copy_file "AGENTS.md" ".windsurf/rules/supabase-auth.md"
fi

if $DO_COPILOT; then
  log "-> GitHub Copilot"
  merge_marked_file "adapters/copilot/copilot-instructions.md" ".github/copilot-instructions.md"
fi

if $DO_CLINE; then
  log "-> Cline"
  copy_file "AGENTS.md" ".clinerules/supabase-auth.md"
fi

if $DO_ROO; then
  log "-> Roo Code"
  copy_file "AGENTS.md" ".roo/rules/supabase-auth.md"
fi

log ""
log "Done! Try prompting your AI agent with:"
log '  "Audit our Supabase Auth setup using supabase-auth (check getUser vs getSession, Turnstile, open redirects, and aal2 RLS)."'
