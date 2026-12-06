# FajrClub — Day-1 Apple & Launch Operations Checklist

**Start Date:** December 5–6, 2026
**Goal:** Eliminate every Apple administrative and entitlement bottleneck on Day 1 so **v1 ships by January 15, 2027** and **v1.1 (`FamilyControls` Salah Shield) lands before Ramadan (Monday, February 8, 2027)**.

---

## 1. Apple Developer & Small Business Program (Do Today: Dec 5–6)

- [ ] **Enroll in Apple Developer Program ($99/yr)** at `https://developer.apple.com/programs/enroll/`
  - Enable Two-Factor Authentication on your Apple ID.
  - Enroll as an **Individual** today for instant start (do not stall Day 1 waiting on LLC/DUNS paperwork).
  - *Escalation Note:* Apple occasionally takes 2–4+ weeks on Individual `FamilyControls` Distribution requests. Because v1.1 is decoupled from v1, this cannot delay Jan 15 launch; if still stalled at Day 21, evaluate upgrading to an Organization (LLC + DUNS) account.
- [ ] **Complete Paid Applications Agreement (App Store Connect → Business)**
  - Sign Paid Applications Agreement, submit US W-9 tax form, and add bank routing/account details immediately.
  - *Why Day 1:* StoreKit 2 products will **not** return in Sandbox or TestFlight until the Paid Applications Agreement is active!
- [ ] **Apply for Apple Small Business Program (15% Commission)**
  - Submit immediately at `https://developer.apple.com/app-store/small-business-program/` once Developer membership activates.
  - Cuts Apple's take rate from **30% → 15%** on the first $1M/year in proceeds.

---

## 2. Bundle ID & App Group Architecture

> **Pick ONE final reverse-DNS prefix before creating IDs (Bundle IDs cannot be renamed).**
> Example below uses `com.fajrclub.app` — swap uniformly to `com.fayadhkader.fajrclub` if you prefer your personal namespace.

- [ ] **Create Shared App Group:** `group.com.fajrclub.app`
  - Shared across all 5 targets so `Adhan-Swift` prayer schedules, active Fajr alarm state, Ramadan toggle, and v1.1 shield flags stay synced across the app, widgets, and extensions.
- [ ] **Register All 5 Explicit Bundle IDs in Apple Developer Portal (Certificates, Identifiers & Profiles → Identifiers):**

| # | Target Name | Explicit Bundle ID | Ship | Capabilities to Enable |
|---|---|---|---|---|
| 1 | `FajrClub` (Main App) | `com.fajrclub.app` | **v1** | App Groups, Push Notifications, Background Modes *(+ FamilyControls in v1.1)* |
| 2 | `FajrClubWidgets` (Widgets + Live Activities) | `com.fajrclub.app.widgets` | **v1** | App Groups |
| 3 | `FajrClubMonitor` (`DeviceActivityMonitor`) | `com.fajrclub.app.monitor` | **v1.1** | App Groups *(+ FamilyControls Distribution)* |
| 4 | `FajrClubShieldConfig` (`ShieldConfiguration`) | `com.fajrclub.app.shield-config` | **v1.1** | App Groups *(+ FamilyControls Distribution)* |
| 5 | `FajrClubShieldAction` (`ShieldAction`) | `com.fajrclub.app.shield-action` | **v1.1** | App Groups *(+ FamilyControls Distribution)* |

- [ ] **Create App Store Connect App Record (`FajrClub`)**
  - Bind to `com.fajrclub.app`, primary language English (U.S.), SKU `FAJRCLUB_IOS_01`.
  - *Why Day 1:* Having an existing App Store Connect listing ready strengthens your `FamilyControls` entitlement review and lets you configure StoreKit products early.
- [ ] **Note on `AlarmKit` (iOS 26+):**
  - `AlarmKit` does **not** require a restricted entitlement request (unlike legacy Critical Alerts). Simply add `NSAlarmKitUsageDescription` in `Info.plist` explaining why FajrClub needs alarm access to wake users reliably for Fajr even in Silent Mode.

---

## 3. CRITICAL DAY-1 TASK: Submit `FamilyControls` (Distribution) for EVERY Bundle ID

> **Hidden Apple Trap (Verified Late 2026):** `com.apple.developer.family-controls` (Development) works locally in Xcode, **but TestFlight and App Store builds fail code-signing unless Apple approves `com.apple.developer.family-controls` (Distribution) separately for EVERY bundle ID that imports FamilyControls / ManagedSettings / DeviceActivity.**

Submit **4 separate requests** today at `https://developer.apple.com/contact/request/family-controls-distribution`:

