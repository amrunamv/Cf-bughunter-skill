#!/usr/bin/env bash
set -euo pipefail

REPO_URL="https://github.com/amrunamv/Cf-bughunter-skill.git"
RAW_BASE="https://raw.githubusercontent.com/amrunamv/Cf-bughunter-skill/main"
CUSTOM_DIR="${SKILLS_DIR:-}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir)
      if [[ $# -lt 2 ]]; then
        echo "Error: --dir membutuhkan argumen path." >&2
        exit 1
      fi
      CUSTOM_DIR="$2"
      shift 2
      ;;
    -h|--help)
      cat <<'EOF'
Pemakaian: install.sh [--dir <path-direktori-skills>]

Memasang skill cf-bug-hunter (dan mengecek/memasang @codexstar/bug-hunter)
ke direktori skills agent AI Anda.

Environment variables:
  SKILLS_DIR   Override direktori tujuan skills
EOF
      exit 0
      ;;
    *)
      echo "Argumen tidak dikenal: $1" >&2
      exit 1
      ;;
  esac
done

detect_skills_dir() {
  if [[ -n "$CUSTOM_DIR" ]]; then
    echo "$CUSTOM_DIR"
    return
  fi
  if [[ -d "$HOME/.gemini" ]]; then
    echo "$HOME/.gemini/config/skills"
  elif [[ -d "$HOME/.claude" ]]; then
    echo "$HOME/.claude/skills"
  elif [[ -d "$HOME/.codex" ]]; then
    echo "$HOME/.codex/skills"
  elif [[ -d "$HOME/.cursor" ]]; then
    echo "$HOME/.cursor/skills"
  elif [[ -d "$HOME/.config/opencode" ]]; then
    echo "$HOME/.config/opencode/skills"
  else
    echo "$HOME/.agents/skills"
  fi
}

find_bug_hunter() {
  local candidates=(
    "${BUG_HUNTER_DIR:-}"
    "$SKILLS_DIR/bug-hunter"
    "$HOME/.gemini/config/skills/bug-hunter"
    "$HOME/.agents/skills/bug-hunter"
    "$HOME/.claude/skills/bug-hunter"
    "$HOME/.codex/skills/bug-hunter"
    "$HOME/.cursor/skills/bug-hunter"
    "$HOME/.config/opencode/skills/bug-hunter"
  )
  for dir in "${candidates[@]}"; do
    if [[ -n "$dir" && -f "$dir/scripts/run-bug-hunter.cjs" ]]; then
      echo "$dir"
      return 0
    fi
  done
  return 1
}

SKILLS_DIR="$(detect_skills_dir)"
TARGET_DIR="$SKILLS_DIR/cf-bug-hunter"

mkdir -p "$SKILLS_DIR"

echo "==> Memasang cf-bug-hunter ke: $TARGET_DIR"
if command -v git >/dev/null 2>&1; then
  if [[ -d "$TARGET_DIR/.git" ]]; then
    git -C "$TARGET_DIR" pull --ff-only
  elif [[ -e "$TARGET_DIR" ]]; then
    echo "Direktori $TARGET_DIR sudah ada (bukan repo git). Memperbarui SKILL.md & README.md..."
    curl -fsSL "$RAW_BASE/SKILL.md" -o "$TARGET_DIR/SKILL.md"
    curl -fsSL "$RAW_BASE/README.md" -o "$TARGET_DIR/README.md"
  else
    git clone "$REPO_URL" "$TARGET_DIR"
  fi
else
  mkdir -p "$TARGET_DIR"
  curl -fsSL "$RAW_BASE/SKILL.md" -o "$TARGET_DIR/SKILL.md"
  curl -fsSL "$RAW_BASE/README.md" -o "$TARGET_DIR/README.md"
fi

if BH_FOUND="$(find_bug_hunter)"; then
  echo "==> Dependency bug-hunter sudah tersedia di: $BH_FOUND"
else
  echo "==> Dependency bug-hunter belum ditemukan. Mencoba memasang @codexstar/bug-hunter..."
  if command -v npm >/dev/null 2>&1; then
    TMP_DIR="$(mktemp -d)"
    trap 'rm -rf "$TMP_DIR"' EXIT
    npm install --prefix "$TMP_DIR" --no-save --silent @codexstar/bug-hunter
    mkdir -p "$SKILLS_DIR/bug-hunter"
    cp -R "$TMP_DIR/node_modules/@codexstar/bug-hunter/." "$SKILLS_DIR/bug-hunter/"
    echo "==> @codexstar/bug-hunter terpasang di: $SKILLS_DIR/bug-hunter"
  else
    echo "Peringatan: npm tidak ditemukan. Pasang @codexstar/bug-hunter secara manual ke $SKILLS_DIR/bug-hunter." >&2
  fi
fi

if command -v node >/dev/null 2>&1; then
  NODE_MAJOR="$(node -p "process.versions.node.split('.')[0]")"
  if [[ "$NODE_MAJOR" -lt 22 ]]; then
    echo "Peringatan: Node.js v$(node -v) terdeteksi. bug-hunter membutuhkan Node.js 22+." >&2
  fi
else
  echo "Peringatan: Node.js belum terpasang. bug-hunter membutuhkan Node.js 22+." >&2
fi

echo ""
echo "Selesai! Gunakan perintah '/cf-bug-hunter' di agent AI Anda."
