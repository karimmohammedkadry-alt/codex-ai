# Phase 48 — Employee Targets & Performance

## Weekly target presets
- Marketing: 20 researched leads, 10 qualified leads, 3 competitor reviews, 2 market analyses, 3 partnership opportunities, 3 marketing ideas.
- Sales: 15 first outreach attempts, 10 follow-ups, 5 serious conversations, 2 meetings, 2 proposals sent.
- Page Manager: 5 published videos, 6 inbox/comment response days, 3 competitor pages reviewed, 5 content ideas.
- Work week: Saturday through Thursday; Friday off.

## Implemented
- Extended the existing employee_targets table with department and notes metadata.
- Added employee_target_updates to submit progress quantities with optional notes.
- Members submit progress only for their own assigned targets.
- Owner/Admin with targets.manage create targets for active Member accounts and approve/reject progress.
- Only approved quantities contribute to employee_targets.actual_value.
- Pending and rejected entries do not count.
- Reviewed entries are immutable; identity and submitted quantity cannot be changed.
- RLS, audit logging, period uniqueness, and indexes.
- Added weekly targets UI, employee assignment, progress submission, manager review queue, and navigation.
- No sample employees, targets, or fake performance data were inserted.

## Permissions
- Members see their own targets and submit progress for those targets.
- Owner/Admin with reports.view_all see team targets.
- Owner/Admin with targets.manage create targets and review progress.

## Limitations
- Progress is manually submitted and manager-approved; automatic proof from CRM, sales activity, publishing, or inbox integrations is not connected yet.
- No accounts were created. Employee dropdown includes only active Member users.
- Week dates use the device's local calendar.
