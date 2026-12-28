#!/usr/bin/env zsh
# Builds and installs into /Applications for this Mac only.
# Signs with an Apple Development certificate when there is one: a stable signature lets macOS keep
# the Input Monitoring grant across updates, which an ad-hoc signature can't.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="GemimiPet"
TARGET="/Applications/${APP}.app"

if [[ -z "${CODESIGN_IDENTITY:-}" ]]; then
    CODESIGN_IDENTITY="$(security find-identity -v -p codesigning | awk '/Apple Development|Developer ID Application/ { print $2; exit }')"
    export CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}"
fi
if [[ "${CODESIGN_IDENTITY}" == "-" ]]; then
    echo "⚠️  No signing certificate found: macOS may ask for Input Monitoring again after each update."
fi

./scripts/bundle_app.sh
codesign --verify --deep --strict "dist/${APP}.app"

# Stage next to the target first, so a failed copy never leaves a broken install behind.
STAGED="/Applications/.${APP}.installing.app"
rm -rf "${STAGED}"
ditto "dist/${APP}.app" "${STAGED}"

if pgrep -x "${APP}" > /dev/null; then
    osascript -e 'tell application id "com.skyminer.GemimiPet" to quit' || true
    for _ in {1..50}; do pgrep -x "${APP}" > /dev/null || break; sleep 0.1; done
    if pgrep -x "${APP}" > /dev/null; then
        rm -rf "${STAGED}"
        echo "❌ ${APP} is still running; quit it and try again." >&2
        exit 1
    fi
fi

rm -rf "${TARGET}"
mv "${STAGED}" "${TARGET}"
open "${TARGET}"
echo "✨ Installed ${TARGET}"
