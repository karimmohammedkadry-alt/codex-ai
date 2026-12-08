# CODEX SYSTEM — Employee Job Roles & Access Baseline

**Status:** Product requirements for Phase 01 Frontend and later authorization/backend phases.  
**Source documents:** `CODEX_Sales_Marketing_Team_Plan.pdf` (pages 1–6) and `CODEX_Social_Media_Manual.pdf` (pages 1–4).  
**Scope:** Employee job responsibilities are distinct from technical system roles. The Owner is not an employee job title.

## 1. Two separate concepts

- **System role** controls application access: `Owner`, `Admin`, `Member`.
- **Job title / department** describes the person's work: for example, Sales & Marketing Manager, Lead Research, Sales Conversion, or Social Media & Digital Marketing.
- A job title must never silently grant broad system permissions. The Owner assigns the system role and can tune individual permissions.
- The Owner remains the top-level account and approval authority. Employee roles below do not replace or inherit Owner authority.

## 2. Employee job catalogue

### A. Sales & Marketing Manager
**Suggested system role:** Admin, only when the Owner authorizes operational team-management permissions.

Responsibilities:
- Set monthly and weekly sales/marketing goals and the work plan.
- Distribute tasks and priorities, monitor execution, and coach beginner employees.
- Review prospect quality, CRM records, communication quality, customer experience, campaign proposals, and performance indicators.
- Approve daily work distribution and prepare the weekly management report.
- Escalate pricing, discounts, contracts, commitments, and company-funded advertising for Owner/authorized management approval.

Boundaries:
- Manages and reviews the team; the role is not intended to replace employees by doing all prospecting and follow-up work.
- Does not gain Owner-only authority, unrestricted user administration, or production/system settings by virtue of the job title.
- The source plan reserves two working hours daily for management, coaching, review, and removing blockers.

### B. Lead Research & Prospecting Specialist (Employee 1)
**Suggested system role:** Member.

Responsibilities:
- Research companies and businesses that may need websites, apps, or digital services.
- Collect and maintain prospect details: business name, activity, area, contact channels, website presence, and relevant notes.
- Review competitors, market sectors, and potential partnership/referral opportunities.
- Identify the likely need/opportunity and prepare a concise research summary.
- Hand qualified prospects to the sales-conversion employee with a clear reason for qualification.

Boundaries:
- Does not negotiate prices, discounts, or contract terms.
- Does not launch paid ads or change approved offers.
- Does not promise delivery dates or services on behalf of the company.

Two-hour daily allocation from the source plan: 20 minutes priorities, 70 minutes research, 20 minutes data organization/handoff, 10 minutes work-log update.

### C. Sales Conversion & Follow-up Specialist (Employee 2)
**Suggested system role:** Member.

Responsibilities:
- Review qualified leads handed over by research/marketing.
- Read prospect history and understand the business need before contacting them.
- Contact prospects professionally, explain approved services, ask discovery questions, and record the outcome.
- Arrange follow-up dates, calls, and meetings.
- Send only approved price offers and update the CRM stage and interaction history.
- Record objections, lost reasons, and next actions.

Boundaries:
- Cannot change prices, create discounts, sign agreements, or make unapproved commitments.
- Escalates complaints, exceptional requests, and major objections to the manager.
- Must not spam prospects or duplicate another employee's active follow-up.

Two-hour daily allocation from the source plan: 15 minutes priorities, 75 minutes contact/follow-up, 20 minutes meeting or approved-offer preparation, 10 minutes CRM update.

### D. Social Media & Digital Marketing Specialist
**Suggested system role:** Member by default; grant only the specific publishing, inbox, and reporting permissions needed.

Responsibilities:
- Manage approved social platforms and publishing calendar.
- Prepare/publish approved content, captions, hashtags, and platform-specific adaptations.
- Monitor comments, messages, reach, views, engagement, and account health.
- Answer general questions and route sales inquiries to the sales team.
- Prepare weekly/monthly content plans and performance reports.
- Research competitors and potential customers where relevant.
- Propose campaigns and budgets for review.

Boundaries:
- Paid advertising is activated only after the company approves and funds the campaign.
- Employees must not pay advertising costs personally.
- No budget changes, campaign extensions, new spend, price changes, or commercial commitments without approval.
- Content outside the role's scope (including photography/design/production if not assigned) must be assigned or approved separately.

## 3. Recommended application permission model

