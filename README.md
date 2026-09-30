# notchpet

Your pet, cut out of a photo, living under the MacBook notch. The ambient
light sensor sits in the notch beside the camera, so covering the notch with
your hand is petting it.

- **Pet it** by cupping a hand over the notch, or by stroking it with the pointer (switch that on in Settings).
- **Mood** fills while it's petted and drains slowly over the day; ignored for
  15 minutes it curls up and sleeps.
- **Your own pet**: import a photo (menu bar → Import a Photo…, or drop one on
  Settings → Pets) and Vision lifts the animal off the background.
- **Purr** (off by default), only while a hand is on it: pick a recorded cat or the synthesized rumble in Settings.

## Build

```
make app      # build/NotchPet.app (release, ad-hoc signed)
make run      # build and open it
swift build   # debug binary, .build/debug/NotchPet
swift test    # PetKit unit tests
make test     # the C sensor engine's tests
```

Needs macOS 14+. Macs without an ambient light sensor can switch on pointer petting in Settings instead.

## Layout

| Path | What |
| --- | --- |
| `src/`, `include/` | the C light sensor engine (lightswitch), exposed to Swift as `CLightSensor` |
| `NotchPet/Kit` | `PetKit`: mood, animation, pet library, photo cut-out, sensor wrapper |
| `NotchPet/App` | the app: notch window, menu bar extra, Settings, purr |
| `NotchPet/Resources/Sounds` | the purr recordings |
| `tools/mkicon.swift` | draws the app icon |
| `docs/SIGNAL.md` | where the detector's thresholds come from |

Pets are stored in `~/Library/Application Support/NotchPet/pets`
(override with `NOTCHPET_PETS_DIR`).

## Sounds

Both purr recordings are public domain, from Wikimedia Commons, trimmed and
level-matched: "Rumbly" is
[Purring cat bertie.ogg](https://commons.wikimedia.org/wiki/File:Purring_cat_bertie.ogg)
by jim_mowatt, "Gentle" is
[Purring cat.oga](https://commons.wikimedia.org/wiki/File:Purring_cat.oga) by Mysid.
