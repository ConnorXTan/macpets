# Launch plan

From a notarized app on one Mac to strangers downloading it, paying, and
getting updates. Three tracks, in the owner's order: the **website**, then
the **coin store** (phase 3), then **auto-updates**. Parts of each can run at
the same time; the gates below say what has to wait.

Decided (2026-10-06):

- The website is its own **private** repo, `macpets-site`: Next.js (App
  Router) on Vercel, on a free `*.vercel.app` address until a domain is
  bought. Pages: landing, download, public leaderboard, changelog,
  support/FAQ, terms, privacy, refunds.
- The download is hosted by Vercel (the repo is private, so GitHub Releases
  can't serve it).
- Order: website → friend test → coin store → auto-updates (Sparkle).

## 1.0, free (decided 2026-10-19)

The owner is launching 1.0 to the public **free**: the coin store (Track B)
becomes a later update. Tracks A and C below are done apart from A7 (the
domain). What 1.0 still needs, without a domain or an app email yet unless
marked:

**Done, released as 0.13 (2026-10-19):**

- End-to-end tests green: the local edge runtime had stopped (503 on
  `delete-account`), and random hex test usernames tripped the username rules.
- The sensor rests while the lid is shut on an external display; it read the
  dark as a hand and petted all day.
- Settings → Account → Help: a device report and a one-minute guided sensor
  test that grades the sensor and saves a recording to send.
- How to Pet, once after a first sign-in on a Mac.
- `docs/DEVICE_TESTING.md`: what testers do, how to read results, the Macs
  and setups to cover.

**Done since 0.13 (not released yet):**

- Move to Applications: opened from the disk image or Downloads, the app
  offers to move itself, since from there it could never update (2026-10-20).
- Update checks every 6 hours (plus launch and wake) instead of every 5
  minutes: at 5 minutes, about 300 everyday users would use up Vercel's free
  million requests a month (2026-10-20).

**App, still to do:**

- Crash reporting. Apple sends nothing for apps outside the App Store.
  Choice for the owner: Sentry (a free account for the owner only, any
  email; users never see it; best tooling), or the app finding its own crash
  reports in `~/Library/Logs/DiagnosticReports` and uploading them to
  Supabase (no new account; a table, a migration, more work).
- Device testing runs on other Macs and on macOS 14 and 15
  (`docs/DEVICE_TESTING.md`), then fixes for what they find.
- Feature freeze, then a bug pass.

**Website (no domain needed):** the demo video on the landing page (the
fridge-door cut in `demo/out`, or the HyperFrames "nature documentary" cut
made 2026-10-21 from `videos/`, both in `demo/out`; the owner is posting the
fridge-door cut to X), Vercel Web
Analytics, removing the create-next-app leftovers in `public/`, hiding the
refunds page until there's a store.

**Needs the owner:**

- A domain, then Resend for sign-in email (A7). The personal Gmail sends
  30 an hour, and anyone can make it send codes to any address, which risks
  Google locking the account. Then `support@<domain>` as the site's contact
  (`src/lib/site.ts`) and `site_url` in Supabase.
- Supabase Pro, or at least usage alerts and manual backups: the Free plan
  has no backups, 1 GB of storage (pet pictures) and 5 GB egress.
- A backup of the Sparkle EdDSA key (`docs/HANDOFF.md`, "Updates").

**Launch:** a private beta (a waitlist, 50–100 people, a week or two of
watching crashes and the first run), a press kit (icon, screenshots, video,
a paragraph, the download link), then 1.0: version, changelog, launch posts.

## Track A: the website (`macpets-site`)

**Status 2026-10-07: A1–A6 done.** Live at https://macpets-site.vercel.app
(private repo `ConnorXTan/macpets-site`, pushes to `main` deploy). The
download is the notarized 0.1 (1) in Vercel Blob (`make release && make
publish`). The board reads the cloud through `public_board` with the site's
own secret key (`macpets_site`, revocable on its own). A7 waits on a domain.

| Step | What | Needs |
| --- | --- | --- |
| A1 | Repo + Vercel project, deploys from `main`, a preview per branch | nothing |
| A2 | Landing: the demo video (`demo/out`, re-rendered with the "Mac Pets" name), petting by covering the notch, your own pet from a photo, friends and the weekly board. Looks like the app: cream paper, berry, rounded type | A1 |
| A3 | Download page: version, size, "MacBook with a notch, macOS 14 or later" (every notch Mac is Apple silicon, and the build is arm64 only) | A1, A6 |
| A4 | Public leaderboard: this week's global board, usernames and XP only (the app's stranger rule), rendered on the server and cached ~5 min | A1, a new server function (below) |
| A5 | Changelog (one Markdown file per version: the same notes feed the update prompt later), support/FAQ (sensor tips, "too dark", deleting your account, a contact address), terms, privacy, refunds | A1 |
| A6 | Publishing a version: `make release` in this repo gains `make publish`, which uploads the notarized zip to Vercel Blob and writes a small `latest.json` (version, size, sha256, date) the site reads. The app gets real version numbers, bumped by `make release` | A1 |
| A7 | When a domain is bought: point it at Vercel, Resend for sign-in email (replaces the personal Gmail in the SMTP form), `site_url` in Supabase | a domain |