- [ ] **Request #1:** `com.fajrclub.app` (Main App — requests `.individual` authorization & presents `FamilyActivityPicker`)
- [ ] **Request #2:** `com.fajrclub.app.monitor` (`DeviceActivityMonitor` — applies/removes `ManagedSettingsStore` shields at scheduled Salah & Bedtime boundaries)
- [ ] **Request #3:** `com.fajrclub.app.shield-config` (`ShieldConfiguration` — renders static branded Salah/Fajr reminder shield UI)
- [ ] **Request #4:** `com.fajrclub.app.shield-action` (`ShieldAction` — handles shield button taps and schedules local unlock reminder notification)

### Copy-Paste Justification Template (Tailor Target Role Line per Request)

```text
App Name: FajrClub (Bundle ID: <INSERT SPECIFIC BUNDLE ID>)
Authorization Mode: Individual (.individual) — adult self-directed focus & digital wellbeing.

Purpose & User Benefit:
FajrClub is a privacy-first Islamic prayer companion and personal focus app designed to help adult users avoid late-night doomscrolling before Fajr (pre-dawn prayer) and stay distraction-free during brief 10–20 minute daily Salah (prayer) windows.

Users explicitly opt in via AuthorizationCenter.shared.requestAuthorization(for: .individual) and manually choose which distracting apps or categories to temporarily shield using Apple's native FamilyActivityPicker.

Role of This Specific Target:
- [For main app]: Requests individual authorization, lets the user pick apps via FamilyActivityPicker, configures DeviceActivitySchedule windows, and lifts shields when the user completes their prayer check-in.
- [For .monitor]: Runs DeviceActivityMonitor to apply and clear ManagedSettingsStore.shield on the user's scheduled Salah and pre-Fajr bedtime intervals in the background.
- [For .shield-config]: Implements ShieldConfigurationDataSource to display a calm, branded reminder screen ("Time for Salah — Stay focused") over user-selected shielded apps.
- [For .shield-action]: Implements ShieldActionDelegate to respond to user button taps on the shield by keeping the app closed or scheduling a local notification reminding the user to check in inside FajrClub.

Privacy Guarantee:
FajrClub uses opaque ApplicationToken / ActivityCategoryToken values strictly on-device. No app usage data, screen time metrics, or token identifiers ever leave the device or touch external servers.
```

- [ ] **Set Calendar Reminder for Day 14 (Dec 20, 2026):** Check approval status of all 4 requests. If still pending, keep v1 100% free of FamilyControls targets so Jan 15 launch stays untouched, and follow up politely on Apple's feedback thread.

---

## 4. App Store Connect Products, RevenueCat & Superwall Setup

### A. App Store Connect In-App Purchases
- [ ] Create Subscription Group: **`FajrClub Pro`**
- [ ] Add Auto-Renewable Subscription: `fajrclub_pro_annual` — **$29.99 / year**
  - Add **Introductory Offer:** **7-day Free Trial** (New Subscribers, all territories).
  - Add **1 Shared Promotional Offer:** Reference Name `MSA Partner 15% Off`, Promotional Offer Identifier **`msa_partner_15off`**, Pay Up Front, **15% off (~$25.49 for 1 year)**, 1 period. *(This single Apple offer powers unlimited MSA & creator affiliate codes!)*
- [ ] Add Auto-Renewable Subscription: `fajrclub_pro_weekly` — **$3.99 / week** *(Ramadan Pass)*
- [ ] Add Non-Consumable IAP: `fajrclub_pro_lifetime` — **$59.99** *(Lifetime Pro)*
- [ ] Generate **In-App Purchase Key (`.p8`)** in App Store Connect (Users & Access → Integrations → In-App Purchase), save the Key ID & Issuer ID in your password manager, and keep the `.p8` file **strictly outside this repo**.

### B. RevenueCat Configuration
- [ ] Create RevenueCat project **`FajrClub`** + iOS App (`com.fajrclub.app`).
- [ ] Upload **App-Specific Shared Secret** and **In-App Purchase Key (`.p8`)** to RevenueCat (enables server-side StoreKit 2 Promotional Offer signing for `msa_partner_15off`).
- [ ] Configure **App Store Server Notifications V2** webhook URL from RevenueCat inside App Store Connect (App Information → App Store Server Notifications — both Production & Sandbox URLs).
- [ ] Create Entitlement: **`pro`** → attach `fajrclub_pro_annual`, `fajrclub_pro_weekly`, and `fajrclub_pro_lifetime`.
- [ ] Create two Offerings:
  - `default` (standard $29.99/yr w/ 7-day trial, $3.99/wk, $59.99 lifetime)
  - `msa_partner` (applies `msa_partner_15off` on Annual for verified `affiliate_code` holders)
- [ ] **Typed `affiliate_code` Tracking Convention:**
  - Normalize user-entered code (`code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()`).
  - Validate against Supabase `affiliate_codes` table (`is_active = true`).
  - Persist via `Purchases.shared.attribution.setAttributes(["affiliate_code": normalizedCode])`.
  - Export RevenueCat customer/transaction CSV monthly grouped by `affiliate_code` to calculate exact **20% net MSA Iftar-fund payouts**.

