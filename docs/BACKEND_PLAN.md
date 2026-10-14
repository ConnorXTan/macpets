# Backend plan

Accounts, pets with XP, friends, leaderboards and a coin store, on Supabase.
This is the contract the build agents work against; change it here first.

## Decisions

- **Sign-in required.** The app does nothing until you're signed in. With a
  saved session it keeps running offline: the pet shows and can be petted, but
  no XP is earned. Offline petting is dropped, never queued and sent later.
- **Pay to win.** Treats and pet slots multiply XP, and boosted XP is what the
  leaderboards rank.
- **The leaderboard ranks weekly XP** (`xp_weekly`), globally and among friends.
- **Taping the sensor and AFK petting are allowed.** The app only refuses XP
  to pointer petting that moves like a program (a mouse jiggler:
  `StrokeCheck`) and while nobody can be at the Mac (screen locked, display
  asleep, screensaver: `Presence`).
- **Friends see each other's pets**: the cut-out picture, name, species, level
  and XP. Pictures are readable by friends only, never public.
- **Strangers see a username and a number.** On the global boards a player
  who isn't your friend shows only their username and their weekly XP (or
  their best pet's level and XP), never a pet's name or picture.
- Two boards, each global and among friends: **this week's XP** (the main
  one, resets Monday 00:00 UTC) and **top pet** (each player's best pet by
  all-time XP).
- Login is email + 6-digit code (no magic links, no deep-link setup). Never a
  password: a token hook refuses any token from a password sign-in.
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

- `seconds` is clamped so a streak never holds more than the server time
  since it started (max 60 per report).
