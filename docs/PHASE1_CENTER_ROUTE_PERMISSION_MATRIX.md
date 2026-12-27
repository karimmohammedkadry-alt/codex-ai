# Phase 1 — Center Route & Permission Matrix

This matrix documents the canonical entry routes added on `codex/unified-mainline-phase1-2026-12-27`. It is a source-level map, not a substitute for RLS or end-to-end authorization tests.

| Center | Entry / Overview | Child route | Route-level permission |
|---|---|---|---|
| Business | `/business-center` | Clients | `clients.view` |
| Business | `/business-center` | Client create | `clients.manage` |
| Business | `/business-center` | Client edit | `clients.manage` or `clients.update_assigned` |
| Business | `/business-center` | CRM | `crm.view` |
| Business | `/business-center` | Sales | `sales.view` |
| Business | `/business-center` | Contracts | `contracts.view` or `contracts.manage` |
| Business | `/business-center` | Invoices | `finance.view` |
| Operations | `/operations-center` | Projects / lifecycle | `projects.view` or `projects.manage` |
| Operations | `/operations-center` | Tasks | `tasks.view` or `tasks.manage` |
| Operations | `/operations-center` | Calendar | `tasks.view`, `projects.view`, or `social.view` |
| Operations | `/operations-center` | Knowledge | `knowledge.view` or `knowledge.manage` |
| Operations | `/operations-center` | Automation | `automation.view` |
| People | `/people-center` | Users | `users.manage` |
| People | `/people-center` | Chat | `chat.view` |
| People | `/people-center` | Attendance / shifts | `attendance.view`, `attendance.view_all`, `attendance.manage`, or `attendance.review` |
| People | `/people-center` | Targets | `targets.view` |
| Finance | `/finance-center` (existing ERP dashboard) | Invoices | `finance.view` |
| Finance | `/finance-center` | Reports | `reports.view` |
| AI | `/ai-center` | Assistant | `ai.view` |
| AI | `/ai-center` | Agents & Runs | `ai.view` or `ai.manage` |
| AI | `/ai-center` | Automation | `automation.view` |
| AI | `/ai-center` | Knowledge | `knowledge.view` or `knowledge.manage` |
| AI | `/ai-center` | Integrations | `integrations.view` |
| Control | `/control-center` | Monitoring | `infrastructure.view` |
| Control | `/control-center` | Reports | `reports.view` |
| Control | `/control-center` | Approvals | Matching attendance/targets/finance/AI/knowledge management or review permissions |
| Control | `/control-center` | Audit | `audit.view` |
| Control | `/control-center` | Settings | `settings.view` |
| Control | `/control-center/settings` | System Logs | Owner role only |
| Control | `/control-center/settings` | Excel training | `settings.manage` or `clients.import` |
| Social | `/social` | Existing tabs | `social.view` plus action-specific manage/create/edit/schedule/publish permissions |

## Compatibility and safeguards

- Existing top-level routes remain available for older links, notifications and feature-internal navigation.
- New center child routes use the same page widgets and repositories as their legacy counterparts; no parallel business-data implementation was introduced.
- Client create/edit routes retain stricter write permissions; visibility of a parent center does not grant create/edit rights.
- System Logs remains Owner-only after nesting under Control Center Settings.
- Supabase Row Level Security remains the data boundary. Route guards and UI visibility are defense-in-depth, not replacements for RLS.
- Automated authorization, deep-link and role-matrix tests are deferred to Phase 5, as agreed. Until then this matrix is source-reviewed, not runtime-certified.
