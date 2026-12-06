# FajrClub Design System — "First Light"

FajrClub is a calm, native iOS 26 daily prayer, Fajr alarm, Qibla, Focus Shield, and brotherhood accountability utility built for 4:30 AM eyes and daylight Salah alike.

## Aesthetic Principles

1. **Native iOS first, zero SaaS chrome:** No radial spotlight glows, no 1px bordered boxes around every row, no nested cards inside cards, and no ALL-CAPS tracked eyebrow spam.
2. **Adaptive Light & Dark Mode:** Follows iOS System Appearance across the app, except the 4:30 AM Wake Mission screen, which stays pitch-black OLED (`#000000`) with warm copper ink to protect night vision.
3. **Quiet human copy:** Never surface internal frameworks, SDK names, database terms, em-dash filler, or repetitive privacy mantras. Controls name their action in 1–3 clear words.
4. **Signature FajrClub visual grammar:**
   - **DawnHorizonArc** — minimal vector solar horizon curve driven by real Fajr, Sunrise, Maghrib, and Isha timestamps.
   - **KaabaGlyph** — bespoke geometric Kaaba mark on an architectural hairline Qibla dial.
   - **Dawn Pulse** — horizontal member avatar ring strip in Clubs showing who woke for Fajr today without social feed clutter.

## Color Tokens (`FajrTheme`)

| Token | Light Mode | Dark Mode | Role |
|---|---|---|---|
| `canvas` | `#F6F4EF` | `#0B0B0D` | Screen background (warm alabaster / warm obsidian) |
| `surface` | `#FFFFFF` | `#161619` | Grouped list & section surface |
| `surfaceElevated` | `#EEEBE4` | `#212125` | Secondary buttons, text fields, inactive chips |
| `accent` | `#BA6F2C` | `#DFA05E` | Signature Fajr Copper (primary actions, active prayer, dawn accent) |
| `sage` | `#2F7252` | `#58A882` | Quiet Olive-Sage (prayed, completed, awake check-ins) |
| `shieldSlate` | `#486382` | `#89A6C7` | Tranquil Slate (Focus Shield status) |
| `destructive` | `#BF4040` | `#E06B6B` | Muted Terracotta (destructive confirmations, errors) |
| `textPrimary` | `#171614` | `#F5F2EB` | Primary warm ink |
| `textSecondary` | `#5F5B54` | `#A5A19A` | Secondary text (≥ 6:1 contrast) |
| `textTertiary` | `#757068` | `#85817B` | Quiet metadata (≥ 4.7:1 contrast) |

## Typography (`FajrType`)

- **Editorial Display (`New York` serif):** Reserved strictly for landmark moments (next prayer hero name, screen titles in Onboarding/Paywall, club titles, Wake Mission greeting).
- **UI & Controls (`SF Pro`):** Native iOS hierarchy with Dynamic Type across all rows, buttons, labels, and navigation titles. No `.rounded` mixing.
- **Numerals & Codes (`.monospacedDigit()`):** All prayer times, countdowns, streaks, Qibla angles, and invite/partner codes use clean `SF Pro` with `.monospacedDigit()` (never monospace typewriter fonts inside text fields).
- **Arabic Script:** Optical parity with English labels (`.subheadline` inline with `.body`, generous `.lineSpacing(10)` on vocalized morning dhikr).

## Iconography Rules

- Bare, unboxed SF Symbols aligned via `.font(...)` — never stuffed inside colored circles on non-Settings cards.
- Outline variants for neutral/inactive states; `.fill` strictly for active/selected states.
- Zero emojis in UI or widgets, zero `sparkles` cliché icons, and a single consistent symbol per concept (`alarm`, `shield`, `sunrise`, `person.2`).
