# Handoff

State of Mac Pets as of 2026-10-06, updated 2026-10-20 (getting ready for a
free 1.0), for the next session picking it up. Read this, then `README.md`,
`docs/LAUNCH_PLAN.md` ("1.0, free") and `docs/BACKEND_PLAN.md` (the backend
contract and every decision behind it).

## What it is

A desktop pet that lives under the MacBook notch. You pet it by covering the
notch (the ambient light sensor is there) or by stroking it with the pointer.
Import a photo and Vision cuts your own pet out of it. It is becoming an
online game: accounts, pet XP and levels (phase 1), friends and leaderboards
(phase 2, built and tested locally), then a paid coin store (phase 3).

- Repo: `/Users/connortan/Documents/GitHub/macpets`, private, `ConnorXTan/macpets`.
  Was called notchpet until 2026-10-05; `LegacyData` moves old settings and pets.
- Swift package, macOS 14+: `CLightSensor` (C engine), `PetKit`
  (`MacPets/Kit`, testable), `MacPets` (`MacPets/App`, the app shell).
- Backend: Supabase. Local stack in Docker for development; cloud project
  `qcbjqsiiyuqjceswbbhw` in org "Mac Pets" (us-east-2, Free plan), **deployed
  2026-10-06**: all 12 migrations, `delete-account`, the auth config
  (`config push`), DB SSL enforced. Sign-in email goes through Gmail SMTP as
  connorxtan@gmail.com (sender "Mac Pets", 30 emails/hour), set through the
  Management API, so it isn't in `config.toml` and `config push` leaves it
  alone. Publishable key: `sb_publishable_pyNHWaomB4yDvF1rWTdq-w_Tx8D6J5o`.
- `main` is pushed and is **version 0.13** (published 2026-10-19). Every
  migration through `20261014120000_afk_tenth` (AFK XP at a tenth) is on the
  local stack and the cloud; 0.13 needed no server change.
- 0.13 is branch `1.0-prep` merged (`9076037`, version `ddab7ea`): end-to-end
  tests green again, the sensor rests while the lid is shut, Settings →
  Account → Help (device report, sensor test), and the How to Pet guide
  after a first sign-in. Testers can use the Help card now; see
  `docs/DEVICE_TESTING.md`.
- Since 0.13, on `main` and not released: the Move to Applications prompt,
  and update checks every 6 hours instead of every 5 minutes.

## Running it

```bash
cd /Users/connortan/Documents/GitHub/macpets
export PATH="$PATH:$HOME/.docker/bin" DOCKER_HOST="unix://$HOME/.docker/run/docker.sock"  # non-login shells
supabase start                     # local stack (Docker Desktop must be running)
make app && pkill -x MacPets; open build/MacPets.app
swift test                         # 259 tests (4 skip: 3 end-to-end ones without the flag below, and the sensor test grader)
MACPETS_INTEGRATION=1 swift test --filter CloudIntegrationTests   # end to end vs local stack (3 tests)
supabase test db && supabase db lint                              # 459 pgTAP checks
MACPETS_RENDER_DEMO=/tmp/demo .build/debug/MacPets                # offscreen stills: every Settings tab (Friends with made-up friends), friends-full, the menu panel, xp bursts, the How to Pet guide in each state
scripts/sensor-test.sh <file.lstrace>                             # grade a tester's sensor test, step by step
make check                         # everything CI runs, on copies under .build/check; the pre-push hook runs it
```

The Supabase CLI isn't on PATH on this Mac: it lives in the npx cache
(`~/.npm/_npx/*/node_modules/.bin/supabase`), or run `npx supabase …`.

Local URLs: API http://127.0.0.1:54321, Studio :54323, Mailpit :54324 (sign-in
codes land here; no real email is sent locally).

## Working agreements with the owner

- **Commit after every logical unit.** Messages are one lowercase line,
  4–7 words, no prefix, no period ("live xp, reports when petting stops").
  Commit only; push only when asked.
- **`git push` runs `make check` first** (`.githooks/pre-push`, on since
  2026-10-19 with `git config core.hooksPath .githooks`): the same jobs as
  CI, on the commit being pushed, in copies under `.build/check`. A failure
  stops the push; fix it rather than `--no-verify`.
- **After every change, rebuild and relaunch the app** (`make app && pkill -x
  MacPets; open build/MacPets.app`). The owner runs the bundled app and wants
  to see changes live.
