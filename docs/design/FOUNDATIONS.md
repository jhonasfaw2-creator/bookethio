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

### Colour: Airbnb's structure, BOTA violet (final, 2026-12-11)

The owner chose Airbnb's colours exactly, with Airbnb's red replaced by **BOTA violet**. Rich Berry was considered first and set aside by the owner. Everything else follows Airbnb's patterns.

| Role | Colour | Where it is used |
|---|---|---|
| Background | `#FFFFFF` white | Every screen |
| Ink | `#222222` | Text, icons, main structure, secondary buttons |
| Grey | `#6A6A6A` | Secondary text (5.4:1 on white) |
| Line | `#DDDDDD` | Borders and dividers |
| Soft fill | `#F7F7F7` | Search field, quiet backgrounds |
| **Accent: BOTA violet** | **`#914DE6`** | The main action on a screen (Book, Pay), the selected tab, saved hearts, the logo. White text on it: 4.76:1 |
| Violet pressed | `#7A30CA` | Button while pressed; any violet text placed on the tint (6.8:1 on white) |
| Violet tint | `#F5F1FC` | Selected time slot, chip or tab background |

The neutrals match Airbnb's as reconstructed by the design community; Airbnb does not publish its palette.

**Status colours**, chosen to stay apart from violet and from each other:

| Status | Colour | White text |
|---|---|---|
| Success (confirmed, paid) | `#087E8B` teal | 4.81:1 |
| Error (failed, refused) | `#D92D20` red | 4.83:1 |
| Warning (waiting, expiring) | `#B25E09` amber | 4.67:1 |

Success is teal, not green, which nearly doubles its distance from error red for red-green colour-blind users (0.085 → 0.158). Violet's worst-case distances from the status colours: 0.126 to teal, 0.154 to amber, 0.243 to red.

> **Superseded 2026-12-12 for the app screens:** the owner limited the UI to three colours (see "Colour limit"). Teal and amber are no longer used for status; the table above stays for reference.

**Rule: status is never colour alone.** Every status shows an icon and a word ("Confirmed", "Payment failed"), as WCAG 1.4.1 requires.

**Why violet:**
- Of every hue, it is the hardest to confuse with error, success, warning or text, in normal vision and in all three common types of colour-blindness.
- White text on it passes.
- No major booking app owns it.
- Red was ruled out: white text on Airbnb's red fails at 3.52:1, and red looks like an error message.
- Rich Berry `#B52D62` was the owner's first pick, then replaced by violet.

Booking platforms mostly use blue for trust (Fresha `#037AFF`, ClassPass, Calendly, Booking.com) or red for energy (Airbnb, OpenTable). No study shows that one hue gets more bookings. The evidence supports readability, distinctiveness, a match with the brand's personality (Labrecque and Milne, 2012), and never confusing actions with statuses.

**The colour-blind search behind this** (`docs/design/tools/accent_search.py`, re-runnable). It found violet as the safest hue overall:

1. **Measure the role Airbnb's red plays.** Rausch `#FF385C` is a vivid colour (OKLCH chroma 0.23) used for the one action that matters on a screen.
2. **Set hard requirements.**
   - White text on it must pass 4.5:1. Rausch itself fails, at 3.52:1.
   - It must be vivid enough to be a brand, with OKLCH chroma 0.16 or more.
3. **Never confuse it with a status colour.** It must not be mistaken for error red, success green, warning amber or ink, including by colour-blind users. Red-green colour-blindness affects up to about 1 in 12 men; the rate varies by population. Each candidate is simulated in normal vision, protanopia, deuteranopia and tritanopia, and scored by its smallest perceptual (OKLab) distance to any status colour.
4. **Search every hue** in 5° steps and keep the highest score.

| Candidate | White text | Worst-case distance to a status colour |
|---|---|---|
| **Violet `#914DE6` (hue 300)** | 4.76:1 | **0.136**, the best of all hues |
| Purple `#9A49E0` (hue 305) | 4.77:1 | 0.130 |
| Blue `#126DF5` (hue 260) | 4.63:1 | 0.080 |
| Airbnb Rausch `#FF385C` | 3.52:1 | 0.041 |
| Terracotta `#C8441F` (earlier proposal) | 4.88:1 | **0.006**: looks the same as error red to red-green colour-blind users |

For comparison, Rich Berry `#B52D62` scores 0.032 against green success and 0.070 against teal success.

### Type: Inter (decided 2026-12-11)

The owner asked for Uber's font. Uber Move (Uber) and Airbnb Cereal (Airbnb) are private typefaces licensed only to those companies, so neither can be used. **Inter** is the closest free match to Uber Move (SIL Open Font License, on Google Fonts). It was drawn for screens and has every weight. Amharic uses **Noto Sans Ethiopic** at the same sizes.

| Style | Size / line height | Weight | Use |
|---|---|---|---|
| Display | 32 / 40 | 700, tracking -0.8 | One big moment per screen (onboarding, confirmation) |
| Title 1 | 26 / 32 | 700, -0.5 | Screen titles, business name |
| Title 2 | 20 / 26 | 600, -0.3 | Section headings |
| Headline | 17 / 24 | 600, -0.2 | Card titles, service names |
| Body | 16 / 24 | 400 | Reading text, inputs |
| Callout | 14 / 20 | 400 | Secondary details |
| Caption | 12 / 16 | 500 | Labels, fine print. Nothing smaller |

