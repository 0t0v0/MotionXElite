#!/usr/bin/env bash
set -euo pipefail

# MOTION X ELITE — macOS iOS Build & IPA Packaging Script
# Usage:
#   ./scripts/build_ipa.sh unsigned                  # Builds ad-hoc signed arm64 iOS IPA (compatible with ESign/KSign/Feather/TrollStore/AltStore/Sideloadly)
#   ./scripts/build_ipa.sh signed TEAM_ID [METHOD]   # Builds signed IPA (development | ad-hoc | app-store)

MODE="${1:-unsigned}"
TEAM_ID="${2:-}"
EXPORT_METHOD="${3:-ad-hoc}"

if [[ "$(uname)" != "Darwin" ]]; then
  echo "ERROR: iOS IPA compilation requires macOS with Xcode 15/16 and the iOS SDK."
  exit 1
fi

PROJECT="MotionXElite.xcodeproj"
SCHEME="MotionXElite"
BUILD_DIR="build"
ARCHIVE_PATH="${BUILD_DIR}/MotionXElite.xcarchive"
EXPORT_DIR="${BUILD_DIR}/ipa"
IPA_NAME="MotionXElite-KozaPro-v2.0.ipa"

rm -rf "${BUILD_DIR}"
mkdir -p "${EXPORT_DIR}"

if [[ "${MODE}" == "unsigned" ]]; then
  echo "==> Building Release arm64 iOS application bundle..."
  xcodebuild \
    -project "${PROJECT}" \
    -scheme "${SCHEME}" \
    -configuration Release \
    -sdk iphoneos \
    -arch arm64 \
    -derivedDataPath "${BUILD_DIR}/DerivedData" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" \
    clean build

  APP_PATH="${BUILD_DIR}/DerivedData/Build/Products/Release-iphoneos/MotionXElite.app"
  if [[ ! -d "${APP_PATH}" ]]; then
    echo "ERROR: MotionXElite.app not found at ${APP_PATH}"
    exit 1
  fi

  mkdir -p "${BUILD_DIR}/Payload"
  cp -R "${APP_PATH}" "${BUILD_DIR}/Payload/"

  # Apply clean ad-hoc Mach-O signature & _CodeSignature so on-device signers (ESign/KSign/Feather/TrollStore/Sideloadly) import smoothly
  echo "==> Applying ad-hoc signature for universal iOS signer compatibility..."
  codesign --force --deep --sign - "${BUILD_DIR}/Payload/MotionXElite.app"
  codesign --verify --deep --strict --verbose=2 "${BUILD_DIR}/Payload/MotionXElite.app"

  # Package with -X (no AppleDouble extra attributes) for maximum compatibility with iOS zip libraries
  (cd "${BUILD_DIR}" && zip -r -X -q "ipa/${IPA_NAME}" Payload)
  cp "${EXPORT_DIR}/${IPA_NAME}" "${EXPORT_DIR}/MotionXElite-Unsigned.ipa"
  ls -lh "${EXPORT_DIR}/${IPA_NAME}"
  echo "SUCCESS: Ad-hoc IPA verified at ${EXPORT_DIR}/${IPA_NAME}"
else
  if [[ -z "${TEAM_ID}" ]]; then
    echo "ERROR: Provide your Apple Development Team ID: ./scripts/build_ipa.sh signed YOUR_TEAM_ID [ad-hoc|app-store|development]"
    exit 1
  fi

  echo "==> Archiving signed iOS build for Team ${TEAM_ID}..."
  xcodebuild archive \
    -project "${PROJECT}" \
    -scheme "${SCHEME}" \
    -configuration Release \
    -sdk iphoneos \
    -archivePath "${ARCHIVE_PATH}" \
    DEVELOPMENT_TEAM="${TEAM_ID}" \
    -allowProvisioningUpdates

  cat > "${BUILD_DIR}/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key>
  <string>${EXPORT_METHOD}</string>
  <key>teamID</key>
  <string>${TEAM_ID}</string>
  <key>signingStyle</key>
  <string>automatic</string>
  <key>compileBitcode</key>
  <false/>
</dict>
</plist>
EOF

  xcodebuild -exportArchive \
    -archivePath "${ARCHIVE_PATH}" \
    -exportPath "${EXPORT_DIR}" \
    -exportOptionsPlist "${BUILD_DIR}/ExportOptions.plist" \
    -allowProvisioningUpdates

  ls -lh "${EXPORT_DIR}"/*.ipa
  echo "SUCCESS: Signed IPA verified in ${EXPORT_DIR}"
fi
