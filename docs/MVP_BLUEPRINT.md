# FajrClub — v1 & v1.1 MVP Blueprint

**Date:** December 5, 2026
**Builder Profile:** Solo first-time SwiftUI developer @ **10–15 hrs/week**
**Hard Catalyst:** **Ramadan 2027 (1448 AH)**
- New moon conjunction: Saturday, Feb 6, 2027 (15:56 UT)
- 1st Taraweeh: **Sunday evening, Feb 7, 2027**
- 1 Ramadan: **Monday, Feb 8, 2027** (±1 day depending on local sighting)
- Eid al-Fitr: ~March 9–10, 2027

**Two-Phase Ship Strategy:**
- **v1 App Store Live:** **January 15, 2027** (Silent-Mode Fajr `AlarmKit` + Local Prayer/Qibla + Ramadan Live Activities + Supabase MSA Clubs + RevenueCat/Superwall).
- **v1.1 App Store Update Live:** **Before February 8, 2027** (`FamilyControls` / `ManagedSettings` Salah & Fajr Doomscroll Shield + Accountability Partner Unlock Code).

---

## 1. Strategic & Technical Guardrails (Why This Scope Wins)

Every scope decision below prevents a documented failure mode for solo iOS launches:

1. **Decouple `FamilyControls` to v1.1:** Individual Apple Developer accounts routinely wait **2–4+ weeks** (or receive rejections) on `com.apple.developer.family-controls` (Distribution), and Apple requires *separate* requests for every extension bundle ID. Submitting all 4 entitlement requests on Day 1 while shipping v1 without `FamilyControls` guarantees we **cannot miss the Jan 15 launch window**.
2. **Cut `CKShare` Permanently from v1:** `SwiftData` only auto-syncs `.private` CloudKit databases—multi-user `CKShare` requires dropping down to raw `NSPersistentCloudKitContainer` / `CKSyncEngine` + `UICloudSharingController` (a Week-2 derailment). Simple **Supabase 6-character join codes** ship in 1–2 days and work cleanly across entire college MSAs.
3. **Respect `AlarmKit`'s Lock Screen Contract:** iOS 26 `AlarmKit` pierces Silent Mode and Focus without Critical Alert entitlements, *but* Apple mandates an unremovable system **Stop** button on the Lock Screen and does not allow custom interactive wake games on the Lock Screen. Solution: pair a custom `AppIntent` wake button (deep-linking into FajrClub's wake mission) with a **30-second re-ring failsafe** if the user dismisses early without completing the mission.
4. **Respect `ShieldConfiguration` / `ShieldAction` Limits (v1.1):** `ShieldConfigurationDataSource` renders only a static branded template (icon, title, subtitle, 2 buttons), and `ShieldActionDelegate` **cannot call `openURL`**. Design an honest, crisp 2-tap unlock (*Shield button → instant local notification / Lock Screen widget → FajrClub check-in or partner code → unshield*).
5. **Avoid the "Pay-to-Pray" Trap & Zero-AI Hardware Floor:** Competing Muslim blockers that paywall basic prayer features stall at <$200 MRR with 1-star reviews. Core prayer times, Qibla, basic Silent-Mode Fajr alarm, and 1 blocked app (v1.1) stay **free forever**. And skipping Apple Intelligence (`Foundation Models`) avoids breaking on the ~55–65% of active US iPhones (iPhone 13/14/base 15) without A17 Pro / 8GB RAM.

---

## 2. Exact v1 Scope (Target Live: Jan 15, 2027)

### Feature A — Silent-Mode Fajr Alarm (`AlarmKit` + `AppIntents`)
- **Automatic Daily Sync:** Pulls tomorrow's Fajr time (plus optional Suhoor offset: e.g., 30 / 45 / 60 min before Fajr) from local `Adhan-Swift` and schedules a rolling 7-day alarm queue refreshed on app open and via `BGAppRefreshTask`.
- **Silent-Mode & Focus Piercing:** Native iOS 26 `AlarmKit` playback with curated calm dawn tones and gentle-to-urgent ramp options.
- **Wake Mission + 30s Re-Ring Failsafe:**
  - Lock Screen presents custom `AppIntent` action (**"Start Wake Mission"**) alongside Apple's mandatory system Stop control.
  - Opening FajrClub starts the user's chosen mission:
    - *Free:* 1-tap **"I'm Awake for Fajr"** confirmation + gentle breath prompt.
    - *Pro:* **Morning Adhkar tap-through** (3-step Sunnah waking remembrance), **Barcode / Sink Photo** (scan bathroom toothpaste/soap barcode to prove you left bed), or **Quick Math Challenge** (3 arithmetic prompts).
  - **Failsafe:** If the user taps the system Stop button without completing the mission, FajrClub triggers a **30-second follow-up re-ring** until the mission is completed (capped safely with a clear emergency cancel inside the app).