### Logo: the Ribbon B (chosen 2026-12-11)

The owner chose Gemini's "Ribbon B" concept and kept Gemini's design as drawn (board "Logo: the Ribbon B (chosen, Gemini design)"). One ribbon forms the stem and top bowl, folds diagonally across the stem, and runs behind it as the lighter bottom loop. It was measured from Gemini's image and rebuilt as a vector on the 100-unit grid, so it is sharp at every size and its parts can be animated.

| Part | Spec |
|---|---|
| Grid | 100 × 100 units; the letter fills about 58% of the tile's height, as in Gemini's design |
| Front stroke | 11.8 units; stem from the baseline (y 79) up to a corner of radius 9, top bowl radius 12.05 |
| Fold | The top bowl's lower stroke sweeps diagonally across the stem; the part over the stem takes the fold colour |
| Loop | 11 units, radius 11.25, slightly wider than the top bowl, behind the stem |
| On the violet tile | Front `#FFFFFF`, loop `#D9C4F7`, fold `#EBE1FB` |
| On white | Front `#914DE6`, loop `#D2BDF6`, fold `#8442DD` |
| Wordmark | "Bota" in Sora Bold (Google Fonts, open licence), tracking about -4% |
| Smallest size | 16 px |

**Motion.** Splash: the ribbon draws up the stem and round the top bowl, the fold appears, then the loop slides out from behind the stem. Loader: the loop pulls in behind the stem and slides back out.

### Spacing, corners, surfaces

- **Spacing:** a 4 px grid, as in Uber's design system: 4, 8, 12, 16, 20, 24, 32, 40, 48. Screen edges 20–24.
- **Corners:** 8 chips, 12 buttons and inputs, 16 cards and photos, 24 sheets, full for pills and avatars.
- **Surfaces:**
  - *Flat:* a 1 px line, for most cards. Airbnb lets photos and whitespace do the work.
  - *Raised:* `0 6px 16px rgba(0,0,0,0.12)`, for search and sheets.
  - *Floating:* a two-layer shadow, for the tab bar and toasts.
- **Touch:** at least 44 × 44 pt (Apple) and 48 × 48 dp (Android Material).

### Components (first set)

- **Buttons:**
  - Violet primary: one per screen, for the action that matters.
  - Ink outline: secondary.
  - Text button: dismiss.
  - Disabled is grey, never faded violet.
- **Time and option chips:** unselected have a line; selected have a violet border on the violet tint.
- **Status labels:** icon plus word plus colour, always all three.
- **Inputs:** a label above, a 2 px ink border when focused, a helpful hint below.
- **Tab bar:** floating pill. The selected tab shows its label in pressed violet on the violet tint; the others show icons only.

### Motion timing

| Moment | Timing |
|---|---|
| Tap feedback | 100 ms, scale to 0.97 |
| Small change | 200 ms, ease out |
| Screen change | 300 ms, spring |
| Sheet open | 350 ms, spring with a slight overshoot |
| Celebration | 600–900 ms, once per moment |
| Reduce motion on | Fade only, 150 ms |

Demo: board "Foundations" on the canvas.

### Icons: Phosphor

Phosphor (MIT license, Flutter package `phosphor_flutter`) is the open-source set closest to SF Symbols. It has 6 weights, one drawing style across 1,000+ icons, and a filled version of each icon for selected states. Apple's SF Symbols can't be used, because their license only allows Apple platforms. Two or three BOTA-specific icons (deposit, booking check) will be drawn to match.

### First launch: splash and welcome film (approved 2026-12-11, built 2026-12-13)

Built in `lib/screens/launch/` (`welcome_film.dart`, `launch_gate.dart`, `launch_mark.dart`, `film_time.dart`). The film is a pure function of time on a 390 × 844 frame scaled to the phone. Changes from the prototype: "Paid" and "Confirmed" are violet, not teal (three-colour rule); business cards use the category glass icons and drop the distance; the subtitle says "Barbers, salons, clinics, car care and more". Sign-in (phone, code, name) was redrawn with it in `widgets/auth_widgets.dart`.

**Evidence behind the choice:**
- **Swipe-through tutorial cards don't help.** In Nielsen Norman Group's test (70 people, 4 apps), people who skipped them did slightly better (94% task success against 91%) and rated the apps easier.
- **Value before sign-up works.** Duolingo's team reports about 20% more daily active users after moving sign-up later.
- **Apple:** launch must feel instant, and onboarding should be "fast, fun, and optional".
- **Splash animations work best under about 2 seconds.** Uber was criticised when its logo intro slowed app opening.

**The film: one ribbon, one booking (updated 2026-12-11).** The earlier slide-style film is replaced by one continuous shot with no cuts. The loop of the Ribbon B unrolls into a long ribbon. Its tip draws the screen from violet to white and leads the viewer from finding a place to a confirmed booking.

