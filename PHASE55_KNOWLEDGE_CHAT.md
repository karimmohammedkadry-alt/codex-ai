# Phase 55 — Knowledge Base & Internal Communication

## Knowledge Base
- Article types: SOP, guide, troubleshooting, policy, and reference.
- Tags support multi-tag classification and search.
- Articles can link to a project, task, client, or social campaign by UUID.
- Optional review due date.
- Content edits create immutable revision snapshots.
- Article version increments only when content/metadata changes; status-only publish/archive transitions do not create content versions.
- Revision history is visible according to the parent article's existing visibility and knowledge permissions.

## Internal Chat
- Searchable team contact picker.
- Unread counts are queried independently of the last 150 messages shown in the conversation.
- Selecting a direct conversation marks all unread messages from that sender as read.
- Team announcement mode does not mark direct messages read.
- Direct message bubbles show sent/read receipt state.
- Sender display names come from the restricted chat contact directory.

## Chat security
- Direct-message recipients can update only the `read_at` field.
- A trigger blocks changes to message body, sender, recipient, team-wide flag, subject, or creation time.
- Read receipts can be set only once by the active recipient.
- Team-wide messages are not mutable through the recipient read-receipt policy.

## Access and data safety
- Existing Knowledge Base permissions remain in force.
- Revision history has RLS and no direct authenticated insert/update/delete policies.
- No sample articles, messages, or user records were inserted.
