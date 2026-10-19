#!/bin/zsh
# Publishes the notarized build from `make release` to the website: the disk
# image and the zip go to the site's Vercel Blob store under releases/, then
# releases/latest.json (version, sizes, sha256s, date, EdDSA signature) is
# replaced so the download button points at the disk image and the site's
# /appcast.xml offers the zip as an update.
# The zip is signed with the Sparkle key in the login Keychain (account
# "macpets", made by Sparkle's generate_keys). Uses the Vercel CLI as linked
# in the site repo (SITE_DIR, default ../macpets-site), whose
# BLOB_READ_WRITE_TOKEN is in its .env.local.
set -euo pipefail

app=build/release/MacPets.app
zip=$PWD/build/release/MacPets.zip
dmg=$PWD/build/release/MacPets.dmg
site=${SITE_DIR:-$PWD/../macpets-site}

[[ -f $zip && -f $dmg ]] || { echo "no $zip or $dmg: run make release first"; exit 1; }
# Its output is filtered for the uploaded URL below, which would hide a
# "command not found" behind "upload failed".
command -v vercel >/dev/null || { echo "no vercel CLI on PATH: it's installed under Node 24 here (nvm use 24)"; exit 1; }
spctl --assess --type execute "$app" 2>/dev/null || { echo "$app isn't notarized: run make release"; exit 1; }
spctl --assess --type open --context context:primary-signature "$dmg" 2>/dev/null \
  || { echo "$dmg isn't notarized: run make release"; exit 1; }
[[ $(plutil -extract SupabaseURL raw "$app/Contents/Info.plist") == https://* ]] || { echo "$app points at a local server"; exit 1; }
plutil -extract SUFeedURL raw "$app/Contents/Info.plist" >/dev/null 2>&1 || { echo "$app has no update feed: run make release"; exit 1; }

# Signed for Sparkle, and checked against the public key the app carries,
# so an update can't go out that the installed apps would refuse.
sparkle=.build/artifacts/sparkle/Sparkle/bin
signature=$($sparkle/sign_update --account macpets -p "$zip")
[[ -n $signature ]] || { echo "couldn't sign $zip: is the Sparkle key in the Keychain?"; exit 1; }
[[ $(plutil -extract SUPublicEDKey raw "$app/Contents/Info.plist") == "$($sparkle/generate_keys --account macpets -p)" ]] \
  || { echo "the Keychain's Sparkle key isn't the one in Info.plist"; exit 1; }
$sparkle/sign_update --account macpets --verify "$zip" "$signature" >/dev/null || { echo "signature didn't verify"; exit 1; }

version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
build=$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")
minimum=$(plutil -extract LSMinimumSystemVersion raw "$app/Contents/Info.plist")
name="MacPets-$version-$build.zip"
dmg_name="MacPets-$version-$build.dmg"
token=$(sed -n 's/^BLOB_READ_WRITE_TOKEN="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' "$site/.env.local")
[[ -n $token ]] || { echo "no BLOB_READ_WRITE_TOKEN in $site/.env.local"; exit 1; }

echo "uploading $name"
url=$(cd "$site" && vercel blob put "$zip" --rw-token "$token" --access public --pathname "releases/$name" \
        --content-type application/zip --allow-overwrite true 2>&1 | grep -oE 'https://[^ ]+\.zip' | tail -1)
[[ -n $url ]] || { echo "upload failed"; exit 1; }

echo "uploading $dmg_name"
dmg_url=$(cd "$site" && vercel blob put "$dmg" --rw-token "$token" --access public --pathname "releases/$dmg_name" \
        --content-type application/x-apple-diskimage --allow-overwrite true 2>&1 | grep -oE 'https://[^ ]+\.dmg' | tail -1)
[[ -n $dmg_url ]] || { echo "disk image upload failed"; exit 1; }

feed=$(mktemp -d)/latest.json
cat > "$feed" <<JSON
{
  "version": "$version",
  "build": "$build",
  "url": "$url",
  "bytes": $(stat -f %z "$zip"),
  "sha256": "$(shasum -a 256 "$zip" | cut -d' ' -f1)",
  "dmg": "$dmg_url",
  "dmgBytes": $(stat -f %z "$dmg"),
  "dmgSha256": "$(shasum -a 256 "$dmg" | cut -d' ' -f1)",
  "edSignature": "$signature",
  "date": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "minimumSystem": "$minimum"
}
JSON
feed_url=$(cd "$site" && vercel blob put "$feed" --rw-token "$token" --access public --pathname releases/latest.json \
        --content-type application/json --allow-overwrite true --cache-control-max-age 60 2>&1 \
        | grep -oE 'https://[^ ]+latest\.json' | tail -1)
[[ -n $feed_url ]] || { echo "latest.json upload failed"; exit 1; }

echo "published $version ($build): $dmg_url"
echo "update zip: $url"
echo "feed: $feed_url"