| Time | Beat | What moves | Haptic |
|---|---|---|---|
| 0.00 s | Launch mark | The stem and top bowl draw in one stroke (450 ms, emphasized decelerate). The fold appears, then the loop slides out from behind the stem (spring 500 ms, bounce 0.15). | None |
| 0.95 s | Name | The mark rises 26 pt; the letters of "Bota" rise through a mask, 40 ms apart. | None |
| 1.60 s | Unfurl | The loop unrolls into a ribbon (1.4 s). Its tip pulls a white circle across the screen. | Soft tick |
| 2.30 s | Find your place | Business cards spring in as the ribbon passes behind them (spring 500 ms, bounce 0.2). | None |
| 4.80 s | Pick your time | The ribbon reels in. The middle card grows into the time sheet (shared element). Friday is tapped, and 10:30 fills violet (spring 400 ms, bounce 0.15). | Selection click |
| 7.30 s | Hold it | The chosen time morphs into the ticket. Pay is tapped; three dots, then teal "Paid". | Light impact |
| 9.90 s | You're booked | "Confirmed" springs in. The perforation marches and the stub tears off with a small burst. | Success |
| 11.80 s | Back to the mark | White closes into the logo, then the film loops. | None |

- **Returning users** skip the film. The mark flies to the Home header (shared element, 500 ms, standard), turning from its on-violet to its on-white colours. Home shows skeletons, then content fades in 40 ms apart.
- "Explore BOTA" and "Sign in" work from the first second. Nobody has to watch.
- **Reduce motion on:** every move becomes a 150 ms fade, and the ribbon is not drawn.

**Motion tokens (verified against the sources):**
- **Curves:** from Flutter's `material/motion.dart` (Material 3):
  - emphasized decelerate `Cubic(0.05, 0.7, 0.1, 1.0)` for things entering;
  - emphasized accelerate `Cubic(0.3, 0, 0.8, 0.15)` for things leaving;
  - standard `Cubic(0.2, 0, 0, 1)` for things moving on screen.
- **Springs:** given as duration and bounce, the way SwiftUI's `.spring(duration:bounce:)` and Flutter's `SpringDescription.withDurationAndBounce` both define them (mass 1, stiffness 4π²/d², damping ratio 1 − bounce). Bounce 0.15 is subtle and 0.3 is noticeable (WWDC23 "Animate with springs"). The same numbers work on both platforms.

**How it gets built in the app:**
- Code, not a video file, so it is sharp at any size, small, and can react to taps.
- The ribbon is a `CustomPainter` that draws part of one path (`PathMetric.extractPath`).
- One `AnimationController`, with `Interval`s for the beats.
- Haptics with `HapticFeedback`.

