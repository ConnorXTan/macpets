# Handoff

State of Mac Pets as of 2026-10-06, for the next session picking it up.
Read this, then `README.md` and `docs/BACKEND_PLAN.md` (the backend
contract and every decision behind it).

## What it is

A desktop pet that lives under the MacBook notch. You pet it by covering the
notch (the ambient light sensor is there) or by stroking it with the pointer.
Import a photo and Vision cuts your own pet out of it. It is becoming an
online game: accounts, pet XP and levels, then friends and a weekly XP
leaderboard (phase 2), then a paid coin store (phase 3).

- Repo: `/Users/connortan/Documents/GitHub/macpets`, private, `ConnorXTan/macpets`.
  Was called notchpet until 2026-10-05; `LegacyData` moves old settings and pets.
- Swift package, macOS 14+: `CLightSensor` (C engine), `PetKit`
  (`MacPets/Kit`, testable), `MacPets` (`MacPets/App`, the app shell).
- Backend: Supabase. Local stack in Docker for development; cloud project
  `qcbjqsiiyuqjceswbbhw` in org "Mac Pets" (us-east-2, Free plan), linked but
  **nothing deployed to it yet**.
- `main` is at `431c246`, pushed, CI green.

## Running it

```bash
cd /Users/connortan/Documents/GitHub/macpets
export PATH="$PATH:$HOME/.docker/bin" DOCKER_HOST="unix://$HOME/.docker/run/docker.sock"  # non-login shells
supabase start                     # local stack (Docker Desktop must be running)
make app && pkill -x MacPets; open build/MacPets.app
swift test                         # 165 tests
MACPETS_INTEGRATION=1 swift test --filter CloudIntegrationTests   # end to end vs local stack
supabase test db && supabase db lint                              # 274 pgTAP checks
MACPETS_RENDER_DEMO=/tmp/demo .build/debug/MacPets                # offscreen stills: every Settings tab, the menu panel, xp bursts
```

Local URLs: API http://127.0.0.1:54321, Studio :54323, Mailpit :54324 (sign-in
codes land here; no real email is sent locally).

## Working agreements with the owner

- **Commit after every logical unit.** Messages are one lowercase line,
  4–7 words, no prefix, no period ("live xp, reports when petting stops").
  Commit only; push only when asked.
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
- **Leaderboard ranks weekly XP** (`xp_weekly`), global and friends.
- **No daily XP cap.** Taping the sensor and AFK petting are fine.
- **Five-minute pets:** full XP for 5 minutes of continuous petting, then
  half until the hand lifts for 3 s; the next petting starts a fresh 5 minutes.
- XP is refused only for pointer petting that moves like a program
  (`StrokeCheck`) and while nobody can be at the Mac: screen locked, display
  asleep, screensaver (`Presence`).
- **Petting by hand is a flat line: under 15 lux** (`FlatThreshold`, release
  over 25, three readings either way). No calibration, no sensitivity. A dark
  room counts as petted all the time; that's accepted. Known risk: in a very
  bright room a leaky cover may stay over 15 lux (the bright-office test trace
  reads ~95 under a hand); raising the number is the fix if it bites.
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
  (`too_soon`), pays full XP for 5 minutes of petting at a time and half after
  that until the hand lifts for 3 s (AFK detection), carries fractions. Password
  sign-ins blocked by a Custom Access Token hook; profile made on email
  confirmation; 50 photo pets max; pictures only for real pets; default
  privileges closed (new functions anywhere get no PUBLIC execute: grant
  explicitly).
- A security review and a cheating review were run and their findings fixed;
  reports were in the previous session's scratchpad (gone). Summary is in the
  git log around `bb33ecb`.

## Next up (in the owner's likely order)

1. **Deploy phase 1 to the cloud project.** `supabase db push` (all 10
   migrations), `supabase functions deploy delete-account`, and
   `supabase config push` or the dashboard for auth settings (`db push` doesn't
   carry config.toml). Before that, the cloud-only checklist in
   `BACKEND_PLAN.md`: site_url and redirect URLs (still 127.0.0.1), Realtime
   public access off, check pg_graphql, `auto_expose_new_tables = false`, SSL
   enforcement. Then `make -B app SUPABASE_URL=https://qcbjqsiiyuqjceswbbhw.supabase.co SUPABASE_KEY=<publishable key>`.
   Until there's custom SMTP, cloud sign-in codes only reach org members, 2 per hour.
2. **Phase 2: friends + weekly XP leaderboard** (contract sketch in
   `BACKEND_PLAN.md`: friendships table, `send_friend_request`, `leaderboard`,
   friends' read access to pet pictures). Validate pictures as PNG before
   showing friends' uploads.
3. **Landing page** in a separate public repo (e.g. `notchpet-site`/`macpets-site`
   on Vercel) with a download button; the `.dmg` can live in the site repo.
   The app is about 11 MB.
4. **Phase 3: coin store** (treats, pet slots, multi-pet layout), merchant of
   record (Paddle / Lemon Squeezy; check they allow in-app currency), legal
   pages, Supabase Pro right before taking money.

## Owner to-dos (waiting on them)

- Turn on the macOS firewall: Docker Desktop publishes the local stack on all
  interfaces (it ignores the daemon `ip` setting), so Mailpit and Studio are
  reachable on the Wi-Fi.
- Buy a domain, set up Resend (real sign-in email), join the Apple Developer
  Program (Developer ID + notarization; builds are currently signed with the
  free Apple Development cert, which is fine locally only).

## Gotchas

- `main.swift` calls `MacPetsApp.main()`; never add `@main`.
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
- Background agents worked in git worktrees under the session scratchpad and
  were merged with `--no-ff`; the stack's mounts follow wherever
  `supabase start` last ran, so restart it from main after merging.
