# Business plan: costs, testers, what makes us different, marketing

Written 2026-12-08. Prices are estimates from public information; confirm each when paying.
Competitor research is in [MARKET.md](MARKET.md).

## 1. Costs

### One-time

| Item | Cost | Notes |
|---|---|---|
| Google Play developer account | $25 | Once, forever |
| Trade license, TIN, trade name | a few hundred to ~2,000 birr | Government fees; confirm at the office |
| Office address for the license | $0 to rent | A home address if accepted; otherwise a co-working desk or a shared office. **Could be the biggest cost; ask first.** |
| Printing: QR posters and stickers for 100 providers | ~5,000–10,000 birr | Shop-door posters, mirror stickers |
| Logo, app icon, store screenshots | $0 | Done in the UI/UX days |
| Mac for iOS builds | $0 | Borrowed. Backup: Codemagic free plan |

### Yearly

| Item | Cost |
|---|---|
| Apple Developer Program | $99 / year |
| Domain (.app or .com) | ~$12–20 / year |
| .et domain (optional, Ethio Telecom) | check price |

### Monthly

| Item | Cost | Notes |
|---|---|---|
| Server (API + database + HTTPS) | ~$6–12 | One small cloud server (2 GB RAM) |
| Database backups | ~$1–3 | Off-site copy, every night |
| SMS (login codes, reminders) | grows with users | Estimate ~1,000–2,000 birr/month at launch; ask AfroMessage / GeezSMS for current per-SMS price |
| Push notifications | $0 | Firebase Cloud Messaging is free |
| Error tracking | $0 | Sentry free plan |
| Email | $0 | Zoho Mail free plan, or Gmail |
| Chapa fees | ~2.5–3.5% of each payment | Taken from the payment, not paid upfront |

### Marketing (you control this)

| Item | Suggested start |
|---|---|
| Micro-influencers on TikTok / Instagram (10k–50k followers) | 3–5 people, paid per post or with free bookings |
| TikTok / Instagram / Telegram ads | small daily budget during Genna and Timket weeks |
| Street team (students) paid per active provider | e.g. 100–200 birr per provider who gets 3 real bookings |
| Launch promo: booking fee free | costs nothing upfront, only income you don't take yet |

### Totals

- **To launch:** about **$140–160** (Apple, Google, domain, first month of server) plus license fees and printing.
- **Every month after:** about **$10–15** for the server, plus SMS, plus whatever you spend on marketing.

### Paying with your cards

- Use the **Visa card** first for Apple and Google. The name on the card should match the name on the developer account.
- If it is declined, try the **Bybit card**. Crypto-backed cards sometimes work, sometimes not.
- Servers and domains usually accept both.

## 2. The Google Play testers (12 people, 14 days)

New personal Play developer accounts must run a **closed test with at least 12 testers who stay opted in for 14 days in a row** before the app can go public. (It was 20 testers; Google lowered it to 12. Confirm in Play Console when you start.)

**How to get them (best first):**

1. **Your first providers.** The salon owners, barbers and shop owners you sign up in your first area. They're your real users, and their feedback is gold.
2. **Their regular customers.** Each provider asks 2–3 loyal customers.
3. **Friends and family** with Android phones.
4. **University classmates and Ethiopian developer Telegram groups.** Developers often test each other's apps.

**Rules for getting it right:**
- **Recruit 20–25**, so at least 12 are still in after 14 days. People drop out.
- Each tester needs a **Gmail account** and an Android phone. They join from a link: the Play Store opt-in page, or a Google Group.
- They must **stay opted in all 14 days**. Ask them to open the app a few times and book something.
- Give them a simple feedback form or a Telegram group for bugs.
- **Don't buy fake testers.** When you apply for production, Google asks about the test and looks at real activity. Fake testers risk a rejection.

**Timing:** the 14 days count from when testers join. Start as soon as an Android test build exists (target: as soon as the backend is online). Google's public release will land a few days after Dec 23. **Apple has no such rule**, so iPhone can go public as soon as Apple approves.

**Way around it:** organization accounts (registered company + D-U-N-S number) don't have the tester rule, but getting a D-U-N-S number takes days to weeks. Good for later, too slow for now.

## 3. What makes us different: value for both sides

The lesson from the market: a booking calendar alone does not excite Ethiopian providers. BeQetero shut down for exactly that. So every feature must **make the provider money, save them work, or save the customer time.**

