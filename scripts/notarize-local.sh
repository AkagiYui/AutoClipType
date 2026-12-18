#!/bin/bash
# Use Xcode's signed-in account for Apple notarization. No credentials in this script.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
team=4M56H5UB5R
bundleID=com.akagiyui.AutoClipType
name=AutoClipType
variant=""
if [[ ${1:-} == --sandbox-test ]]; then
    shift
    bundleID+=.Sandbox
    name+=" Sandbox"
    variant=" --sandbox-test"
fi
if [[ $# == 2 && $1 == --resume && -d $2/Submissions ]]; then
    archive="$(cd "$2" && pwd)"
elif [[ $# != 0 ]]; then
    echo "Usage: $0 [--sandbox-test] [--resume path/to/AutoClipType.xcarchive]" >&2
    exit 2
fi

cd "$root"
mkdir -p build
out="$(mktemp -d "$root/build/notarize.XXXXXX")"
if [[ $# == 0 ]]; then
    if [[ -n $variant ]]; then
        set -- -xcconfig Config/SandboxTest.xcconfig
    fi
    archive="$out/AutoClipType.xcarchive"
    xcodebuild archive -project AutoClipType.xcodeproj -scheme AutoClipType \
        -configuration Release -destination 'generic/platform=macOS' \
        -archivePath "$archive" "$@" ONLY_ACTIVE_ARCH=NO DEVELOPMENT_TEAM="$team" \
        CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" \
        CURRENT_PROJECT_VERSION="${BUILD_NUMBER:-$(date +%Y%m%d%H%M)}"

    options="$out/DeveloperIDUpload.plist"
    plutil -create xml1 "$options"
    plutil -insert destination -string upload "$options"
    plutil -insert method -string developer-id "$options"
    plutil -insert signingStyle -string manual "$options"
    plutil -insert signingCertificate -string "Developer ID Application" "$options"
    plutil -insert teamID -string "$team" "$options"
    xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$options" \
        -exportPath "$out/XcodeNotary"
fi

# Staple the exact app submitted by Xcode. Re-exporting can change its signature.
submission="$(plutil -extract Distributions.0.identifier raw "$archive/Info.plist")"
app="$out/$name.app"
ditto "$archive/Submissions/$submission/AutoClipType.app" "$app"
codesign --verify --strict --deep --all-architectures \
    -R="identifier \"$bundleID\" and anchor apple generic and certificate leaf[subject.OU] = \"$team\"" "$app"
if [[ -n $variant ]]; then
    codesign -d --entitlements - --xml "$app" > "$out/entitlements.plist"
    test "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.app-sandbox' "$out/entitlements.plist")" = true
fi
echo "提交记录 $submission"
echo "如需继续获取票据，运行 ./scripts/notarize-local.sh$variant --resume \"$archive\""
for attempt in {1..40}; do
    if xcrun stapler staple "$app"; then break; fi
    if [[ $attempt == 40 ]]; then
        echo "未能获取票据。请在 Xcode Organizer 中检查公证结果。" >&2
        exit 1
    fi
    sleep 15
done
xcrun stapler validate "$app"

version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
build="$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")"
zip="$out/${name// /-}-$version-$build-notarized.zip"
ditto -c -k --norsrc --noextattr --noacl --keepParent "$app" "$out/check.zip"
unzip -q "$out/check.zip" -d "$out/verify"
check="$out/verify/$name.app"
test -x "$check/Contents/MacOS/AutoClipType"
codesign --verify --strict --deep --all-architectures "$check"
xcrun stapler validate "$check"
spctl --assess --type execute -vv "$check"
mv "$out/check.zip" "$zip"
shasum -a 256 "$zip"
