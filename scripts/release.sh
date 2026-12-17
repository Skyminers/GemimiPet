#!/usr/bin/env zsh
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="GemimiPet"
RAW_VERSION="${1:-$(tr -d '[:space:]' < VERSION 2>/dev/null || echo "1.2.0")}"
VERSION="${RAW_VERSION#v}"
ARCH_SUFFIX="${UNIVERSAL:-1}"
if [[ "${ARCH_SUFFIX}" == "1" ]]; then
    PLATFORM_TAG="macOS-universal"
else
    PLATFORM_TAG="macOS-$(uname -m)"
fi

DIST_DIR="dist"
APP_BUNDLE="${DIST_DIR}/${APP_NAME}.app"
DMG_NAME="${APP_NAME}-v${VERSION}-${PLATFORM_TAG}.dmg"
ZIP_NAME="${APP_NAME}-v${VERSION}-${PLATFORM_TAG}.zip"
DMG_PATH="${DIST_DIR}/${DMG_NAME}"
ZIP_PATH="${DIST_DIR}/${ZIP_NAME}"
CHECKSUM_PATH="${DIST_DIR}/SHA256SUMS.txt"

if [[ "${SKIP_TESTS:-0}" == "1" ]]; then
    echo "🧪 Step 1/4: Skipping unit test suite (SKIP_TESTS=1)..."
else
    echo "🧪 Step 1/4: Running unit test suite..."
    swift test
fi

echo "📦 Step 2/4: Building ${APP_NAME}.app (v${VERSION}, ${PLATFORM_TAG})..."
rm -rf "${DIST_DIR}"
mkdir -p "${DIST_DIR}"
UNIVERSAL="${ARCH_SUFFIX}" VERSION="${VERSION}" ./scripts/bundle_app.sh

# Optional Apple Notarization if NOTARY_PROFILE is configured
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    echo "🔏 Submitting ${APP_BUNDLE} for Apple Notarization (profile: ${NOTARY_PROFILE})..."
    TEMP_NOTARY_ZIP="/tmp/${APP_NAME}-notary.zip"
    ditto -c -k --keepParent "${APP_BUNDLE}" "${TEMP_NOTARY_ZIP}"
    xcrun notarytool submit "${TEMP_NOTARY_ZIP}" --keychain-profile "${NOTARY_PROFILE}" --wait
    xcrun stapler staple "${APP_BUNDLE}"
    rm -f "${TEMP_NOTARY_ZIP}"
fi

echo "💿 Step 3/4: Creating distributable DMG & ZIP archives..."
STAGE_DIR="$(mktemp -d "/tmp/${APP_NAME}_dmg_stage.XXXXXX")"
trap 'rm -rf "${STAGE_DIR}"' EXIT

cp -R "${APP_BUNDLE}" "${STAGE_DIR}/"
ln -s /Applications "${STAGE_DIR}/Applications"

# Retry hdiutil create up to 4 times to survive transient XProtect / diskimages resource-busy contention in CI
DMG_CREATED=0
for attempt in 1 2 3 4; do
    rm -f "${DMG_PATH}"
    if hdiutil create \
        -volname "Gemimi ${VERSION}" \
        -srcfolder "${STAGE_DIR}" \
        -ov \
        -format UDZO \
        "${DMG_PATH}" >/dev/null; then
        DMG_CREATED=1
        break
    fi
    echo "⚠️  hdiutil create attempt ${attempt}/4 failed; retrying in 3s..." >&2
    sleep 3
done
if [[ "${DMG_CREATED}" != "1" ]]; then
    echo "❌ Failed to create DMG after 4 attempts." >&2
    exit 1
fi

ditto -c -k --keepParent "${APP_BUNDLE}" "${ZIP_PATH}"

echo "🔐 Step 4/4: Generating SHA-256 checksums..."
(
    cd "${DIST_DIR}"
    shasum -a 256 "${DMG_NAME}" "${ZIP_NAME}" > "SHA256SUMS.txt"
)

echo ""
echo "✅ Release v${VERSION} artifacts ready in ${DIST_DIR}/:"
ls -lh "${APP_BUNDLE}" "${DMG_PATH}" "${ZIP_PATH}" "${CHECKSUM_PATH}"
echo ""
cat "${CHECKSUM_PATH}"