### For providers ("why I'd use it")

| Their real problem | What we give them |
|---|---|
| Customers book and don't show up | **No-show protection.** The customer pays a small fee to book; if they don't come, **the provider gets it.** |
| Phone ringing while they work (clippers in hand) | Bookings arrive in the app, later also in **Telegram**, with Accept/Decline. No calls. |
| No website, hard to be found | **A free web page for every business** (e.g. `app-name.app/abebe-salon`) with services, prices, hours, reviews and a Book button, plus a **QR code** for the door. |
| Posting on TikTok and Telegram but no way to book | **Their own booking link** to put in every post |
| Empty chairs on quiet days | Later: **"quiet hour" deals** (e.g. 20% off Tuesday 10–12) that we show to nearby customers |
| Paperwork, cost | **Free, no license, live in 5 minutes.** We set them up in person. |

### For customers ("why I'd book here instead of calling")

| Their real problem | What we give them |
|---|---|
| Waiting hours in line (Saturday barber, salons before holidays) | **A guaranteed time.** Later: **join the line from home** and get a ping when you're nearly next. |
| Calling and nobody answers | Book in 3 taps, instant confirmation, 24/7 |
| Not knowing the price until you arrive | **Prices shown upfront** |
| Not knowing if a place is good | **Real reviews**, only from people who actually booked and went |
| Forgetting the appointment | **Reminders** (push, SMS for the important ones) |
| Rebooking your regular barber | **"Book again"** in 2 taps |
| English apps, heavy data | **Amharic first**, light on data |

### What goes into v1 (by Dec 23) and what comes after

| v1 (launch) | January | Later |
|---|---|---|
| Book a time, instant confirmation | Join the line from home (live wait time) | Cinemas and hotels |
| Booking fee via Chapa + no-show protection | Telegram bot for providers | Mini app inside Telebirr / M-PESA |
| Prices upfront, real reviews | Referral codes | Quiet-hour deals |
| Reminders | Loyalty: 5th booking fee free | Provider subscriptions (optional) |
| Provider share link + QR + free web page | | |
| Promo switch (fee free at launch) | | |
| Amharic + English | | |

## 4. Marketing plan

**Phase 1: before launch (now → Dec 23). Providers first.**
- Pick **one area** (e.g. Bole or CMC) and **2–3 categories** (barbers, salons and beauty, plus one more).
- Sign up **50–100 providers in person.** Set them up yourself in 5 minutes; give each their QR poster and link.
- They become your Play Store testers too.
- Open a **Telegram channel** and a **TikTok account** now. Post the build journey ("building Ethiopia's no-waiting app").

**Phase 2: launch (Dec 23 → Jan 19). Ride the holidays.**
- Campaign: **"Book your Genna look. Skip the line."** Genna (Jan 7) and Timket (Jan 19) are the busiest weeks of the year for salons and barbers.
- **Booking fee free** during the launch.
- **3–5 micro-influencers** filming a booking: tap, arrive, no waiting.
- Providers post their booking link; QR posters on every door.

**Phase 3: grow (February →).**
- Referral codes, loyalty, the virtual line, the Telegram bot.
- Next area, then next categories.
- Then cinemas and hotels.

**TikTok content that works:** the Saturday line at a barber versus our user walking straight in; before and after; "a day in the life" of a provider; short Amharic how-tos.

## 5. How not to fail

| Risk | How we beat it |
|---|---|
| Empty app (no providers → no customers) | Supply first, one area, sign them up by hand. **Better 100 providers in one area than 100 spread across the city.** |
| Providers don't care (BeQetero's fate) | Lead with what makes or saves them money: no-show protection, free web page, new customers. Zero work for them. |
| Customers won't pay to book | The fee buys a **guaranteed slot with no waiting.** Free at launch, then small. The value is obvious on holiday rush days. |
| After the first visit, they call directly | Make repeat booking easier than calling: "Book again", reminders, loyalty. Accept some leakage. |
| Bad providers hurt trust | Reviews from real bookings, quick removal, support via Telegram |
| Running out of money | Costs ~$15/month. Grow on revenue. |
| Not knowing if it's working | Every week: active providers, bookings per week, repeat customers, no-show rate. If bookings don't grow for 3 weeks in a row, change something. |
| Legal | Correct license category; privacy policy; follow Ethiopia's 2024 personal data protection law |
