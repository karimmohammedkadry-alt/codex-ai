# CODEX Design System — White / Electric Blue

Status: Approved design baseline for the CODEX full redesign
Repository: `karimmohammedkadry-alt/codex-ai`
Active implementation branch: `codex/phase2-ai-operations-completion`
Date: 2026-12-19

## 1. Product design principles

1. Business-first clarity: prioritize the next action and the information needed to make a decision.
2. Calm, premium, and precise: avoid decorative noise, excessive gradients, heavy glassmorphism, and oversized empty hero areas inside operational pages.
3. Consistency: one shared component language across all six hubs.
4. Progressive disclosure: show essential information first; expose advanced controls in details, menus, tabs, or drawers.
5. Accessible by default: readable contrast, keyboard/focus states, semantic labels, and comfortable touch targets.
6. Responsive without feature loss: desktop, tablet, and Android adapt the navigation and layout without hiding core workflows.
7. Motion with purpose: animation confirms state changes and guides attention; it must not delay work.

## 2. Brand and color tokens

### Light theme (default)

| Token | Value | Use |
|---|---|---|
| Brand / Electric Blue | `#2563EB` | Primary actions, selected navigation, links, focus |
| Brand Hover | `#1D4ED8` | Hover/pressed primary actions |
| Brand Tint | `#EFF6FF` | Selected surfaces, subtle callouts |
| App Background | `#F7F9FC` | Main page canvas |
| Surface | `#FFFFFF` | Cards, panels, dialogs, navigation |
| Surface Subtle | `#F1F5F9` | Secondary panels and input fills |
| Text Primary | `#111827` | Main content |
| Text Secondary | `#64748B` | Metadata and descriptions |
| Border | `#E2E8F0` | Dividers and outlines |
| Success | `#15803D` | Successful state only |
| Warning | `#D97706` | Warning state only |
| Danger | `#DC2626` | Destructive/error state only |
| AI Accent | `#7C3AED` | AI-specific indicators only |

Do not use Electric Blue as a full-page background. Reserve saturated blue for primary actions and focused areas.

### Dark theme (available in Settings only)

| Token | Value |
|---|---|
| App Background | `#0B1220` |
| Surface | `#111C2E` |
| Surface Elevated | `#172338` |
| Text Primary | `#F8FAFC` |
| Text Secondary | `#A7B4C7` |
| Border | `#26364D` |
| Brand | `#60A5FA` |
| Brand Tint | `#172D4F` |

Light is the first-run default. Keep Dark as an explicit Settings selection. Do not show theme controls on Login. Do not expose a System option in the redesigned Settings UI.

## 3. Typography

- Arabic: retain Noto Naskh Arabic support and review line height/weight for compact dashboard UI.
- Latin: use Inter when bundled and licensed; otherwise use the existing Roboto/system fallback until font packaging is approved.
- Page title: 24–28 px desktop, 21–24 px mobile, weight 700–800.
- Section title: 16–18 px, weight 700.
- Body: 14–16 px.
- Metadata/helper text: 12–13 px; never use low-contrast tiny text for essential status.
- Numeric KPI: 26–32 px with tabular figures where available.
- Avoid mixing too many font weights or display styles.

## 4. Layout and responsive behavior

### Desktop / Windows
- Collapsible sidebar target width: 264 px expanded, 76 px collapsed.
- Top bar target height: 68–72 px.
- Main content max width: 1600 px; use available width for data-heavy tables.
- Main page padding: 24–32 px.
- Use a 12-column responsive grid; cards align to a consistent spacing scale.

### Tablet
- Use compact navigation rail or collapsible drawer according to available width.
- Main content padding: 20–24 px.
- Two-column layouts collapse when content becomes cramped.

### Android / narrow mobile
- Bottom navigation for primary destinations plus More for secondary destinations.
- Main content padding: 16 px.
- Single-column cards and forms; data tables become card lists or horizontally scrollable only when column relationships require it.
- Minimum interactive target: 44 x 44 logical pixels.
- Never require hover to reveal an essential action.

### Shared shell
The six primary destinations are Home, Business Hub, Operations Hub, Social Hub, Team Hub, and Control Center. Search, notifications, profile, and help are shared utilities, not extra competing hubs.

## 5. Core component specifications

### Navigation
- Sidebar groups use clear section labels and consistent iconography.
- Selected destination uses a pale blue surface, blue icon/text, and a restrained indicator.
- Collapsed sidebar retains tooltips and accessible labels.
- Mobile More drawer lists secondary destinations with the same grouping as desktop.

### Cards and panels
- Radius: 14–18 px.
- Border: 1 px neutral; shadow is subtle and used only to separate layers.
- Avoid nesting multiple cards without a clear information hierarchy.
- KPI cards include label, value, optional trend, and optional comparison period.

