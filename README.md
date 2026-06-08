# Claude Code + NVIDIA Kimi K2.6 Installer

This is a one-command setup script to use Anthropic's **Claude Code** with the **NVIDIA NIM** free tier (specifically `moonshotai/kimi-k2.6`) via a LiteLLM proxy.

## Features
- Automatically installs Claude Code (if missing).
- Installs LiteLLM proxy and runs it as a background service on Mac (LaunchAgent).
- Configures `~/.claude/settings.json` and `~/.zshrc`.
- Automatically injects configuration into the Claude Code extension settings for **VS Code**, **Cursor**, and **Windsurf**.
- Completely idempotent — safe to run multiple times.

## Quick Start

Run this command in your terminal, replacing `nvapi-XXXXXX` with your actual NVIDIA API key:

```bash
curl -fsSL https://raw.githubusercontent.com/Odiabackend099/claude-code-kimi-k/main/install-claude-nvidia.sh | bash -s nvapi-XXXXXX
```

*By ODIADEV AI · [odia.dev](https://odia.dev)*
