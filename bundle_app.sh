#!/bin/bash

APP_NAME="xxMac"
APP_BUNDLE="$APP_NAME.app"
APPLICATIONS_APP_PATH="${APPLICATIONS_APP_PATH:-/Applications/$APP_BUNDLE}"
APP_ENTITLEMENTS="xxMac.entitlements"
WIDGET_SHARED_DIRECTORY_EXCEPTION="/Library/Application Support/xxMac/Widget/"
WIDGET_PROJECT="TodoWidget/TodoWidget.xcodeproj"
WIDGET_SCHEME="TodoWidgetExtension"
WIDGET_PROCESS_NAME="TodoWidgetExtension"
WIDGET_DERIVED_DATA=".build/TodoWidgetDerivedData"
WIDGET_PRODUCT="$WIDGET_DERIVED_DATA/Build/Products/Release/TodoWidgetExtension.appex"
WIDGET_ENTITLEMENTS="TodoWidget/TodoWidgetExtension/TodoWidgetExtension.entitlements"
EMBEDDED_WIDGET="$APP_BUNDLE/Contents/PlugIns/TodoWidgetExtension.appex"
PREVIEW_SOURCE="Plugins/ImportsPreview"
EMBEDDED_PREVIEW="$APP_BUNDLE/Contents/PlugIns/ImportsPreview.appex"
FINDER_UNLOCK_SOURCE="Plugins/FinderUnlock"
EMBEDDED_FINDER_UNLOCK="$APP_BUNDLE/Contents/PlugIns/FinderUnlock.appex"
PLUGIN_KIT_NAME="libxxMacPluginKit.dylib"
EMBEDDED_PLUGIN_KIT="$APP_BUNDLE/Contents/Frameworks/$PLUGIN_KIT_NAME"
CHARGE_ONLY_SOURCE="Plugins/ChargeOnly"
EMBEDDED_CHARGE_ONLY="$APP_BUNDLE/Contents/PlugIns/com.xiaomi318.xxMac.ChargeOnly.xxmacplugin"

# Signing Identity (Default: "qbmiller" for stable local signing)
# To use your Apple ID, create a certificate in Xcode (Settings > Accounts > Manage Certificates)
# Then run: security find-identity -v -p codesigning
# And set SIGNING_IDENTITY to the name of your certificate, e.g.:
# SIGNING_IDENTITY="Apple Development: Your Name (XXXXXXXXXX)"
SIGNING_IDENTITY="${SIGNING_IDENTITY:-qbmiller}"
REQUIRE_SIGNING_IDENTITY="${REQUIRE_SIGNING_IDENTITY:-1}"

if [ "$REQUIRE_SIGNING_IDENTITY" = "1" ] && [ "$SIGNING_IDENTITY" = "-" ]; then
    echo "REQUIRE_SIGNING_IDENTITY=1 requires a fixed SIGNING_IDENTITY."
    exit 1
fi

if [ ! -f "$APP_ENTITLEMENTS" ]; then
    echo "Host entitlement file is missing: $APP_ENTITLEMENTS"
    exit 1
fi
if [ ! -f "$WIDGET_ENTITLEMENTS" ] || ! grep -Fq "$WIDGET_SHARED_DIRECTORY_EXCEPTION" "$WIDGET_ENTITLEMENTS"; then
    echo "Widget entitlement file is missing shared-directory access: $WIDGET_SHARED_DIRECTORY_EXCEPTION"
    exit 1
fi
if ! /usr/libexec/PlistBuddy -c "Print :com.apple.security.app-sandbox" "$WIDGET_ENTITLEMENTS" 2>/dev/null | grep -qx "true"; then
    echo "Widget entitlement file must enable the App Sandbox."
    exit 1
fi

# Default to a native build. Release packaging always requests both slices.
ARCHS=("$(uname -m)")
if [[ -z "${INCLUDE_INTEL:-}" ]]; then
    printf '是否同时打包 Intel 和 Apple 芯片通用版？[y/N，30 秒默认 N] '
    if ! read -r -t 30 INCLUDE_INTEL; then
        INCLUDE_INTEL=n
        printf '\n'
    fi
