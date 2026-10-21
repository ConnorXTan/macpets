---
format: 1080x1920
duration: 30s
message: "A tiny pet lives at the top of your MacBook, and you pet it by cupping your hand over the top of the screen"
arc: "Demo Loop, told as a wildlife documentary: hook → product intro (the core loop) → demo 1 (moods) → demo 2 (your own pet) → trust (friends) → CTA"
audience: "MacBook owners who love cute pets"
mode: autonomous
music: whimsical nature-documentary chamber score (MusicGen, local)
---

## Video direction

- **Look:** a picture-book field guide. The cream canvas (`cream`) is the paper; every card, label and the illustrated MacBook wear the Daisy Days atoms from `frame.md`: 3px `text-dark` outlines, hard offset shadows (no blur), generous radii, white card bodies with pastel caps (`butter`, `soft-pink`, `peach`). `coral` (the site's berry) is the single accent: the one key word per frame, the "Free" tag, the #1 row marker. Sparse hand-drawn ornaments (a daisy, a sun, a cloud) sit at the frame edges as the "habitat", never behind content.
- **Type:** display/headline ramp for species names and titles ("Felis macbookus"); body ramp for field notes; nothing in a third family. Field-guide labels are drawn on with the registry's hand-drawn blocks (`hw-box-label`, `hw-arrow`, `hw-underline`), not hand-built.
- **The pet is always the real app:** Mochi and Louie come only from the `app-*` renders (transparent WebM/PNG); never redraw, recolor, crop through, or mirror them. The illustrated MacBook is hardware drawn in the picture-book style (outlined lid, dark camera strip at top center), never a screenshot of macOS. App UI appears only as the real `app-*` images.
- **Motion grammar:** smooth long-tail settles (`power3`; `expo.out` for the one camera pull in Frame 1). Every reveal lands on its spoken cue (word times are in each Scene line); nothing front-loads. Camera static everywhere except Frame 1's single zoom-out. During holds only subtle jitter (`sine-wave-loop`, low amplitude) or the hand-drawn boil on drawn marks; the pet clips themselves provide the life.
- **Rhythm:** Frame 1 builds (the one camera move) → Frame 2 is the busiest beat (the core loop) → Frame 3 cascades → Frame 4 lands a symmetric spread and holds → Frame 5 is the calm breather (one marker move, then still) → Frame 6 is a quiet title-card hold to the last frame.
- **Never:** the word "notch"; bouncy/elastic entrances (the only overshoot is Frame 4's badge pop); lazy breathing; slow pans or pushes in a frame's back half; everything entering at once; gradients, bokeh, glow-orbs or "AI" purple; real cursors; `Math.random`; infinite loops. Both failure modes are banned: slideshow (front-load then freeze) and screensaver (many things drifting independently).
- **Caption band:** the bottom ~17% stays empty for the caption pill in every frame.
- **Canvas:** 1080×1920 for TikTok/Reels/Shorts: stack, don't squeeze; the hero sits in the upper two-thirds, labels in the band above the captions, and nothing important within ~120px of the right edge (platform buttons).

## Frame 1 — Habitat

- scene: Tight on a small orange face under a dark strip; the view pulls back to show it lives at the very top of a MacBook screen; a field-guide label pins "Felis macbookus"
- voiceover: "Here, at the very top of the screen, lives one of nature's smallest companions."
- duration: 5.547s
- transition_in: cut
- status: animated
- src: compositions/frames/01-habitat.html
- type: hook
- persuasion: Curiosity gap (the creature before the product)
- beat: curiosity + delight
- asset_candidates: assets/app-mochi-idle.webm — Mochi breathing and blinking, transparent; assets/app-mochi.png — Mochi hero portrait, transparent
- blueprint: zoom-out-workspace-reveal (Adapt)
- focal: assets/app-mochi.png
- roles: app-mochi = cutout (crisp for the close-up) · app-mochi-idle = cutout (takes over, same position, once the pull nears scale 1 so Mochi blinks)
- registry: hw-box-label, hw-arrow
- sfx: birds chirping

narrativeRole: Opens on a mystery (a tiny creature in close-up) and re-scopes it to its habitat, the top of a MacBook, in the documentary's hushed voice.
keyMessage: A tiny pet lives at the top of your MacBook.

Adapt: keep the single decelerating zoom-out from a full-bleed detail to its containing whole (sub-shape A, the pull running from frame 0, then a locked frame with a post-lock payoff); change the containing whole from a design tool to an illustrated MacBook lid, and the payoff to a field-guide label drawing on.
Scene 1 (0.0–2.0s, "Here, at the very top of the screen,"): extreme close-up, full-bleed: Mochi's face fills the frame just under a dark band (the camera strip, seen enormous); the pull-back is already running underneath on the one `.world` (`viewport-change`, `expo.out`). Nothing else on screen.
Scene 2 (2.0–3.4s, "lives one of"): the continuing pull resolves the intermediate level: Mochi small, hanging at top center below the dark strip of a pale `sky` screen.
Scene 3 (3.4–4.2s, "nature's smallest"): the pull stops and LOCKS: the screen is the top of an illustrated MacBook lid filling the frame width, anchored in the upper half (outlined, offset shadow, dark camera strip at top center); a daisy ornament at one lower corner of the lid. Mochi crossfades from the PNG to the idle clip at the same position.
Scene 4 (4.2–5.55s, "companions."): on "companions", a field-guide label draws on centered below the lid, above the caption band (`hw-box-label`: white body, `butter` cap): "Felis macbookus" (display ramp), "the Mac Pet" (body ramp); a hand-drawn arrow (`hw-arrow`) draws up from the label to Mochi. Holds still (boil only).

## Frame 2 — How to pet one

- scene: The painted hand comes down over the top of the screen; the light-sensor meter fills past the paw mark; hearts and "+1" sparks pop and Mochi purrs
- voiceover: "This is the Mac Pet. To pet one, simply cup a hand over the top of the screen."
- duration: 5.824s
- transition_in: crossfade
- status: animated
- src: compositions/frames/02-petting.html
- type: product_intro
- persuasion: Show-don't-tell proof
- beat: delight + ease
- asset_candidates: assets/app-mochi-idle.webm — Mochi seated, blinking (before the hand); assets/app-mochi-petted.webm — the hand strokes Mochi, hearts and +1 XP, then a happy glow; assets/app-sensor-meter-ready.png — light sensor meter at rest; assets/app-sensor-meter-past.png — meter past the paw mark (covered)
- blueprint: device-surface-showcase (Adapt)
- focal: assets/app-mochi-petted.webm
- roles: app-mochi-idle = cutout (0–2.4s) · app-mochi-petted = cutout (the hero from 2.4s: hand, hearts, +1s) · app-sensor-meter-ready / app-sensor-meter-past = supporting (the app's real light-sensor readout, swapped by state)
- registry: hw-box-label
- sfx: none

narrativeRole: Names the product and lands the promise by doing the core loop once: hand over the light sensor beside the camera, and the pet is petted. Sound: the app's own purr (assets/app-purr.m4a, host audio) under the stroke.
keyMessage: You pet it with your hand.

Adapt: keep the stepwise-flow variant's cursorless core loop completed inside one held surface, with element-level state swaps and a static camera; change the surface to Frame 1's illustrated MacBook lid held closer, drop the title-card bookends, and let the app's own light-sensor meter be the state readout. Before 2.4s Mochi is the idle clip; at 2.4s the petted clip starts in the same spot (its first second is the same seated pose, so the swap is invisible) and its hand lands at ~3.4s on "cup a hand".
Scene 1 (0.0–1.9s, "This is the Mac Pet."): the illustrated MacBook lid's top edge fills the frame width in the upper half, Mochi large and centered under the camera strip; nothing else enters.
Scene 2 (1.9–3.3s, "To pet one, simply"): a white outlined card rises in below the lid, full width minus margins, holding the real meter image `app-sensor-meter-ready`; a small hand-drawn label (`hw-box-label`, soft) draws on beside the camera strip: "light sensor".
Scene 3 (3.3–5.0s, "cup a hand over the top of the screen."): the app's painted hand comes down onto Mochi (from the clip); as it lands the meter card swaps (`discrete-text-sequence`) to `app-sensor-meter-past`; hearts and "+1" sparks pop from the clip.
Scene 4 (5.0–5.82s): hold: the hand strokes on, hearts drift, the meter stays past the mark; still.

## Frame 3 — Moods

- scene: Three specimen cards land one by one in a field-guide spread: content (petted), gloomy (neglected), asleep (fifteen minutes alone)
- voiceover: "Neglected, its mood drains away. Leave it fifteen minutes, and it falls asleep."
- duration: 6.016s
- transition_in: push-slide LEFT
- status: animated
- src: compositions/frames/03-moods.html
- type: feature_showcase
- persuasion: Emotional stakes (it needs you)
- beat: tenderness → amusement
- asset_candidates: assets/app-mochi-happy.webm — Mochi glowing happy; assets/app-mochi-gloomy.webm — Mochi grey with rain streaks; assets/app-mochi-sleepy.webm — Mochi dozing with drifting z's
- blueprint: grid-card-assemble (Adapt)
- focal: assets/app-mochi-gloomy.webm
- roles: app-mochi-happy = cutout (card 1, "content") · app-mochi-gloomy = cutout (card 2, the focal "neglected") · app-mochi-sleepy = cutout (card 3, "asleep")
- registry: hw-arrow, hw-underline
- sfx: paper flip

narrativeRole: Shows the pet is alive: its mood fills when petted, drains when ignored, and it sleeps after fifteen minutes alone — a reason to come back and pet it.
keyMessage: It notices when you're there, and when you're not.

Adapt: keep the staggered card cascade into fixed slots, paced to the voice, then a near-static hold; change the tiles to three field-guide specimen cards (white body, pastel cap, outline, offset shadow) each housing one real mood clip, and connect them with hand-drawn arrows instead of a camera move.
Scene 1 (0.0–1.1s, "Neglected,"): three horizontal specimen cards stacked down the top 83% (clip at left, caption at right); card 1 is already seated at top (`butter` cap, "Petted: content", the happy clip), card 2 drops into the middle slot on "Neglected" (`spring-pop-entrance`, smooth settle): `soft-pink` cap, "Neglected: gloomy", the gloomy clip.
Scene 2 (1.1–2.9s, "its mood drains away."): a short hand-drawn arrow (`hw-arrow`) draws down from card 1 to card 2, note "no pets".
Scene 3 (2.9–4.6s, "Leave it fifteen minutes"): card 3 drops into the bottom slot on "Leave": `peach` cap, "15 min alone: asleep", the sleepy clip; an arrow draws from card 2 to card 3, note "15 min".
Scene 4 (4.6–6.02s, "and it falls asleep."): a hand-drawn underline (`hw-underline`, `coral`) draws under "asleep"; hold still.

## Frame 4 — Bring your own

- scene: A photo of Louie, a real tabby-and-white cat, beside the same cat lifted off the background and living on the Mac, being petted
- voiceover: "Some keepers bring their own, lifted whole from a single photo."
- duration: 4.523s
- transition_in: push-slide LEFT
- status: animated
- src: compositions/frames/04-your-own.html
- type: feature_showcase
- persuasion: Personalisation (your own cat or dog)
- beat: aww + aspiration
- asset_candidates: assets/a-photo-of-louie-a-tabby-and-white-cat-l.jpg — the photo of Louie; assets/app-louie-petted.webm — Louie cut out by the app, petted on the Mac; assets/app-louie-cutout.png — Louie lifted off the background
- blueprint: comparison-split (Adapt)
- focal: assets/app-louie-petted.webm
- roles: a-photo-of-louie = supporting (left card: the photo) · app-louie-petted = cutout (right card: Louie on the Mac, petted) · app-louie-cutout = supporting (fallback still for the right card's first frame)
- sfx: camera shutter

narrativeRole: The second demo: any cat or dog photo becomes your pet, so the pet can be yours.
keyMessage: It can be your own pet.

Adapt: keep the title slide-down, the two cards from opposite wings with mirrored book-open tilts, and the inner-edge badge pop (the one overshoot in the video); change the right card to land on its own cue ("lifted"), not 0.2s behind the left, because the voice names them a beat apart. The right card's clip starts when it lands, so the hand arrives about a second later.
Scene 1 (0.0–0.9s, "Some keepers"): the title slides down at the top: "Bring your own", "own" in `coral`.
Scene 2 (0.9–2.1s, "bring their own,"): the top card enters from the left with a book-open tilt (`split-tilt-cards`, rotated for a stack): Louie's real photo, caption "the photo".
Scene 3 (2.1–3.4s, "lifted whole"): the bottom card enters from the right with the mirrored tilt: Louie lifted off the background, the petted clip begins, caption "on your Mac". Cards stacked, equal widths, in the top 83%.
Scene 4 (3.4–4.52s, "from a single photo."): pill badges pop where the two cards meet, top then bottom: "1 photo" (`butter`), "your pet" (`coral`); hold.

## Frame 5 — The gathering

- scene: The app's real weekly friends board, held like a specimen plate as the camera drifts down the rows; "you" highlighted
- voiceover: "And each week, they gather, to see whose pet was loved the most."
- duration: 4.288s
- transition_in: crossfade
- status: animated
- src: compositions/frames/05-friends.html
- type: benefit_highlight
- persuasion: Friendly competition
- beat: belonging + playfulness
- asset_candidates: assets/app-settings-friends.png — Settings → Friends, the weekly board (maya, you, junebug), made-up friends
- blueprint: device-surface-showcase (Adapt)
- focal: assets/app-settings-friends.png
- roles: app-settings-friends = supporting (the real weekly board, cropped to the "This week" board card)
- registry: hw-box-label, hw-underline
- sfx: pencil writing

narrativeRole: Trust and pull: friends and a weekly XP board turn petting into a little game with people you know.
keyMessage: Race your friends every week.

Adapt: keep the static-tour variant (the real surface held as hero, static camera, element-level moves only, a side headline beside it); change the surface to the app's Friends board shown as a specimen plate, cropped to its "This week" board, and the screen advance to a single hand-drawn marker on the #1 row. This is the video's breather frame.
Scene 1 (0.0–1.2s, "And each week,"): the side headline "Every week" (display ramp) settles at the top; the board plate (the real `app-settings-friends` image cropped to the "This week" card, white outlined plate) slides up into the middle of the frame, full width minus margins.
Scene 2 (1.2–2.9s, "they gather, to see whose pet"): the field note "friends race for XP" writes on under the headline.
Scene 3 (2.9–4.29s, "was loved the most."): a hand-drawn ring (`hw-box-label`, `coral`) draws around the #1 row (maya, 2,410 XP) and a short `hw-underline` marks "you"; hold still.

## Frame 6 — Find one

- scene: The Mac Pets icon and name settle on cream paper with Mochi beside them; a "Free" tag; macpets-site.vercel.app; "Apple silicon MacBooks · macOS 14 or later"
- voiceover: "Mac Pets. Free, for your MacBook."
- duration: 2.901s
- transition_in: blur-crossfade
- status: animated
- src: compositions/frames/06-cta.html
- type: cta
- persuasion: Risk reversal (free)
- beat: warmth + urgency-to-act
- asset_candidates: assets/icon-icon-1024x1024.png — the Mac Pets app icon; assets/app-mochi-idle.webm — Mochi breathing and blinking
- blueprint: titlecard-reveal (Adapt)
- focal: assets/icon-icon-1024x1024.png
- roles: icon = cutout (the app icon in the lockup) · app-mochi-idle = cutout (Mochi beside the lockup)
- sfx: soft chime

narrativeRole: The ask: name, price (free), where to get it, which Macs.
keyMessage: Get it free at macpets-site.vercel.app.

Adapt: keep the calm CTA lockup with one restrained move and a still hold to the last frame; change the end-card chain to one card whose three lines reveal on their spoken cues (the frame is under 3s, so no hard cuts).
Scene 1 (0.0–0.7s, "Mac Pets."): the lockup settles centered in the upper half (`scale-swap-transition`): the app icon above "Mac Pets" in the display ramp, Mochi (idle clip) seated beside the icon.
Scene 2 (0.7–1.4s, "free,"): a `coral` pill tag "Free" lands under the wordmark.
Scene 3 (1.4–2.9s, "for your MacBook."): "macpets-site.vercel.app" reveals left to right beneath (well inside the right-edge keep-out), then "Apple silicon MacBooks · macOS 14 or later" in body type; hold still to the final frame.
