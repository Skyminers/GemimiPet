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

echo "🧪 Step 1/4: Running unit test suite..."
swift test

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

hdiutil create \
    -volname "星芒哈基米 ${VERSION}" \
    -srcfolder "${STAGE_DIR}" \
    -ov \
    -format UDZO \
    "${DMG_PATH}" >/dev/null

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
