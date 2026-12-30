#!/usr/bin/env bash
set -euo pipefail

# MOTION X ELITE — macOS iOS Build & IPA Packaging Script
# Usage:
#   ./scripts/build_ipa.sh unsigned                  # Builds unsigned arm64 iOS IPA (no Apple cert needed)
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

rm -rf "${BUILD_DIR}"
mkdir -p "${EXPORT_DIR}"

if [[ "${MODE}" == "unsigned" ]]; then
  echo "==> Building unsigned Release arm64 iOS application bundle..."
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
  (cd "${BUILD_DIR}" && zip -r -q "ipa/MotionXElite-Unsigned.ipa" Payload)
  ls -lh "${EXPORT_DIR}/MotionXElite-Unsigned.ipa"
  echo "SUCCESS: Unsigned IPA verified at ${EXPORT_DIR}/MotionXElite-Unsigned.ipa"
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