### C. Superwall Configuration
- [ ] Create Superwall project **`FajrClub`** and wire `Superwall.configure(...)` with a `PurchaseController` delegated to `RevenueCat` (keeps RevenueCat as the single source of truth for subscription status).
- [ ] Build placements:
  - `onboarding_quiz_complete` (multi-page onboarding paywall)
  - `pro_feature_locked` (triggered from Pro wake missions, Dynamic Island Live Activities, creating a club, or >1 blocked app in v1.1)
  - `msa_code_applied` (shows 15%-off partner banner + "20% donated to [MSA Name]'s Iftar Fund")

---

## 5. Supabase Setup (v1 Clubs & Affiliate Codes)

- [ ] Create Supabase project (`fajrclub-prod`, US East).
- [ ] Enable **Anonymous Sign-Ins** (Auth → Providers) so users can join an MSA club with zero email friction; optionally enable **Sign in with Apple** for backup/recovery.
- [ ] Enable **Row-Level Security (RLS)** on `clubs`, `club_members`, `fajr_checkins`, and `affiliate_codes` before TestFlight.
- [ ] Copy `SUPABASE_URL` and `SUPABASE_ANON_KEY` into gitignored `Config/Secrets.xcconfig` only (never `service_role`).

---

## 6. App Store Review Compliance Gate (Verify Before Submitting v1)

### Legal Hub & Guideline 3.1.2(c) (Auto-Renewable Subscriptions)
All legal pages are hosted publicly via [`fayadhkader-design/FajrClub-Web`](https://github.com/fayadhkader-design/FajrClub-Web):

- [ ] **Verify Live GitHub Pages URLs Return HTTP 200:**
  - Marketing / Landing URL: `https://fayadhkader-design.github.io/FajrClub-Web/`
  - Privacy Policy URL: `https://fayadhkader-design.github.io/FajrClub-Web/privacy.html`
  - Terms of Use (EULA) URL: `https://fayadhkader-design.github.io/FajrClub-Web/terms.html`
  - Support / FAQ URL: `https://fayadhkader-design.github.io/FajrClub-Web/support.html`
- [ ] **Inside the Paywall Binary (Every Superwall Template):**
  - Displays dynamic localized price & billing period from StoreKit (`Product.displayPrice` — never hardcoded).
  - Clearly states 7-day free trial terms, auto-renewal notice, and how to cancel in Apple ID Settings.
  - Includes working **Restore Purchases** button and visible dismissal / **"Continue Free"** option.
  - Includes **clickable** `Privacy Policy` and `Terms of Use (EULA)` links opening the live `FajrClub-Web` URLs above.
- [ ] **Inside App Store Connect Metadata:**
  - Set App Privacy Policy URL, Support URL, Marketing URL, and paste clickable Terms of Use (EULA) link in the App Description (required alongside in-binary links).

### Reviewer Demo Flow & Sandbox Verification (Guideline 2.1)
- [ ] **In-App Silent-Mode Alarm Demo:** Ensure Settings/Alarm includes **"Test Alarm in 5 Seconds"** and highlight it in App Review Notes so reviewers can verify `AlarmKit` without waiting until Fajr.
- [ ] **Pre-Seeded Demo Club:** Keep a live demo club (`DEMO27`) populated with sample check-ins and include the join code in App Review Notes.
- [ ] **Sandbox End-to-End Check:** Test fresh install → onboarding → Continue Free → Pro trial purchase → force-quit & relaunch → Restore Purchases → affiliate code flow on a physical iPhone with a fresh Sandbox Apple ID.

### Native Quality, Privacy & Content Safety (Guidelines 4.2, 5.1.1, 1.4.1)
- [ ] **Guideline 4.2 (Native Surfaces):** Verify `AlarmKit`, `ActivityKit` Live Activities (Lock Screen + Dynamic Island), `WidgetKit`, `CoreLocation` Qibla compass, and offline `Adhan-Swift` all work cleanly on iOS 26 with zero placeholder tabs or broken buttons.
- [ ] **Guideline 5.1.1 (Privacy & Deletion):**
  - Bundle `PrivacyInfo.xcprivacy` declaring UserDefaults / API reasons accurately.
  - Confirm Location is marked **Data Not Collected** in App Store Privacy Nutrition Labels (strictly on-device calculation).
  - Include a working **Delete Account & Club Data** button in Settings (mandatory whenever user records/Sign in with Apple exist — Guideline 5.1.1(v)).
  - Zero third-party ad SDKs, zero IDFA tracking (no ATT popup needed).
- [ ] **Zero Fiqh / Medical Claims:**
  - Present prayer times explicitly as standard astronomical calculations (ISNA, MWL, etc.) with a brief note to confirm local masjid announcements for moon sighting and iqamah times.
  - Avoid any fatwa/fiqh rulings or clinical sleep/medical treatment claims (keeps app cleanly outside Guideline 1.4.1 medical review).