- **Reviewer / User Test Mode:** A 1-tap **"Test Alarm in 5 Seconds"** button in Alarm settings lets users (and Apple App Review!) verify Silent-Mode wake behavior instantly.

### Feature B — 100% On-Device Prayer Times & Qibla (`Adhan-Swift` + `CoreLocation`)
- **Zero-Tracking Architecture:** One-shot `CLLocationManager` lookup computes latitude/longitude strictly in RAM (or allows manual city search) and calculates all 5 prayers + Sunrise/Dhuha/Midnight/Last Third locally via `Adhan-Swift`. **Coordinates never touch any server.**
- **Calculation Controls:** Supports ISNA (default US/Canada), MWL, Umm al-Qura, Egyptian, Karachi, Moonsighting Committee, plus Shafi'i (Standard) vs. Hanafi Asr madhhab, high-latitude rules, and per-prayer ±minute adjustments.
- **Haptic Qibla Compass:** Clean `CLHeading` magnetometer dial computing great-circle bearing to the Kaaba (`21.4225° N, 39.8262° E`) with crisp haptic tick + gold alignment ring when pointed within ±3°.
- **Local Prayer & Ramadan Log (`SwiftData`):** 1-tap check-ins for Fajr and daily Salah, streak counter, and 30-day Ramadan fasting/Fajr grid.

### Feature C — Lock Screen & Dynamic Island Live Activities (`ActivityKit` + `WidgetKit`)
- **Next-Prayer Countdown Live Activity:** Real-time Lock Screen banner and Dynamic Island compact/expanded pill counting down to the next Salah.
- **Ramadan Suhoor / Iftar Mode:** Toggleable fasting progress bar showing time remaining until **Suhoor cutoff (Fajr)** at night and **Iftar (Maghrib)** during daylight hours.
- **Widgets (`WidgetKit`):** Lock Screen circular/rectangular next-prayer countdown + Home Screen small/medium daily schedule and Fajr streak card.

### Feature D — MSA & Friend Streak Clubs (Supabase 6-Char Join Codes)
- **Zero Friction, Zero `CKShare`:** Uses Supabase Anonymous Auth (with optional Sign in with Apple for backup/restore) and 6-character uppercase join codes (e.g., `UNC27F`, `CHARL5`, `DUKE27`).
- **Minimal Postgres Schema (3 core tables + 1 affiliate table, all RLS-protected):**
  - `clubs`: `id`, `code` (unique 6-char), `name`, `campus_or_masjid`, `creator_user_id`, `created_at`
  - `club_members`: `club_id`, `user_id`, `display_name`, `current_streak`, `longest_streak`, `last_fajr_date`, `joined_at`
  - `fajr_checkins`: `id`, `user_id`, `club_id`, `local_date` (unique per user/club/day), `checked_in_at`
  - `affiliate_codes`: `code` (uppercase), `partner_name`, `partner_type` (`msa` | `creator` | `masjid`), `is_active`
- **Social Proof Without Noise:** Shows *"18/25 awake for Fajr today"* pulse, club streak leaderboard, and a clean iOS Share Sheet invite card with club code + App Store link. No open chat feeds (eliminates moderation burden and App Store Guideline 1.2 UGC review friction!).

### Feature E — Monetization, Onboarding & MSA Affiliate Attribution (`RevenueCat` + `Superwall`)
- **Multi-Page Superwall Onboarding Quiz:** High-intent, respectful 5-step flow capturing Fajr consistency pain point, Ramadan goal, preferred wake mission, optional MSA/creator code, and tailored paywall.
- **Typed `affiliate_code` System (Supports 150+ MSAs with 1:1 StoreKit Pricing):**
  - User enters an MSA or creator code (e.g., `UNCMSA`, `NCSU27`, `MCC27`) during onboarding or in Settings.
  - App normalizes the code, validates against Supabase `affiliate_codes` (`discount_percent = 0`, `iftar_share_percent = 20` in v1 so every plan matches StoreKit `Product.displayPrice` 1:1 with zero Guideline 3.1.2(c) / Promotional Offer new-subscriber friction), and saves `affiliate_code` as a **RevenueCat Subscriber Attribute**.
  - Every month, export RevenueCat subscriber revenue grouped by `affiliate_code` and donate **20% of net proceeds** directly to that MSA's Ramadan Iftar fund.

