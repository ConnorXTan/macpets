# Backend plan

Accounts, pets with XP, friends, leaderboards and a coin store, on Supabase.
This is the contract the build agents work against; change it here first.

## Decisions

- **Sign-in required.** The app does nothing until you're signed in. With a
  saved session it keeps running offline: the pet shows and can be petted, but
  no XP is earned. Offline petting is dropped, never queued and sent later.
- **Pay to win.** Treats and pet slots multiply XP, and boosted XP is what the
  leaderboards rank.
- **Friends see each other's pets**: the cut-out picture, name, species, level
  and XP. Pictures are readable by friends only, never public.
- Login is email + 6-digit code (no magic links, no deep-link setup).
- Usernames are unique, case-insensitive, 3–20 chars of `a-z 0-9 _`.
- Coins can't be cashed out or traded between users. No random loot boxes.

## Rules that matter most

1. **The client never writes XP or coins.** Row-level security makes those
   columns read-only to clients; every change goes through a `security definer`
   function or an Edge Function.
2. **The server owns the clock.** XP is computed from server time, not from
   numbers the app sends.
3. **Coins are a ledger.** Every grant, spend and refund is a row; a balance
   is the sum. Payment rows carry the provider's event ID under a unique index,
   so a retried webhook can't credit twice.

## XP

Every 60 s the app calls `report_petting(pet_ids uuid[], seconds int)`:

- `seconds` is clamped to the server time since that user's last report (max 60).
- A daily cap applies to *base* petting seconds; multipliers apply after the
  cap, so paying keeps paying off once you hit it.
- Continuous petting has diminishing returns after a stretch (the pet gets
  content), which blunts taped-over sensors and mouse jigglers.
- Only pets in an active slot earn. One hand pets every pet on screen.
- XP gained = base × treat multiplier, written to the pet and to `xp_weekly`
  in the same transaction.

Cheating can't be stopped on a desktop client, only bounded: the worst a
modified app can do is hit the cap every day.

## Tables

| Table | Holds |
| --- | --- |
| `profiles` | `id` (= `auth.users.id`), `username` (citext, unique), `pet_slots` (default 1), `created_at` |
| `pets` | `id`, `owner_id`, `name`, `species`, `image_path`, `xp`, `active`, `created_at` |
| `friendships` | `requester`, `addressee`, `status` (pending / accepted / blocked) |
| `coin_ledger` | `id`, `user_id`, `delta`, `reason`, `ref` (unique payment event ID), `created_at` |
| `store_items` | `id`, `kind` (treat / slot / effect), `price_coins`, `effect` jsonb |
| `active_effects` | `user_id`, `pet_id`, `item_id`, `multiplier`, `expires_at` |
| `petting_reports` | `user_id`, `reported_at`, `seconds`, `xp` (audit trail + clamp state) |
| `xp_weekly` | `user_id`, `week_start`, `xp` (leaderboard rollup) |

Level is derived from XP in one SQL function so the app and server agree.

Pet pictures go in a Storage bucket `pets/<owner_id>/<pet_id>.png`; policies
allow the owner and accepted friends to read, only the owner to write.

## Server functions

- `report_petting(pet_ids, seconds)` → XP gained per pet
- `claim_username(name)`
- `send_friend_request(username)`, `respond_friend_request(id, accept)`, `remove_friend(id)`, `block_user(id)`
- `leaderboard(scope: global|friends, kind: weekly_xp|top_pet_level, limit)`
- `buy_item(item_id, pet_id)` → spends coins, adds the effect or slot
- `delete_account()`

Edge Functions: `create-checkout` (opens the payment page for a coin pack,
user ID in metadata) and `payments-webhook` (verifies the signature, writes the
ledger row; refunds and chargebacks write a negative row).

## Phases

Each phase ships on its own.

1. **Accounts**: sign-in gate, username, pets and pictures synced to the
   account, existing local pets uploaded on first sign-in, server XP and levels.
2. **Friends + leaderboards**: requests by username, friends' pets view,
   global and friends boards (weekly XP, top pet level).
3. **Store**: coin packs, treats, pet slots, several pets under the notch.

## Agents

The schema and function signatures above are the contract. Per phase, each in
its own worktree:

- **db**: migrations, RLS, functions, pgTAP tests (`supabase/`)
- **payments**: the two Edge Functions (phase 3)
- **client**: `MacPets/Kit/Cloud`, supabase-swift, session, XP sync, offline handling
- **ui**: sign-in, username picker, friends, leaderboard, store, multi-pet layout
- **site**: separate public repo, landing + download + legal pages

Then two reviewers: an RLS/security audit, and an attacker agent that tries to
get free XP or coins out of the local stack.

## Environments

- **Local**: `supabase start` from the repo root (needs Docker Desktop
  running). Develop and test here; nothing touches the cloud.
- **Cloud**: project `qcbjqsiiyuqjceswbbhw` in the "Mac Pets" org (renamed from "Notch Pet"), region
  us-east-2, Free plan. The repo is linked (`supabase link`), so
  `supabase db push` ships migrations there. Push only tested migrations.

