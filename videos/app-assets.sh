#!/bin/sh
# Renders the app's own pictures offscreen (MACPETS_RENDER_DEMO) and copies
# them into both HyperFrames projects as assets/app-*: the pet animations as
# transparent VP9 WebM, the stills as PNG, and one recorded purr. Run from
# anywhere; needs swift and ffmpeg.
set -e
cd "$(dirname "$0")/.."
swift build
rm -rf videos/app-renders
mkdir -p videos/app-renders/video
MACPETS_RENDER_DEMO="$PWD/videos/app-renders" MACPETS_DEMO_SCALE=4 .build/debug/MacPets

R=videos/app-renders
for c in idle petted happy sleepy gloomy mine; do
    if [ "$c" = mine ]; then n=louie-petted; else n="mochi-$c"; fi
    ffmpeg -loglevel error -y -framerate 60 -i "$R/frames/$c/frame-%05d.png" \
        -c:v libvpx-vp9 -pix_fmt yuva420p -b:v 0 -crf 32 -row-mt 1 -auto-alt-ref 0 \
        "$R/video/$n.webm"
done

for p in macpets-promo macpets-promo-vertical; do
    A="videos/$p/assets"
    mkdir -p "$A"
    for c in petted idle happy sleepy gloomy; do cp "$R/video/mochi-$c.webm" "$A/app-mochi-$c.webm"; done
    cp "$R/video/louie-petted.webm" "$A/app-louie-petted.webm"
    cp "$R/stills/mochi.png" "$A/app-mochi.png"
    cp "$R/stills/hand-standard.png" "$A/app-hand.png"
    cp "$R/stills/guide-covering.png" "$A/app-guide-covering.png"
    cp "$R/stills/guide-petted.png" "$A/app-guide-petted.png"
    for s in ready half past; do cp "$R/stills/shade-$s.png" "$A/app-sensor-meter-$s.png"; done
    cp "$R/stills/xp-bursts.png" "$A/app-xp-bursts.png"
    cp "$R/stills/settings-pet.png" "$A/app-settings-pet.png"
    cp "$R/stills/settings-friends.png" "$A/app-settings-friends.png"
    cp "$R/stills/mine-cutout.png" "$A/app-louie-cutout.png"
    cp MacPets/Resources/Sounds/purr-mysid.m4a "$A/app-purr.m4a"
done
