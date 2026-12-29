# Stationhouse — Design System

## Identity
Stationhouse is a calm, architectural multi-site device dashboard inspired by TailDeck/NodeHQ and native macOS 27 / iOS 27 surfaces. It reads like a precision home-lab instrument — crisp hierarchy, quiet glass cards, tabular numerals, and clear status signals.

## 3 Visual Refinements Considered
1. **Dense NOC Matrix** — high-contrast dark-only terminal table. Rejected: feels stressful and unfriendly on iPad/iPhone and lacks warmth for smart-home appliances.
2. **Soft Consumer Cards** — oversized pastel gradients and playful illustrations. Rejected: sacrifices scanability when monitoring 20+ devices across multiple sites.
3. **Architectural Glass Deck (Selected)** — layered neutral material cards with subtle dual-hairline borders, Signal Teal accent (`#0D7A6E` light / `#2EC4B6` dark), compact status pills, rounded headings, and `.monospacedDigit()` metrics. Supports both Light and Dark appearances natively.

## Palette & Status Semantics
- **Accent:** Signal Teal (`#0D7A6E` in Light, `#2EC4B6` in Dark)
- **Online / Healthy:** Emerald (`#16A34A` / `#34D399`)
- **Sleeping / Degraded:** Warm Amber (`#D97706` / `#FBBF24`)
- **Dormant (expected away):** Cool Slate (`#64748B` / `#94A3B8`)
- **Offline / Unreachable:** Coral Red (`#DC2626` / `#F87171`)
- **Missing Metrics:** Always `--` in tertiary text, never `0`.

## Typography
- Titles & KPI values: SF Pro Rounded (`semibold`/`bold`)
- Body & row labels: SF Pro
- Numeric readouts, byte rates, latencies, context lengths, version stamps: `.monospacedDigit()`
- Section micro-labels: 10pt bold uppercase with `0.55` tracking (per `llmchat-mac-settings-ui`).

## Navigation & Layout
- **macOS / iPadOS regular width:** Floating translucent left rail + top pill strip with **Devices**, **Tree**, **Agents**, **Activity**, **Local AI**, and **Settings**, plus **Sites** switcher with online/dormant/offline badges. Trailing Tailscale & Local AI inspector collapses cleanly below `900pt` width so narrow windows (`800×540`) never clip.
- **iOS compact width:** **5-tab** `TabView` (`Devices`, `Tree`, `Agents` with Peers/Activity segmented switcher, `Local AI`, `Settings`) with top site switcher menu.
- **Settings (macOS `llmchat-mac-settings-ui` pattern):** Labeled **Add** button under each list, one shared Add/Edit modal dialog per entity, up/down reorder chevrons, confirmation dialogs on delete, and visible **pencil** / **trash** action buttons on each row. Adapts to a segmented section picker on compact widths.

## States & Accessibility
- Empty, loading, offline/dormant-site, corrupt-store, stale-Tailscale, and error states use structured `ContentUnavailableView` / glass status banners that preserve last-known devices.
- Every interactive control has an explicit VoiceOver label/selected trait, keyboard shortcut (`⌘1`–`⌘5`, `⌘,`, `⌘R` on macOS & iPadOS), and honors `@Environment(\.accessibilityReduceMotion)`.