---

## 3. Exact v1.1 Scope (Target Live: Before Mon Feb 8, 2027)

*Shipped as an over-the-air App Store update as soon as Apple approves all 4 `com.apple.developer.family-controls` Distribution entitlements (applied Day 1).*

1. **Salah & Fajr Doomscroll Shield (`FamilyControls` + `ManagedSettings` + `DeviceActivity`):**
   - Individual authorization (`AuthorizationCenter.shared.requestAuthorization(for: .individual)`).
   - Native `FamilyActivityPicker` to select distracting apps/categories (TikTok, Instagram, Reels, X, YouTube).
   - Two core schedules:
     - **Salah Focus Window:** Auto-shields chosen apps for a user-set window (e.g., 10–20 min from Adhan) until the user checks off their prayer in FajrClub.
     - **Pre-Fajr Bedtime Shield:** Shields doomscroll apps from bedtime (e.g., 11:00 PM) until Fajr wake-up so users actually sleep in time for Fajr.
2. **Honest 2-Tap Shield Unlock Flow:**
   - Branded static `ShieldConfiguration` screen (*"Time for Fajr — Lock in for 5 minutes"*, buttons: **"I'm Ready to Pray"** / **"Keep Focused"**).
   - Tapping **"I'm Ready to Pray"** in `ShieldActionDelegate` triggers an immediate local notification (since Apple blocks `openURL` from shield extensions); tapping the notification opens FajrClub to complete check-in and clear `ManagedSettingsStore.shield`.
3. **Accountability Partner Unlock Code (Pro):**
   - Optional strict mode where early bypass requires entering a rotating 4-digit code generated by a club accountability partner (plus 1 daily emergency override to prevent lockout frustration).

---

## 4. Free vs. Pro Split ("Anti-Pay-to-Pray" Pricing)

| Capability | Free Forever | FajrClub Pro |
|---|---|---|
| Ad-free, 100% local prayer times (`Adhan-Swift`) | Included | Included |
| Qibla compass + all calculation methods / madhhabs | Included | Included |
| Basic Silent-Mode Fajr `AlarmKit` alarm (1 alarm + tap wake) | Included | Included |
| Daily Salah check-in + basic Lock Screen countdown widget | Included | Included |
| Join 1 friend/MSA club (view daily pulse & streak) | Included | Included |
| Salah Shield *(v1.1)* | **1 blocked app** | **Unlimited apps & categories** |
| Custom Wake Missions (Adhkar, Barcode/Sink scan, Math) + 30s re-ring failsafe | — | Included |
| Suhoor, Tahajjud & all 5 prayer Silent-Mode schedules | — | Included |
| Dynamic Island & Ramadan Suhoor/Iftar Live Activities | — | Included |
| Create/lead unlimited MSA clubs + streak freeze + full Ramadan analytics | — | Included |
| Accountability Partner strict unlock code *(v1.1)* | — | Included |

