#!/usr/bin/env bash
# Build the Flutter app (unless SKIP_WEB=1) and run the API on port 5000.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ "${SKIP_WEB:-0}" != "1" ]; then
  bash script/build-web.sh
fi

export ASPNETCORE_ENVIRONMENT="${ASPNETCORE_ENVIRONMENT:-Development}"

# Links inside emails must point to the URL users open in the browser.
if [ -n "${CODESPACE_NAME:-}" ]; then
  export App__PublicBaseUrl="https://${CODESPACE_NAME}-5073.${GITHUB_CODESPACES_PORT_FORWARDING_DOMAIN:-app.github.dev}"
fi
echo "Public base URL: ${App__PublicBaseUrl:-http://localhost:5073}"

cd api
dotnet run --urls http://0.0.0.0:5073
