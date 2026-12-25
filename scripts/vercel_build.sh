#!/usr/bin/env bash
# Gene - Nov, 08, 2026: Automated Flutter Web build script for Vercel CI/CD & Beta Deployments
# Gene - December, 2, 2026: Forward optional commercial map tile & geocoding env vars via --dart-define
set -euo pipefail

echo "==> Preparing BookIt Flutter Web build for Vercel..."

# 1. Resolve or install Flutter SDK in Vercel Linux build container
if command -v flutter >/dev/null 2>&1; then
  echo "==> Using system Flutter SDK: $(command -v flutter)"
else
  FLUTTER_DIR="/tmp/flutter"
  # FLUTTER_VERSION pinned tag instead of floating stable branch
  # git clone https://github.com/flutter/flutter.git --depth 1 -b stable "$FLUTTER_DIR"
  # Gene - Dec, 25, 2026: pin Flutter SDK version tag so Vercel builds don't break on upstream SDK bumps
  FLUTTER_VERSION="${FLUTTER_VERSION:-3.50.1}"
  if [ ! -d "$FLUTTER_DIR" ]; then
    echo "==> Cloning Flutter SDK ${FLUTTER_VERSION} into $FLUTTER_DIR..."
    git clone https://github.com/flutter/flutter.git --depth 1 -b "$FLUTTER_VERSION" "$FLUTTER_DIR"
  fi
  export PATH="$FLUTTER_DIR/bin:$PATH"
fi

flutter --version
flutter config --enable-web

# 2. Install Dart/Flutter package dependencies
flutter pub get

# 3. Assemble optional --dart-define arguments from Vercel Environment Variables
DART_DEFINES=()
for VAR_NAME in SUPABASE_URL SUPABASE_ANON_KEY FORCE_MOCK_MODE APP_BASE_URL MAP_TILE_URL MAP_TILE_API_KEY MAP_TILE_ATTRIBUTION GEOCODING_PROXY_URL GEOCODING_CONTACT_EMAIL; do
  VAR_VAL="${!VAR_NAME:-}"
  if [ -n "$VAR_VAL" ]; then
    DART_DEFINES+=("--dart-define=${VAR_NAME}=${VAR_VAL}")
  fi
done

# 4. Build release web bundle into build/web
echo "==> Running flutter build web --release..."
if [ ${#DART_DEFINES[@]} -gt 0 ]; then
  flutter build web --release "${DART_DEFINES[@]}"
else
  flutter build web --release
fi

echo "==> BookIt Web build completed successfully in build/web!"