## Before we start

- Docker Desktop, for `supabase start` (local stack, no cloud project needed)
- Before testers: a domain, Resend for auth email (Supabase's built-in email
  only reaches team members, 2/hour), a Supabase cloud project
- Before release: Apple Developer Program (Developer ID signing + notarization)
- Before phase 3: a merchant of record (Paddle or Lemon Squeezy) that allows
  in-app currency; terms, privacy and refund pages live on the site; smallest
  coin pack ~$4.99 so the fixed fee doesn't eat it
- Supabase Pro ($25/mo) right before taking real money, in its own org (Free
  has no backups)

## Phase 1 contract

Exact enough for the db and Swift agents to build in parallel. Error codes are
raised as the exception *message* (`raise exception 'username_taken'`) so the
client can match on them.

### Tables

- `profiles`: `id uuid pk references auth.users on delete cascade`,
  `username citext unique` (null until claimed), `pet_slots int not null default 1`,
  `created_at timestamptz not null default now()`.
- `pets`: `id uuid pk default gen_random_uuid()`,
  `owner_id uuid not null references profiles on delete cascade`,
  `kind text not null check (kind in ('default','photo'))`,
  `name text not null` (1–40 chars), `species text not null default 'unknown'`
  (`cat` / `dog` / `unknown`), `is_cutout bool not null default true`,
  `image_path text` (null for the default pet), `xp bigint not null default 0`,
  `created_at`, `updated_at`.
  - Clients may insert their own `photo` pets **with their own id** (the local
    pet folder's UUID, so local and server ids match), update `name`,
    `species`, `is_cutout`, `image_path`, and delete their own `photo` pets.
    Nothing else: `xp`, `owner_id`, `kind` are never client-writable
    (column-level grants + RLS). `owner_id` defaults to `auth.uid()` and
    `kind` to `'photo'`, so an insert sends only `id`, `name`, `species`,
    `is_cutout`, `image_path`; a retried insert that hits 23505 falls back to
    an update of those columns.
- `petting_state` (internal, no client access): `user_id pk`,
  `last_report_at`, `streak_seconds`, `day date`, `day_base_xp int`.
- `petting_reports` (internal audit): `user_id`, `reported_at`,
  `seconds_claimed`, `seconds_credited`, `base_xp`.
- `xp_weekly`: `user_id`, `week_start date` (Monday, UTC), `xp bigint`,
  pk `(user_id, week_start)`. Clients read their own rows.

A trigger on `auth.users` insert creates the profile (no username) and the
user's default pet: `kind 'default'`, name `Mochi`, species `cat`. In the app,
"no imported pet selected" (`Preferences.activePet == nil`) maps to that row.

Storage: private bucket `pets`, objects at `<owner_id>/<pet_id>.png`, PNG only,
2 MB max. Owner can read and write their own folder (phase 2 adds friends' read).

### Functions

- `level_for_xp(xp bigint) returns int`, immutable:
  `floor(sqrt(xp / 100.0)) + 1`. Level L starts at `100 × (L−1)²` XP. The Swift
  client mirrors this exactly.
- `claim_username(name text) returns profiles`: lowercases, then requires
  `^[a-z0-9_]{3,20}$` (`username_invalid`), not reserved (`username_reserved`:
  admin, support, macpets, notchpet, mochi, …), not taken (`username_taken`). Can be
  called again to rename.
- `report_petting(pet_ids uuid[], seconds int)
  returns table(pet_id uuid, xp_gained int, xp bigint, level int)`:
  - every id must be the caller's pet (`not_your_pet`) and
    `cardinality(pet_ids) <= pet_slots` (`too_many_pets`);
  - credited = `least(seconds, 60, elapsed since last report + 2)`, or
    `least(seconds, 60)` on the first report;
  - streak: if the last report was under 90 s ago, `streak += credited`, else
    `streak = credited`; content factor is 1.0 up to 600 s, 0.5 up to 1200 s,
    0.25 beyond;
  - daily cap: at most 3600 base XP per user per UTC day;
  - each listed pet gains `base × multiplier` (multiplier is 1 until phase 3),
    added to `pets.xp` and the caller's `xp_weekly` row in the same transaction.
- `delete_account() returns void`: deletes the caller's auth user (cascades)
  and their storage folder.

The numbers (1 XP per petted second, 60 s window, 10 min streak, 1 h daily cap,
level curve) are first guesses; they live in one place so they can be tuned.

### Client

- Login is email + 6-digit code (`signInWithOTP`, then `verifyOTP` type
  `.email`). The auth email templates show `{{ .Token }}`.
- The app reports every 60 s, only when there were petted seconds, with the
  ids of the pets on screen. Offline (or on error) those seconds are dropped.
- Debug builds talk to the local stack (`http://127.0.0.1:54321`). Release
  builds read `SupabaseURL` / `SupabaseKey` from Info.plist, which `make app`
  fills in: the local stack by default, the cloud project with
  `make -B app SUPABASE_URL=… SUPABASE_KEY=…`.
