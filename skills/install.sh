#!/usr/bin/env bash
# Install BS/BSP/BUC + Ponytail skills to ~/.cursor (default) or ~/.codebuddy
set -euo pipefail

SOURCE_ROOT="$(cd "$(dirname "$0")" && pwd)"
FORCE=0
PROJECT_ROOT=""
TARGET="cursor"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --force) FORCE=1; shift ;;
    --project) PROJECT_ROOT="$2"; shift 2 ;;
    --target) TARGET="$2"; shift 2 ;;
    *) echo "Unknown arg: $1"; exit 1 ;;
  esac
done

if [[ "$TARGET" != "cursor" && "$TARGET" != "codebuddy" ]]; then
  echo "Unknown target: $TARGET (allowed: cursor|codebuddy)"; exit 1
fi
AGENT_DIR=".$TARGET"

SKILL_IDS=(
  bsp-orchestrator buc-orchestrator code-review coder bsp-large-system
  ponytail ponytail-review ponytail-audit ponytail-debt ponytail-gain ponytail-help
)
COMMAND_FILES=(
  bs.md bsp.md buc.md code-review.md coder.md cudec.md
  ponytail.md ponytail-review.md ponytail-audit.md ponytail-debt.md ponytail-gain.md ponytail-help.md
)

# 源文件统一按 ~/.cursor/ 书写；非 cursor 目标安装时改写前缀
copy_file() {
  local src="$1" dest="$2"
  if [[ "$AGENT_DIR" == ".cursor" ]]; then
    cp -f "$src" "$dest"
  else
    sed "s|~/\.cursor/|~/$AGENT_DIR/|g" "$src" > "$dest"
  fi
}

install_to() {
  local skills_root="$1"
  local commands_root="$2"
  mkdir -p "$commands_root"

  for id in "${SKILL_IDS[@]}"; do
    mkdir -p "$skills_root/$id"
    local skill_dest="$skills_root/$id/SKILL.md"
    if [[ "$FORCE" -eq 1 || ! -f "$skill_dest" ]]; then
      copy_file "$SOURCE_ROOT/$id/SKILL.md" "$skill_dest"
      echo "[OK] Skill -> $skill_dest"
    else
      echo "[SKIP] Skill exists (use --force): $skill_dest"
    fi
  done

  for cmd in "${COMMAND_FILES[@]}"; do
    local cmd_dest="$commands_root/$cmd"
    if [[ "$FORCE" -eq 1 || ! -f "$cmd_dest" ]]; then
      copy_file "$SOURCE_ROOT/commands/$cmd" "$cmd_dest"
      echo "[OK] Command -> $cmd_dest"
    else
      echo "[SKIP] Command exists (use --force): $cmd_dest"
    fi
  done
}

echo "BS/BSP/BUC + Ponytail Skills install from: $SOURCE_ROOT"
echo "Target agent dir: ~/$AGENT_DIR"
install_to "$HOME/$AGENT_DIR/skills" "$HOME/$AGENT_DIR/commands"

if [[ -n "$PROJECT_ROOT" ]]; then
  echo ""
  echo "Project install: $PROJECT_ROOT"
  install_to "$PROJECT_ROOT/$AGENT_DIR/skills" "$PROJECT_ROOT/$AGENT_DIR/commands"
fi

echo ""
echo "Done. Restart the IDE (or new Agent session)."
echo "Shortcuts: /bs /bsp /buc /code-review /coder /cudec /ponytail*"
