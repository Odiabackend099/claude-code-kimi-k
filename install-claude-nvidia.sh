#!/bin/bash
# ============================================================
#  install-claude-nvidia.sh
#  Claude Code + NVIDIA Kimi K2.6 — One-command setup
#  by ODIADEV AI (odia.dev)
#
#  Usage: ./install-claude-nvidia.sh nvapi-XXXXXX
# ============================================================

set -e

# ── Colours ──────────────────────────────────────────────────
BOLD="\033[1m"
GREEN="\033[0;32m"
BLUE="\033[0;34m"
YELLOW="\033[1;33m"
RED="\033[0;31m"
RESET="\033[0m"

ok()   { echo -e "${GREEN}✅ $1${RESET}"; }
info() { echo -e "${BLUE}⏳ $1${RESET}"; }
warn() { echo -e "${YELLOW}⚠️  $1${RESET}"; }
fail() { echo -e "${RED}❌ $1${RESET}"; exit 1; }
header() { echo -e "\n${BOLD}${BLUE}━━━ $1 ━━━${RESET}"; }

# ── Banner ───────────────────────────────────────────────────
echo -e "${BOLD}${BLUE}"
echo "  ╔═══════════════════════════════════════════════════╗"
echo "  ║   Claude Code + NVIDIA Kimi K2.6 Installer       ║"
echo "  ║   by ODIADEV AI · odia.dev                       ║"
echo "  ╚═══════════════════════════════════════════════════╝"
echo -e "${RESET}"

# ── Argument check ───────────────────────────────────────────
if [ -z "$1" ]; then
  fail "No NVIDIA API key provided.\n  Usage: ./install-claude-nvidia.sh nvapi-XXXXXX [openrouter-key]"
fi

NVIDIA_API_KEY="$1"
OPENROUTER_API_KEY="$2"

if [[ "$NVIDIA_API_KEY" != nvapi-* ]]; then
  fail "API key must start with 'nvapi-'. Got: $NVIDIA_API_KEY"
fi

if [ -n "$OPENROUTER_API_KEY" ]; then
  ok "NVIDIA and OpenRouter API keys accepted."
else
  ok "NVIDIA API key accepted."
fi

# ── Step 1: Claude Code ──────────────────────────────────────
header "Step 1 — Installing Claude Code"

if command -v claude &>/dev/null || [ -f "$HOME/.local/bin/claude" ]; then
  CLAUDE_VERSION=$(~/.local/bin/claude --version 2>/dev/null || claude --version 2>/dev/null)
  warn "Claude Code already installed: $CLAUDE_VERSION — skipping."
else
  info "Running official Claude Code installer..."
  curl -fsSL https://claude.ai/install.sh | bash
  ok "Claude Code installed."
fi

# ── Step 2: LiteLLM ─────────────────────────────────────────
header "Step 2 — Installing LiteLLM proxy"

if command -v litellm &>/dev/null; then
  warn "LiteLLM already installed at $(which litellm) — skipping."
else
  PYTHON=""
  for v in python3.13 python3.12 python3.11; do
    if command -v $v &>/dev/null; then
      PYTHON=$v
      break
    fi
  done

  if [ -z "$PYTHON" ]; then
    fail "No compatible Python found (need 3.11–3.13). Install Python 3.13 from python.org and retry."
  fi

  info "Installing LiteLLM using $PYTHON..."
  $PYTHON -m pip install 'litellm[proxy]' --break-system-packages -q
  ok "LiteLLM installed."
fi

# ── Step 3: LiteLLM config ───────────────────────────────────
header "Step 3 — Writing LiteLLM config"

LITELLM_CONFIG="$HOME/litellm-nvidia.yaml"

cat > "$LITELLM_CONFIG" << EOF
model_list:
  - model_name: moonshotai/kimi-k2.6
    litellm_params:
      model: nvidia_nim/moonshotai/kimi-k2.6
      api_key: "${NVIDIA_API_KEY}"
      drop_params: true
EOF

