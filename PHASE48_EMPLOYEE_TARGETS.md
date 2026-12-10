# Phase 48 — Employee Targets & Performance

## Scope
Weekly performance tracking for CODEX's Sales, Marketing, and Page Manager roles. This is operational performance tracking, not HR, payroll, leave, or disciplinary management.

## Weekly target presets
- Marketing: 20 researched leads, 10 qualified leads, 3 competitor reviews, 2 market analyses, 3 partnership opportunities, 3 marketing ideas.
- Sales: 15 first outreach attempts, 10 follow-ups, 5 serious conversations, 2 meetings, 2 proposals sent.
- Page Manager: 5 published videos, 6 inbox/comment response days, 3 competitor pages reviewed, 5 content ideas.

Work week is Saturday through Thursday; Friday is off.

## Implemented
- Added department and notes metadata to existing employee_targets.
- Added employee_target_updates to submit quantities with optional supporting notes.
- Members can submit progress only for their own assigned targets.
- Owner/Admin with targets.manage can create targets for active Member accounts and approve/reject submitted progress.
- Approved quantities are aggregated into employee_targets.actual_value automatically.
- Pending or rejected entries do not count toward achievement.
- Reviewed entries are immutable; submitted quantity and identity cannot be altered during review.
- RLS, audit logging, indexes, period uniqueness, and weekly target route/navigation.
- No sample targets, employees, or fake performance data inserted.

## Permissions
- Target visibility follows existing employee_targets RLS: members see their own targets; users with reports.view_all (Owner/Admin) see team targets.
- Target management follows existing targets.manage (Owner/Admin).
- Progress submission is self-only.
- Review is manager-only and recorded with reviewer UID and timestamp.

## Limitations
- Progress is submitted manually and approved by a manager. Automatic proof from CRM, sales activity, social platform publishing, or inbox integrations is not yet connected.
- Employee directory is limited to active users with role=member; no user accounts were created.
- Weekly page calculates Saturday–Thursday using the device's local calendar.
