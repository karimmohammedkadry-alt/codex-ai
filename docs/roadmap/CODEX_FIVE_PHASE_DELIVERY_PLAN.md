# CODEX SYSTEM — Five-Phase Delivery Plan

**Approved delivery structure:** exactly five delivery phases.  
**Platforms in this release plan:** Web first for launch; existing Flutter foundation remains shared with Windows and Android.  
**Backend:** Supabase only. Firebase is out of scope.  
**Production safety:** no Production deployment, destructive action, or live Supabase schema/data change without explicit approval.

## Phase 01 — Complete Frontend
Scope across CRM, ERP, and CHAT:
- Finish all agreed screens, navigation, forms, tables, dashboards, empty/loading/error states, and responsive layouts.
- CRM: prospects/leads, clients, pipeline, deals/approved offers, contacts, activities, follow-ups, marketing and support.
- ERP: company dashboard, projects, tasks, employees, HR, attendance, finance, invoices/expenses, reports, settings, assets/inventory where approved.
- CHAT: direct/group/team conversations, file-sharing UI, notifications, and meeting entry points where included in the approved product scope.
- Preserve CODEX identity and support Arabic RTL / English LTR and light/dark themes.
- Keep System Role separate from employee Job Title.
- Build role-aware navigation and task views without treating frontend checks as security enforcement.
- Provide daily and weekly reporting screens and approval-request UI for commercial exceptions.

**Acceptance:** every agreed screen and navigation path exists; no dead primary actions or placeholder/demo-only controls are presented as complete; responsive and localization checks pass.

## Phase 02 — Backend
- Implement business use cases and repository contracts for every module.
- Authentication, session lifecycle, account provisioning, and server-side role/permission checks.
- CRM lead qualification, assignment, activities, pipeline, follow-ups, and approved offers.
- ERP workflows for projects, tasks, HR, finance, and reporting.
- CHAT messaging, attachments, notifications, and realtime events.
- Approval workflows for prices, discounts, contracts, and paid-ad budgets.
- Daily employee reports and Thursday weekly reporting.

**Acceptance:** every implemented action calls a real backend operation; authorization is checked server-side; failures are handled and auditable.

## Phase 03 — Database
- Reconcile existing Supabase schema and migration history before applying anything.
- Add only reviewed missing tables, relations, constraints, indexes, and RPC/Edge Function contracts.
- Apply and test RLS for Owner, Admin, and Member plus job-specific permission overrides.
- Preserve single-company CODEX architecture unless the product owner changes it explicitly.
- Add Storage and Realtime policies for attachments and CHAT.
- Validate backup and rollback procedures before Production changes.

**Acceptance:** data persists correctly, relationships and constraints are verified, RLS tests pass for each role, and no demo repository is used for production workflows.

## Phase 04 — Review & QA
- Static analysis, unit, widget, integration, and end-to-end tests.
- Test CRM, ERP, and CHAT workflows together.
- Test role boundaries, job-specific permissions, Owner overrides, inactive accounts, and unauthorized access.
- Test Arabic/English, RTL/LTR, responsive breakpoints, accessibility, and performance.
- Verify data integrity, audit logs, approval flows, and error recovery.
- Fix critical/high defects and publish a test report.

**Acceptance:** no open critical/high release blockers; agreed test suite is green; manual acceptance checklist is signed off.

## Phase 05 — Web Release
- Prepare production web build and environment configuration.
- Verify domain, SSL, auth redirects, Supabase connectivity, storage, and realtime.
- Confirm production migrations and rollback plan are explicitly approved.
- Deploy only after QA acceptance and deployment authorization.
- Run post-deployment smoke tests for login, role permissions, CRM, ERP, CHAT, and reports.

**Acceptance:** the live Web version is reachable, secured, and passes production smoke tests.

## Employee roles — mandatory cross-phase requirement

The employee job descriptions supplied by the Owner are captured in `docs/product/EMPLOYEE_JOB_ROLES_AND_ACCESS.md`. They apply across all five phases:

- Owner: separate top-level company/system owner, not an employee job title.
- Sales & Marketing Manager: plans, assigns, reviews, coaches, approves delegated operational work, and reports; does not replace employees' daily execution.
- Employee 1 — Lead Research & Prospecting: finds and qualifies prospects, gathers/maintains prospect data, and hands qualified leads to Sales.
- Employee 2 — Sales Conversion & Follow-up: contacts qualified leads, discovers needs, schedules follow-ups/meetings, sends only approved offers, and updates CRM.
- Social Media & Digital Marketing Specialist: manages approved publishing, inbox/community responses, content plans, channel metrics, and campaign proposals; paid campaigns require company approval and funding.

### Work schedule and reporting baseline
- Saturday through Thursday; Friday off.
- Two working hours per employee per working day; 12 hours per employee per week.
- Daily end-of-work report for every employee.
- Consolidated weekly report due Thursday before the work period ends.
- Role-specific time allocation and report contents follow the source documents.

## Production data integrity — mandatory across all phases

- No demo mode, mock repositories, sample business records, seeded customer identities, or in-memory fallbacks may ship in the application.
- If a module has no verified persistent backend, show an explicit unavailable state and keep write actions disabled.
- Never show a success state for a write unless the persistent backend confirms it.
- Automated test fixtures are allowed only inside test code and must never be wired into production providers.

## Change control
- Build on a dedicated feature branch and review diffs before merging.
- Keep `main`, Production, and live Supabase data/schema untouched until explicitly authorized.
- A phase is not complete because its screens or documentation exist; it closes only after its acceptance checks pass.
- Any scope expansion or change to employee responsibilities must be approved by the Owner.
