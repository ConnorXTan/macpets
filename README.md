# Mac Pets

Your pet, cut out of a photo, living under the MacBook notch. The ambient
light sensor sits in the notch beside the camera, so covering the notch with
your hand is petting it.

- **Pet it** by cupping a hand over the notch, or by stroking it with the pointer (switch that on in Settings → Petting).
- **Mood** fills while it's petted and drains slowly over the day; ignored for
  15 minutes it curls up and sleeps.
- **Your own pet**: import a photo (menu bar → Pet → Import a Photo…, or drop one on
  Settings → Pet) and Vision lifts the animal off the background. It also
  tells cats from dogs, and keeps only the animal when someone's holding it.
- **Purr** (off by default), only while a hand is on it: pick from four recorded cats in Settings → Petting. Each pet picks the purr up where the last one stopped.
- **First sign-in** on a Mac opens How to Pet: the live pet, a meter that fills as you cover the sensor, and pointer petting offered where the sensor can't help. With the lid shut on an external display the sensor rests ("Lid closed"): it's in the lid and would read the dark as a hand.
- **Help** (Settings → Account): a device report to copy (the Mac, its screens, what the sensor reads) and a one-minute guided sensor test that grades this Mac's sensor and saves a recording. For testing on other Macs: see `docs/DEVICE_TESTING.md`.
- **Move to Applications**: opened from the disk image or Downloads, where it can't update itself, the downloaded app offers to move itself into Applications and reopens from there (the disk image is ejected, the download trashed). Development builds never ask; `MACPETS_APPLICATIONS=<dir>` stands in for Applications to try it.

## Build

```
make app      # build/MacPets.app (release, ad-hoc signed)
make run      # build and open it
swift build   # debug binary, .build/debug/MacPets
swift test    # PetKit unit tests
make test     # the C sensor engine's tests
scripts/sensor-test.sh <file.lstrace>   # grade a sensor test someone saved
make check    # everything CI runs, on copies under .build/check (Linux jobs need Docker)
```

`git push` runs `make check` on what's being pushed and stops on a failure
(`git push --no-verify` skips it). Turn the hook on once per clone with
`git config core.hooksPath .githooks`. Don't run `make ci` in the repo
itself: it starts with `make clean`, which deletes `build/`.

Needs macOS 14+. Macs without an ambient light sensor can switch on pointer petting in Settings instead.

### Accounts

Mac Pets needs you signed in (email and a 6-digit code). Debug builds talk to
the local Supabase stack: `supabase start` from the repo root (with Docker
Desktop running), and the codes land in the local mail viewer at
http://127.0.0.1:54324. Point a build elsewhere with `MACPETS_SUPABASE_URL`
and `MACPETS_SUPABASE_KEY`. Release builds read `SupabaseURL` and
`SupabaseKey` from their Info.plist, which `make app` fills in: the local
stack by default, or the cloud project with
`make -B app SUPABASE_URL=… SUPABASE_KEY=…`. See `docs/BACKEND_PLAN.md`.

## Layout

| Path | What |
| --- | --- |
| `src/`, `include/` | the C light sensor engine (lightswitch), exposed to Swift as `CLightSensor` |
| `MacPets/Kit` | `PetKit`: mood, animation, pet library, photo cut-out, sensor wrapper, account and sync (`Cloud/`) |
| `MacPets/App` | the app: notch window, menu bar extra, Settings, purr |
| `MacPets/Resources/Sounds` | the purr recordings |
| `tools/mkicon.swift` | draws the app icon |
| `docs/SIGNAL.md` | where the detector's thresholds come from |
| `docs/DEVICE_TESTING.md` | trying it on other Macs: what testers do, how to read their sensor tests, results |

Pets are stored in `~/Library/Application Support/MacPets/pets`
(override with `MACPETS_PETS_DIR`). Release builds keep the sign-in in the
Keychain; debug builds, re-signed on every build, keep it in
`~/Library/Application Support/MacPets/session` (override with
`MACPETS_SESSION_DIR`) so the Keychain doesn't ask each launch.

## Sounds

The purrs are recordings from Wikimedia Commons, trimmed and level-matched:

| In Settings | Recording | By | License |
| --- | --- | --- | --- |
| Steady | [Cat Purring.ogg](https://commons.wikimedia.org/wiki/File:Cat_Purring.ogg) | Sgerbic | CC BY-SA 3.0 |
| Gentle | [Purring cat.oga](https://commons.wikimedia.org/wiki/File:Purring_cat.oga) | Mysid | public domain |
| Cozy | [Felis silvestris catus purrs.ogg](https://commons.wikimedia.org/wiki/File:Felis_silvestris_catus_purrs.ogg) | Tobias Puderer | CC BY-SA 3.0 |
| Sleepy | [Jupey purring.wav](https://commons.wikimedia.org/wiki/File:Jupey_purring.wav) | Pangea1962 | CC BY-SA 4.0 |

The edited files in `MacPets/Resources/Sounds` are shared under the same licenses.