fi
case "$INCLUDE_INTEL" in
    y|Y|yes|Yes|YES|1|true|TRUE) ARCHS=(arm64 x86_64) ;;
esac

# 1. Build the host and widget extension
# Build each slice separately so ChargeOnly imports the matching PluginKit module.
for arch in "${ARCHS[@]}"; do
    echo "Building $arch..."
    swift build --arch "$arch" || exit 1
    BUILD_DIR=".build/$arch-apple-macosx/debug"
    xcrun swiftc -module-cache-path .build/ModuleCache -target ${arch}-apple-macosx13.0 -parse-as-library -application-extension \
        -module-name ImportsPreview -Xlinker -e -Xlinker _NSExtensionMain \
        "$PREVIEW_SOURCE/PreviewProvider.swift" Sources/xxMac/Plugins/ImportsPreviewText.swift \
        -o "$BUILD_DIR/ImportsPreview" || exit 1

    xcrun swiftc -module-cache-path .build/ModuleCache -target ${arch}-apple-macosx13.0 -parse-as-library -application-extension \
        -module-name FinderUnlock -Xlinker -e -Xlinker _NSExtensionMain \
        "$FINDER_UNLOCK_SOURCE/FinderUnlock.swift" Sources/xxMac/Plugins/FinderUnlockRequest.swift \
        -o "$BUILD_DIR/FinderUnlock" || exit 1

    xcrun swiftc -module-cache-path .build/ModuleCache -target ${arch}-apple-macosx13.0 \
        -emit-library -module-name ChargeOnly \
        -I "$BUILD_DIR/Modules" -L "$BUILD_DIR" -lxxMacPluginKit \
        "$CHARGE_ONLY_SOURCE/ChargeOnlyPlugin.swift" "$CHARGE_ONLY_SOURCE/ChargeOnlyDisplayManager.swift" \
        -o "$BUILD_DIR/ChargeOnly" || exit 1
done

