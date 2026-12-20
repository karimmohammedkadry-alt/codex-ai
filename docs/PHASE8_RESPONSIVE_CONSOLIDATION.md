# CODEX — Phase 8 Responsive & Visual Consolidation

**Date:** 2026-12-20  
**Repository:** `karimmohammedkadry-alt/codex-ai`  
**Branch:** `codex/phase1-core-redesign-ai-foundation`

## Scope

Phase 8 consolidates the existing CODEX Flutter experience across desktop, tablet, and Android-sized screens. It must preserve the approved visual identity (white/light default, black surfaces where purposeful, and electric blue `#2563EB`), Arabic RTL and English LTR, role-based navigation, and existing route authorization.

This phase is a source-level implementation and review pass. A screen being responsive in source does not count as device-verified until it has been exercised at the target viewport.

## Responsive navigation contract

The application shell currently uses these layout bands:

| Available width | Navigation pattern |
|---|---|
| 1120 px and above | Desktop collapsible sidebar + workspace top bar |
| 1000–1119 px | Extended tablet NavigationRail with labels |
| 850–999 px | Compact tablet NavigationRail |
| Below 850 px | Bottom navigation + More sheet |

The 2026-12-20 update to `lib/app/app_shell.dart` makes the tablet rail switch between compact and extended modes at 1000 px. The compact rail retains labels; the extended rail allocates a wider labelled navigation surface. The desktop sidebar collapse animation now respects the platform's reduce-motion preference.

Navigation remains permission-filtered at the primary destinations and route authorization remains enforced by the router/access policy. Client-side navigation visibility is not a replacement for backend authorization.

## Visual system to preserve

- Light theme is the default; dark theme remains a user-selectable Settings preference.
- Primary accent: `#2563EB`.
- Shared spacing and radius tokens remain centralized in `CodexColors`.
- Arabic uses the configured Noto Naskh Arabic font; locale direction must follow the selected language.
- Interactive targets should remain comfortably tappable on touch devices.
- Page transitions and decorative motion must respect reduced-motion preferences.
- Avoid horizontal overflow: wide tables, forms, filters, and dashboards should adapt, scroll intentionally, or reflow instead of clipping.

## Review checklist

### Desktop
- [ ] Sidebar expand/collapse at common laptop and wide-monitor widths.
- [ ] Top-bar search remains usable without squeezing page content.
- [ ] Data tables, dialogs, charts, and forms stay within the workspace width.
- [ ] Long Arabic and English labels do not collide with icons or actions.

### Tablet
- [x] Navigation rail switches compact/extended presentation at 1000 px.
- [x] Tablet workspace retains the same top-bar page search available on desktop.
- [ ] 850–999 px portrait/tablet layouts retain usable content width.
- [ ] 1000–1119 px landscape layouts retain readable page content.
- [ ] Keyboard, touch, and RTL rail interactions remain correct.

### Android / narrow screens
- [ ] Bottom navigation and More sheet remain reachable with system insets.
- [ ] Forms use full-width fields and avoid clipped action rows.
- [ ] Tables use intentional horizontal scrolling or card layouts.
- [x] Employee creation dialog constrains its height to 88% of the available screen and uses narrower insets on phones.
- [ ] Other dialogs and bottom sheets fit short screens and the on-screen keyboard.
- [ ] No page requires hover to reveal a critical action.

### Shared behavior
- [x] Core Clients, Tasks, Projects, ERP, Social Hub, and Social Content editor inherit the app's selected locale direction instead of forcing RTL.
- [ ] Arabic RTL and English LTR visually checked on each navigation pattern.
- [ ] Role-restricted destinations stay hidden and routes remain denied when unauthorized.
- [ ] Loading, empty, error, and long-content states remain usable.
- [ ] Reduced-motion preference suppresses nonessential transitions.
- [ ] Light and dark themes retain readable contrast.

## Verification limits and release gates

- No Flutter build, tests, or analyzer were run in this pass, per the owner's instruction to defer final verification.
- No desktop, tablet, or Android device smoke test is claimed yet.
- No Vercel build/deployment or GitHub merge to `main` was performed.
- The owner has chosen to remain on Supabase Free and not establish backups at this time. Backup/restore readiness is therefore **not verified** and remains an accepted operational risk, not a completed control.
- This document does not mark Phase 8 complete. The remaining responsive review must be completed before the stage can be closed.


## Additional implementation notes — 2026-12-20

- Core Clients, Tasks, Projects, ERP, and Social Hub roots now inherit the app's current text direction rather than overriding English LTR with forced RTL.
- The Social Content editor dialog follows the same inherited locale direction.
- The Add Employee dialog now uses a screen-relative maximum height (88%) and narrower horizontal insets on phone-sized screens.
- These are source-level corrections only; visual confirmation in both locales and on physical devices remains outstanding.
