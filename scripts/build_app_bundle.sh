#!/usr/bin/env bash
set -euo pipefail

# Builds a complete, launchable macOS Stationhouse.app bundle with embedded
# StationhouseKit & StationhouseUI frameworks, AppIcon.icns, fleet version
# stamp, and verified CodeSign signature.
#
# Usage:
#   ./scripts/build_app_bundle.sh [output_dir]
#   SIGN_IDENTITY="Developer ID Application: ..." ./scripts/build_app_bundle.sh [output_dir]

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${1:-${REPO_ROOT}/build}"
APP="${OUT_DIR}/Stationhouse.app"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

echo "Building StationhouseApp (Release)..."
xcodebuild \
  -project "${REPO_ROOT}/Stationhouse.xcodeproj" \
  -scheme StationhouseApp \
  -configuration Release \
  -sdk macosx \
  -destination 'generic/platform=macOS' \
  -derivedDataPath "${WORK}/DerivedData" \
  CODE_SIGNING_ALLOWED=NO \
  build >/tmp/stationhouse-xcodebuild.log

REL="${WORK}/DerivedData/Build/Products/Release"
mkdir -p "${OUT_DIR}"
rm -rf "${APP}"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Frameworks" "${APP}/Contents/Resources"

# Copy executable, frameworks, and bundled IEEE OUI database
ditto "${REL}/StationhouseApp" "${APP}/Contents/MacOS/StationhouseApp"
ditto "${REL}/StationhouseKit.framework" "${APP}/Contents/Frameworks/StationhouseKit.framework"
ditto "${REL}/StationhouseUI.framework" "${APP}/Contents/Frameworks/StationhouseUI.framework"
if [[ -f "${REPO_ROOT}/Sources/StationhouseUI/Resources/oui.csv" ]]; then
  cp "${REPO_ROOT}/Sources/StationhouseUI/Resources/oui.csv" "${APP}/Contents/Resources/oui.csv"
fi
install_name_tool -add_rpath "@executable_path/../Frameworks" "${APP}/Contents/MacOS/StationhouseApp" 2>/dev/null || true

# Build AppIcon.icns from docs/assets/AppIcon-1024.png
SRC_ICON="${REPO_ROOT}/docs/assets/AppIcon-1024.png"
if [[ -f "${SRC_ICON}" ]]; then
  ICONSET="${WORK}/AppIcon.iconset"
  mkdir -p "${ICONSET}"
  for s in 16 32 128 256 512; do
    sips -z "${s}" "${s}" "${SRC_ICON}" --out "${ICONSET}/icon_${s}x${s}.png" >/dev/null
    s2=$((s * 2))
    sips -z "${s2}" "${s2}" "${SRC_ICON}" --out "${ICONSET}/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "${ICONSET}" -o "${APP}/Contents/Resources/AppIcon.icns"
fi

cat << 'EOF' > "${APP}/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>StationhouseApp</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>local.stationhouse.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Stationhouse</string>
    <key>CFBundleDisplayName</key>
    <string>Stationhouse</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>2026.12.29</string>
    <key>CFBundleVersion</key>
    <string>2026122901</string>
    <key>LSMinimumSystemVersion</key>
    <string>27.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSLocalNetworkUsageDescription</key>
    <string>Stationhouse discovers local LAN devices, Bonjour services, and read-only telemetry endpoints on your networks.</string>
    <key>NSBonjourServices</key>
    <array>
        <string>_airplay._tcp</string>
        <string>_raop._tcp</string>
        <string>_hap._tcp</string>
        <string>_matter._tcp</string>
        <string>_miio._udp</string>
        <string>_googlecast._tcp</string>
        <string>_smb._tcp</string>
        <string>_ipp._tcp</string>
        <string>_sparkesp32._tcp</string>
        <string>_http._tcp</string>
    </array>
</dict>
</plist>
EOF

"${REPO_ROOT}/scripts/inject_git_version.sh" "${APP}/Contents/Info.plist"

IDENTITY="${SIGN_IDENTITY:--}"
codesign --force --deep --sign "${IDENTITY}" "${APP}"
codesign --verify --deep --strict "${APP}"
echo "Built and verified: ${APP}"
