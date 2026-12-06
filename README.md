# FajrClub (Private iOS Engineering Repository)

> **Wake up for Fajr. Lock in for Ramadan.**
> Privacy-first native iOS app featuring Silent-Mode Fajr `AlarmKit` wake-up (with custom dawn tones, Tahajjud & 5-prayer schedules, and Barcode/Dhikr/Wudu/Math wake missions), 100% on-device prayer times & Qibla, Lock Screen & Dynamic Island Ramadan countdowns, Supabase MSA & friend streak clubs, and Apple-approved `FamilyControls` Salah & Pre-Fajr Focus Shield.

- **Repository Visibility:** Private commercial source (`fayadhkader-design/fajrclub`)
- **Public Showcase & Legal Hub:** [`fayadhkader-design/FajrClub-Web`](https://github.com/fayadhkader-design/FajrClub-Web) → [fayadhkader-design.github.io/FajrClub-Web](https://fayadhkader-design.github.io/FajrClub-Web/)
- **Key Milestones:**
  - **v1 App Store Launch Target:** January 15, 2027
  - **v1.1 Salah Shield Target:** Before Monday, February 8, 2027 (**1 Ramadan 1448 AH**; 1st Taraweeh Sunday evening Feb 7, 2027)

---

## Product Vision & Non-Negotiables

Most Muslim prayer apps suffer from two chronic failures: aggressive ad networks / location data brokers, and Fajr alarms that silently fail when iOS is on Silent Mode or Focus. FajrClub is built around three core principles:

1. **Silent-Mode Fajr Reliability (`AlarmKit`):** Uses iOS 26's native `AlarmKit` to pierce Silent Mode and Focus without requiring restricted Critical Alert entitlements, paired with an App Intent wake mission and a 30-second anti-snooze re-ring failsafe.
2. **Anti-Pay-to-Pray Privacy Pledge:** Zero ads, zero data brokers, and GPS coordinates **never leave the device**. Ad-free local prayer times, Qibla compass, basic Silent-Mode Fajr alarm, and 1 shielded app (in v1.1) stay **free forever**.
3. **Community Accountability Built for Ramadan 2027:** Frictionless 6-character join-code MSA & friend Fajr streak clubs with a 20% net revenue share donated back to participating university MSA Ramadan Iftar funds.

---

## Native iOS 26/27 Architecture & Stack

| Layer | Technology | Engineering Guardrail |
|---|---|---|
| **UI & App Shell** | SwiftUI (iOS 26+ baseline), `@Observable`, Swift Concurrency | 100% native Apple surfaces (Guideline 4.2); zero third-party UI kits. |
| **Prayer & Qibla Engine** | `Adhan-Swift` + `CoreLocation` (`CLHeading`) | 100% offline astronomical calculation; coordinates stay strictly on-device. |
| **Silent-Mode Fajr Alarm** | `AlarmKit` + `AppIntents` | Pierces Silent Mode/Focus. Because iOS mandates an unremovable Lock Screen Stop button, wake missions launch via custom App Intent + a 30s re-ring failsafe. |
| **Live Surfaces** | `ActivityKit` + `WidgetKit` | Lock Screen & Dynamic Island countdowns for next prayer and Ramadan Suhoor/Iftar. |
| **Local Storage** | `SwiftData` | Local device persistence (and optional `.private` iCloud sync only). **No `CKShare`** — SwiftData does not natively support shared CloudKit zones. |
| **MSA & Friend Clubs** | Supabase (`supabase-swift`, Postgres + RLS) | 6-char join codes (`UNC27F`), anonymous/display-name streak check-ins, zero GPS stored. |
| **Salah Shield** | `FamilyControls`, `ManagedSettings`, `ManagedSettingsUI`, `DeviceActivity` | **Apple Distribution approved (`HYFS29RHUV`) & embedded across all 4 Screen Time targets** (`.monitor`, `.shield-config`, `.shield-action`) with 2-tap unlock notification & offline rotating Accountability Partner codes. |
| **Monetization & Paywalls** | `RevenueCat` (StoreKit 2) + `Superwall` | Multi-page onboarding quiz paywall + typed `affiliate_code` subscriber attribute (20% net MSA Ramadan Iftar fund share; matches StoreKit `Product.displayPrice` 1:1). |
| **On-Device AI** | **Intentionally omitted in v1/v1.1** | Apple Intelligence (`Foundation Models`) excludes ~55–65% of active US iPhones (iPhone 13/14/base 15). Deterministic Swift delivers ~$0 marginal COGS on every iOS 26 device. |

---

## Local Development Requirements

- **Xcode:** `Xcode 26.6` (Build `17F113`) — verified installed locally
- **SDK:** `iOS 26.5 SDK` (`iphoneos26.5`) — verified installed locally
- **Package Manager:** Swift Package Manager (SPM) only — no CocoaPods or Carthage
- **Physical Device Requirement:** An iOS 26+ iPhone is required to validate `AlarmKit` silent-mode bypass, Dynamic Island Live Activities, magnetometer Qibla alignment, StoreKit Sandbox purchases, and v1.1 `FamilyControls` shielding.

---

## Repository Structure (v1 Xcode Project Ready)

Built and verified with **Xcode 26.6 (`Build 17F113`)** against **iOS 26.5 SDK** (`Swift 6.0`, deployment target `iOS 26.0+`), with **6 native targets** (`FajrClub`, `FajrClubWidgets`, `FajrClubMonitor`, `FajrClubShieldConfig`, `FajrClubShieldAction`, `FajrClubTests` — **23/23 tests passing**) and zero external package bloat:

```text
fajrclub/
├── .gitignore
├── README.md
├── project.yml                         # XcodeGen-compatible declarative target spec
├── FajrClub.xcodeproj/                 # Native Xcode project + shared FajrClub scheme (StoreKit wired)
├── Config/
│   ├── Base.xcconfig                   # Single-line APP_BUNDLE_ID & APP_GROUP_ID override
│   └── Secrets.xcconfig.example        # Copy to gitignored Config/Secrets.xcconfig for Team ID & public keys
├── Shared/                             # Shared across FajrClub, FajrClubWidgets & FajrClubTests
│   ├── AppConstants.swift              # App Group, legal URLs, StoreKit product IDs, xcconfig readers
│   ├── PrayerModels.swift              # Prayer, CalculationMethod, AsrMadhhab, HighLatitudeRule, WakeMissionType
│   ├── PrayerEngine.swift              # Pure-Swift NOAA/Adhan astronomical engine + Qibla + Ramadan 1448 AH math
│   ├── FajrActivityAttributes.swift    # ActivityKit attributes (Next Prayer + Ramadan Suhoor/Iftar progress)
│   ├── FajrAlarmMetadata.swift         # AlarmKit AlarmMetadata + AppGroup failsafe state store
│   ├── FajrAppIntents.swift            # LiveActivityIntent: StartWakeMissionIntent + 30s AlarmStoppedFailsafeIntent
│   └── SharedScheduleSnapshot.swift    # Offline WidgetKit timeline snapshot via App Group
├── FajrClub/                           # Main SwiftUI iOS 26.0+ App target ($(APP_BUNDLE_ID))
│   ├── App/                            # FajrClubApp, AppState, RootTabView (BGAppRefreshTask + SwiftData)
│   ├── Core/
│   │   ├── DesignSystem/               # FajrTheme (#090C12 obsidian, #E5A952 horizon gold, #34D399 emerald)
│   │   ├── Persistence/                # DailyPrayerLog (@Model), StreakCalculator, UserPreferencesStore
│   │   └── Services/                   # LocationQiblaService, FajrAlarmService (AlarmKit), LiveActivityService,
│   │                                   # SubscriptionService (StoreKit 2 + affiliate_code), ClubService (Supabase/Local)
│   ├── Features/                       # Onboarding, Today, Alarm (+ WakeMissionSheet), Qibla, Clubs, Paywall, Settings
│   └── Resources/                      # Assets.xcassets (AppIcon), Info.plist, Entitlements, PrivacyInfo.xcprivacy, FajrClub.storekit
├── FajrClubWidgets/                    # WidgetKit + ActivityKit + AlarmKit Live Activity extension ($(APP_BUNDLE_ID).widgets)
├── FajrClubTests/                      # 16 XCTest unit tests (astronomy, Qibla, clubs, affiliates, streaks, snapshots)
├── supabase/
│   └── schema.sql                      # Postgres schema, RLS policies, atomic RPCs & starter MSA affiliate codes
├── scripts/
│   └── generate_xcodeproj.py           # Deterministic Xcode project generator
└── docs/
    ├── MVP_BLUEPRINT.md                # Complete v1 (Jan 15) + v1.1 (pre-Feb 8) product & build plan
    └── DAY1_APPLE_CHECKLIST.md         # Apple Developer, FamilyControls, RevenueCat, Superwall & Review runbook
```

### Quickstart Build & Test

1. **Optional signing & API keys (for physical iPhone / live Supabase):**
   ```bash
   cp Config/Secrets.xcconfig.example Config/Secrets.xcconfig
   # Edit Config/Secrets.xcconfig to set DEVELOPMENT_TEAM, APP_BUNDLE_ID (optional),
   # SUPABASE_URL, SUPABASE_ANON_KEY, REVENUECAT_PUBLIC_IOS_KEY, SUPERWALL_PUBLIC_API_KEY
   ```
   *(Works 100% out-of-the-box in Simulator without creating `Secrets.xcconfig` — includes `FajrClub.storekit` local purchases and pre-seeded `DEMO27` / `UNCMSA` clubs.)*
2. **Build & run unit tests from terminal:**
   ```bash
   xcodebuild -project FajrClub.xcodeproj -scheme FajrClub -destination 'generic/platform=iOS Simulator' build
   xcodebuild -project FajrClub.xcodeproj -scheme FajrClub -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
   ```
3. **Provision Supabase Clubs (when ready for TestFlight):**
   - Paste `supabase/schema.sql` into your Supabase SQL Editor and enable Anonymous Sign-Ins under Auth → Providers.

---

## Security & Secret Hygiene Rules

1. **Zero Secrets in Git:** Never commit `.env`, `Secrets.xcconfig`, `.p8` App Store Connect keys, `.p12` certificates, `.mobileprovision` profiles, RevenueCat secret API keys, or Supabase `service_role` keys.
2. **Client Config Pattern:** Store client-safe public keys (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `REVENUECAT_PUBLIC_IOS_KEY`, `SUPERWALL_PUBLIC_API_KEY`) only in a gitignored `Config/Secrets.xcconfig` copied from a committed `Config/Secrets.xcconfig.example`, referenced via `Info.plist` build variables.
3. **Supabase RLS Mandatory:** Every Postgres table (`clubs`, `club_members`, `fajr_checkins`, `affiliate_codes`) must have Row-Level Security enabled and tested before the first TestFlight build. Never bundle `service_role` credentials in the app.
4. **Strict Location Privacy:** `CLLocation` coordinates are consumed exclusively in-memory by `Adhan-Swift` and `CoreLocation` Qibla math; never log coordinates to analytics, crash reports, or Supabase.
5. **Pre-Push Sanity Check:** Run `git status` and `git diff --cached` before every commit/push, and verify the remote remains private (`fayadhkader-design/fajrclub`).

---

## Documentation Index

- **[docs/MVP_BLUEPRINT.md](docs/MVP_BLUEPRINT.md)** — Full v1 & v1.1 scope, Free vs. Pro split, 6-screen UX flow, 6-week solo build calendar (Dec 6 → Feb 8, 2027), and MSA outreach milestones.
- **[docs/DAY1_APPLE_CHECKLIST.md](docs/DAY1_APPLE_CHECKLIST.md)** — Day-1 Apple Developer & Small Business Program setup, 5-target Bundle ID architecture, multi-extension `FamilyControls` submissions, RevenueCat/Superwall affiliate config, and App Store Review compliance checklist.
