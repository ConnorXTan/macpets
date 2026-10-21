---
workflow: product-launch-video
flow: automation
storyboard: yes
message: "A tiny pet lives at the top of your MacBook, and you pet it by cupping your hand over the top of the screen"
destination: tiktok-reels-shorts
aspect: 1080x1920
language: en
audience: "MacBook owners (a MacBook with a camera housing at the top, macOS 14+) who love cute pets"
length: 30s
angle: nature-documentary
narration: yes
---

## Intent

A promo for Mac Pets (free), told as a hushed wildlife documentary about a rare
creature that lives at the very top of a MacBook. Cute themed: cute and funny at
once. Opening hook: "Here, at the very top of the screen, lives one of nature's
smallest companions." Field-guide labels ("Felis macbookus"), a calm British
narrator, word-timed captions, slow wildlife camera moves over the app's real
pictures. The owner wants it made only with HyperFrames, as a comparison with
the Remotion video, in landscape and vertical (this project is the vertical cut; the
other cut is its own project, `../macpets-promo`).

## Assets

- capture of https://macpets-site.vercel.app — brand colors, fonts, and the Mochi and Louie pictures.
- ../app-renders/ — the app's own offscreen renders (MACPETS_RENDER_DEMO): the pet Mochi, the menu panel, Settings, How to Pet. The real product UI; never redraw it.
- ../../MacPets/Resources/Sounds/purr-*.m4a — the app's four recorded purrs (Wikimedia Commons, CC BY-SA 3.0/4.0 and public domain; credits in ../../README.md). The purr under the petting beat.

## Customizations

- Narration by a calm British voice (local Kokoro), with word-timed captions.
- Field-guide labels and slow wildlife camera moves.

## Notes

- Don't look at the current Remotion video (`../../demo/`) for inspiration.
- On-screen text says "the top of your screen" / "by the camera", never "notch" (the site doesn't say it either).
- Facts to keep true: the pet hangs just below the camera at the top of the screen; cupping a hand over it (the light sensor sits by the camera) is petting; mood fills while petted and drains over the day; left alone 15 minutes it curls up and sleeps; you can make your own pet from a photo (the animal is lifted off the background); friends and a weekly XP board; optional purr; free; MacBooks with the camera housing, macOS 14 or later.
- Close on the address: macpets-site.vercel.app.
- Sound offline: no library music (no HeyGen sign-in); narration, free sound effects, the app's purrs.
- Commit locally only; don't push or publish.
