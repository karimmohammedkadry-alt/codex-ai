# CODEX Product Roadmap — Database Last

## Approved product scope

CODEX is a unified business management platform. The virtual 3D office is removed from the product scope and must not be reintroduced unless the owner explicitly requests it.

Included modules:
- ERP: HR, employees, attendance, leave, payroll, finance, invoices, expenses, projects, tasks, and documents.
- CRM: leads, customers, sales pipeline, quotations, follow-ups, and interaction history.
- CODEX Chat: internal direct and group conversations, attachments, and contextual links to customers/projects/tasks.
- AI Agents: configurable assistants with explicitly scoped tools, permissions, approval gates, and execution logs.
- Reports & Analytics: operational, sales, HR, and financial reporting.
- Users & Permissions: Owner, Admin, and Member roles, with Owner-managed granular permissions.

## Mandatory delivery order

1. Frontend foundation and complete screen/navigation inventory.
2. Backend application architecture and business services, isolated from any specific database.
3. ERP modules.
4. CRM modules.
5. Internal CODEX Chat.
6. AI Agents.
7. Reports & Analytics.
8. Users, roles, and granular permissions.
9. Integration testing, security review, accessibility, and QA.
10. Database design and final data-provider integration.
11. Release preparation and deployment.

## Database-last constraints

- Do not create, alter, truncate, seed, or delete production database objects or records before phase 10.
- Do not change Supabase Auth, RLS, policies, Storage, SQL migrations, or production settings before phase 10.
- Existing Supabase code may be inspected for compatibility, but new feature work must use repository/service interfaces and clearly labelled local demo data.
- Demo data must never be presented as remotely persisted or synchronized.
- Keep the final database provider replaceable behind repository interfaces; feature UI and business rules must not depend directly on Supabase query APIs.
- Before phase 10, no claim of durable cross-device persistence or real-time synchronization is allowed.

## Branch and release controls

- Work on a dedicated feature branch for each phase.
- Keep main unchanged until the owner explicitly approves a merge.
- Do not deploy production or change production configuration without explicit approval.
- Run available automated checks for each code change and report exact results.
- Preserve the existing CODEX visual identity and supported platforms; do not perform unrelated redesigns.

## Superseded planning

Any earlier schema-first or Supabase-first phase proposal is deferred. The finance foundation design is a reference only until the database phase. The virtual 3D office is out of scope.