- No daily cap: petting earns for as long as it goes on (the owner's call).
  A modified app reporting nonstop can farm all day; accepted.
- AFK detection: five minutes of petting at a time earn in full; past that,
  a tenth, until the hand lifts for 3 s. The next petting starts a fresh five
  minutes.
- Only pets in an active slot earn. One hand pets every pet on screen.
- XP gained = base × treat multiplier, written to the pet and to `xp_weekly`
  in the same transaction.

Cheating can't be stopped on a desktop client, only bounded: the server keeps
each report honest to the clock (at most real time, 60 s at a time), so the
worst a modified app can do is pet nonstop.

## Tables

| Table | Holds |
| --- | --- |
| `profiles` | `id` (= `auth.users.id`), `username` (citext, unique), `pet_slots` (default 1), `created_at` |
| `pets` | `id`, `owner_id`, `name`, `species`, `image_path`, `xp`, `active`, `created_at` |
| `friendships` | `requester`, `addressee`, `status` (pending / accepted / declined) |
| `blocks` | `blocker`, `blocked` |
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
- `send_friend_request(username)`, `respond_friend_request(requester, accept)`,
  `remove_friend(other)`, `block_user(other)`, `unblock_user(other)`,
  `friends()`, `friend_pets(friend)`
- `leaderboard(scope: global|friends, kind: weekly_xp|top_pet_level, max_rows)`
- `buy_item(item_id, pet_id)` → spends coins, adds the effect or slot

Edge Functions: `delete-account` (removes the caller's pictures through the
Storage API, then their auth user), `create-checkout` (opens the payment page for a coin pack,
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
  It doesn't ship the rest: Edge Functions go with `supabase functions
  deploy`, and the auth settings in config.toml (token hook, confirmations,
  code limits) with `supabase config push` or the dashboard.
- **Local**, after pulling config or function changes: `supabase stop` then
  `supabase start` (keeps the data) so Auth and the Edge Runtime pick them up.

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
  `name text not null` (1–40 chars; no control, zero-width or bidi
  characters, no spaces at the ends), `species text not null default 'unknown'`
  (`cat` / `dog` / `unknown`), `is_cutout bool not null default true`,
  `image_path text` (null for the default pet; else exactly
  `<owner_id>/<pet_id>.png`, lowercase), `xp bigint not null default 0`,
  `created_at`, `updated_at`. At most 50 photo pets per owner
  (`too_many_saved_pets`).
  - Clients may insert their own `photo` pets **with their own id** (the local
    pet folder's UUID, so local and server ids match), update `name`,
    `species`, `is_cutout`, `image_path`, and delete their own `photo` pets.
    Nothing else: `xp`, `owner_id`, `kind` are never client-writable
    (column-level grants + RLS). `owner_id` defaults to `auth.uid()` and
    `kind` to `'photo'`, so an insert sends only `id`, `name`, `species`,
    `is_cutout`, `image_path`; a retried insert that hits 23505 falls back to
    an update of those columns.
- `petting_state` (internal, no client access): `user_id pk`,
  `last_report_at`, `streak_seconds`, `streak_started_at`, `day date`,
  `day_base_xp int`, `xp_fraction`.
- `petting_reports` (internal audit, only reports that credited something):
  `user_id`, `reported_at`, `seconds_claimed`, `seconds_credited`, `base_xp`.
- `xp_weekly`: `user_id`, `week_start date` (Monday, UTC), `xp bigint`,
  pk `(user_id, week_start)`. Clients read their own rows.

A trigger on `auth.users` creates the profile (no username) and the user's
default pet (`kind 'default'`, name `Mochi`, species `cat`) once the email is
confirmed, i.e. the first code is typed in; asking for a code alone makes
nothing. In the app,
"no imported pet selected" (`Preferences.activePet == nil`) maps to that row.

Storage: private bucket `pets`, objects at `<owner_id>/<pet_id>.png`, PNG only,
2 MB max. Owner can read and delete in their own folder, and upload or replace
only the picture of an existing photo pet, at exactly its `image_path` (so the
app inserts the row, then uploads). Phase 2 adds friends' read.

### Functions

- `level_for_xp(xp bigint) returns int`, immutable:
  `floor(sqrt(xp / 100.0)) + 1`. Level L starts at `100 × (L−1)²` XP. The Swift
  client mirrors this exactly.
- `claim_username(name text) returns profiles`: lowercases, then requires
  Roblox's format (2026-10-07): 3 to 20 of `a-z 0-9` with at most one
  underscore, never first or last (`username_invalid`); passes
  `private.username_problem` (`username_reserved` for the team and app names,
  `username_inappropriate` for the word list, `username_private` for seven
  digits in a row); not taken (`username_taken`, case-insensitive). Can be
  called again to rename; keeping your current name skips the word list.
- `report_username(username text) returns void` (2026-10-07): flags someone's
  name for review (`user_not_found`, `cant_report_yourself`,
  `too_many_reports` past 20 a day; repeats count once). Three different
  reporters set `profiles.username_held`, which keeps the name off the
  global boards until the owner runs `private.moderate_username(name,
  'remove' | 'keep')`. 'remove' nulls the username, sets
  `profiles.username_removed` (the app asks for a new name and says why),
  and blocks that name for everyone. The word list
  (`private.username_terms`, with `private.username_allowed` for innocent
  words like grape and scunthorpe) is read with underscores dropped, numbers
  read as letters, and letters allowed to repeat. `scripts/usernames.sh`
  wraps the review.
- `report_petting(pet_ids uuid[], seconds int)
  returns table(pet_id uuid, xp_gained int, xp bigint, level int)`:
  - every id must be the caller's pet (`not_your_pet`) and
    `cardinality(pet_ids) <= pet_slots` (`too_many_pets`);
  - a report under 5 s after the last one is refused (`too_soon`) and changes
    nothing;
  - streak: a new one starts when `elapsed - least(seconds, 60) >= 3` (a hand
    lifted for 3 s), else the report adds to the current one;
  - credited = `least(seconds, 60)`, and within a streak at most
    `time since the streak started + 3 - streak seconds so far`; the very
    first report is clamped to the profile's age;
  - factor 1.0 for the first 300 streak seconds, 0.1 beyond, a report
    crossing 300 split there; fractions carry;
  - no daily cap (`day_base_xp` still counts the day's base XP);
  - each listed pet gains `base × multiplier` (multiplier is 1 until phase 3),
    added to `pets.xp` and the caller's `xp_weekly` row in the same transaction.
- Edge Function `delete-account` (POST, the user's token): removes every
  object under `pets/<uid>/` through the Storage API, then
  `auth.admin.deleteUser` (cascades). Fails with `pictures_remaining` (and
  deletes nothing) if a picture can't be removed.

The numbers (1 XP per petted second, 60 s window, 5 min at full rate,
level curve) are first guesses; they live in one place so they can be tuned.

### Client

- Login is email + 6-digit code (`signInWithOTP`, then `verifyOTP` type
  `.email`). The auth email templates show `{{ .Token }}`.
- The app reports when petting stops (at most every 10 s) and every 60 s while
  it goes on, only when there were petted seconds, with the ids of the pets on
  screen. Offline (or on error) those seconds are dropped; a `too_soon`
  refusal sends them with the next report.
- Debug builds talk to the local stack (`http://127.0.0.1:54321`). Release
  builds read `SupabaseURL` / `SupabaseKey` from Info.plist, which `make app`
  fills in: the local stack by default, the cloud project with
  `make -B app SUPABASE_URL=… SUPABASE_KEY=…`.

## Phase 2 contract

Friends and the two boards. Same rules as phase 1: clients get no direct
access to the new tables, every read and write is a `security definer`
function granted to `authenticated` only, and errors are the exception
message.

### Tables

- `friendships`: `requester uuid`, `addressee uuid` (both `references
  profiles on delete cascade`), `status text` (`pending` / `accepted` /
  `declined`), `created_at`, `accepted_at` (null until accepted). Primary key
  `(requester, addressee)`, `requester <> addressee`, and one row per pair
  either way round (unique on `least(..), greatest(..)`).
  - `declined` is private to the addressee: the requester keeps seeing their
    request as waiting, so a decline is never announced and can't be re-sent
    over and over.
- `blocks`: `blocker uuid`, `blocked uuid` (both `references profiles on
  delete cascade`), `created_at`. Primary key `(blocker, blocked)`, no
  self-blocks. Separate from `friendships` so two people can block each
  other and an unblock brings nothing back.

Clients have no grants on either; RLS on, no policies.

Limits: 200 friends per account (`too_many_friends`, checked for both people
when a friendship would start) and 50 waiting requests sent
(`too_many_requests`; declined ones count, since the sender still sees them
as waiting).

### Functions

- `send_friend_request(username text) returns text`: `'pending'` or
  `'accepted'`.
  - The caller needs a username themselves (`username_needed`). The name is
    matched case-insensitively; none → `user_not_found`; their own →
    `cant_friend_yourself`; already friends → `already_friends`.
  - If the other person already asked the caller (`pending` or `declined`),
    this accepts it: `'accepted'`.
  - If the caller already asked them, nothing changes: `'pending'`.
  - If the caller had blocked them, the block is lifted (asking to be friends
    says so).
  - If they have blocked the caller, the request is stored as `declined`
    and the answer is still `'pending'`: the caller can't tell.
- `respond_friend_request(requester uuid, accept boolean) returns void`:
  the caller is the addressee of a `pending` request from `requester`
  (else `no_request`). Accept → `accepted` (limits checked); decline →
  `declined`.
- `remove_friend(other uuid) returns void`: ends a friendship, or takes back
  a request the caller sent (`pending` or `declined`). A request the caller
  received is left alone (that's `respond_friend_request`). Nothing to remove
  is fine.
- `block_user(other uuid) returns void`: adds the block, ends any friendship,
  takes back the caller's request to them, and declines theirs. Blocking
  someone already blocked is fine; yourself → `cant_friend_yourself`.
- `unblock_user(other uuid) returns void`: removes the block. Nothing else
  comes back.
- `friends() returns table(user_id uuid, username text, status text, since timestamptz)`:
  everyone in the caller's lists, `status` one of
  - `friend` (since `accepted_at`),
  - `incoming` (a `pending` request to the caller from someone they haven't
    blocked),
  - `outgoing` (the caller's request, `pending` or `declined`),
  - `blocked` (people the caller blocked, since the block).
  Ordered by status in that order, then username.
- `friend_pets(friend uuid) returns table(id uuid, kind text, name text,
  species text, is_cutout boolean, image_path text, xp bigint, level int,
  image_version text)`: an accepted friend's pets (else `not_friends`), most
  XP first. `image_version` (2026-10-07) is the stored picture's ETag (null
  with no picture): the path never changes, so the app keeps friends'
  pictures on disk by version (`FriendPictureCache`) and downloads one only
  when it changed.
- `leaderboard(scope text, kind text, max_rows int default 50)
  returns table(rank int, user_id uuid, username text, is_me boolean,
  xp bigint, level int, pet_id uuid, pet_name text)`:
  - `scope`: `friends` (the caller and their friends, all of them, even at
    0 XP) or `global` (everyone with a username and more than 0 on that
    board). `kind`: `weekly_xp` (this UTC week's `xp_weekly`, the week
    starting Monday) or `top_pet_level` (each player's pet with the most XP,
    oldest first on a tie). Anything else → `leaderboard_invalid`.
  - `rank` is `rank()` over the board's XP, highest first (ties share a rank);
    rows come by rank, then username. The top `max_rows` (clamped to 1–100)
    are returned, plus the caller's own row if it isn't among them; on the
    global board the caller's row has `rank` null when they have nothing
    there.
  - `xp`: the week's XP, or the top pet's XP. `level`: the top pet's level
    (null on `weekly_xp`).
  - `user_id`, `pet_id` and `pet_name` are filled only for the caller and
    their friends; strangers show `username`, `xp`, `level` and `rank` only.

Storage: accepted friends can read the picture of each other's photo pets,
i.e. an object that is some pet's `image_path` whose owner is a friend.
Nothing else in the bucket opens up.

Helpers that policies call but clients shouldn't (a friend check) live in a
`private` schema, which the API doesn't expose.

### Client

- `CloudBackend` gains one method per function above, plus
  `downloadPicture(at:)`. Server error codes map to new `CloudError` cases.
- A `Friends` model (PetKit) keeps the lists, the boards and friends' pets,
  and refreshes when the Friends tab opens and on the app's retry heartbeat
  (for the count of requests waiting).
- A friend's picture is shown only if it is a real PNG: the right signature,
  2 MB at most, one image, sensible dimensions; decoded with ImageIO told to
  expect PNG and refuse anything else. Anything that fails shows the
  species' placeholder.
- UI: one **Friends** tab in Settings (Pet | Petting | Friends | Account):
  the board (this week / top pet, friends / everyone), requests, adding a
  friend by username, friends and their pets, blocked people. The tab's pill
  shows how many requests are waiting.
