#!/usr/bin/env bash
# Устанавливает Flutter stable в Codespaces (один раз при создании контейнера).
set -euo pipefail

VERSION="3.50.2"
ZIP="flutter_linux_${VERSION}-stable.tar.xz"
URL="https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/${ZIP}"

if [ -d "$HOME/flutter" ]; then
  echo "Flutter уже установлен"
  exit 0
fi

echo "Скачиваем Flutter ${VERSION}..."
curl -fsSL -o "/tmp/${ZIP}" "${URL}"
tar -xf "/tmp/${ZIP}" -C "$HOME"
rm -f "/tmp/${ZIP}"

# PATH для всех будущих терминалов
grep -qxF 'export PATH="$HOME/flutter/bin:$PATH"' "$HOME/.bashrc" || \
  echo 'export PATH="$HOME/flutter/bin:$PATH"' >> "$HOME/.bashrc"

export PATH="$HOME/flutter/bin:$PATH"
flutter --disable-analytics || true
flutter config --no-analytics || true
flutter --version