merge_binary() {
    local arch
    local inputs=()
    for arch in "${ARCHS[@]}"; do
        inputs+=(".build/$arch-apple-macosx/debug/$1")
    done
    if [[ ${#inputs[@]} == 1 ]]; then
        cp "${inputs[0]}" "$2" || exit 1
    else
        lipo -create "${inputs[@]}" -output "$2" || exit 1
    fi
}

APP_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Sources/xxMac/Info.plist)"
APP_BUILD_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Sources/xxMac/Info.plist)"

echo "Building Todo Widget Extension..."
xcodebuild \
    -project "$WIDGET_PROJECT" \
    -scheme "$WIDGET_SCHEME" \
    -configuration Release \
    -destination "generic/platform=macOS" \
    -derivedDataPath "$WIDGET_DERIVED_DATA" \
    ARCHS="${ARCHS[*]}" ONLY_ACTIVE_ARCH=NO \
    CODE_SIGNING_ALLOWED=NO \
    MARKETING_VERSION="$APP_VERSION" \
    CURRENT_PROJECT_VERSION="$APP_BUILD_VERSION" \
    build || { echo "Todo Widget Extension build failed"; exit 1; }

if [ ! -d "$WIDGET_PRODUCT" ]; then
    echo "Todo Widget Extension product not found: $WIDGET_PRODUCT"
    exit 1
fi

# 2. Create Directory Structure
echo "Creating App Bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"
mkdir -p "$APP_BUNDLE/Contents/PlugIns"

# 3. Assemble the executable
merge_binary "$APP_NAME" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

# 4. Copy Info.plist
cp "Sources/xxMac/Info.plist" "$APP_BUNDLE/Contents/"

# 5. Copy Resources (Icon and localizations)
if [ -d "Resources" ]; then
    cp -R Resources/. "$APP_BUNDLE/Contents/Resources/"
fi

# 6. Embed the system extensions
cp -R "$WIDGET_PRODUCT" "$EMBEDDED_WIDGET" || exit 1
mkdir -p "$EMBEDDED_PREVIEW/Contents/MacOS" || exit 1
cp "$PREVIEW_SOURCE/Info.plist" "$EMBEDDED_PREVIEW/Contents/Info.plist" || exit 1
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $APP_VERSION" "$EMBEDDED_PREVIEW/Contents/Info.plist" || exit 1
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $APP_BUILD_VERSION" "$EMBEDDED_PREVIEW/Contents/Info.plist" || exit 1
merge_binary ImportsPreview "$EMBEDDED_PREVIEW/Contents/MacOS/ImportsPreview"

mkdir -p "$EMBEDDED_FINDER_UNLOCK/Contents/MacOS" || exit 1
cp "$FINDER_UNLOCK_SOURCE/Info.plist" "$EMBEDDED_FINDER_UNLOCK/Contents/" || exit 1
cp -R "$FINDER_UNLOCK_SOURCE/Resources" "$EMBEDDED_FINDER_UNLOCK/Contents/" || exit 1
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $APP_VERSION" "$EMBEDDED_FINDER_UNLOCK/Contents/Info.plist" || exit 1
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $APP_BUILD_VERSION" "$EMBEDDED_FINDER_UNLOCK/Contents/Info.plist" || exit 1
merge_binary FinderUnlock "$EMBEDDED_FINDER_UNLOCK/Contents/MacOS/FinderUnlock"

mkdir -p "$EMBEDDED_CHARGE_ONLY/Contents/MacOS" || exit 1
cp "$CHARGE_ONLY_SOURCE/Info.plist" "$EMBEDDED_CHARGE_ONLY/Contents/" || exit 1
cp -R "$CHARGE_ONLY_SOURCE/Resources" "$EMBEDDED_CHARGE_ONLY/Contents/" || exit 1
merge_binary ChargeOnly "$EMBEDDED_CHARGE_ONLY/Contents/MacOS/ChargeOnly"

# Embed Sparkle's framework, including its installer/launcher helpers.
SPARKLE_FRAMEWORK=""
for candidate in .build/artifacts/*/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework; do
    if [ -d "$candidate" ]; then
        SPARKLE_FRAMEWORK="$candidate"
        break
    fi
done
if [ ! -d "$SPARKLE_FRAMEWORK" ]; then
    echo "Sparkle framework not found: $SPARKLE_FRAMEWORK"
    exit 1
fi
mkdir -p "$APP_BUNDLE/Contents/Frameworks"
merge_binary "$PLUGIN_KIT_NAME" "$EMBEDDED_PLUGIN_KIT"
ditto "$SPARKLE_FRAMEWORK" "$APP_BUNDLE/Contents/Frameworks/Sparkle.framework"
install_name_tool -add_rpath @executable_path/../Frameworks "$APP_BUNDLE/Contents/MacOS/$APP_NAME" || exit 1

# Override the embedded update configuration for release builds.
# The public key is safe to ship. Never put the private key in the app.
if [ -n "${SPARKLE_PUBLIC_ED_KEY:-}" ]; then
    /usr/libexec/PlistBuddy -c "Set :SUPublicEDKey $SPARKLE_PUBLIC_ED_KEY" "$APP_BUNDLE/Contents/Info.plist" || exit 1
fi
if [ -n "${SPARKLE_FEED_URL:-}" ]; then
    /usr/libexec/PlistBuddy -c "Set :SUFeedURL $SPARKLE_FEED_URL" "$APP_BUNDLE/Contents/Info.plist" || exit 1
fi

# 7. Make binaries executable
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$EMBEDDED_WIDGET/Contents/MacOS/TodoWidgetExtension"

# Check requested architectures, including nested Sparkle helpers, before signing.
while IFS= read -r -d '' binary; do
    if [[ "$(file -b "$binary")" == Mach-O* ]]; then
        lipo "$binary" -verify_arch "${ARCHS[@]}" || {
            echo "Missing required architecture in $binary"
            exit 1
        }
    fi
done < <(find "$APP_BUNDLE" -type f -print0)

sign_bundles() {
    local identity="$1"
    # Sign deepest Sparkle code before its enclosing framework and host.
    local sparkle="$APP_BUNDLE/Contents/Frameworks/Sparkle.framework/Versions/B"
    codesign --force --verbose --sign "$identity" "$sparkle/XPCServices/Downloader.xpc" || return 1
    codesign --force --verbose --sign "$identity" "$sparkle/XPCServices/Installer.xpc" || return 1
    codesign --force --verbose --sign "$identity" "$sparkle/Autoupdate" || return 1
    codesign --force --verbose --sign "$identity" "$sparkle/Updater.app" || return 1
    codesign --force --verbose --sign "$identity" "$APP_BUNDLE/Contents/Frameworks/Sparkle.framework" || return 1
    codesign --force --verbose --sign "$identity" \
        --entitlements "$WIDGET_ENTITLEMENTS" "$EMBEDDED_WIDGET" || return 1
    codesign --force --verbose --sign "$identity" "$EMBEDDED_PLUGIN_KIT" || return 1
    codesign --force --verbose --sign "$identity" "$EMBEDDED_CHARGE_ONLY" || return 1
    codesign --force --verbose --sign "$identity" \
        --entitlements "$PREVIEW_SOURCE/ImportsPreview.entitlements" "$EMBEDDED_PREVIEW" || return 1
    codesign --force --verbose --sign "$identity" \
        --entitlements "$FINDER_UNLOCK_SOURCE/FinderUnlock.entitlements" "$EMBEDDED_FINDER_UNLOCK" || return 1
    codesign --force --verbose --sign "$identity" \
        --entitlements "$APP_ENTITLEMENTS" "$APP_BUNDLE" || return 1
}

# 8. Code sign nested code first, then the host app
echo "Code signing with identity: $SIGNING_IDENTITY"
sign_bundles "$SIGNING_IDENTITY" || {
    echo "Warning: Code signing failed with identity: $SIGNING_IDENTITY"
    if [ "$REQUIRE_SIGNING_IDENTITY" = "1" ]; then
        echo "Fixed signing is required; refusing to fall back to ad-hoc signing."
        exit 1
    fi
    if [ "$SIGNING_IDENTITY" != "-" ]; then
        echo "Falling back to ad-hoc signing (-)..."
        sign_bundles - || { echo "Ad-hoc signing failed."; exit 1; }
    else
        echo "Code signing failed completely."
        exit 1
    fi
}

# 9. Verify nested signatures and signed entitlements
codesign --verify --strict --verbose=2 "$EMBEDDED_WIDGET" || exit 1
codesign --verify --strict --verbose=2 "$EMBEDDED_PREVIEW" || exit 1
codesign --verify --strict --verbose=2 "$EMBEDDED_FINDER_UNLOCK" || exit 1
codesign --verify --strict --verbose=2 "$EMBEDDED_PLUGIN_KIT" || exit 1
codesign --verify --strict --verbose=2 "$EMBEDDED_CHARGE_ONLY" || exit 1
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE" || exit 1

SIGNED_APP_ENTITLEMENTS="$(mktemp -t xxmac-app-entitlements).plist"
SIGNED_WIDGET_ENTITLEMENTS="$(mktemp -t xxmac-widget-entitlements).plist"
codesign -d --entitlements :- "$APP_BUNDLE" 2>&1 | sed -n '/<?xml/,$p' > "$SIGNED_APP_ENTITLEMENTS"
codesign -d --entitlements :- "$EMBEDDED_WIDGET" 2>&1 | sed -n '/<?xml/,$p' > "$SIGNED_WIDGET_ENTITLEMENTS"

if ! grep -Fq "$WIDGET_SHARED_DIRECTORY_EXCEPTION" "$SIGNED_WIDGET_ENTITLEMENTS"; then
    echo "Signed widget is missing shared-directory access: $WIDGET_SHARED_DIRECTORY_EXCEPTION"
    rm -f "$SIGNED_APP_ENTITLEMENTS" "$SIGNED_WIDGET_ENTITLEMENTS"
    exit 1
fi
if ! /usr/libexec/PlistBuddy -c "Print :com.apple.security.app-sandbox" "$SIGNED_WIDGET_ENTITLEMENTS" 2>/dev/null | grep -qx "true"; then
    echo "Signed widget is missing the App Sandbox entitlement."
    rm -f "$SIGNED_APP_ENTITLEMENTS" "$SIGNED_WIDGET_ENTITLEMENTS"
    exit 1
fi
rm -f "$SIGNED_APP_ENTITLEMENTS" "$SIGNED_WIDGET_ENTITLEMENTS"

echo "Success! $APP_BUNDLE created."
echo "You can run it by: open $APP_BUNDLE"
echo ""
echo "⚠️  IMPORTANT: On first run, macOS will prompt for permissions:"
echo "   1. System Settings > Privacy & Security > Accessibility"
echo "   2. Add 'xxMac' to the allowed apps list"
echo "   3. Restart the app for global hotkeys to work"

# Install to /Applications only after explicit confirmation. The environment
# variable remains available for scripts that intentionally opt into this step.
INSTALL_RESPONSE=""
if [ "${INSTALL_TO_APPLICATIONS:-0}" = "1" ]; then
    INSTALL_RESPONSE="y"
    echo "INSTALL_TO_APPLICATIONS=1，自动确认覆盖 ${APPLICATIONS_APP_PATH}。"
else
    # Builds can leave Return presses queued in stdin. Require an explicit answer
    # instead of treating the first buffered empty line as a declined installation.
    while true; do
        printf "是否覆盖原文件 %s？[y/n] " "$APPLICATIONS_APP_PATH"
        if ! read -r INSTALL_RESPONSE; then
            INSTALL_RESPONSE=""
            printf '\n未收到确认输入，跳过覆盖。\n'
            break
        fi
        case "$INSTALL_RESPONSE" in
            y|Y|yes|Yes|YES|n|N|no|No|NO)
                break
                ;;
            *)
                echo "请明确输入 y/yes（覆盖）或 n/no（保留），回车不会跳过确认。"
                ;;
        esac
    done
fi

case "$INSTALL_RESPONSE" in
    y|Y|yes|Yes|YES)
        echo "准备替换 $APPLICATIONS_APP_PATH..."

        # Ask the running app to quit first, then wait before touching its bundle.
        if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
            echo "正在关闭当前已启动的 $APP_NAME..."
            osascript -e "tell application \"$APP_NAME\" to quit" >/dev/null 2>&1 || true

            WAIT_SECONDS=0
            while pgrep -x "$APP_NAME" >/dev/null 2>&1 && [ "$WAIT_SECONDS" -lt 10 ]; do
                sleep 0.5
                WAIT_SECONDS=$((WAIT_SECONDS + 1))
            done

            if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
                echo "应用未正常退出，强制关闭 $APP_NAME..."
                killall "$APP_NAME" 2>/dev/null || true
                sleep 1
            fi

            if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
                echo "无法关闭当前运行中的 ${APP_NAME}，已取消覆盖。"
                exit 1
            fi
        fi

        if ! rm -rf "$APPLICATIONS_APP_PATH"; then
            echo "删除旧应用失败，已取消覆盖：$APPLICATIONS_APP_PATH"
            exit 1
        fi
        if ! cp -R "$APP_BUNDLE" "$APPLICATIONS_APP_PATH"; then
            echo "复制到 $APPLICATIONS_APP_PATH 失败。"
            exit 1
        fi

        echo "正在重新加载待办小组件..."
        killall "$WIDGET_PROCESS_NAME" 2>/dev/null || true
        # Reload extension metadata as well as its timeline. WidgetKit's host
        # caches supported families, so restarting only the extension leaves
        # the gallery showing the previous set of sizes after a local update.
        /usr/bin/pluginkit -a "$APPLICATIONS_APP_PATH/Contents/PlugIns/TodoWidgetExtension.appex" || {
            echo "警告：小组件重新注册失败，请重新登录后检查小组件库。"
        }
        /usr/bin/pluginkit -a "$APPLICATIONS_APP_PATH/Contents/PlugIns/ImportsPreview.appex" || {
            echo "警告：Quick Look 扩展注册失败，请在系统设置中检查。"
        }
        killall chronod 2>/dev/null || true
        killall NotificationCenter 2>/dev/null || true

        # Opening the host registers Finder Sync. A concurrent pluginkit -a
        # can make Finder load two menu providers for the same extension.
        if ! open "$APPLICATIONS_APP_PATH"; then
            echo "应用已替换，但重新打开失败：$APPLICATIONS_APP_PATH"
            exit 1
        fi

        echo "已替换为新应用并打开：$APPLICATIONS_APP_PATH"
        ;;
    *)
        echo "已保留生成的 ${APP_BUNDLE}，未覆盖 ${APPLICATIONS_APP_PATH}。"
        ;;
esac
