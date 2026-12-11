# Design foundations

Status: **in progress**. Decisions are recorded below as the owner makes them. Nothing here is built yet.

The redesign starts from zero. This file fixes the foundations every screen will use: colour, type, spacing, shape and motion. Screens come after, one at a time, starting with the splash and first launch.

Demo screens for the colour directions: [BOTA design foundations canvas](https://claude.ai/artifact/9BP8b757qpAgdjcnDgBXwg) (private to the owner).

## What the design must do

- **Pull people in before they book.** Opening the app should feel good even when someone is only looking around: smooth, alive, rewarding to touch, at the level of Duolingo, Airbnb and Apple.
- **Make booking effortless.** Fewest taps, no dead ends, and the next step is always obvious.
- **Earn trust with money involved.** Deposits are paid in the app, so the design must feel safe and clear about what happens to the money.
- **Bring people back.** Habits come from small rewards, anticipation (the next visit) and easy repeat booking ("book again"), not from nagging.

Anti-goals:
- Looking generic or AI-made: gradient washes, emoji as icons, random colours.
- Dark patterns: fake urgency, hidden costs, guilt-tripping. Apple and Google reject them, and they cost trust.
- Motion that slows people down or makes them wait.

## Constraints

- **Three brand colours at most:** a background, a text colour and one action colour. Status colours (success, warning, error) are separate and only used for status.
- **Contrast:** body text and button labels at least 4.5:1 (WCAG AA). Every colour in the directions below was chosen to pass.
- **Amharic later.** The font must have an Ethiopic (Ge'ez script) companion of matching weight. Noto Sans Ethiopic covers the Ethiopic blocks with weights 100–900 and is the planned Amharic face whichever Latin font we pick.
- **Reduced motion.** Every animation has a still version for people who turn motion off in their phone settings.
- **Flutter.** Everyday motion uses Flutter's own animation tools. Character-style animation, if we add a mascot later, uses Rive, which is what Duolingo uses.

## What the research says

- **Colour psychology is weaker than blogs claim.** Studies on "blue means trust" in online shops could not confirm the effect, and most conversion figures are anecdotes. So colour is chosen for **contrast, consistency, culture and distinctiveness**, then tested with real users. It is not chosen from a "colour meanings" chart.
- **Culture.** Green, yellow and red are Ethiopia's flag colours; all three together read as national or political. One of them on its own is fine. Yellow also recalls Adey Abeba, the Meskel daisy of the Ethiopian New Year. Coffee (buna) is the strongest everyday symbol of hospitality.
- **Duolingo's animation** is built in Rive: separate states for poses and mouths that are blended live, not pre-recorded clips.

## The three directions

Each uses three colours and a different font, shown on the same splash and Home screens.

| | A · Buna | B · Meadow | C · Adey |
|---|---|---|---|
| Feeling | Warm, welcoming, hospitality | Fresh, confident, "go" | Premium, striking, night-time |
| Background | `#FBF6EE` cream | `#FFFFFF` white | `#0E0E12` near-black |
| Text | `#231A15` espresso | `#0E1B14` deep green-black | `#F5F3EE` warm white |
| Action | `#C8441F` ember | `#087A4F` deep green | `#FFC833` Adey yellow |
| Font | Plus Jakarta Sans | Nunito (rounded) | Manrope |
| Close to | Airbnb's warmth | Duolingo's friendliness | Uber's boldness |
| Risk | Orange can read as "warning" | Green is common in fintech apps | Dark screens are harder in bright sun |

**Replaced:** the owner chose the white, ink and one-accent model below. Original pick: **A · Buna**. It is the most Ethiopian without using the flag. It is warm and inviting, which suits a hospitality product. And no big booking app owns it, so BOTA would stand out. Its weak point is that orange can look like a warning, so status colours will be clearly separate.

## Decisions

### Colour: white, ink and one accent (decided 2026-12-11)

The owner chose the Airbnb and Uber model over the three directions above. Uber's design system keeps exactly three main colours: white, black and one accent.

| Role | Colour | Where it is used |
|---|---|---|
| Background | `#FFFFFF` white | Every screen |
| Ink | `#171717` near-black | Text, icons, borders and the main buttons |
| Accent | `#C8441F` terracotta (proposed) | The logo, the selected tab, one highlight per screen. Never on large areas |

- Main buttons are ink, not terracotta, so the accent stays rare and meaningful.
- Greys are tints of ink: `#6A6A6A` secondary text, `#EBEBEB` lines, `#F5F5F5` soft fills.
- Status colours (confirmed, waiting, failed) are separate and appear only as status.
- Contrast: ink on white 17.9:1, white on terracotta 4.9:1, terracotta on white 4.9:1.
- Why terracotta: warm like coffee and hospitality, distinct from Airbnb's coral, and different from the green that Ethiopian payment apps tend to use. Not yet confirmed by the owner.

Demo: board "D · White + terracotta" on the canvas.

### Icons: Phosphor

Phosphor (MIT license, Flutter package `phosphor_flutter`) is the open-source set closest to SF Symbols. It has 6 weights, one drawing style across 1,000+ icons, and a filled version of each icon for selected states. Apple's SF Symbols can't be used, because their license only allows Apple platforms. Two or three BOTA-specific icons (deposit, booking check) will be drawn to match.

### Launch, splash and the story intro

Apple's guidance: the launch screen should look like the first screen and is not a branding moment, while onboarding should be "fast, fun, and optional".

1. **Launch screen** (the system shows it while the app starts): plain white with the logo mark, so it appears instantly.
2. **Animated splash:** the logo pops in, about 1 second. It plays while the app loads, never as extra waiting.
3. **Story intro, first launch only:** a short animated sequence showing BOTA's real journey: find a service → pick a time → pay the deposit → booking confirmed. Skippable. It ends on "Explore", not on a sign-up wall, because people can browse without an account.

## Experience rules

These apply to every screen.

**Nobody waits on a blank screen.**
- Skeleton placeholders in the shape of the real content, never a spinner on an empty page.
- Cached content shows first, then updates quietly.
- Actions update the screen at once (a favourite, a cancel request) and roll back with a message if the server refuses.
- Pull to refresh everywhere a list can change.

**Network problems are explained, not dumped.**
- No connection: a slim banner ("You're offline. Showing what you saw last."), content stays visible, and retries happen on their own when the connection returns.
- A failed action says what happened and what to do, in plain words, with a Retry button. Never an error code.
- Payments in progress are never lost: the booking card shows "checking your payment" until the server confirms.

**Type less.**
- Login code fills in by itself: Android's SMS User Consent API (works with any SMS, so it works with AfroMessage) and iOS's one-time-code autofill. Our SMS text already contains the word "code", which iOS looks for.
- Phone number offered from the phone's own number hint on Android.
- The app remembers the area, the last service and the last business, so booking again is one tap.

**Motion has a job.**
- Calm by default: 200–300 ms transitions, spring curves, things move from where they came from.
- Celebrate the moments that matter: booking confirmed, first booking, first review.
- Every animation has a still version when the phone's reduce-motion setting is on.

## Questions for the owner

1. **Accent colour:** keep terracotta `#C8441F`, or another colour?
2. **Font:** Inter, Plus Jakarta Sans or DM Sans (board "Fonts")?
3. **Light only at launch, or light and dark?**
4. **Mascot:** none at launch (current assumption), or a character later?
5. **Logo:** the check-in-a-tile mark is a placeholder. Keep the idea, or wait for the final name?

## Sources

- [Uber: Introducing Base Web](https://www.uber.com/blog/introducing-base-web/) and [Uber's design platform (3 main colours, 4 px grid)](https://www.uber.com/ca/fr-ca/careers/design/work/design-platform/)
- [Apple HIG: launching](https://developer.apple.com/design/human-interface-guidelines/launching), [onboarding](https://developer.apple.com/design/human-interface-guidelines/onboarding), [loading](https://developer.apple.com/design/human-interface-guidelines/loading), [feedback](https://developer.apple.com/design/human-interface-guidelines/feedback)
- [Phosphor icons](https://phosphoricons.com) and [Lucide license](https://lucide.dev/license)
- [smart_auth: Android SMS Retriever and User Consent for Flutter](https://pub.dev/packages/smart_auth)

- [Broeder and Snijder (2019): blue online environments and booking intention](https://econ.ubbcluj.ro/mid/journal/papers/2-1/Broeder%20and%20Snijder%20-%20MID%202019%202(1).pdf)
- [UserTesting: colour and conversion](https://usertesting.com/blog/color-ux-conversion-rates)
- [Flag of Ethiopia (Britannica)](https://www.britannica.com/topic/flag-of-Ethiopia)
- [Noto Sans Ethiopic (Google Fonts)](https://fonts.google.com/noto/specimen/Noto+Sans+Ethiopic/about)
- [Noto Sans Ethiopic variable weights (Fontsource)](https://fontsource.org/fonts/noto-sans-ethiopic/about)
- [Duolingo: character visemes in Rive](https://blog.duolingo.com/world-character-visemes)
- [Rive: Duolingo's Lily](https://rive.app/blog/duolingo-s-ai-powered-video-call-brings-lily-to-life)
- [WCAG 2.2 contrast minimum](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html)
