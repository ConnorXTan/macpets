#!/bin/zsh
# Signs MacPets.app from the inside out: Sparkle's helpers, the framework,
# then the app (never --deep, which signs nested code the wrong way).
#
#   tools/sign-app.sh <identity> <app>                 everyday builds
#   tools/sign-app.sh <identity> <app> <entitlements>  releases: adds the hardened
#                                                      runtime and a secure timestamp,
#                                                      as notarization needs
set -euo pipefail

identity=$1 app=$2 entitlements=${3:-}
flags=(--force --sign "$identity")
[[ -n $entitlements ]] && flags+=(--options runtime --timestamp)

sparkle=$app/Contents/Frameworks/Sparkle.framework
b=$sparkle/Versions/B
codesign $flags $b/XPCServices/Installer.xpc
codesign $flags --preserve-metadata=entitlements $b/XPCServices/Downloader.xpc
codesign $flags $b/Autoupdate
codesign $flags $b/Updater.app
codesign $flags $sparkle
if [[ -n $entitlements ]]; then
  codesign $flags --entitlements $entitlements $app
else
  codesign $flags $app
fi
