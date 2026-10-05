# notchpet

Your pet, cut out of a photo, living under the MacBook notch. The ambient
light sensor sits in the notch beside the camera, so covering the notch with
your hand is petting it.

- **Pet it** by cupping a hand over the notch, or by stroking it with the pointer (switch that on in Settings).
- **Mood** fills while it's petted and drains slowly over the day; ignored for
  15 minutes it curls up and sleeps.
- **Your own pet**: import a photo (menu bar → Import a Photo…, or drop one on
  Settings → Pets) and Vision lifts the animal off the background. It also
  tells cats from dogs, and keeps only the animal when someone's holding it.
- **Purr** (off by default), only while a hand is on it: pick from four recorded cats in Settings. Each pet picks the purr up where the last one stopped.

## Build

```
make app      # build/NotchPet.app (release, ad-hoc signed)
make run      # build and open it
swift build   # debug binary, .build/debug/NotchPet
swift test    # PetKit unit tests
make test     # the C sensor engine's tests
```

Needs macOS 14+. Macs without an ambient light sensor can switch on pointer petting in Settings instead.

### Accounts

NotchPet needs you signed in (email and a 6-digit code). Debug builds talk to
the local Supabase stack: `supabase start` from the repo root (with Docker
Desktop running), and the codes land in the local mail viewer at
http://127.0.0.1:54324. Point a build elsewhere with `NOTCHPET_SUPABASE_URL`
and `NOTCHPET_SUPABASE_KEY`. Release builds read `SupabaseURL` and
`SupabaseKey` from `NotchPet/Info.plist`, placeholders until the cloud project
is ready. See `docs/BACKEND_PLAN.md`.

## Layout

| Path | What |
| --- | --- |
| `src/`, `include/` | the C light sensor engine (lightswitch), exposed to Swift as `CLightSensor` |
| `NotchPet/Kit` | `PetKit`: mood, animation, pet library, photo cut-out, sensor wrapper, account and sync (`Cloud/`) |
| `NotchPet/App` | the app: notch window, menu bar extra, Settings, purr |
| `NotchPet/Resources/Sounds` | the purr recordings |
| `tools/mkicon.swift` | draws the app icon |
| `docs/SIGNAL.md` | where the detector's thresholds come from |

Pets are stored in `~/Library/Application Support/NotchPet/pets`
(override with `NOTCHPET_PETS_DIR`). Release builds keep the sign-in in the
Keychain; debug builds, re-signed on every build, keep it in
`~/Library/Application Support/NotchPet/session` (override with
`NOTCHPET_SESSION_DIR`) so the Keychain doesn't ask each launch.

## Sounds

The purrs are recordings from Wikimedia Commons, trimmed and level-matched:

| In Settings | Recording | By | License |
| --- | --- | --- | --- |
| Steady | [Cat Purring.ogg](https://commons.wikimedia.org/wiki/File:Cat_Purring.ogg) | Sgerbic | CC BY-SA 3.0 |
| Gentle | [Purring cat.oga](https://commons.wikimedia.org/wiki/File:Purring_cat.oga) | Mysid | public domain |
| Cozy | [Felis silvestris catus purrs.ogg](https://commons.wikimedia.org/wiki/File:Felis_silvestris_catus_purrs.ogg) | Tobias Puderer | CC BY-SA 3.0 |
| Sleepy | [Jupey purring.wav](https://commons.wikimedia.org/wiki/File:Jupey_purring.wav) | Pangea1962 | CC BY-SA 4.0 |

The edited files in `NotchPet/Resources/Sounds` are shared under the same licenses.