**Prototype:** [BOTA first launch: motion prototype](https://claude.ai/artifact/XMEkD4bsxWgkNomXNqMYKs), with play, scrub, 0.25× speed, returning-user mode and reduce motion. Source: `docs/design/prototypes/first-launch.html` (GSAP 3.13).

### Home (proposed 2026-12-12)

Prototype: [BOTA Home: interaction prototype](https://claude.ai/artifact/KH46Kt62aAHBtjVaZzZcXB). It is live, so you can scroll, tap, press and hold, and swipe it, and it has guided demos. Source: `docs/design/prototypes/home.html`.

**Tried and dropped: D, "Airbnb style" (2026-12-12).** After B was on the phone, the owner asked for something more like Airbnb. D was built and put on the phone, and the owner did not like it (no search bar or category row at the top). Two more tops were drawn from the owner's reference image, F (violet top with round corners) and G (pale lavender top), but **the owner chose to go back to B**, then asked to drop the Ribbon B and add shape: Home now has a soft lavender panel (#EDE1FC to #F6F1FD) with 36 px rounded bottom corners, ending halfway down the search so the search sits on its edge, and three faint violet rings in the top-right corner. Category icons were shrunk to 50 so the grid takes less room. For the record, D was:
- no greeting and no logo in the header; the page is white;
- a big white search pill, "What do you need?" over "Any service · area · Any time", with a soft shadow, next to a round bell;
- under it, a sideways strip of categories (All first), each a small glass icon with a label; the chosen one gets a short ink underline. Tapping one filters the cards on Home (Airbnb's category bar works the same way);
- a hairline under the header, which becomes a soft shadow once the page scrolls;
- the lists are titled "Popular in Addis Ababa ⌄" (tap the title to change area) and "Top rated";
- wide cards show "Loved by customers" when a place has 4.8 stars or more from at least 10 reviews, and the review count next to the stars.

Option E (Ribbon B in the corner) was also set aside. The wide-card changes from D stay: the review count, and "Loved by customers" for 4.8+ stars from 10+ reviews.

**Earlier: header changed after seeing it on a phone (owner, 2026-12-12).** The violet band filled the status bar and felt boxy and flat, and the avatar repeated the You tab. The owner left the choice of three options to Claude, which built **B, "soft glow"**:
- the page is white under the status bar;
- a faint violet glow in the top right, with a large Ribbon B at 7 % behind the greeting;
- the location (violet pin) and a round bell, with no avatar;
- "Selam, Hana" over "What can we **book** for you today?", with "book" in violet;
- a white search field with a hairline border.

The rejected options were A (a violet card with the logo) and C (floating glass icons). The rest of the layout below still applies.

**Layout (v3, 2026-12-12; the owner's reference image is a starting point, not a copy):**
- A short violet band: location in a glass pill, a glass bell, the avatar, then a one-line greeting ("Selam, Hana. What can we book?"). The band was shortened by a third so the next booking and all categories fit on the first screen.
- The search field ("Search services, places or areas") sits on the band's bottom edge, half violet, half white.
- The promo box and its illustration are removed.
- Book again: a sideways row of shortcuts right under the search ("Abebe · Haircut"). One tap opens that place. This is Uber's pattern of putting saved and recent places first; haircuts, nails and clinic visits repeat every few weeks.
- Your next booking.
- Categories: a 4-column grid of glass icons with labels, with no tiles or boxes. The grid shows Barber, Beauty, Spa, Clinic, Dental, Fitness, Car care and More; Photo studio and Tutoring are under More.
- A popular rail, then top-rated cards.
- A floating glass tab bar with a glass lens on the selected tab, plus a round glass search button.

**Any business that takes appointments**, not only barbers and salons. Later, after the UI: a provider whose type isn't listed picks "Other" and names the business type and what they offer.

**Less purple.** Violet is used only for the header band, the selected tab and the Book button (plus small state marks). Links, dates and icons are neutral or full colour.

**Glass, still one layer, but wherever something floats over moving content.** Apple says Liquid Glass belongs to the controls and navigation layer, never the content layer. Glass is used for:
- the tab bar and search button;
- the docked search strip (white glass; status bar text turns dark);
- the "Next free" badge and the heart buttons on photos (the badge reads "Today 2:30 PM", "Tomorrow 9:00 AM" or "Thu 9:00 AM" from the server's `nextFreeAt`, and hides when nothing is free this week);
- the business page's title bar (fades in on scroll) and its floating Book bar;
- the toast (dark glass) and menus.

**Branded loader (pull to refresh):** the Ribbon B is written as one pen line. It goes straight up the stem, round the top curve, then round the bottom curve, following the pull, and is complete at 72 pt. While loading, the line is wiped from where it started (500 ms) and written again (800 ms), standard easing. When done, the B settles with a small spring and fades. This replaces the earlier version where the loop slid sideways, which the owner rejected.

**Budget Android phones:** live blur is expensive. One Flutter test on an old phone measured about 29 ms a frame for a `BackdropFilter`, against 6 ms for `ImageFiltered` (flar's gist). So:
- Real glass is used only where the phone keeps up.
- A frame-time check (`SchedulerBinding.addTimingsCallback`) and a low-memory check switch every glass surface to a near-solid frosted fill with the same colours, shape and highlight.
- Settings gets a "Reduce effects" switch.
- The glass icons have their blur baked in, so they cost nothing.
- The prototype's "Budget phone mode" box shows the fallback.

**Later (before locking strings):** render Home in Amharic. Ethiopic is taller and words run longer, so check the greeting, tab labels and category names for overflow.

**Icons: a layered glass set drawn for BOTA** (the owner rejected flat Phosphor, then 3D emoji as "looking like emoji"):
- Each icon has three layers: a colour shape behind (rotated 14 degrees), a frosted glass pane in front that shows the shape blurred through it, and a solid glyph on the pane in the colour's deep shade.
- One colour per kind of business: barber slate, beauty pink, spa green, clinic blue, dental cyan, fitness orange, car care indigo, photo red, tutoring amber, More violet.
- Used for the categories, the search Browse grid and photo placeholders. Glyph shapes come from Phosphor fill (MIT).
- In Flutter, export each icon once as an SVG asset with the blur baked in, drawn with `flutter_svg`, so there is no live blur cost.
- Tab bar: the selected tab sits in a brighter glass lens instead of a violet pill. Home and Bookings are solid glyphs filled with the violet gradient, grey when not selected, with a bounce on selection. You is the user's avatar.
- Small glyphs (bell, back, share) stay Phosphor 2.1.1 (MIT).

**The owner's ideas, checked:**

| Idea | Verdict | How, and the source |
|---|---|---|
| Floating pill tab bar | Used | Glass pill above the content, as in iOS 26 |
| Search by the tab bar | Used | Its own round button on the trailing side, as iOS 26 places a search tab |
| Animated icons | Used, once each | One short move when chosen; nothing loops |
| Shrinks as you scroll | Used | iOS 26 `tabBarMinimizeBehavior(.onScrollDown)` |
| Collapsing title | Used | Home: logo row folds, search docks. Bookings and You: large title into the bar |
| Swipe to switch tabs | Not used | Material: swiping the content doesn't move between bottom tabs. It would also fight the card rails and swipe-back. Tabs cross-fade instead |
| Long-press shortcuts | Used twice | Card preview menu (Apple context menus, three groups at most); app icon quick actions (`quick_actions` 1.1.0) |
| Bar becomes a menu | Used | Search button and bar grow into the search screen (Material container transform) |
| Side menu | Not used | Nielsen Norman Group: hidden navigation cuts how often people find it almost in half |
| Swipe back anywhere | Used | On pushed pages, as in iOS 26; not on the sideways row of times |

**Also added:**
- Pull to refresh draws the Ribbon B.
- Saving pops the heart with Undo.
- Your next booking sits at the top of Home.

**Built with:**
- `CustomScrollView` and a pinned `SliverPersistentHeader`.
- `UserScrollNotification` for the tab bar.
- `OpenContainer` and `FadeThroughTransition` from the `animations` package (2.1.1).
- `CupertinoContextMenu` or our own version of it.
- Our own full-width back gesture, because Flutter's built-in back swipe starts at the left edge.
- The Ribbon B painter for refresh.

### Business page and booking flow (proposed 2026-12-12)

Prototype: [BOTA Booking flow: interaction prototype](https://claude.ai/artifact/MeKY7ketMLExyTpjMCJrSS). Source: `docs/design/prototypes/booking.html`.

1. **Business page.** The photo with glass Back, Share and Save buttons; the name, rating and hours; Call, Directions, Share and Save; then services (each with a "+"), free times today, and the deposit and cancelling rule in plain words. A floating glass bar shows "From ETB 300" and Book.
2. **Choose a time (sheet).** It rises over the business page, which shrinks to 94% behind it. It has three parts: service chips, a 14-day strip (Today, Closed days struck through), and times grouped Morning, Afternoon and Evening. Whatever you tapped on the page (a service, a free time, Book) is already chosen. Your choices are black, as on Airbnb; violet is only for Continue. A fully booked or closed day offers "Next free: Mon 14, 9:30". Drag the handle down to close.
3. **Sign in, only now.** This is the Airbnb-style phone, code and name sheet described below. The code fills itself from the SMS and moves on; returning people skip the name.
4. **Review and pay.** "We're holding 10:30 for you for 9:59" (a 10-minute hold), then:
   - the booking card with Change;
   - the price lines: the service, "Deposit, pay now" and "Pay at the salon";
   - Pay with telebirr, CBE Birr or a bank card, all through Chapa, with the line "BOTA never sees your PIN or card number";
   - the exact cancelling deadline written out, or, under 24 hours, that the deposit can't be refunded;
   - a glass bar with "Pay ETB 120".
5. **Approve.** A sheet: "Approve in telebirr. We sent a request for ETB 120 to +251…". The Ribbon B is written in a loop (the same pen-line loader as pull to refresh), with a countdown and Cancel. It then shows "Approved. Confirming your payment…".
6. **Booked.** The sheet grows to the full screen. A violet circle springs in and the check draws. "You're booked", then the ticket (date, time, paid now, at the salon, a code to show), then Add to calendar, Directions, Share and Done.
7. **Failed payment.** "Payment didn't go through. Nothing was taken from your account. Your time is still held for 9:47." Buttons: Try again, and Pay another way.

**v2 changes (2026-12-12, owner feedback):**
- **Payment options are Chapa and telebirr only.** Chapa is live: its secure page takes telebirr, CBE Birr and bank cards. telebirr direct shows "Coming soon" until Ethio Telecom approves the merchant account. Paying has three steps: opening Chapa, finishing on Chapa, confirming. The real app shows the official Chapa and telebirr marks from their merchant kits.
- **Photos like Airbnb, but smaller.** One cover photo and up to four more (the space, recent work, the team) in a swipeable gallery with a counter, plus a round profile photo on the edge of the page. Provider sign-up asks for a profile photo, a cover photo and up to four more; until then the category's glass icon stands in.
- **VIP services.** The business switches a service to VIP and adds:
  - up to three perks (private room, senior stylist, home visit);
  - its own deposit, up to the full price;
  - optionally, a daily limit.

  VIP shows as a dark card above the other services, keeps a VIP tag in the time sheet, and lists its perks on Review. The provider screens come later.
- **Motion on every action:**
  - the "+" turns into a check;
  - the chosen day is a black pill that slides, and times slide in from that side;
  - the summary rolls to the new text;
  - ready buttons spring and a light sweeps across them;
  - typed characters pop in;
  - the code boxes turn green;
  - the hold ring empties;
  - the Pay button grows into the payment sheet;
  - booked spreads two rings and rolls in the code.

  All of it respects Reduce motion.
- Action icons (Call, Directions, Share, Save, Add to calendar) are solid glyphs in their colour gradient on a soft tint.

New on the server: the 10-minute hold on a chosen time, released if not paid; VIP flag, perks and per-service deposit; up to 5 business photos plus a profile photo.

### Colour limit (owner, 2026-12-12)

At most three colours: violet (and its tints), ink and greys, and white. Status uses violet tints, and warnings use neutral grey. Red only marks destructive actions and errors. Category icons keep their own colours. A new hue needs the owner's yes.

### Bookings tab (built 2026-12-13)

Built in `app/lib/screens/bookings_screen.dart`. Not built yet: Add to calendar (needs a calendar package), Call on the booking page (bookings carry no phone number), cancel reason chips (the server stores no reason), who cancelled (the server does not say), and the card growing into the booking page.

Prototype: `docs/design/prototypes/bookings.html`. Everything after "You're booked", with the money consequence said before the customer confirms. Rules follow the server as it is today.

1. **Upcoming.** A booking waiting for payment sits on top on a violet tint, with a ring that empties over the 15-minute hold (`PAYMENT_HOLD_MINUTES`) and Pay. The next confirmed visit is a large card: day, time, place, Directions and Add to calendar. The rest is a list with "in 2 days".
2. **Past.** Completed visits show five stars in the row; tapping one opens a short review (1 to 5 stars and an optional comment). Cancellations say who cancelled and what was refunded. A no-show shows "Deposit kept · I was there".
3. **Booking page.** The row grows into the page. It shows the status, date and time, the code to show at the business, a bar of the free-cancelling time left with the exact end, payment, and place with Call and Directions.
4. **Move.** A paid booking can be moved once, before free cancelling ends (`PATCH /me/bookings/:id`). The old time rolls to the new one and "Moved" appears. After that, the button explains why it can't move again.
5. **Cancel.** Early: "Your deposit comes back through Chapa, less Chapa's small fee." Late: "The deposit goes to the business. You won't pay the rest." There are optional reason chips. The status flips to Cancelled and the card folds out of Upcoming.
6. **No-show dispute.** "Were you there?" opens for 24 hours with a short note (`POST /me/bookings/:id/dispute`) and becomes "Under review".
7. **Empty state.** The calendar glass icon, one line, and Find a place.

Motion: the Upcoming/Past pill springs across and the lists slide the same way; the large title hands over to a glass bar; stars fill one by one; Reduce motion turns every move into a 150 ms fade.

### Provider sign-up (built 2026-12-13)

Built in `provider_onboarding_screen.dart`. The "Other" kind and premium services were added with the server on 2026-12-13. Phone sign-in before the first part is the existing customer sign-in.

Prototype: `docs/design/prototypes/provider.html`. Open listing: any business that works by appointment, no licence needed. There are three parts with a progress bar each, and Back and Next at the bottom (Airbnb host pattern):

1. **About your business.**
   - Kind of business: one tap on a glass icon. "Other" opens "What do you do?".
   - Name, area chips or "Another area" to type their own (stored as free text in `location`), street or landmark, and the phone from sign-in.
   - Hours: a switch per day and one time for all open days, with an optional lunch break.
   - How many customers at the same time (`capacity`).
2. **What you offer.**
   - Regular services: name, length and price.
   - A premium switch opens a second list with "What's included". Only then does the dark premium card appear on the page, and the live preview shows it.
   - The deposit: part of the price (10 to 100%) or a fixed amount. A live example in birr, the free-cancel window (12, 24 or 48 hours), and the rules in one grey box: BOTA keeps 10% of each deposit.
3. **Photos and go live.**
   - Where Chapa sends the money: a bank or telebirr, plus the account.
   - A profile photo, a cover and up to 4 more. Only the cover is required.
   - A review page with an Edit link on each part.
   - Go live with the pen-line B, then "You're on BOTA". The business is listed right away; the verified badge comes after BOTA's check.

New on the server: an "Other" category with its own name; a premium flag and included items on services.

**v2 (owner, 2026-12-12):**
- Sign-up with a phone number and SMS code comes first, using the same fields as the customer sign-in. One account: someone who already books skips it.
- Each part opens with an intro screen ("Step 1: Tell us about your business").
- **Payout is optional.** The button reads "Skip for now" until telebirr or a bank is picked. The review and the "You're on BOTA" screen remind the owner, and they can edit it any time in You › Business › Payout.
- Photos are laid out like the real page: the cover with the profile circle over its corner, then 4 more.
- Spacing and type match the customer side: 20 px margins, 30 px titles, 16 px body, 52 px pill buttons.

### Provider home (Today, Earnings and Business built 2026-12-13)

Built in `provider_today_screen.dart`, `provider_earnings_screen.dart`, `side_switch.dart` and `side_preference.dart`. Earnings comes from `GET /providers/me/earnings` (by the day each deposit was paid). Not built yet: the lunch break on the timeline and under Hours (the server stores no breaks).

Prototype: `docs/design/prototypes/provider-home.html`. **One app, two sides** (owner agreed): everyone starts as a customer. The You tab offers "List your business", which becomes "Switch to your business" once they have one. The switch writes the pen-line B, then shows the business tabs: Today, Earnings and Business. "Switch to booking" goes back, and the app opens on the side used last.

- **Today:**
  - A "Taking bookings" pill pauses new bookings (`acceptingBookings`).
  - A summary line, then a late customer with "Did they come?": They came, or No-show (allowed 15 minutes after the start). The no-show sheet says the deposit stays the business's (BOTA's 10% is taken once, when the customer books, never at no-show), and that the customer can dispute within 24 hours.
  - "Next up": Check in opens 15 minutes before the start, with the 4 code numbers or without them. Then Mark done.
  - "With you now", then a timeline with a now line and the lunch break, then "Earlier".
- **Earnings:** the business's share of deposits for the week or month as violet bars, where Chapa pays it (or "is waiting" with Add if payout isn't set), and recent deposits. Money paid at the place isn't counted. An earnings summary endpoint is **new on the server**.
- **Business:** the page preview, settings rows (services, hours, deposit, payout, photos, share) and "Switch to booking".

### Sign-in, Airbnb style (proposed 2026-12-11)

It replaces the old phone, code and profile screens.

1. **Phone.** A sheet slides up over the business page when someone taps Book. It has one grouped field (country, then phone number) and a violet Continue button. A note says the booking is held while they sign in.
2. **Code.** "Enter the code we sent by SMS to +251…". Six boxes that fill themselves from the SMS (Android SMS User Consent, iOS one-time-code autofill), a resend countdown, and Continue.
3. **Name, new accounts only.** First and last name in one grouped field (sent to the server as one name), the Terms and Privacy line, and "Agree and continue".

Returning people skip step 3, and everyone lands back on the business page they came from.

Demo: board "Sign-in, Airbnb style" on the canvas.

### In the app (Flutter, 2026-12-12)

The tokens above now live in `app/lib/design_system/`:
- `AppColors`: violet, ink and white. Success and info fold into violet; warning is grey.
- `AppTypography`: Inter, with the new roles `hero` 34, `screenTitle` 30, `sectionTitle` 22 and `button` 16.
- `AppMotion`: the emDec, emAcc and std curves, plus the snappy (0.5 s, bounce 0.15) and bouncy (0.4 s, bounce 0.3) springs.
- `AppTheme`: the Material theme built from these tokens.

Shared widgets live in `widgets/`: `BotaButton`, `GroupedFields`, `GlassSurface` and `BotaGlassIcon`.

The pen-line loader comes with the booking flow, where it is first used.

### You tab and settings (built 2026-12-13)

No separate prototype: built in the language of the approved Business tab (big title, soft violet icon tiles, the value under each name, hairlines, grey section words) so both sides of the app read as one. Order: who you are, the business card, Saved, Account, Settings (language, area, Reduce effects), Support, then sign out and delete. The guest's sign-in card is the only violet block on the tab; the business card is white with a hairline. Notification settings, Help, Edit name and the language and area sheets use the same parts (`lib/widgets/settings_parts.dart`).

## Experience rules

These apply to every screen.

**Nobody waits on a blank screen.**
- Skeleton placeholders in the shape of the real content, never a spinner on an empty page.
- Cached content shows first, then updates quietly.
- Actions update the screen at once (a favourite, a cancel request) and roll back with a message if the server refuses.
- Pull to refresh everywhere a list can change.

**Three kinds of waiting, each with its own look** (board "Loading states"):
1. **Logo loader**, only for full-screen waits of more than about 1 s (confirming a payment, signing in, opening a share link). The violet tile breathes and the check draws, fades and redraws. It always has a line of text saying what is happening.
2. **Skeleton**: lists and pages show grey shapes in the layout of the content, with a soft shimmer.
3. **Button dots**: an action being sent swaps its label for three pulsing dots, and the button can't be tapped twice. On success it turns into the result ("Booked").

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

### Owner decisions, 2026-12-11

- **Name:** BOTA is final.
  - The store app ID (now `com.example.ethio_booking`) can be set once the domain is known, because app IDs are written as a reversed domain.
  - The leftover "BookEthio" text in the app and in the legal pages gets replaced.
- **Light mode only at launch.** Dark mode comes after launch, once real users have given feedback.
- **No mascot for now.**
- **Logo:** the Ribbon B (see "Logo" above), chosen after four rounds.
- **First-run screens** (splash, story intro, welcome, sign-in) are engineered motion work, not plain pages. The old sign-in and code screens are replaced completely.

### How the redesign is run (owner, 2026-12-11)

1. **Phase A, UI:** every screen and its motion, for customers and providers. More animation and a more premium feel than the first drafts.
2. **Phase B, UX:** every state a person can be in, designed with psychology so nobody is ever unsure what is happening:
   - loading;
   - errors;
   - offline;
   - empty;
   - success;
   - waiting on someone else (a provider's answer, a payment).
3. **Logo before the first-launch screens,** because the splash and welcome film are built around it.
   - **The name's meaning:** ቦታ (bota) is Amharic for "place" or "spot". Booking a time is holding your spot.
   - **Round 1** (board "Logo concepts, round 1"): the spot, ቦ, booked, the dot.
   - **Round 2** (board "Logo, round 2"), after the owner asked for an idea rather than a picture, as with Apple (not a computer) and Airbnb (not a house):
     1. **Here:** a map pin drawn in one line whose point is a check, with a dot for "you". Place plus booked. As a loader, a segment travels around the pin. Recommended.
     2. **The b spot:** a bold lowercase b whose bowl holds a dot.
        - **Capital B version** (board "Logo, capital B"), asked for by the owner: one continuous line with a small top bowl and a bigger bottom bowl that holds the dot. As a loader, a segment runs along the B while the dot pulses.
     3. **Wordmark:** "bota" with the o as a spot, as Uber, Booking.com and Booksy do.
   - **Dropped, with reasons:** a ring with a lifted slot (reads as refresh), clock hands forming a check (identical to the "Confirmed" status icon), a doorway with a dot (reads as a gravestone), a bookmark with a check (the standard "saved" icon).
   - Every mark is drawn on a 100-unit grid, checked at 20 px, and doubles as the branded loader.
   - **Round 3** (board "Logo, round 3: capital B"): the owner kept the capital B and asked for completely new ideas and other fonts.
     1. **Two rooms:** a solid B with two round counters (negative space).
     2. **Two slots:** a B built from two stacked time slots; the bottom one holds the dot (booked).
     3. **The ribbon:** one ribbon folded into a B, the lower loop behind the stem in lighter violet `#D9C4F7`.
     4. **The ticket:** the B's waist becomes a tear line with perforation dots and a matching notch.
     5. **The serif B:** Fraunces with a full-stop dot.
   - **Final round** (board "Logo, final round"):
     - **ቦ + B ribbon** (recommended): the owner liked the ribbon and asked to combine it with the Amharic letter. The front layer is ቦ (bo), the first letter of ቦታ, drawn from its shape in Noto Sans Ethiopic: an arch whose short right leg ends in a ring. The ribbon folds behind in `#D9C4F7` and closes the shape into a Latin B, with the ring at the waist.
     - **No letter, no map:** Adey (the Meskel daisy, nine petals), the slot (a grid of time slots, one taken), Jebena (the coffee-ceremony pot).
   - **Twisted ribbon B** (board "Logo, twisted ribbon B"), from a reference image the owner supplied: one ribbon with two faces that twists at the waist into a small loop. Redrawn on the grid from four circles (radii 15.3, 19.5, 9.5, 10.5) and four guide lines. Stroke 8 at large sizes and 10 below 40 px. Colour pairs: violet and ink (recommended), violet and deep violet `#4A2384`, white and lavender on the app tile.
   - **Logo fonts compared** (all from Google Fonts, free for commercial and logo use): Inter, Geist, Sora, Space Grotesk, Bricolage Grotesque, Syne, Unbounded, Fraunces. The logo font is used only for the name; app text stays in Inter.

## Questions for the owner

1. **Domain:** which domain will BOTA use (for the app ID, share links and email)?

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
- [Labrecque and Milne (2012): Exciting red and competent blue](https://link.springer.com/article/10.1007/s11747-010-0245-y)
- [Elliot et al. (2009): red and avoidance](https://pubmed.ncbi.nlm.nih.gov/19223458/)
- [WCAG 1.4.1: use of colour](https://www.w3.org/WAI/WCAG22/Understanding/use-of-color.html)
- Booking app colours from Mobbin: [Fresha](https://mobbin.com/colors/brand/fresha.md), [OpenTable](https://mobbin.com/colors/brand/opentable.md), [ClassPass](https://mobbin.com/colors/brand/classpass.md), [Calendly](https://mobbin.com/colors/brand/calendly.md)
- [Design Week: DesignStudio's Bélo for Airbnb](https://www.designweek.co.uk/issues/july-2014/designstudio-creates-symbol-of-belonging-for-airbnb-rebrand/) and [Dezeen: Airbnb rebrand](https://www.dezeen.com/2014/07/16/airbnb-rebrand-designstudio/)
- [TidBITS: Rob Janoff explains the Apple bite](https://tidbits.com/2009/08/07/original-apple-logo-designer-explains-the-bite/)
- [Google Fonts FAQ: open-source licences, commercial use](https://developers.google.com/fonts/faq)
- [Flutter: material/motion.dart (durations and easing curves)](https://github.com/flutter/flutter/blob/master/packages/flutter/lib/src/material/motion.dart)
- [Flutter: SpringDescription.withDurationAndBounce](https://api.flutter.dev/flutter/physics/SpringDescription/SpringDescription.withDurationAndBounce.html)
- [WWDC23: Animate with springs](https://developer.apple.com/videos/play/wwdc2023/10158/)
- [GSAP is now free, including all plugins (Webflow, 2025)](https://webflow.com/blog/gsap-becomes-free)
- [Donny Wals: tab bars on iOS 26 with Liquid Glass](https://www.donnywals.com/exploring-tab-bars-on-ios-26-with-liquid-glass/)
- [Material: bottom navigation](https://material.io/components/bottom-navigation)
- [Material: motion, container transform](https://material.io/develop/android/theming/motion)
- [NN/g: hidden navigation on mobile](https://www.nngroup.com/articles/find-navigation-mobile-even-hamburger/)
- [MacRumors: iOS 26 swipe-back from anywhere](https://www.macrumors.com/2025/06/10/ios-26-tweaks-swipe-back-gesture/)
- [Apple HIG: context menus](https://developer.apple.com/design/human-interface-guidelines/context-menus)
- [Apple HIG: materials (Liquid Glass)](https://developer.apple.com/design/human-interface-guidelines/materials)
- [Phosphor icons core (MIT)](https://github.com/phosphor-icons/core)
- [Uber: the redesigned app](https://www.uber.com/newsroom/were-redesigning-the-uber-app-just-for-you)
- [Flutter blur cost on an old phone (flar's gist)](https://gist.github.com/flar/1cafb43533652e8e16ea224d93c8a1ec)
- [Airbnb 2025 Summer Release (services)](https://news.airbnb.com/product-releases/airbnb-2025-summer-release/)
- [pub.dev: quick_actions](https://pub.dev/packages/quick_actions), [animations](https://pub.dev/packages/animations)
- [Inter (Google Fonts)](https://fonts.google.com/specimen/Inter)
- [What font does Uber use? (WeFonts)](https://www.wefonts.net/what-font-does-uber-use/)
- [Apple HIG: layout and hit targets](https://developer.apple.com/design/human-interface-guidelines/layout)
- [Material Design: touch targets](https://m3.material.io/foundations/designing/structure)
- [NN/g: mobile tutorials](https://www.nngroup.com/articles/mobile-tutorials/)
- [Taplytics: Duolingo's delayed sign-up](https://taplytics.com/blog/duolingo-ab-test-onboarding/)
- [SVGator: mobile app animation examples](https://www.svgator.com/blog/mobile-apps-animation-examples/)
- [Machado, Oliveira and Fernandes (2009): a physiologically-based model for simulation of colour vision deficiency](https://www.inf.ufrgs.br/~oliveira/pubs_files/CVD_Simulation/CVD_Simulation.html)
- [OKLab colour space (Björn Ottosson)](https://bottosson.github.io/posts/oklab/)
- [Airbnb colours, community reconstruction (Mobbin)](https://mobbin.com/colors/brand/airbnb.md)
- [WCAG 2.2 contrast minimum](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html)
