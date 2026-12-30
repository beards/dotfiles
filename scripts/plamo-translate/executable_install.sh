#!/usr/bin/env bash
# Install (or remove) the system-wide PLaMo translator on macOS.
#
#   ~/scripts/plamo-translate/install.sh              # install / re-install
#   ~/scripts/plamo-translate/install.sh --uninstall  # remove server + symlink
#
# Pieces:
#   - llama.cpp (Homebrew) serving a PLaMo 3 Translate GGUF on 127.0.0.1:$PORT
#     through a LaunchAgent, so it starts at login.
#   - ~/.local/bin/plamo-translate -> this directory's script.
#   - The Ctrl+Option+T trigger is a rule in the chezmoi-managed Karabiner
#     config; it calls ~/.local/bin/plamo-translate --dialog --selection.
#
# Model: reuses the GGUF Sakutto (browser extension) already downloaded, else
# downloads it from Hugging Face. Override with PLAMO_MODEL=/path/to/model.gguf.
set -euo pipefail

LABEL=com.simon.plamo-server
PORT=8765
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
BIN_LINK="$HOME/.local/bin/plamo-translate"
MODEL_FILE=plamo-3-translate-2b-Q4_K_M.gguf
MODEL_URL="https://huggingface.co/pfnet/plamo-3-translate-2b-GGUF/resolve/main/$MODEL_FILE"
SAKUTTO_MODEL="$HOME/Documents/Sakutto/sakutto-models/$MODEL_FILE"
OWN_MODEL="$HOME/.local/share/plamo-translate/$MODEL_FILE"

[[ "$(uname -s)" == Darwin ]] || { echo "macOS only" >&2; exit 1; }

if [[ "${1:-}" == --uninstall ]]; then
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
  rm -f "$PLIST" "$BIN_LINK"
  echo "Removed the server and $BIN_LINK."
  echo "Left in place: llama.cpp, model files, and the Karabiner rule (chezmoi-managed)."
  exit 0
fi

# 1. llama.cpp
command -v brew >/dev/null || { echo "Homebrew is required" >&2; exit 1; }
brew list llama.cpp >/dev/null 2>&1 || brew install llama.cpp
LLAMA_SERVER="$(brew --prefix)/bin/llama-server"

# 2. Model: explicit override, then Sakutto's copy, then our own download.
if [[ -n "${PLAMO_MODEL:-}" ]]; then
  MODEL="$PLAMO_MODEL"
elif [[ -f "$SAKUTTO_MODEL" ]]; then
  MODEL="$SAKUTTO_MODEL"
else
  MODEL="$OWN_MODEL"
  if [[ ! -f "$MODEL" ]]; then
    echo "Downloading $MODEL_FILE (~1.7 GB). PLaMo Community License applies:"
    echo "  https://plamo.preferredai.jp/info/plamo-community-license-en"
    mkdir -p "$(dirname "$MODEL")"
    curl -fL --progress-bar -o "$MODEL.part" "$MODEL_URL"
    mv "$MODEL.part" "$MODEL"
  fi
fi
[[ -f "$MODEL" ]] || { echo "Model not found: $MODEL" >&2; exit 1; }

# 3. CLI symlink
mkdir -p "$(dirname "$BIN_LINK")"
ln -sfn "$HERE/plamo-translate" "$BIN_LINK"

# 4. LaunchAgent (rewritten each run, so re-running picks up a new model path)
mkdir -p "$(dirname "$PLIST")" "$HOME/Library/Logs"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array>
    <string>$LLAMA_SERVER</string>
    <string>-m</string><string>$MODEL</string>
    <string>-c</string><string>8192</string>
    <string>--host</string><string>127.0.0.1</string>
    <string>--port</string><string>$PORT</string>
    <string>--alias</string><string>plamo-3-translate</string>
    <string>--jinja</string><string>--no-prefill-assistant</string>
  </array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ProcessType</key><string>Background</string>
  <key>StandardOutPath</key><string>$HOME/Library/Logs/plamo-server.log</string>
  <key>StandardErrorPath</key><string>$HOME/Library/Logs/plamo-server.log</string>
</dict></plist>
EOF
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"

# 5. Smoke test
for _ in $(seq 1 60); do curl -sf "http://127.0.0.1:$PORT/health" >/dev/null && break; sleep 1; done
echo "Smoke test: $(echo 'Translation is working.' | "$BIN_LINK")"

cat <<'EOF'

Done. Select text in any app and press Ctrl+Option+T.
First use: allow the Karabiner helper / osascript under
System Settings > Privacy & Security > Accessibility.
EOF