Backend for A4: `public_board(kind text, max_rows int)` returning only
`rank, username, xp, level`, executable by `service_role` only (not `anon`).
The site calls it from the server with the secret key kept in Vercel's
environment, so the page is cached and the database never sees the public
directly.

Legal pages are drafted to match what the app really does (email, username,
pet pictures and XP stored in Supabase us-east-2; the hand photo never leaves
the Mac; account deletion in the app) and reviewed by the owner. They're not
legal advice.

**Gate 1, website live on vercel.app → friend test.**

## Track B: the coin store (phase 3)

What the plan already says (`BACKEND_PLAN.md`): pay to win (treats and pet
slots multiply XP, boosted XP ranks), coins can't be cashed out or traded,
no loot boxes, a coin ledger with the payment provider's event id unique, a
`create-checkout` and a `payments-webhook` Edge Function, Supabase Pro in its
own org right before taking money.

**B0, decisions for the owner first:**

1. **Coins, or buying items directly.** Paddle's acceptable use policy
   forbids selling "virtual currency or stored value", so a coin layer rules
   Paddle out. The choice:
   - *Direct items* (e.g. "3 treats, $1.99", "a second pet slot, $2.99"):
     works with Paddle, Polar or Stripe Managed Payments; simplest schema
     (purchases grant items, no balance).
   - *Coins* ("500 coins, $4.99", spent in an in-app store): needs a
     game-focused merchant of record that allows in-game currency (Xsolla,
     Fungies); a ledger and a balance.
2. **The merchant of record**, which follows from 1. Lemon Squeezy belongs to
   Stripe and its team now builds Stripe Managed Payments, so it's a
   migration waiting to happen; avoid starting there.
3. **The catalogue and prices**: what a treat does (×2 XP for an hour?), how
   many pet slots at most, any cosmetics.
4. **Refund policy** (the refunds page and the webhook's negative rows).

Then, mostly in parallel:

| Step | What | Needs |
| --- | --- | --- |
| B1 | The phase 3 contract in `BACKEND_PLAN.md`: tables, `buy_item` (or grants from purchases), the multiplier in `report_petting`, pet slots, webhook payloads | B0 |
| B2 | db agent (worktree): migrations, RLS, pgTAP, against mocked webhook payloads; no provider account needed | B1 |
| B3 | App: a Store section, several pets under the notch when slots > 1, active treats shown on the pet; checkout opens in the browser and the app picks up the purchase from the server | B1 |
| B4 | Edge Functions against the provider's sandbox | B1, a sandbox account |
| B5 | Security + cheating review of phase 3 (the cheat prompt worded as authorized abuse testing of our own local stack, so it isn't refused) | B2–B4 |
| B6 | Go live: provider approval (they want a live site with pricing and the legal pages, usually on a real domain), Supabase Pro in its own org, then switch to live keys | A5, A7, B5 |

**Gate 2, a domain → provider application. Gate 3, provider approved +
Supabase Pro → store live.**

## Track C: auto-updates (Sparkle)

**Status 2026-10-07: C1–C4 done, shipped in 0.3** (pulled ahead of the
friend test, so testers get fixes automatically). Tested end to end: a
Developer ID build found a signed update on a local appcast, downloaded,
verified, installed and relaunched as the new version. 0.1 and 0.2 users
download 0.3 by hand once.

Last, as decided. Sparkle (sparkle-project/Sparkle, MIT-style, ~9.8k stars;
boringNotch, cmux, AppCleaner and LinearMouse use it):

| Step | What |
| --- | --- |
| C1 | Sparkle through Swift Package Manager; the Makefile embeds `Sparkle.framework` in the bundle and signs its helpers for notarization |
| C2 | An EdDSA key pair (private half in the owner's Keychain, public half in Info.plist); the feed URL is the site's `/appcast.xml` |
| C3 | `make publish` also signs the zip and updates the appcast, with the changelog entry as the release notes |
| C4 | "Check for Updates…" in the menu panel and Settings; a daily automatic check |

Copies downloaded before C ships have no updater and need one manual
re-download. If many people install before then, consider pulling C forward
(it's about half a day and doesn't touch the other tracks).

## What runs in parallel

```
now ──► A1–A6 website ──────────────► Gate 1: friend test
    ├─► B0 decisions ─► B1 ─► B2 db ─┐
    │                     └─► B3 app ┼─► B5 review ─► B6 (Gates 2–3) ─► store live
    │            (sandbox) ─► B4 ────┘
    └─► A7 + provider application, whenever the domain is bought
                                                         └─► C1–C4 updates
```

The website (A) and the store's design and database (B0–B2) don't touch
each other and can start together; only A4 needs one small function in this
repo.