| Capability | Owner | Sales & Marketing Manager | Employee 1: Research | Employee 2: Sales | Social Media |
|---|---|---|---|---|---|
| All-company settings and security | Full | No by default | No | No | No |
| Manage users / assign system roles | Full | No by default | No | No | No |
| View own dashboard and tasks | Yes | Yes | Yes | Yes | Yes |
| View all team tasks and team reports | Yes | Yes, if granted | No by default | No by default | No by default |
| Create/edit prospect records | Yes | Yes | Yes | Yes, assigned/qualified records | Limited to approved prospecting scope |
| Assign leads to employees | Yes | Yes, if granted | No | No | No |
| View all clients and export all data | Yes | Only if explicitly granted | No | No | No |
| Update assigned client/activity history | Yes | Yes | Yes, research fields | Yes, contact and follow-up fields | Only social inquiry/source fields if granted |
| Change prices, discounts, contracts | Yes / authorized approval | No unless separately delegated | No | No | No |
| Publish social content | Yes | Review/approve if delegated | No | No | Yes, within approved calendar |
| Launch/change paid campaigns | Approve/fund | Propose/manage only after approval | No | No | Only within approved budget and scope |
| View company-wide finance / payroll | Yes | No by default | No | No | No |
| Access chat and notifications | Yes | Team scope | Assigned/team scope | Assigned/team scope | Assigned/team scope |

This matrix is a proposed starting policy derived from the uploaded role boundaries. It is not yet a claim that all these controls are implemented in the backend. The Owner must be able to override permissions per employee.

## 4. Reporting and working schedule

From the Sales & Marketing team plan:
- Working days: Saturday through Thursday.
- Each employee works two hours per day.
- Friday is the weekly day off.
- Total planned work: 12 hours per employee per week.
- Every employee submits a daily end-of-work report covering completed work, new prospects/customers, follow-ups, outcomes, blockers, and next action.
- A weekly report is submitted on Thursday before the work period ends; Friday is not a reporting/work day.
- The manager reviews individual reports and submits the consolidated weekly report to the Owner.

The social-media manual additionally calls for daily activity reporting, weekly performance review, and a monthly comparison of reach/engagement, content performance, inquiries, campaign spend/results (only where campaigns were approved), competitor observations, and next-month recommendations.

## 5. Frontend acceptance requirements

- Account creation must show **System Role** separately from **Job Title**.
- The Owner must be able to identify an employee's department and job title in the user list.
- The interface must not label every employee simply as “Admin” or “Member”; show both the technical role and job title.
- Permission controls must remain individually adjustable by the Owner.
- Do not automatically elevate the Social Media Specialist or either sales employee to Admin.
- Show clear approval boundaries for pricing, discounts, contracts, and paid-ad budgets.
- Do not claim that job-title selection itself enforces backend security. Enforcement belongs in trusted backend authorization and Supabase RLS.

## 6. Implementation status

### Completed frontend work
- [x] Job-title choices added to the user-creation frontend for the three roles in the Sales & Marketing plan and the Social Media role.
- [x] User-creation UI labels technical system role separately from job title.
- [x] User directory displays job title and system role separately.
- [x] Task visibility presentation logic filters by signed-in account or team-task permission.
- [x] Unit tests cover employee, manager, and missing-identity task visibility.
- [x] Removed the in-memory/demo repository implementations for Clients, CRM activities, and Tasks.
- [x] Disabled temporary task/CRM creation actions and temporary settings controls where no durable backend exists.

### Production integrity rule
- The app must never silently fall back to sample, mock, seeded, or in-memory business records.
- Until a persistent Supabase repository is implemented and verified for a module, that module must show a clear unavailable/not-connected state and must not accept writes that appear to have been saved.
- The Home dashboard currently uses unavailable placeholders rather than fabricated KPIs.
- Unit/widget tests are retained as quality checks; test fixtures are not production data.

### Important limitations
- Clients, CRM activities, and Tasks currently have repository contracts but no persistent Supabase implementation. Their providers fail closed; these modules are intentionally unavailable rather than pretending to save records.
- The task visibility helper is client-side presentation logic only. It is not authorization and does not protect database records.
- Manager-to-employee task assignment is not implemented.
- Settings controls are disabled until durable preference storage is implemented.
- Do not treat these modules as production-ready until persistent repositories, trusted authorization, Supabase RLS, and integration tests are implemented.

### Remaining work
- [ ] Implement and test Supabase repositories for Clients, CRM activities, and Tasks using the reconciled live schema.
- [ ] Add role-aware navigation and individual permission overrides.
- [ ] Implement backend/RLS enforcement for the permission matrix.
- [ ] Add manager task assignment with validated employee selection and backend authorization.
- [ ] Add daily and Thursday weekly report workflows.
- [ ] Add durable settings storage.
- [ ] Add approval workflows for prices, discounts, contracts, and paid-ad budgets.