- **Never `supabase db reset` locally.** The local DB holds the owner's real
  test account (`testingaccount`, connorxtan@gmail.com, pet Louie with XP).
  Apply new migrations with `supabase migration up`; for config changes,
  `supabase stop` then `supabase start` (keeps data).
- Keep the Obsidian note current: `~/Documents/Obsidian Vault/Projects/macpets/macpets.md`
  (the `obsidian-brain` skill describes how).

## Owner decisions (don't relitigate)

- Sign-in required (email + 6-digit code; no passwords, ever). Offline with a
  saved session the pet runs and can be petted but earns no XP.
- Pay to win: boosts and pet slots will multiply XP, and boosted XP ranks.
- Friends see each other's pets (picture, name, level, XP).
- **Leaderboard ranks weekly XP** (`xp_weekly`), global and friends; a
  second board ranks each player's top pet (all-time XP).
- **Strangers see a username and a number**: on global boards, no pet
  pictures, no user ids. Friends see each other's pets and pictures.
  **Exception (2026-10-07): the website's top pets board leads with the
  pet's name**, the username under it (`public_board` returns `pet_name`;
  names the username rules find rude or holding a phone number come back
  null, but reserved words like Mochi are fine). Privacy policy updated.
- **Friends live in one Settings tab** (Pet | Petting | Friends | Account),
  not a separate window, and nothing about them in the menu panel for now.
- **Pets are cats or dogs.** An imported photo must have one Vision
  recognises (`PetCutout.make` throws `notACatOrDog`, checked before the
  cut-out); otherwise an alert asks for another photo. No confidence floor
  of our own (Louie's cut-out reads as a cat at only 0.59). Pets imported
  before this (species unknown) stay.
- **Don't talk about the notch** (2026-10-07): people drag the pet away from
  it. UI and site say "on your Mac" / "the light sensor"; the reset button is
  "Recenter"; the petting toggle is "Cover the sensor". (Code names like
  `NotchWindow` stay.)
- **Tester accounts** (2026-10-07): `profiles.is_tester` keeps an account off
  the global boards (the app's "Everyone" and the website's board); friends
  still see it, and it sees its own row unranked. Set it by SQL:
  `update public.profiles set is_tester = true where username = '…'`.
  Flagged locally: `testingaccount`, `testfriend`. In the cloud nobody is
  flagged; `connortan` (renamed from `connortesting` 2026-10-07) is the
  owner's real account and stays ranked.
- **The pet on screen** (2026-10-07): `profiles.active_pet_id`, set by the
  app through `set_active_pet` (PetSync tells it after each sync and on every
  switch; nil means Mochi). The friends board returns each row's current pet
  (`avatar_kind/species/path/version`, friends and you only) and the app
  shows it beside the name. The app has no "Everyone" board any more; the
  global board is the website's.
- **Friends' pictures are kept on disk** (2026-10-07) in
  `~/Library/Caches/<bundle id>/FriendPictures/<account>/<friend>/`, by the
  version `friend_pets` gives (`FriendPictureCache`), so the same picture
  isn't downloaded every day (egress is the free plan's first limit). A
  friend's folder goes when they stop being a friend (on the next list
  refresh), the account's on sign-out; only pictures that passed
  `FriendPicture` are kept, and they're read back through it.
- **Updates (Sparkle 2.10)** (2026-10-07): `MacPets/App/Updates.swift`. Only
  `make release` builds update: it sets `SUFeedURL` to
  https://macpets-site.vercel.app/appcast.xml (dev and cloud builds have no
  feed, so they never replace themselves). The site builds the appcast from
  `releases/latest.json` plus the changelog entry; `make publish` signs the
  zip with the EdDSA key in the login Keychain (account `macpets`; public
  half is `SUPublicEDKey` in Info.plist) and refuses if the two don't match.
  **Back the key up**: `.build/artifacts/sparkle/Sparkle/bin/generate_keys
  --account macpets -x <file>`, keep the file somewhere safe (a password
  manager), then delete it. Lose it and installed copies can't be updated.
  `tools/sign-app.sh` signs Sparkle's helpers before the app (no --deep).
  Besides Sparkle's daily check, a quiet probe reads the appcast at launch,
  on wake and every 6 hours (`Updates.watchInterval`; 5 minutes from 0.7 to
  0.13, cut 2026-10-20: every running copy asks the site, about 3,600
  requests per Mac a month at 5 minutes, and Vercel's free plan stops at a
  million requests a month for the whole site). Keychain signing (codesign, sign_update) fails with -25320 while the Mac
  sleeps (dark wake).
