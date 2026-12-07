#!/usr/bin/env zsh
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="GemimiPet"
VERSION="${VERSION:-$(tr -d '[:space:]' < VERSION 2>/dev/null || echo "1.0.0")}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}"
UNIVERSAL="${UNIVERSAL:-0}"

BUNDLE_DIR="dist/${APP_NAME}.app"
CONTENTS_DIR="${BUNDLE_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

BUILD_FLAGS=(-c release)
if [[ "${UNIVERSAL}" == "1" ]]; then
    echo "🐾 Building ${APP_NAME} v${VERSION} (Universal: arm64 + x86_64)..."
    BUILD_FLAGS+=(--arch arm64 --arch x86_64)
else
    echo "🐾 Building ${APP_NAME} v${VERSION} (Release)..."
fi

swift build "${BUILD_FLAGS[@]}"
BIN_DIR="$(swift build "${BUILD_FLAGS[@]}" --show-bin-path)"
BIN_PATH="${BIN_DIR}/${APP_NAME}"

rm -rf "${BUNDLE_DIR}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp "${BIN_PATH}" "${MACOS_DIR}/${APP_NAME}"
chmod +x "${MACOS_DIR}/${APP_NAME}"

# Copy sprite assets, Antigravity plugin reference bundle & SwiftPM resource bundle
cp Sources/GemimiPet/Resources/*.png "${RESOURCES_DIR}/"
mkdir -p "${RESOURCES_DIR}/antigravity-plugin"
cp -R integrations/antigravity/gemimi-pet "${RESOURCES_DIR}/antigravity-plugin/"
if [[ -d "${BIN_DIR}/${APP_NAME}_${APP_NAME}.bundle" ]]; then
    cp -R "${BIN_DIR}/${APP_NAME}_${APP_NAME}.bundle" "${RESOURCES_DIR}/"
fi

# Generate macOS AppIcon.icns from character portrait
echo "🎨 Generating AppIcon.icns..."
swift scripts/generate_icon.swift "Sources/GemimiPet/Resources/hakimi_idle.png" "${RESOURCES_DIR}/AppIcon.icns"

cat > "${CONTENTS_DIR}/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>星芒哈基米</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.skyminer.GemimiPet</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>星芒哈基米</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSInputMonitoringUsageDescription</key>
    <string>星芒哈基米仅在本地感知按键节奏以驱动左右手打字动画与键帽星光特效，绝不记录、存储或联网上传任何按键内容。</string>
    <key>NSAccessibilityUsageDescription</key>
    <string>星芒哈基米仅在本地感知按键节奏以驱动左右手打字动画与键帽星光特效，绝不记录、存储或联网上传任何按键内容。</string>
</dict>
</plist>
EOF

xattr -cr "${BUNDLE_DIR}" 2>/dev/null || true
SIGN_ARGS=(--force --deep --sign "${CODESIGN_IDENTITY}")
if [[ "${CODESIGN_IDENTITY}" != "-" ]]; then
    SIGN_ARGS+=(--options runtime --timestamp)
fi
codesign "${SIGN_ARGS[@]}" "${BUNDLE_DIR}"

echo "✨ Packaged native app bundle: $(pwd)/${BUNDLE_DIR} (v${VERSION})"
