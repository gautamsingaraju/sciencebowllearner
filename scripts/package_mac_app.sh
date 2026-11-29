#!/bin/bash
set -e

echo "Building Science Bowl Learner macOS Native Universal App Bundle (Apple Silicon + Intel)..."
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR/macOS"

# Build universal binary containing both arm64 (Apple Silicon) and x86_64 (Intel)
swift build -c release --arch arm64 --arch x86_64

# Locate the compiled universal binary
BINARY_PATH=""
if [ -f ".build/out/Products/Release/ScienceBowlLearner" ]; then
    BINARY_PATH=".build/out/Products/Release/ScienceBowlLearner"
elif [ -f ".build/apple/Products/Release/ScienceBowlLearner" ]; then
    BINARY_PATH=".build/apple/Products/Release/ScienceBowlLearner"
elif [ -f ".build/release/ScienceBowlLearner" ]; then
    BINARY_PATH=".build/release/ScienceBowlLearner"
else
    # Fallback search
    BINARY_PATH=$(find .build -name ScienceBowlLearner -type f -perm +111 | grep -E "Release|release" | head -n 1)
fi

if [ -z "$BINARY_PATH" ] || [ ! -f "$BINARY_PATH" ]; then
    echo "Error: Could not locate compiled ScienceBowlLearner binary!"
    exit 1
fi

echo "Using binary: $BINARY_PATH"
file "$BINARY_PATH"

APP_NAME="ScienceBowlLearner.app"
CONTENTS_DIR="build/$APP_NAME/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "build/$APP_NAME"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

# Copy compiled universal binary
cp "$BINARY_PATH" "$MACOS_DIR/ScienceBowlLearner"
chmod +x "$MACOS_DIR/ScienceBowlLearner"

# Copy questions corpus data and prompt templates into app bundle resources
cp "../data/corpus.json" "$RESOURCES_DIR/"
cp "../data/taxonomy.json" "$RESOURCES_DIR/"
if [ -d "../prompts" ]; then
    cp -R "../prompts" "$RESOURCES_DIR/"
fi

# Copy App Icon
if [ -f "AppIcon.icns" ]; then
    cp "AppIcon.icns" "$RESOURCES_DIR/"
fi

# Generate or increment build number
BUILD_FILE="$ROOT_DIR/.build_number"
if [ ! -f "$BUILD_FILE" ]; then
    echo "101" > "$BUILD_FILE"
fi
CURRENT_BUILD=$(cat "$BUILD_FILE")
NEW_BUILD=$((CURRENT_BUILD + 1))
echo "$NEW_BUILD" > "$BUILD_FILE"

GIT_COMMIT=$(git rev-parse --short HEAD 2>/dev/null || echo "release")
VERSION_STRING="1.0.0"

echo "Packaging Version $VERSION_STRING (Build $NEW_BUILD, Commit $GIT_COMMIT)..."

# Create Info.plist with explicit Microphone, Speech Recognition descriptions and Build Number
cat << EOF > "$CONTENTS_DIR/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>ScienceBowlLearner</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.sciencebowllearner.mac</string>
    <key>CFBundleName</key>
    <string>Science Bowl Learner</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION_STRING</string>
    <key>CFBundleVersion</key>
    <string>$NEW_BUILD</string>
    <key>GitCommit</key>
    <string>$GIT_COMMIT</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSMicrophoneUsageDescription</key>
    <string>Science Bowl Learner needs access to your microphone to speak your answers and reasoning aloud to the Socratic tutor.</string>
    <key>NSSpeechRecognitionUsageDescription</key>
    <string>Science Bowl Learner uses on-device speech recognition to transcribe your spoken answers during competition drills.</string>
</dict>
</plist>
EOF

# Ensure executable permissions are strictly preserved
chmod +x "$MACOS_DIR/ScienceBowlLearner"

# Determine signing identity (use local certificate if available, fallback to ad-hoc)
SIGNING_IDENTITY="-"
if security find-identity -v -p codesigning | grep -q "Sadhana CodeSign"; then
    SIGNING_IDENTITY="Sadhana CodeSign"
    echo "Using Code Signing Identity: '$SIGNING_IDENTITY'"
else
    echo "Using ad-hoc identity '-'"
fi

ENTITLEMENTS_FLAG=""
if [ -f "Entitlements.plist" ]; then
    ENTITLEMENTS_FLAG="--entitlements Entitlements.plist"
    echo "Applying Entitlements: Entitlements.plist"
fi

echo "Signing app bundle with designated requirements ($SIGNING_IDENTITY)..."
codesign --force --deep --options runtime $ENTITLEMENTS_FLAG --sign "$SIGNING_IDENTITY" "build/$APP_NAME"

echo "Verifying code signature..."
codesign --verify --deep --strict --verbose=2 "build/$APP_NAME"

# 1. Create a cleanly preserved distribution zip using ditto
ZIP_NAME="ScienceBowlLearner-macOS-Universal.zip"
echo "Creating distribution archive: build/$ZIP_NAME..."
rm -f "build/$ZIP_NAME"
ditto -c -k --keepParent "build/$APP_NAME" "build/$ZIP_NAME"

# 2. Create a clean drag-and-drop DMG installer
DMG_NAME="ScienceBowlLearner-macOS-Universal.dmg"
DMG_STAGING="build/dmg_staging"
echo "Creating drag-and-drop disk image: build/$DMG_NAME..."
rm -rf "$DMG_STAGING" "build/$DMG_NAME"
mkdir -p "$DMG_STAGING"
cp -R "build/$APP_NAME" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"
hdiutil create -volname "Science Bowl Learner" -srcfolder "$DMG_STAGING" -ov -format UDZO "build/$DMG_NAME"
rm -rf "$DMG_STAGING"

echo "==========================================================="
echo "Build complete!"
echo "Universal App Bundle: macOS/build/$APP_NAME"
echo "Universal DMG:        macOS/build/$DMG_NAME"
echo "Universal ZIP:        macOS/build/$ZIP_NAME"
echo "==========================================================="
