# Phase 46 — Internal Knowledge Base

## Scope
The CODEX team now has an internal knowledge base for operating procedures, technical notes, sales and marketing playbooks, and quality guidance.

This is an internal employee tool. It is not a customer portal and does not create customer accounts, tickets, or external access.

## Flutter implementation
- Screen: `lib/features/knowledge/presentation/knowledge_base_page.dart`
- Route: `/knowledge`
- Navigation: mobile More sheet and desktop sidebar utility list
- Capabilities: search title/summary/content/category, view article details, create and edit drafts, publish, return to draft, archive
- Article fields use the existing `public.knowledge_articles` schema.

## Authorization
- Owner: full access.
- Admin: article management via `knowledge.manage`.
- Member: read published team-visible articles and their own drafts, subject to Supabase RLS.
- Articles marked `owner_admin` are not exposed to ordinary members.
- No client-side role check replaces database RLS.

## Database impact
No schema changes, seed rows, or sample content were added. Existing table policies and constraints were inspected before implementation.

## Validation
- Access policy tests cover member read-only access and Admin management.
- App shell test covers the Knowledge Base navigation route.
- GitHub Actions PR workflow runs Flutter analyze, automated tests, and an Android debug APK build.
- End-to-end Supabase CRUD and installed-device verification remain pending until CI passes and a real authenticated session is available.
