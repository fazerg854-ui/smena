#!/usr/bin/env bash
# Собирает веб-версию. Запуск: bash build_web.sh
# URL и ключ Supabase берутся из переменных окружения (или .env.app).
set -euo pipefail

cd "$(dirname "$0")/app"

# Подхватываем .env.app, если есть
if [ -f ../.env.app ]; then
  # shellcheck disable=SC1091
  set -a; source ../.env.app; set +a
fi

: "${SUPABASE_URL:?Задайте SUPABASE_URL (см. .env.app.example)}"
: "${SUPABASE_ANON_KEY:?Задайте SUPABASE_ANON_KEY}"

export PATH="$HOME/flutter/bin:$PATH"

flutter pub get
flutter build web --release \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY"

echo "Готово: app/build/web — публикуйте эту папку (GitHub Pages, Netlify, Cloudflare Pages)."