### Pricing Tiers & Unit Economics (Apple Small Business Program — 15% Fee)
- **Annual (Default Highlighted):** **$29.99 / year** with **7-day Free Trial** (`~$2.50/mo` | Net after 15% Apple fee: **`$25.49/yr`**; with MSA/creator code applied: **`$5.10/student` donated to the chapter's Ramadan Iftar fund**, net to founder **`$20.39/yr`**).
- **MSA / Creator Code Attribution (v1):** `discount_percent = 0` across all plans (`$29.99/yr`, `$3.99/wk`, `$59.99` lifetime) so displayed prices always match StoreKit `Product.displayPrice` 1:1 while attributing **20% of net proceeds** to the partner MSA's Ramadan Iftar fund.
- **Ramadan Pass (Weekly):** **$3.99 / week** (captures high-intent Ramadan fasters who resist annual plans; Net: `$3.39/wk`).
- **Lifetime (One-Time IAP):** **$59.99** (converts subscription-averse Muslim users; Net: `$50.99`).

---

## 5. Screen-by-Screen Flow (6 Core Screens)

1. **Onboarding & Superwall Quiz (First Launch Only)**
   - Value promise (*"Wake up for Fajr — even on Silent Mode"*) → 2-question Fajr/Ramadan quiz → Location permission (with privacy note + manual city option) & Calculation Method preview → Notification + `AlarmKit` permission priming → Optional MSA / Creator code input → Superwall Paywall (7-day trial CTA + visible *"Continue Free"*).
2. **Today (Home Dashboard)**
   - Dark-dawn editorial hero card: active countdown to next prayer (and Ramadan Suhoor/Iftar progress bar when enabled), quick Fajr alarm status pill (*"Fajr 5:34 AM • Silent-Mode Armed"*), clean 5-prayer list with 1-tap check-ins, and streak badge.
3. **Fajr Alarm & Wake Mission**
   - Toggle Fajr + Suhoor alarms, choose offset (e.g., 15 min before Fajr / at Adhan), pick Wake Mission + 30s re-ring failsafe, sound picker, **"Test Alarm in 5s"** button, and the full-screen active Wake Mission sheet when triggered.
4. **Qibla & Ramadan Tracker**
   - Segmented top toggle: **Qibla** (smooth rotating compass dial, degrees to Kaaba, calibration hint, haptic lock) & **Tracker** (30-day Ramadan Fajr + fasting heatmap grid powered by local `SwiftData`).
5. **Clubs (MSA & Friends)**
   - Join via 6-char code or create a club, daily *"Awake for Fajr Today"* completion bar, streak leaderboard, 1-tap *"I'm Awake"* check-in sync, and Share Sheet invite card.
6. **Shield *(v1.1)* & Settings**
   - **v1:** Calculation method, Asr madhhab, manual minute offsets, Live Activity controls, Enter MSA/Creator Code, Manage Subscription / Restore Purchases, Delete Club Data, Privacy Policy / Terms / Support links, plus a crisp *"Salah Focus Shield — Shipping Before Ramadan"* preview card.
   - **v1.1:** Dedicated **Focus Shield** section with `FamilyActivityPicker`, Salah Window & Bedtime Shield toggles, and Accountability Partner strict unlock.

---

## 6. Realistic 6-Week Build & Pre-Ramadan Launch Calendar (10–15 hrs/wk)

| Week | Dates | Focus & Concrete Deliverables | Hrs |
|---|---|---|---|
| **Week 1** | **Dec 6 – Dec 12** | **Day-1 Apple Admin + Core Prayer Engine:** Enroll in Apple Developer & Small Business Program; register all 5 Bundle IDs; **submit all 4 `FamilyControls` Distribution requests**; scaffold Xcode project (`FajrClub` + `FajrClubWidgets`); integrate `Adhan-Swift` + `CoreLocation` + Qibla compass + `SwiftData` models; build **Today** and **Qibla** screens. | 12–15 |
| **Week 2** | **Dec 13 – Dec 19** | **Silent-Mode `AlarmKit` + Wake Missions:** Integrate `AlarmKit` + `AppIntents` lock-screen button; implement rolling 7-day Fajr/Suhoor scheduler (`BGAppRefreshTask`); build Wake Missions (Tap, Adhkar, Barcode, Math) + 30s re-ring failsafe + 5-sec Test Alarm button; stress-test on physical iPhone in Silent Mode & Sleep Focus. | 12–15 |
| **Week 3** | **Dec 20 – Dec 26** | **Live Activities + Widgets + Supabase Clubs:** Build `ActivityKit` Lock Screen & Dynamic Island countdowns (Next Prayer + Ramadan Suhoor/Iftar); add Lock/Home widgets; provision Supabase Postgres + RLS (`clubs`, `club_members`, `fajr_checkins`, `affiliate_codes`); build **Clubs** tab with 6-char join codes & Share Sheet invite cards. *(Check `FamilyControls` status on Dec 20.)* | 12–15 |
| **Week 4** | **Dec 27 – Jan 2** | **Monetization + Onboarding + Polish:** Configure App Store Connect products (Annual w/ 7-day trial, Weekly Ramadan Pass, Lifetime); integrate `RevenueCat` + `Superwall`; build 5-step onboarding quiz + typed `affiliate_code` (20% MSA Iftar fund share) flow; wire Privacy Policy / Terms / Support links; add Delete Club Data & Restore Purchases; polish dark-dawn UI & haptics. | 12–15 |
| **Week 5** | **Jan 3 – Jan 9** | **TestFlight Pilot + Hardening:** Ship v1 to TestFlight; run 20–50 user beta with UNC MSA & MCC Charlotte; test timezone/DST edge cases, Silent-Mode audio reliability across iPhone models, StoreKit sandbox purchases/trials/restores; generate crisp App Store screenshots + preview clip. | 10–14 |
| **Week 6** | **Jan 10 – Jan 16** | **App Store Review & v1 Public Launch:** Submit v1 to App Store Review by **Jan 10–11** (leaves 4–5 days buffer for metadata/review revisions); **v1 LIVE by Jan 15, 2027**! Kick off Wave 1 MSA outreach immediately upon live link. | 10–12 |
| **Weeks 7–8** | **Jan 17 – Jan 31** | **v1.1 `FamilyControls` Salah Shield + Growth Blitz:** Once Apple approves all 4 `FamilyControls` entitlements, add `FajrClubMonitor`, `FajrClubShieldConfig`, and `FajrClubShieldAction` targets; implement Salah Window + Bedtime Shield + 2-tap unlock + Partner Code; TestFlight & submit **v1.1 by Jan 31**. | 12–15 |
| **Week 9** | **Feb 1 – Feb 8** | **v1.1 Live & Ramadan Kickoff Surge:** v1.1 live before **Sun Feb 7 (1st Taraweeh)** & **Mon Feb 8 (1 Ramadan)**; support MSA chapter signups, track RevenueCat conversion & `affiliate_code` leaderboards, monitor crash-free rate daily. | 10–12 |

### Explicit "NOT in v1" Scope Cuts (Protect the Jan 15 Ship Date)
- No `FamilyControls` in v1 (cleanly deferred to v1.1).
- No `CKShare` / CloudKit shared zones (replaced by Supabase 6-char join codes).
- No Apple Watch app, no Quran audio/mushaf reader, no open social chat/comments, no Android build, no Apple Intelligence / cloud LLM features.

---

## 7. MSA Cold-Outreach & Ramadan 2027 Distribution Plan

**Unfair Distribution Edge:** Direct local roots (UNC + MCC Charlotte) plus cold outreach to **150+ university MSAs** right when boards are planning Ramadan Iftar budgets and campus challenges.

- **The Irresistible MSA Pitch:**
  - *"We built a 100% ad-free, zero-tracking Fajr wake-up & Ramadan app (`FajrClub`) with a private 5 AM Fajr streak leaderboard for your MSA. Your chapter gets a custom code (`[SCHOOL]27`) — students get a 7-day free trial of Pro, and **20% of all net proceeds go directly to your MSA's Ramadan Iftar Fund**."*
- **Execution Milestones:**
  1. **Dec 15 – Dec 22:** Scrape & verify 150+ US/Canada MSA executive emails & Instagram handles (prioritizing NC/Southeast: UNC, NC State, Duke, UNCC, Wake Forest, UVA, VT, UMD, Georgia Tech, UF, plus top large MSAs like UMich, UT Austin, Rutgers, UTD, UIC).
  2. **Jan 5 – Jan 12:** Seed **Pilot Cohort** (UNC MSA + MCC Charlotte youth group) on TestFlight; record 20-second vertical demo showing iPhone in Silent Mode + Sleep Focus ringing loudly for Fajr and unlocking via Morning Adhkar mission.
  3. **Jan 16 – Jan 25 (Wave 1):** Launch personalized cold email + IG DM blitz to all 150+ MSAs with live App Store link, 20-sec demo, and pre-reserved chapter club codes. Target: **15–30 partnered MSAs** locked in before Feb 1.
  4. **Jan 26 – Feb 6 (Wave 2):** Send follow-ups + ready-to-post MSA Instagram Story graphics & Jumu'ah QR flyers; post daily founder-led Ramadan prep Reels/TikToks (*"Day X of building a silent-mode Fajr alarm before Ramadan"*).
  5. **Feb 7 – Feb 14 (Ramadan Week 1):** Publish live campus FajrClub leaderboard updates (most consistent MSAs), celebrate first Iftar-fund payout milestones, and convert weekly Ramadan Pass trials into Annual plans.
