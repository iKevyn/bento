#!/usr/bin/env bash
# Instala o Bento no Ubuntu (22.04 ou mais novo). Rodar de dentro da pasta baixada:  bash linux/instalar.sh
# Pede a senha só pro apt. Instala o que faltar: bibliotecas do WebKit, Rust, Node e o Claude Code.
set -euo pipefail
aqui="$(cd "$(dirname "$0")/.." && pwd)"
app="$HOME/.local/share/bento-app"
NODE_V=v26.14.0

sudo apt-get update
sudo apt-get install -y libwebkit2gtk-4.1-dev build-essential curl file libssl-dev librsvg2-dev libxdo-dev zenity libnotify-bin git xz-utils

command -v cargo >/dev/null || [ -x "$HOME/.cargo/bin/cargo" ] || curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
[ -x "$HOME/.local/bin/claude" ] || curl -fsSL https://claude.ai/install.sh | bash

mkdir -p "$app/deps"
cp -r "$aqui/src" "$aqui/ui" "$aqui/ponte" "$aqui/linux" "$aqui/package.json" "$aqui/package-lock.json" "$app/"

case "$(uname -m)" in x86_64) arq=x64 ;; aarch64) arq=arm64 ;; *) echo "processador não suportado"; exit 1 ;; esac
if [ ! -x "$app/deps/node/bin/node" ]; then
  nome="node-$NODE_V-linux-$arq.tar.xz"; tmp="$(mktemp -d)"
  curl -fsSL "https://nodejs.org/dist/$NODE_V/$nome" -o "$tmp/$nome"
  curl -fsSL "https://nodejs.org/dist/$NODE_V/SHASUMS256.txt" -o "$tmp/SHASUMS256.txt"
  (cd "$tmp" && grep " $nome\$" SHASUMS256.txt | sha256sum -c -)
  mkdir -p "$app/deps/node" && tar -xJf "$tmp/$nome" -C "$app/deps/node" --strip-components=1
  rm -rf "$tmp"
fi
export PATH="$app/deps/node/bin:$HOME/.cargo/bin:$PATH"
(cd "$app" && npm ci --omit=dev --ignore-scripts && node linux/montar.mjs)
(cd "$app/linux/src-tauri" && cargo build --release)

mkdir -p "$HOME/.local/bin" "$HOME/.local/share/applications"
install -m 755 "$app/linux/src-tauri/target/release/bento" "$HOME/.local/bin/bento"
cat > "$HOME/.local/share/applications/bento.desktop" <<FIM
[Desktop Entry]
Type=Application
Name=Bento
Exec=$HOME/.local/bin/bento
Icon=$app/ui/icone.png
Categories=Utility;
Terminal=false
FIM
echo "Pronto: procura por Bento nos aplicativos."