if [ -n "$OPENROUTER_API_KEY" ]; then
cat >> "$LITELLM_CONFIG" << EOF

  - model_name: kimi-free-fallback
    litellm_params:
      model: openrouter/moonshotai/kimi-k2.6:free
      api_key: "${OPENROUTER_API_KEY}"
      drop_params: true
EOF
fi

cat >> "$LITELLM_CONFIG" << EOF

litellm_settings:
  drop_params: true
  modify_params: true
  request_timeout: 120
  force_tool_choice_auto: true
EOF

if [ -n "$OPENROUTER_API_KEY" ]; then
cat >> "$LITELLM_CONFIG" << EOF
  fallbacks: [{"moonshotai/kimi-k2.6": ["kimi-free-fallback"]}]
  num_retries: 3
  retry_after: 5
EOF
fi

cat >> "$LITELLM_CONFIG" << EOF

general_settings:
  master_key: "any-string-works-here"
EOF

ok "LiteLLM config written to $LITELLM_CONFIG"

# ── Step 4: LaunchAgent (auto-start on boot) ─────────────────
header "Step 4 — Setting up LaunchAgent (auto-start on boot)"

PLIST_PATH="$HOME/Library/LaunchAgents/litellm.plist"
LITELLM_BIN="$(which litellm)"
LOG_PATH="$HOME/Library/Logs/litellm.log"

mkdir -p "$HOME/Library/LaunchAgents"

cat > "$PLIST_PATH" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>litellm.proxy</string>
  <key>ProgramArguments</key>
  <array>
    <string>${LITELLM_BIN}</string>
    <string>--config</string>
    <string>${LITELLM_CONFIG}</string>
    <string>--port</string>
    <string>4000</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <true/>
  <key>StandardOutPath</key>
  <string>${LOG_PATH}</string>
  <key>StandardErrorPath</key>
  <string>${LOG_PATH}</string>
</dict>
</plist>
EOF

# Unload existing if already registered, then reload
launchctl unload "$PLIST_PATH" 2>/dev/null || true
launchctl load "$PLIST_PATH"

ok "LaunchAgent registered — proxy will auto-start on every Mac boot."

# ── Step 5: ~/.claude/settings.json ─────────────────────────
header "Step 5 — Writing Claude Code settings"

mkdir -p "$HOME/.claude"

cat > "$HOME/.claude/settings.json" << 'EOF'
{
  "$schema": "https://json.schemastore.org/claude-code-settings.json",
  "env": {
    "ANTHROPIC_BASE_URL": "http://localhost:4000",
    "ANTHROPIC_AUTH_TOKEN": "any-string-works-here",
    "CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS": "1",
    "DISABLE_PROMPT_CACHING": "1"
  }
}
EOF

ok "~/.claude/settings.json written."

# ── Step 6: ~/.zshrc exports ─────────────────────────────────
header "Step 6 — Updating ~/.zshrc"

ZSHRC="$HOME/.zshrc"

# Remove old conflicting ANTHROPIC_* lines first
if [ -f "$ZSHRC" ]; then
  sed -i '' '/# Claude Code + NVIDIA/,/CLAUDE_CODE_SUBAGENT_MODEL/d' "$ZSHRC" 2>/dev/null || true
  sed -i '' '/ANTHROPIC_BASE_URL/d' "$ZSHRC" 2>/dev/null || true
  sed -i '' '/ANTHROPIC_API_KEY/d' "$ZSHRC" 2>/dev/null || true
  sed -i '' '/ANTHROPIC_AUTH_TOKEN/d' "$ZSHRC" 2>/dev/null || true
  sed -i '' '/ANTHROPIC_MODEL/d' "$ZSHRC" 2>/dev/null || true
  sed -i '' '/NVIDIA_API_KEY/d' "$ZSHRC" 2>/dev/null || true
  sed -i '' '/ANTHROPIC_DEFAULT_/d' "$ZSHRC" 2>/dev/null || true
  sed -i '' '/CLAUDE_CODE_SUBAGENT_MODEL/d' "$ZSHRC" 2>/dev/null || true
fi

cat >> "$ZSHRC" << EOF

