#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MARKETPLACE_SOURCE="${RSTACK_MARKETPLACE_SOURCE:-rezailmi/rstack}"
MARKETPLACE_REF="${RSTACK_MARKETPLACE_REF:-main}"
NO_PULL=0

for arg in "$@"; do
  case "$arg" in
    --no-pull) NO_PULL=1 ;;
    -h|--help)
      cat <<'EOF'
Usage: scripts/update.sh [--no-pull]

Pulls the latest rezailmi/rstack, validates the plugin, and installs/updates it
across Antigravity (agy) and Codex CLI (codex), keeping ~/.agents/skills/rstack
pointing to the installed plugin skill directory with no duplicate copies.
EOF
      exit 0
      ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

if [[ "$NO_PULL" -eq 0 ]] && git -C "$REPO_DIR" remote get-url origin >/dev/null 2>&1; then
  echo "==> pulling latest origin/$MARKETPLACE_REF"
  git -C "$REPO_DIR" pull --ff-only origin "$MARKETPLACE_REF"
fi

if command -v agy >/dev/null 2>&1; then
  echo "==> validating plugin with agy"
  agy plugin validate --strict "$REPO_DIR"

  echo "==> installing rstack plugin into agy"
  agy plugin install "$REPO_DIR"
  agy plugin enable rstack >/dev/null 2>&1 || true

  AGY_SKILL_DIR="$HOME/.gemini/config/plugins/rstack/skills/rstack"
  if [[ -d "$AGY_SKILL_DIR" ]]; then
    mkdir -p "$HOME/.agents/skills"
    if [[ -L "$HOME/.agents/skills/rstack" ]]; then
      ln -sfn "$AGY_SKILL_DIR" "$HOME/.agents/skills/rstack"
    elif [[ -e "$HOME/.agents/skills/rstack" ]]; then
      python3 -c 'import shutil, sys; shutil.rmtree(sys.argv[1])' "$HOME/.agents/skills/rstack"
      ln -sfn "$AGY_SKILL_DIR" "$HOME/.agents/skills/rstack"
    else
      ln -sfn "$AGY_SKILL_DIR" "$HOME/.agents/skills/rstack"
    fi
    if [[ -d "$HOME/.claude/skills" ]]; then
      ln -sfn "../../.agents/skills/rstack" "$HOME/.claude/skills/rstack"
    fi
  fi
fi

if command -v codex >/dev/null 2>&1; then
  echo "==> registering/upgrading rstack marketplace in codex"
  if codex plugin marketplace list 2>/dev/null | awk 'NR>1 {print $1}' | grep -qx "rstack"; then
    codex plugin marketplace upgrade
  else
    codex plugin marketplace add "$MARKETPLACE_SOURCE" --ref "$MARKETPLACE_REF"
  fi
  echo "==> installing/updating rstack@rstack plugin in codex"
  codex plugin add rstack@rstack

  if [[ -L "$HOME/.codex/skills/rstack" ]]; then
    rm -f "$HOME/.codex/skills/rstack"
  fi
fi

echo "==> rstack updated ($(git -C "$REPO_DIR" rev-parse --short HEAD 2>/dev/null || echo local))"
