#!/usr/bin/env bash
# OpenCode v2 installation support: install HELIX Origin AGENTS.md,
# canonical rules, skills, and OpenCode v2 JSON config entries
# (`instructions`, `skills`, and ordered `permissions` rules).
#
# By default, copies rules and skills into the global OpenCode config
# directory so OpenCode stays self-contained even if the checkout moves.
# Pass --link-checkout to reference the live checkout paths instead.
# Existing files are backed up (.bak-<timestamp>) before edits.
#
# Usage: install-opencode.sh [--standards-path DIR]
#        [--workspace-agents PATH] [--config-dir DIR]
#        [--link-checkout] [--no-default-permissions] [--dry-run]
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO_ROOT=$(CDPATH= cd -- "$SCRIPT_DIR/../../.." && pwd)
CONFIG_DIR=${OPENCODE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/opencode}
WORKSPACE_AGENTS=''
LINK_CHECKOUT=0
DEFAULT_PERMISSIONS=1
DRY_RUN=0

while [ $# -gt 0 ]; do
  case "$1" in
    --standards-path) REPO_ROOT=$(CDPATH= cd -- "$2" && pwd); shift 2 ;;
    --workspace-agents) WORKSPACE_AGENTS=$2; shift 2 ;;
    --config-dir) CONFIG_DIR=$2; shift 2 ;;
    --link-checkout) LINK_CHECKOUT=1; shift ;;
    --no-default-permissions) DEFAULT_PERMISSIONS=0; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

HELPER_SCRIPT="$SCRIPT_DIR/update-opencode-config.mjs"
RULES_SRC="$REPO_ROOT/rules/helix-standards.md"
SKILLS_SRC="$REPO_ROOT/skills"
TEMPLATE_AGENTS="$REPO_ROOT/templates/agents/AGENTS.md"

[ -f "$HELPER_SCRIPT" ] || { echo "OpenCode config helper not found: $HELPER_SCRIPT" >&2; exit 1; }
[ -f "$RULES_SRC" ] || { echo "helix-standards rules not found: $RULES_SRC" >&2; exit 1; }
[ -d "$SKILLS_SRC" ] || { echo "helix-standards skills directory not found: $SKILLS_SRC" >&2; exit 1; }
[ -f "$TEMPLATE_AGENTS" ] || { echo "AGENTS.md template not found: $TEMPLATE_AGENTS" >&2; exit 1; }
command -v node >/dev/null 2>&1 || { echo "node is required to update OpenCode v2 JSON config files." >&2; exit 1; }

backup_once() {
  if [ -f "$1" ]; then
    bak="$1.bak-$(date +%Y%m%d%H%M%S)"
    if [ "$DRY_RUN" -eq 1 ]; then
      echo "[dry-run] backup $1 -> $bak"
    else
      cp -p "$1" "$bak"
      echo "[OK] backup $1 -> $bak"
    fi
  fi
}

echo "ConfigDir:       $CONFIG_DIR"
echo "Standards root:  $REPO_ROOT"
echo "Install mode:    $([ "$LINK_CHECKOUT" -eq 1 ] && echo 'link-checkout' || echo 'copy')"
echo "Workspace AGENTS: ${WORKSPACE_AGENTS:-'(not added)'}"

# 1. Global AGENTS.md (universal template).
TARGET_AGENTS="$CONFIG_DIR/AGENTS.md"
if [ -f "$TARGET_AGENTS" ] && cmp -s "$TARGET_AGENTS" "$TEMPLATE_AGENTS"; then
  echo '[OK] global AGENTS.md already matches the template'
else
  backup_once "$TARGET_AGENTS"
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "[dry-run] copy $TEMPLATE_AGENTS -> $TARGET_AGENTS"
  else
    mkdir -p "$CONFIG_DIR"
    cp "$TEMPLATE_AGENTS" "$TARGET_AGENTS"
    echo "[OK] installed global AGENTS.md -> $TARGET_AGENTS"
  fi
fi

