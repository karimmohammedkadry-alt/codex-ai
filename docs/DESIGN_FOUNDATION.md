# CODEX Design Foundation

This document records the shared visual and interaction rules for the CODEX workspace. Feature screens should build on these foundations instead of introducing isolated design systems.

## Brand and theme

- Primary action blue: `#2563EB`; pressed/darker blue: `#1D4ED8`.
- Main canvas: `#F5F8FC`; surfaces: white; primary text: `#101722`.
- Structural navigation: deep navy `#080D16`; selected navigation uses the blue accent.
- Light and dark themes are defined centrally in `CodexTheme`. The app follows the selected preference (light, dark, or system); the setting is controlled from Settings.
- Shared typography uses the bundled Noto Naskh Arabic font, with consistent text-theme scales.
- Shared spacing, radii, and content-width values live in `CodexColors`.

## Responsive workspace

The shell selects its navigation layout from the available width:

| Width | Workspace layout |
| --- | --- |
| Below 850 px | Mobile content with a bottom navigation dock |
| 850–1119 px | Tablet layout with a navigation rail; rail expands at 1000 px |
| 1120 px and above | Desktop layout with the collapsible sidebar and workspace top bar |

The main content should remain fluid and avoid fixed widths that cause horizontal overflow. Use local `LayoutBuilder` constraints for cards and page-level content. The shared maximum content width is 1440 px.

The Home dashboard uses responsive metric and quick-action grids. Metric cards compact below 190 px and protect long values and labels with scaling/ellipsis rather than overflow.

## Navigation and access

- Navigation entries are filtered through the current `AccessPolicy`; the More/Sections surface applies the same route policy.
- Mobile prioritizes Home, Clients, Sales, and Tasks. Secondary destinations remain reachable through More.
- The route-to-navigation mapping must use the actual route so nested pages highlight the correct section.
- Workspace search waits 300 ms after typing, limits searches to modules the current policy can open, clears stale results, and ignores responses for superseded queries.
- Client-side policy checks are navigation hints only. Supabase Row Level Security remains the authorization source of truth.

## Localization and direction

- Arabic and English are supported by the app locale.
- The workspace shell applies RTL for Arabic and LTR for English.
- Direction-sensitive spacing, borders, and navigation arrows should use directional APIs or explicitly mirror icons.
- User-provided content (names, descriptions, phone numbers, and record values) should not be translated.

## Motion and accessibility

- Respect `MediaQuery.disableAnimations` for route transitions, navigation feedback, and loading shimmer.
- Keep navigation items exposed as semantic buttons with readable labels and selected state.
- Keep touch targets comfortable and retain visible labels in the mobile dock.
- Loading states use the shared skeleton component; retry actions remain available when a recoverable error occurs.
- Status colors must be paired with readable text; color alone must not communicate state.

## Shared building blocks

Use the reusable components in `lib/core/widgets/codex_design_components.dart` where appropriate:

- `CodexPageHeading` for responsive page titles and actions.
- `CodexMetricCard` for KPI summaries.
- `CodexPanel` for consistent content sections.
- `CodexStatusPill` for semantic statuses.
- `CodexSearchField` for shared search styling.

Use `CodexPageHeader` for icon-led page introductions, `ConnectionStatusBanner` for offline/connection warnings, and `CodexLoadingSkeleton` for loading and retry states.

## Verification matrix

Before calling a visual review complete, inspect representative widths at 360, 390, 768, 1024, 1280, and 1440 px. Check both locales (Arabic RTL and English LTR), both themes, and reduced-motion enabled/disabled. Verify that:

- The mobile dock has no clipped labels or horizontal overflow and More exposes every permitted secondary destination.
- Tablet rail and desktop sidebar retain readable labels and a clear active route.
- Page headings, panel headers, action groups, metric values, and connection banners wrap without overflow.
- Search remains usable at narrow widths and does not show records from inaccessible modules.
- Loading and error states remain legible, scrollable, and retryable.
- Focus, semantic labels, and selected states remain available to assistive technology.

## Change discipline

When adding a shared component or changing a breakpoint, update this document and check mobile, tablet, desktop, Arabic, English, light, dark, and reduced-motion behavior. Visual verification and Flutter analysis/build remain required before release approval.
