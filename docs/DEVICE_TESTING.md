# Testing on other Macs

Mac Pets reads the ambient light sensor through a private IOKit API, and the
petting rules (`RoomThreshold`: a hand is under 20% of the room's light,
gone over 30%) were tuned on one Mac: a Mac17,2 (Apple M5) on macOS 26.6.
Before 1.0 it needs trying on other notch MacBooks, other macOS versions and
other setups. Started 2026-10-19.

## What can differ from Mac to Mac

- **Whether the sensor opens at all.** The C engine finds the sensor by
  asking every HID service for an ambient light event; another model could
  expose it differently. If it can't, the app says "No light sensor" and the
  how-to-pet guide offers pointer petting.
- **How much light a hand lets through.** Measured here: a cupped hand let
  3% of an 85 lux room through. A sensor behind thicker glass, or further
  from where a hand naturally goes, could read more.
- **How often the reading changes.** Here the sensor updates about 2 times a
  second (in whole lux at ~100 lux), though it's polled 10 times a second.
  Three readings in a row make a cover, so a slower sensor feels laggy.
- **Leaning in.** Here, leaning close dims the sensor by only 10–20%. If
  another Mac's sensor dims more, leaning could pet by mistake.
- **Screens and the lid.** Where the pet sits (under the notch, or the
  middle of the menu bar on a Mac without one) and what happens with the lid
  shut on an external display: the sensor is in the lid and reads only the
  dark, so since 2026-10-19 the app stops the sensor and says "Lid closed"
  (`Presence.lidClosed`, from the power manager's `AppleClamshellState`).

## What a tester does

Needs 0.13 or later (published 2026-10-19), which has the Help card. The
tester:

1. Downloads Mac Pets from the site, opens it, signs in. A first sign-in on
   that Mac shows the **How to Pet** window: does covering the sensor fill
   the meter and say "That's it!"?
2. Opens **Settings → Account → Help → Sensor test → Start** and follows
   the prompts for a minute: hands off, cover, let go, cover, let go, lean in
   close without covering, cover and hold, let go. Needs a lit room (over
   10 lux; the result says "Too dark" otherwise).
3. Clicks **Save…** and keeps the `.lstrace` file.
4. Clicks **Copy** next to **Device report** and pastes it into a message.
5. Sends you the report and the recording.

## What you do with it

```bash
scripts/sensor-test.sh "Mac Pets sensor test Mac14,2 2026-10-20.lstrace"
```

prints each step with how much of it the pet was petted, the same way the
app grades it (`SensorTest.grade`):

```
  ok   0–10 s    0% petted    Sit as you usually do, hands off
  ok   10–15 s   100% petted  Cover the sensor with your hand
  …
  8 of 8 steps right, room 85 lux, a hand let 3% through, leaning in went down to 82%, 2.1 updates a second
```

Reading the numbers against the rules:

| Number | Fine | Trouble |
| --- | --- | --- |
| a hand let N% through | well under 20% (3% here) | near or over 20%: covers missed; `coverShare` too strict for this sensor |
| leaning in went down to N% | well over 30% (80–90% here) | near or under 20%: leaning pets; `coverShare` too loose |
| N updates a second | 1.5 or more (about 2 here) | under 1: petting starts and stops late |
| room N lux | over 10 | under 10: retest in a lit room |

A failing step with good numbers usually means the tester was late to a
prompt; ask for another run before changing anything. Keep recordings that
show a real problem: they can become fixtures in `tests/traces` (with the
tester's OK) and a `RoomThreshold` test, like the 2026-10-07 dusk trace.

## Macs to cover

Every notch Mac is Apple silicon and a MacBook. Families, oldest first:

| Mac | Why it matters |
| --- | --- |
| MacBook Pro 14"/16", M1 Pro/Max (2021) | the first notch; oldest sensor |
| MacBook Air 13", M2 (2022) and 15" (2023) | the Air's thinner lid |
| MacBook Pro 14"/16", M2 Pro/Max (2023) | |
| MacBook Pro 14"/16", M3 family (2023) | |
| MacBook Air 13"/15", M3 (2024) | |
| MacBook Pro 14"/16", M4 family (2024) | |
| MacBook Air 13"/15", M4 (2025) | |
| MacBook Pro 14", M5 (2025) | the Mac it was tuned on |

Worth one run each, though the download page promises only notch MacBooks:
an older MacBook without a notch (has a sensor; the pet sits mid menu bar)
and a desktop Mac (no sensor: "No light sensor", pointer petting).

macOS: 14 Sonoma (the oldest the app runs on), 15 Sequoia, 26 Tahoe. A
virtual machine (UTM, or `tart` from Cirrus Labs) can check that the app
launches, signs in and draws on 14 and 15, and shows the no-sensor path
(VMs have no light sensor); it can't test petting by hand.

## Setups to check on any notch Mac

- [ ] Fresh install: How to Pet shows once after the first sign-in, not on later launches
- [ ] Lid open, no other screen: pet under the notch, petting by hand works
- [ ] Lid open plus an external display, either one as the main screen: the pet stays on the built-in screen under the notch
- [ ] Lid shut on an external display: menu and Settings say "Lid closed", no petting from the sensor, pointer petting still works; open the lid and hand petting comes back within a few seconds
- [ ] A dark room (under 10 lux): "Petted in the dark", AFK after five minutes
- [ ] Full-screen apps and other Spaces: the pet stays visible
- [ ] Lock the screen and come back: no XP while locked, the sensor learns the room again
- [ ] Activity Monitor: the app idles around 6% CPU or less
- [ ] An update from the previous version through Sparkle

## Results

| Date | Mac | macOS | Sensor test | Hand | Lean | Updates/s | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 2026-10-19 | Mac17,2, M5 | 26.6.2 | hands-off steps only (nobody covered) | – | 89% | 2.0 | pipeline check; 20 lux room. Lid shut on an external display: "Lid closed" shown (owner) |