- **Username rules** (2026-10-07, like Roblox's): format, word list,
  reports and review are in `20261008130000_username_rules.sql` (see
  BACKEND_PLAN). To review: `scripts/usernames.sh reports`, then `remove
  <name>` or `keep <name>`; grow the list with `block <word> [exact]` and fix
  a false positive with `allow <word>`; `check` scans every current name.
  Add `--local` for the local stack. In the app: right-click a name on a
  board, a friend or a request → Report Username….
- **A new account starts with Mochi only.** Pets on a Mac belong to the
  account(s) that made them (`Pet.owners` in pet.json, `PetStore.owner`);
  another account signing in there doesn't see or upload them. Pets from
  before this were claimed by the first account to sign in (Louie →
  `connortan` on the cloud; `testingaccount` adopts him locally because
  its server already has him).
- **No daily XP cap.** Taping the sensor and AFK petting are fine.
- **Five-minute pets:** full XP for 5 minutes of continuous petting, then
  a tenth until the hand lifts for 3 s; the next petting starts a fresh 5
  minutes (it was half until 2026-10-14, the owner's call).
- XP is refused only for pointer petting that moves like a program
  (`StrokeCheck`) and while nobody can be at the Mac: screen locked, display
  asleep, screensaver (`Presence`).
- **Petting by hand is 20% of the room's light** (`RoomThreshold`: under
  20% of the room is a hand, over 30% it has gone, three readings either way;
  no sensitivity setting). Under 10 lux of room light it can't feel a hand,
  so the dark counts as one (2026-10-10, owner: "turn it into afking rather
  than completely turning off"; it used to stop with "Too dark"): after 10 s
  of dark the pet is petted, AFK after five minutes like tape, until the room
  is over 15 lux. The owner tried a flat lux line first and went back.
  **After five minutes covered, AFK or a darker room** (2026-10-07): under
  10% of the room is still a hand (AFK, keeps petting at 1/10 XP; a cupped
  hand measured 3%); between 10% and 30% for 10 s is the room grown darker
  under a pet that was never a hand, so the room is learned again and the
  pet let go, unless it's learned under 10 lux: then it stays petted, AFK.
  Fixes pets stuck on as a room dims at dusk.
  **When the Mac or its display wakes, the room is learned again**
  (`Presence.onWake` → `LightSensor.recalibrate()`): the light may have
  changed while the lid was shut, and a darker room would read as a hand.
- **The server's pet list is what an account has** (2026-10-08): this Mac's
  folders are a copy. A pet missing here (new Mac, files deleted by hand or
  by a cleaner app like AppCleaner) is restored from the server's picture on
  the next sync. Only pets imported in the app upload (`PetSync.added`
  queues the `create`); a folder dropped into the library by hand is never
  uploaded or shown (`PetStore.synced`), so it can't skip the cat-or-dog
  check. Editing files locally only changes that Mac's screen. Someone
  calling the API directly can still upload any PNG for their own pets; the
  next layer would be reporting pictures.
- Display name "Mac Pets", code `MacPets`, ids `macpets`, bundle id
  `com.connortan.macpets`. (Apple's trademark rules frown on "Mac" in product
  names; the owner was told and kept it.)

## What's built

- **App:** pet under the notch; live XP with pastel "+1" bursts all around the
  pet (`XPBursts`); menu bar **panel** (`.menuBarExtraStyle(.window)`, not a
  native menu, which lost hover because the sensor republishes many times a
  second); Settings with three tabs: Pet (pets with levels + on screen),
  Petting (cover the notch, pointer, hand on screen, purr), Account.
- **Cloud client** (`MacPets/Kit/Cloud`): `Account` (sign-in state machine),
  `PetSync` (pets and pictures to the server, row before picture),
  `XPReporter` (reports when petting stops, at least 10 s apart, and every
  60 s during long petting; guesses XP live by the server's rules),
  `SupabaseBackend` behind the `CloudBackend` protocol (tests use `MockBackend`).
- **Backend** (`supabase/`): 10 migrations, Edge Function `delete-account`,
  email templates, pgTAP tests. Server owns XP: `report_petting` clamps every
  report to real time with a streak budget, refuses reports under 5 s apart
  (`too_soon`), pays full XP for 5 minutes of petting at a time and a tenth after
  that until the hand lifts for 3 s (AFK detection), carries fractions. Password
  sign-ins blocked by a Custom Access Token hook; profile made on email
  confirmation; 50 photo pets max; pictures only for real pets; default
  privileges closed (new functions anywhere get no PUBLIC execute: grant
  explicitly).
- **Phase 2, friends and leaderboards** (`BACKEND_PLAN.md`, "Phase 2
  contract"): migration `20261007120000_phase2_friends.sql` (tables
  `friendships`, `blocks`; functions `send_friend_request`,
  `respond_friend_request`, `remove_friend`, `block_user`, `unblock_user`,
  `friends`, `friend_pets`, `leaderboard`; a `private` schema for helpers the
  API can't reach; a storage policy letting friends read each other's photo
  pets' pictures). Declines and blocks are silent: a declined or blocked
  request still looks "waiting" to the sender. Limits: 200 friends, 50
  waiting requests sent. Client: `Friends` model (`MacPets/Kit/Cloud`),
  `FriendPicture` (a friend's picture is shown only if it is a real PNG,
  checked by hand before ImageIO), and `FriendsView.swift` (board, add by
  username, requests, friends with their pets, blocked). The Friends pill
  counts waiting requests; the retry heartbeat (2 min) refreshes them.
- **Getting ready for 1.0** (2026-10-19, released as 0.13):
  - The light sensor rests while the lid is shut with the Mac awake on
    another display (`Presence.lidClosed` from the power manager's
    `AppleClamshellState`, checked on screen changes and wake;
    `LightSensor.stopForClosedLid()`, status `.lidClosed`, "Lid closed"). It
    used to read the dark under the lid as a hand and pet (and earn XP) all
    day in clamshell mode.
  - **Settings → Account → Help**: "Device report" copies the Mac, macOS,
    screens (notch height, built-in), lid, sensor status and lux, ways to pet
    and username (`DeviceReport`, gathered in `DeviceReport+Mac.swift`).
    "Sensor test" is a minute of prompts (`SensorTest.steps`) while every
    reading is recorded (`SensorRecorder`, the `tests/traces` format, via
    `LightSensor.startRecording`), graded through `RoomThreshold`
    (`SensorTest.grade`: per step petted share, hand share, lean share,
    updates a second), then saved where the tester picks
    (`SensorTestRun`, kept by `PetModel` so closing Settings doesn't lose it).
  - **How to Pet** (`PettingGuide.swift`): after a sign-in by hand (not a
    restored session), once per Mac (`Preferences.pettingGuideShownKey`): the
    live pet, `ShadeMeter`, "That's it!" once the pet is petted; offers
    pointer petting where the sensor can't help.
- **Move to Applications** (2026-10-20, not released yet): an app opened from
  the disk image or Downloads can't update (the disk image is read-only, and
  macOS runs a download from a read-only translocated copy), so at launch,
  before anything else, the app offers to move itself (`MoveToApplications`,
  "Don't ask again" in `moveToApplications.dontAsk`). `AppMove` finds the real
  location (Security's `SecTranslocate…` calls, looked up with `dlsym`),
  copies into /Applications (else ~/Applications), trashing an older copy
  after quitting it if it's running, clears the quarantine flag on the copy
  (as Finder does, or the copy is translocated too), trashes the download or
  ejects the disk image, and reopens the copy. Only builds with a feed ask.
  Tested 2026-10-20 from a real disk image and a Downloads-style folder with
  `MACPETS_APPLICATIONS`, and the translocation lookup against a translocated
  copy of the notarized 0.13.
- A security review and a cheating review were run and their findings fixed;
  reports were in the previous session's scratchpad (gone). Summary is in the
  git log around `bb33ecb`.

## Next up (in the owner's likely order)

**2026-10-19: the owner is launching 1.0 free, with the store as a later
update.** The 1.0 checklist is in `docs/LAUNCH_PLAN.md` ("1.0, free"); it
supersedes the order below where they differ (the coin store moves after 1.0).

Done since this list was written: the website (macpets-site), Developer ID
signing and notarization, Sparkle updates (a new-version watch since 0.7,
every 6 hours since 2026-10-20), the disk image download (0.6), restoring
pets from the server (0.8).

1. **A real sign-in email sender** before sharing widely: a domain plus
   Resend instead of the owner's Gmail (30 emails an hour, and it shows his
   address). The owner buys the domain.
2. **Security/cheating review of phase 2** (friends, boards, storage), as
   phase 1 had. 2026-10-08 turned up two server-side bugs (hosted Storage's
   operation label, hand-added pet folders uploading).
3. **Phase 3: coin store** (treats, pet slots, multi-pet layout), merchant of
   record (Paddle / Lemon Squeezy; check they allow in-app currency), legal
   pages, Supabase Pro right before taking money.
4. Smaller: an uninstall section on the support page, reporting
   friends' pet pictures, a fixture from the 2026-10-07 dusk trace.

## The website

`/Users/connortan/Documents/GitHub/macpets-site` (private repo
`ConnorXTan/macpets-site`, Next.js 16 on Vercel, live at
https://macpets-site.vercel.app; a push to `main` deploys). Shipping a new
version of the app: bump `CFBundleShortVersionString`/`CFBundleVersion` in
`MacPets/Info.plist`, `make release` (notarizes the app, then builds the
disk image from `tools/dmg` and notarizes that too), `make publish` (uploads
the disk image and the zip to the site's Blob store and replaces
`releases/latest.json`, which the download button reads within a minute;
the button gets the disk image, Sparkle's appcast the zip), and add an entry to
`src/content/changelog.ts` in the site. Vercel env: `SUPABASE_URL`,
`SUPABASE_SECRET_KEY` (the `macpets_site` secret key, used only for
`public_board`), `RELEASE_FEED_URL`, `BLOB_READ_WRITE_TOKEN`. The legal pages
are drafts the owner should review (no governing-law clause yet; the contact
is connorxtan@gmail.com). See `docs/LAUNCH_PLAN.md` for what's next.

## Owner to-dos (waiting on them)

- Before sharing widely: a dedicated sender (a domain + Resend) instead of
  the owner's personal Gmail. Swap it in the dashboard's SMTP form; nothing
  else changes.
- Turn on the macOS firewall: Docker Desktop publishes the local stack on all
  interfaces (it ignores the daemon `ip` setting), so Mailpit and Studio are
  reachable on the Wi-Fi.
- Buy a domain, set up Resend (real sign-in email). (The Apple Developer
  Program is done: releases are Developer ID signed and notarized since 0.1.)
- Back up the Sparkle EdDSA key (see "Updates" above) if not done yet;
  nothing records that it was.

## Gotchas

- **Never `make ci` in the repo**: it starts with `make clean`, which
  deletes `build/` (the running app, `build/release` with the notarized
  build, `build/cloud`). `make check` runs it on a copy.
- **CI's Xcode is older than this Mac's** (Xcode 27.1 here, Swift 6.4; the
  runner is `macos-26-arm64`): an inferred one-line closure passed here and
  failed CI as "unable to type-check this expression in reasonable time"
  (fixed `2acfdc0`; it takes ~500 ms here). `make check` fails on any
  expression over 200 ms; give those explicit types.
- **Node 16 is the shell default here (nvm), but the Vercel CLI and the
  site's lint and build need Node 24**: `make publish` and `npx eslint` /
  `next build` in macpets-site fail under 16 (`publish.sh` now says so).
  `nvm use 24`, or put `~/.nvm/versions/node/v24.15.0/bin` first on PATH.
- **The local edge runtime can stop on its own** while the rest of the stack
  keeps running (`supabase_edge_runtime_macpets` exited with SIGTERM around
  2026-10-12). Every Edge Function call then answers 503, so deleting an
  account fails; the end-to-end tests now say so up front. Fix:
  `docker start supabase_edge_runtime_macpets`.
- End-to-end test usernames are random letters from `hjqrvz` only
  (`CloudIntegrationTests.tag()`): hex tags tripped the username rules now
  and then (`fa9…` reads as fag after digits become letters, `a55` as ass,
  seven digits as a phone number). 200,000 such names checked clean against
  the rules on 2026-10-19.
- UI scripting the app (`osascript` / System Events) finds processes by
  name: with the bundled app and a debug build both running, "MacPets"
  means whichever came first. Quit one.
- **Hosted Storage labels a signed-in download `object.get_authenticated_info`**;
  the local stack says `storage.object.get_authenticated`. A storage policy
  that checks the operation must accept both (`allow_any_operation`), or it
  works locally and refuses everyone in the cloud (friends' pictures did,
  until `20261008170000_friend_pictures_hosted.sql`).
- Testing storage policies against the cloud: the CDN caches an allowed
  download per token (`cf-cache-status: HIT`) and Storage remembers an
  allowed decision for a few seconds. Add `?v=<random>` to every request
  and wait between policy changes, or results lie.
- `auth/v1/admin/generate_link` creates the account if the email has none.
  `connortan` in the cloud is not connorxtan@gmail.com; look the email up first.
- Switching between `build/cloud` (Apple Development) and the website build
  (Developer ID) makes macOS ask for the login password: the Keychain session
  item belongs to the other signature. "Always Allow" once per switch.
- **The download is a disk image** (since 0.6): `tools/dmg/settings.py`
  (dmgbuild) over `background.png`, rendered from `background.html` by
  `render.cjs`; icon positions are in both. dmgbuild must be 1.6.7+ (Python
  3.10+, so not `/usr/bin/python3`): older ones write a background bookmark
  Finder on macOS 26.2+ can't follow, and the window shows blank.
- `main.swift` calls `MacPetsApp.main()`; never add `@main`.
- **The pet is drawn only as often as it needs** (`DrawRate`, 2026-10-09):
  60 fps for petting, the afterglow, hearts, "+1"s and hops (seen 0.25 s
  ahead); 24 for breathing; 12 asleep; none when still, covered, hidden or
  the screen is locked. Its body (picture, shadow, gloom tint) is rendered
  once (`PetBody`) and drawn as an image each frame. 0.8 drew everything at
  60 fps with a blur per frame: ~17% CPU idle, up to 200%; now ~6% idle.
  Anything new that moves fast must count in `DrawRate.of`.
- **Never draw text or SF Symbols in the pet's `Canvas` at a scale or angle
  that changes per frame** (growing hearts, wobbling "+1"s, a rotating emoji).
  Core Graphics rasterises and caches every glyph size it sees, forever: it
  leaked ~40 MB a minute while petted. Draw them as pictures from `Sprites`.
- `PetStore` is `@MainActor`; don't use `PetStore()` as a default argument.
- SourceKit shows "No such module XCTest/PetKit/Supabase" in this package; the
  build is fine. Trust `swift build`.
- zsh doesn't word-split `$VAR` into filenames; list files explicitly.
- `make app` signs with "Apple Development: CONNOR XIAOYAN TAN" (stable
  Keychain identity across rebuilds) and points the app at the local stack;
  change the server with `make -B app SUPABASE_URL=… SUPABASE_KEY=…`.
- The Supabase CLI can't rename projects or orgs; the management API renames
  projects, orgs only in the dashboard.
- The local default keys (`sb_publishable_ACJ…`, `sb_secret_N7UND…`) are the
  standard ones every local stack shares; not secrets.
- The local stack has a fake friend for testing: `testfriend`
  (testfriend@macpets.test, a dog "Pudding"), made through the Auth admin API
  and SQL. It never signs in.
- On the free plan, `config push` can't change email templates until custom
  SMTP is set (HTTP 400), and the push is all-or-nothing for auth.
- Background agents worked in git worktrees under the session scratchpad and
  were merged with `--no-ff`; the stack's mounts follow wherever
  `supabase start` last ran, so restart it from main after merging.
- To test a migration without applying it (the local DB holds the owner's
  account), run each pgTAP file in one psql session as `begin; \i
  <migration>; \i <test file>`: the test's own `rollback` undoes the
  migration too. Then `supabase migration up` once it's right.
- `SupabaseBackend` uses its own `URLSession` with **no URL cache**. Storage
  answers pictures with an hour's max-age, and the shared cache replayed a
  friend's picture after the friendship ended (the end-to-end test caught
  it). Keep it that way.
- Helpers that RLS or storage policies call but clients mustn't go in the
  `private` schema (not exposed by the API), with `usage` and `execute`
  granted only as far as the policy needs.
- The offscreen renderer draws a thin line at the left end of text fields;
  the real app doesn't. Check UI in the running app before "fixing" it.
- **Trying the Move to Applications prompt**: only builds with `SUFeedURL`
  ask, so add one to a copy (`plutil -replace SUFeedURL …`, then
  `tools/sign-app.sh` again) and open it from a disk image or folder with
  `open --env MACPETS_APPLICATIONS=<dir> …`. The variable rides along through
  the relaunch (`open` hands the environment on), so the reopened copy
  doesn't ask again. The prompt comes to the front over whatever the owner is
  doing; script the click. A move trashes the replaced copy and the download
  into the real Trash.
- Making a translocated copy on purpose (`SecTranslocateCreateSecureDirectoryForURL`)
  fails with "Operation not permitted"; open a quarantined copy of a
  notarized build instead (`xattr -w com.apple.quarantine "0081;…;Safari;"`)
  and macOS translocates it.
