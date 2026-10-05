# Backend plan

Accounts, pets with XP, friends, leaderboards and a coin store, on Supabase.
This is the contract the build agents work against; change it here first.

## Decisions

- **Sign-in required.** The app does nothing until you're signed in. A saved
  session keeps working offline (the pet still shows), but XP only counts while
  the server can be reached.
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
- **client**: `NotchPet/Kit/Cloud`, supabase-swift, session, XP sync, offline handling
- **ui**: sign-in, username picker, friends, leaderboard, store, multi-pet layout
- **site**: separate public repo, landing + download + legal pages

Then two reviewers: an RLS/security audit, and an attacker agent that tries to
get free XP or coins out of the local stack.

## Environments

- **Local**: `supabase start` from the repo root (needs Docker Desktop
  running). Develop and test here; nothing touches the cloud.
- **Cloud**: project `qcbjqsiiyuqjceswbbhw` in the "Notch Pet" org, region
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
