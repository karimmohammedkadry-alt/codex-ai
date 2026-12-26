# CODEX D1 — Design System Foundation

Status: implementation baseline prepared on `design/d1-design-system-2026-12-26`.

## Visual contract
- Light workspace is the default. Dark mode remains a deliberate user choice from Settings.
- White surfaces and a cool, near-white canvas carry the interface; electric blue is an action and focus accent, never a full-page background.
- Text hierarchy uses strong ink for headings, slate for supporting copy, and restrained semantic colors for success, warning and error.
- Cards use a clear border and restrained shadow rather than heavy elevation or glass effects.
- Spacing and corner radii come from shared tokens in `CodexColors`.

## Responsive rules
- Desktop sidebar target: 264 px expanded / 76 px collapsed.
- Top bar target: 70 px.
- Content max width: 1600 px.
- Compact layouts stack page-header actions below the title block.
- Interactive controls must retain comfortable touch targets (44 px minimum).

## Shared building blocks
- `CodexPageHeader`: responsive title, description, optional eyebrow and action slot.
- `CodexSectionCard`: consistent section surface with optional heading and trailing action.
- `CodexEmptyState`: consistent icon, title, explanation and optional recovery action.
- `CodexLoadingSkeleton`: reserved for loading layouts; keep content geometry stable and respect reduced-motion preferences.

## Login contract
The login screen retains exactly two input fields (username and password) and one primary sign-in action. Password visibility is an affordance on the password field, not an additional sign-in method. Keep the current Supabase authentication flow and validation unchanged.

## Out of scope for D1
- Dashboard composition and module-by-module page redesign (D2 onward).
- Navigation information architecture (D2).
- Bug fixes, security changes, database migrations, permission changes, deployment and social-provider integrations.