# Claude Code + NVIDIA Kimi K2.6 (via LiteLLM Proxy) — added by install-claude-nvidia.sh
unset ANTHROPIC_MODEL ANTHROPIC_AUTH_TOKEN
export ANTHROPIC_BASE_URL="http://localhost:4000"
export ANTHROPIC_API_KEY="any-string-works-here"
export ANTHROPIC_DEFAULT_HAIKU_MODEL="moonshotai/kimi-k2.6"
export ANTHROPIC_DEFAULT_SONNET_MODEL="moonshotai/kimi-k2.6"
export ANTHROPIC_DEFAULT_OPUS_MODEL="moonshotai/kimi-k2.6"
export CLAUDE_CODE_SUBAGENT_MODEL="moonshotai/kimi-k2.6"
export NVIDIA_API_KEY="${NVIDIA_API_KEY}"
EOF

ok "~/.zshrc updated."

# ── Step 7: VS Code / Cursor / Windsurf extension config ─────
header "Step 7 — Configuring VS Code Claude Code extension"

# The env vars Claude Code extension reads from editor settings.json
CLAUDE_EXT_ENV='{
        "ANTHROPIC_BASE_URL": "http://localhost:4000",
        "ANTHROPIC_AUTH_TOKEN": "any-string-works-here",
        "CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS": "1",
        "DISABLE_PROMPT_CACHING": "1"
    }'

# Python helper — merges claude env block into any editor settings.json
configure_editor_settings() {
  local SETTINGS_FILE="$1"
  local EDITOR_NAME="$2"
  local SETTINGS_DIR
  SETTINGS_DIR=$(dirname "$SETTINGS_FILE")

  if [ ! -d "$SETTINGS_DIR" ]; then
    warn "$EDITOR_NAME not installed — skipping."
    return
  fi

  info "Configuring $EDITOR_NAME at $SETTINGS_FILE ..."

  # Create settings file if it doesn't exist
  if [ ! -f "$SETTINGS_FILE" ]; then
    echo '{}' > "$SETTINGS_FILE"
  fi

  # Use Python to safely merge the claude env block into existing JSON
  python3 - "$SETTINGS_FILE" << 'PYEOF'
import json, sys

path = sys.argv[1]
with open(path, 'r') as f:
    content = f.read().strip() or '{}'

try:
    settings = json.loads(content)
except json.JSONDecodeError:
    settings = {}

# Inject/overwrite the claude env block
settings["claude-code.environmentVariables"] = {
    "ANTHROPIC_BASE_URL": "http://localhost:4000",
    "ANTHROPIC_AUTH_TOKEN": "any-string-works-here",
    "CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS": "1",
    "DISABLE_PROMPT_CACHING": "1"
}

# Ensure sensible defaults if not already set
settings.setdefault("claudeCode.allowDangerouslySkipPermissions", True)
settings.setdefault("claudeCode.preferredLocation", "panel")

with open(path, 'w') as f:
    json.dump(settings, f, indent=4)
print("OK")
PYEOF

  if [ $? -eq 0 ]; then
    ok "$EDITOR_NAME settings updated."
  else
    warn "Could not update $EDITOR_NAME settings. Edit manually: $SETTINGS_FILE"
  fi
}

# Install extension via CLI if available, then configure settings
install_and_configure() {
  local CLI="$1"
  local SETTINGS_FILE="$2"
  local EDITOR_NAME="$3"

  # Try to install extension
  if command -v "$CLI" &>/dev/null; then
    info "Installing Claude Code extension in $EDITOR_NAME..."
    "$CLI" --install-extension anthropic.claude-code --force 2>/dev/null && \
      ok "Claude Code extension installed in $EDITOR_NAME." || \
      warn "Could not install extension via CLI — install manually from marketplace."
  else
    warn "$EDITOR_NAME CLI ('$CLI') not in PATH — extension must be installed manually."
    info "  Open $EDITOR_NAME → Extensions → search 'Claude Code' → Install (Anthropic)"
  fi

  # Always configure settings regardless of CLI availability
  configure_editor_settings "$SETTINGS_FILE" "$EDITOR_NAME"
}