### Buttons
- Primary: solid Electric Blue, white text.
- Secondary: white/surface with neutral border.
- Tertiary: text/ghost.
- Destructive: semantic red and confirmation for irreversible actions.
- Loading state disables duplicate submission and shows a compact progress indicator.
- Buttons must perform a real action; remove inert controls.

### Forms
- Persistent labels; placeholder is not the only label.
- Inline validation near the field.
- Preserve entered values after recoverable errors.
- Clearly distinguish required and optional fields.
- Confirm destructive or financially consequential changes.

### Tables and lists
- Clear column labels, sort/filter affordances, pagination or incremental loading for large sets.
- Empty states explain what belongs here and show a permitted next action.
- Row actions remain visible or available through an accessible overflow menu.
- Never rely on color alone to communicate status.

### Dialogs and drawers
- Use dialogs for short focused decisions and drawers for contextual editing/details.
- Preserve context and unsaved input when closing is accidental.
- Mobile dialogs become near-full-screen sheets where needed.

### Notifications and feedback
- Toast for brief success/failure confirmation.
- Persistent inline banner for unresolved or actionable errors.
- Notification center retains read/unread state and deep-links to the relevant record where supported.

## 6. Authentication and startup

### Startup / loading before login
- White background.
- Centered CODEX mark; retain current logo asset initially, with the future C-lettermark treated as a separate brand approval.
- Skeleton placeholders for the shell/content when workspace data is being prepared.
- Gentle shimmer, no fabricated percentage.
- No unnecessary marketing tagline or decorative splash sequence that delays the login.
- If startup fails, show a concise retry/error state.

### Login
Only these visible elements:
1. CODEX logo/mark.
2. Username field.
3. Password field with show/hide control.
4. Sign In button.

Explicitly excluded from Login:
- Forgot Password.
- Google sign-in.
- Apple sign-in.
- Sign-up/create account.
- Language switch.
- Theme switch.
- Any additional authentication choice.

Preserve the current username authentication implementation, server-side validation, secure session handling, disabled/loading state, and useful error feedback. The redesign must not weaken security or expose credentials.

## 7. Loading, empty, error, and access states

Every data-driven page must support:
- Initial loading skeleton shaped like the final content.
- Refresh loading that does not unnecessarily blank the whole page.
- Empty state with explanation and authorized action.
- Populated state.
- Recoverable error with retry.
- Unauthorized state that does not reveal protected data.
- Offline/connection state when applicable.
- Saving/submitting state with duplicate-action protection.

Skeletons must approximate the final page layout (table rows for tables, KPI blocks for dashboards, form rows for forms) rather than show one generic spinner for every situation.

## 8. Motion and transitions

| Interaction | Target behavior |
|---|---|
| Route change | 180–240 ms subtle fade + 1–2% vertical movement |
| Sidebar collapse | 180–220 ms width and label fade |
| Dialog/drawer | 180–240 ms fade/scale or slide |
| Skeleton shimmer | 1.2–1.6 s loop, low contrast |
| Card hover (desktop) | 120–160 ms slight elevation/border change |
| Toast | 180–220 ms enter/exit |
| KPI count-up | Optional, 450–700 ms, only on first meaningful load |

- Respect reduced-motion settings.
- Do not animate large page regions repeatedly on every rebuild.
- Do not delay navigation or form submission to finish an animation.
- Avoid parallax, perpetual floating, excessive blur, and decorative motion in operational workflows.

## 9. Accessibility and quality bar

- Text contrast target: WCAG AA (4.5:1 normal text; 3:1 large text and essential UI boundaries where applicable).
- Visible keyboard focus.
- Correct RTL mirroring for Arabic, while preserving LTR treatment for emails, URLs, IDs, and numeric formats where appropriate.
- Accessible names for icon-only actions.
- Do not communicate state by color alone.
- Support system text scaling without clipped buttons/forms.
- Reduced motion preference must be honored.

## 10. Implementation acceptance

A screen is accepted only when:
- It follows the shared design tokens and responsive layout.
- All visible actions work and have loading/error feedback.
- It uses real repository/provider data, not invented demo values, unless clearly marked as sample.
- Its permission checks match the backend/RLS policy.
- Loading, empty, populated, error, and unauthorized states are handled.
- RTL and LTR layouts are reviewed.
- Existing records and connected integrations remain intact.
- The screen is reviewed at desktop, tablet, and mobile breakpoints.

This document defines the design baseline; it does not claim these changes have already been implemented in the application.

## 11. Explicitly deferred scope

The following work is intentionally postponed and is not part of the current two-stage completion:
- Backup, restore, and backup scheduling.
- User-role, permission, and authorization redesign or changes.
- Gemini API key configuration remains deferred, not cancelled.

Do not implement, deploy, or represent these items as complete until the project owner explicitly reopens their scope.
