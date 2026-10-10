# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Users

MacBook owners who love their pet. They have a real cat or dog at home and
would enjoy having it, or a cute stand-in, living on their laptop. They find
Mac Pets through a friend's link, a share or a short video, decide in a
minute whether it is charming and trustworthy enough to install, and later
come back to pet it daily, race friends on the weekly board and, once the
store opens, buy treats and pet slots.

## Product Purpose

Mac Pets is a native macOS menu bar app: a pet that lives on your Mac's
screen (it starts at the top and people drag it wherever they like). You pet
it with your hand or the pointer; it earns XP, levels up and has moods.
Success: people install it, keep petting it, add friends, and later buy
in-app items without hesitating.

## Positioning

You pet it with your actual hand: covering the ambient light sensor beside
the camera shades it, and that counts as a pet. Your own cat or dog can move
in from one photo (Vision cuts it out). Pets earn XP while petted (one point
a second), and friends race on a weekly board. No other desktop pet works
through the light sensor.

## Operating Context

- Needs a MacBook with Apple silicon and macOS 14 or later.
- The app is free; an in-app store (treats that multiply XP, extra pet slots)
  comes next, paid through a merchant of record.
- Downloads come from the website (macpets-site.vercel.app) as a notarized
  disk image; the app updates itself (Sparkle).
- Sign-in is an email code, no passwords. The weekly board resets Monday
  00:00 UTC.

## Capabilities and Constraints

- The app is native macOS (SwiftUI and AppKit); this repo also holds the
  backend (Supabase), the light-sensor engine, and the demo video (Remotion,
  in `demo/`), whose pet animation is rendered by the app itself.
- Moods: happy after a pet, slowly gloomier when left alone over the day,
  asleep after 15 minutes untouched.
- Friends add each other by username and see each other's pets, levels and
  XP; strangers see only a username and a number.
- Cats and dogs only (imports are refused otherwise).
- No custom domain yet (`*.vercel.app`); one will be chosen later.

## Brand Commitments

- Name: Mac Pets. The default pet is Mochi, an orange cat drawn in code.
- Owner direction (2026-10-07): cute, but on the formal side, because the
  product will take purchases. No emojis anywhere. Our own visuals, not
  stock decoration. No gratuitous gradients. It should feel made by a
  person, not generated.
- Never talk about the notch (owner, 2026-10-07): people move the pet away
  from it, so copy says "on your Mac" and "the light sensor by the camera",
  and nothing draws a notch.
- Mac is Apple's trademark; Mac Pets is not affiliated with Apple and must
  not use Apple's logo.

## Evidence on Hand

- The owner's own cat, Louie: his cut-out from the app library, approved as
  the real example.
- Everything the app renders through `MACPETS_RENDER_DEMO` (`make
  demo-frames`): Mochi's animation in every mood (idle, petted with hearts
  and "+1"s, happy, gloomy, asleep), the app's painted petting hands, the
  light meter, Settings and menu panel screenshots.
- No testimonials, reviews, press, user counts or pricing yet. Do not invent
  any.

## Product Principles

- Trust before charm: it has to look like a real, careful product someone
  would pay for.
- Show the real thing: app renders, real pets, real numbers. Nothing faked.
- Warm and specific beats loud and generic.
- The privacy promise is part of the product, not fine print.

## Accessibility & Inclusion

Light and dark, reduced motion respected; on-screen text in videos stays
large and inside the areas phone apps leave uncovered.