# 2. Rules & skills paths (copied into ConfigDir by default).
if [ "$LINK_CHECKOUT" -eq 1 ]; then
  EFFECTIVE_RULES="$RULES_SRC"
  EFFECTIVE_SKILLS="$SKILLS_SRC"
else
  EFFECTIVE_RULES="$CONFIG_DIR/rules/helix-standards.md"
  EFFECTIVE_SKILLS="$CONFIG_DIR/skills"

  if [ -f "$EFFECTIVE_RULES" ] && cmp -s "$EFFECTIVE_RULES" "$RULES_SRC"; then
    echo '[OK] global rules/helix-standards.md already matches the checkout'
  else
    backup_once "$EFFECTIVE_RULES"
    if [ "$DRY_RUN" -eq 1 ]; then
      echo "[dry-run] copy $RULES_SRC -> $EFFECTIVE_RULES"
    else
      mkdir -p "$CONFIG_DIR/rules"
      cp "$RULES_SRC" "$EFFECTIVE_RULES"
      echo "[OK] installed rules -> $EFFECTIVE_RULES"
    fi
  fi

  for skill_dir in "$SKILLS_SRC"/*; do
    [ -d "$skill_dir" ] || continue
    [ -f "$skill_dir/SKILL.md" ] || continue
    skill_id=$(basename "$skill_dir")
    dest_dir="$EFFECTIVE_SKILLS/$skill_id"
    if [ "$DRY_RUN" -eq 1 ]; then
      echo "[dry-run] sync skill $skill_dir -> $dest_dir"
    else
      mkdir -p "$EFFECTIVE_SKILLS"
      rm -rf "$dest_dir"
      cp -R "$skill_dir" "$dest_dir"
      echo "[OK] installed skill -> $dest_dir"
    fi
  done
fi

# 3. Wire instructions, skills, and permissions in OpenCode v2 config.
CONFIG_FILE=''
for candidate in opencode.jsonc opencode.json; do
  if [ -f "$CONFIG_DIR/$candidate" ]; then CONFIG_FILE="$CONFIG_DIR/$candidate"; break; fi
done
[ -n "$CONFIG_FILE" ] || CONFIG_FILE="$CONFIG_DIR/opencode.jsonc"

set -- \
  --config "$CONFIG_FILE" \
  --instructions "$EFFECTIVE_RULES" \
  --skills "$EFFECTIVE_SKILLS" \
  --read-allow "$EFFECTIVE_RULES" \
  --read-allow "$EFFECTIVE_SKILLS/**"

for skill_dir in "$SKILLS_SRC"/*; do
  [ -d "$skill_dir" ] || continue
  [ -f "$skill_dir/SKILL.md" ] || continue
  skill_id=$(basename "$skill_dir")
  set -- "$@" --allow-skill "$skill_id"
done

if [ "$DEFAULT_PERMISSIONS" -eq 1 ]; then
  set -- "$@" --include-default-permissions
fi
if [ "$DRY_RUN" -eq 1 ]; then
  set -- "$@" --dry-run
fi

node "$HELPER_SCRIPT" "$@"

# 4. Workspace-local wiring: <workspace>/.opencode/opencode.jsonc
if [ -n "$WORKSPACE_AGENTS" ]; then
  WS_ROOT=$(dirname "$WORKSPACE_AGENTS")
  LOCAL_DIR="$WS_ROOT/.opencode"
  LOCAL_FILE="$LOCAL_DIR/opencode.jsonc"
  if [ ! -f "$LOCAL_FILE" ] && [ -f "$LOCAL_DIR/opencode.json" ]; then
    LOCAL_FILE="$LOCAL_DIR/opencode.json"
  fi
  set -- --config "$LOCAL_FILE" --instructions "$WORKSPACE_AGENTS"
  if [ "$DRY_RUN" -eq 1 ]; then
    set -- "$@" --dry-run
  fi
  node "$HELPER_SCRIPT" "$@"
fi

echo 'OpenCode reloads config live; use /reload only to force a full reload.'
