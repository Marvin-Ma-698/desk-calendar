#!/bin/zsh
# 编译并生成 dist 里的 app · Builds the app into dist/
# 文件名跟着系统语言：桌面日程.app，或者 Desk Calendar.app
set -euo pipefail
cd "${0:A:h}/.."
cache="${BUILD_DIR:-.build}" # 编译缓存位置
source scripts/name.sh
swift build -c release --product DeskCalendar --scratch-path "$cache/app"
app="dist/$name.app"
rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$cache/app/release/DeskCalendar" "$app/Contents/MacOS/"
cp scripts/Info.plist "$app/Contents/"
cp -R scripts/en.lproj scripts/zh-Hans.lproj "$app/Contents/Resources/"
for k in CFBundleName CFBundleDisplayName; do /usr/libexec/PlistBuddy -c "Set :$k $name" "$app/Contents/Info.plist"; done
if [[ ! -f "$cache/AppIcon.icns" ]]; then
  mkdir -p "$cache/AppIcon.iconset"
  swift scripts/icon.swift "$cache/AppIcon.iconset"
  iconutil -c icns "$cache/AppIcon.iconset" -o "$cache/AppIcon.icns"
fi
cp "$cache/AppIcon.icns" "$app/Contents/Resources/"

# 固定签名：更新后系统仍认得是同一个 app，日历和文件夹权限不用重新允许。
# 私钥只留在这台电脑的这个文件夹里。拿到它的人能冒充这个 app 用这些权限，不要分享。
keys="$HOME/Library/Application Support/DeskCalendar/signing/signing.keychain-db"
if [[ ! -f "$keys" ]]; then
  mkdir -p "${keys:h}"; chmod 700 "${keys:h}"
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
  cat > "$tmp/cert.cnf" <<'END'
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = DeskCalendar Local Signing
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
END
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -keyout "$tmp/key.pem" -out "$tmp/cert.pem" -config "$tmp/cert.cnf" 2>/dev/null
  /usr/bin/openssl pkcs12 -export -inkey "$tmp/key.pem" -in "$tmp/cert.pem" -out "$tmp/id.p12" -passout pass:desk
  { security create-keychain -p desk "$keys" && security set-keychain-settings "$keys" &&
    security import "$tmp/id.p12" -k "$keys" -P desk -T /usr/bin/codesign &&
    security set-key-partition-list -S apple-tool:,apple: -s -k desk "$keys" } >/dev/null || { rm -f "$keys"; say "没能建立签名用的钥匙串" "Could not create the keychain for signing"; exit 1 }
fi
security unlock-keychain -p desk "$keys" # 密码只是格式需要，靠文件夹权限保护
id=$(security find-identity -p codesigning "$keys" | grep -oE '[0-9A-F]{40}' | head -1)
codesign --force --keychain "$keys" --sign "$id" "$app"
say "完成：$PWD/$app" "Done: $PWD/$app"
