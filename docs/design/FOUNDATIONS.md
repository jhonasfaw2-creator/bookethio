# Design foundations

Status: **open**. Decisions are filled in as the owner answers the questions at the end. Nothing here is built yet.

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

**My recommendation: A · Buna.** It is the most Ethiopian without using the flag. It is warm and inviting, which suits a hospitality product. And no big booking app owns it, so BOTA would stand out. Its weak point is that orange can look like a warning, so status colours will be clearly separate.

## Questions for the owner

Answered one at a time. Each answer is written here before moving on.

1. **Colour direction:** A, B, C, or a mix (say which parts)?
2. **Light or dark:** one theme at launch, or light and dark both?
3. **Font personality:** rounded and playful (like Duolingo), or clean and sharp (like Airbnb and Apple)?
4. **Mascot:** none at launch (current assumption), or a character later?
5. **Motion level:** subtle everywhere, or big celebration moments (a booking confirmed, a first booking) with calm motion elsewhere?
6. **Logo:** the check-in-a-tile mark in the demos is a placeholder. Keep the idea, or wait for the final name?

## Decisions

None yet.

## Sources

- [Broeder and Snijder (2019): blue online environments and booking intention](https://econ.ubbcluj.ro/mid/journal/papers/2-1/Broeder%20and%20Snijder%20-%20MID%202019%202(1).pdf)
- [UserTesting: colour and conversion](https://usertesting.com/blog/color-ux-conversion-rates)
- [Flag of Ethiopia (Britannica)](https://www.britannica.com/topic/flag-of-Ethiopia)
- [Noto Sans Ethiopic (Google Fonts)](https://fonts.google.com/noto/specimen/Noto+Sans+Ethiopic/about)
- [Noto Sans Ethiopic variable weights (Fontsource)](https://fontsource.org/fonts/noto-sans-ethiopic/about)
- [Duolingo: character visemes in Rive](https://blog.duolingo.com/world-character-visemes)
- [Rive: Duolingo's Lily](https://rive.app/blog/duolingo-s-ai-powered-video-call-brings-lily-to-life)
- [WCAG 2.2 contrast minimum](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html)