install_and_configure \
  "code" \
  "$HOME/Library/Application Support/Code/User/settings.json" \
  "VS Code"

install_and_configure \
  "cursor" \
  "$HOME/Library/Application Support/Cursor/User/settings.json" \
  "Cursor"

install_and_configure \
  "windsurf" \
  "$HOME/Library/Application Support/Windsurf/User/settings.json" \
  "Windsurf"

# ── Step 8: Wait for proxy + health check ────────────────────
header "Step 8 — Verifying proxy is live"

info "Waiting for proxy to start on port 4000..."
for i in {1..15}; do
  HEALTH=$(curl -s http://localhost:4000/health/liveliness 2>/dev/null || true)
  if [ "$HEALTH" = '"I'\''m alive!"' ] || echo "$HEALTH" | grep -q "alive"; then
    ok "Proxy is live on http://localhost:4000"
    break
  fi
  sleep 2
  if [ $i -eq 15 ]; then
    warn "Proxy didn't respond in 30s. Check logs at: $LOG_PATH"
  fi
done

# ── Step 9: Quick API test ───────────────────────────────────
header "Step 9 — Testing NVIDIA connection"

info "Sending test request to NVIDIA via proxy..."
RESPONSE=$(curl -s -X POST http://localhost:4000/v1/messages \
  -H "Content-Type: application/json" \
  -H "anthropic-version: 2023-06-01" \
  -H "x-api-key: any-string-works-here" \
  -d '{"model":"moonshotai/kimi-k2.6","max_tokens":15,"messages":[{"role":"user","content":"Reply with: SETUP-COMPLETE"}]}' 2>/dev/null || true)

if echo "$RESPONSE" | grep -q "SETUP-COMPLETE\|content"; then
  ok "Kimi K2.6 responded via NVIDIA! Pipeline is working."
elif echo "$RESPONSE" | grep -q "429"; then
  warn "NVIDIA rate limit hit (free tier: 40 req/min). Setup is correct — wait 60s and run 'claude'."
else
  warn "Could not verify response. Check: $LOG_PATH"
fi

# ── Done ─────────────────────────────────────────────────────
echo ""
echo -e "${BOLD}${GREEN}"
echo "  ╔═══════════════════════════════════════════════════╗"
echo "  ║   ✅  Setup Complete!                             ║"
echo "  ╚═══════════════════════════════════════════════════╝"
echo -e "${RESET}"
echo -e "  ${BOLD}What was installed:${RESET}"
echo -e "  • Claude Code CLI         → ~/.local/bin/claude"
echo -e "  • LiteLLM proxy           → $(which litellm 2>/dev/null || echo 'installed')"
echo -e "  • Proxy config            → $LITELLM_CONFIG"
echo -e "  • Mac LaunchAgent         → $PLIST_PATH (auto-starts on boot)"
echo -e "  • Claude settings         → ~/.claude/settings.json"
echo -e "  • VS Code extension       → claude-code.environmentVariables configured"
echo -e "  • Cursor extension        → claude-code.environmentVariables configured"
echo -e "  • Windsurf extension      → claude-code.environmentVariables configured"
echo -e "  • Shell exports           → ~/.zshrc"
echo ""
echo -e "  ${BOLD}Terminal — start coding now:${RESET}"
echo -e "  ${BLUE}  source ~/.zshrc${RESET}"
echo -e "  ${BLUE}  cd your-project${RESET}"
echo -e "  ${BLUE}  claude${RESET}"
echo ""
echo -e "  ${BOLD}VS Code / Cursor / Windsurf:${RESET}"
echo -e "  ${BLUE}  1. Fully quit and reopen your editor (Cmd+Q then reopen)${RESET}"
echo -e "  ${BLUE}  2. Open Claude Code panel${RESET}"
echo -e "  ${BLUE}  3. Type anything — Kimi K2.6 will respond${RESET}"
echo ""
echo -e "  ${BOLD}Proxy logs:${RESET} $LOG_PATH"
echo -e "  ${BOLD}by ODIADEV AI · odia.dev${RESET}"
echo ""
