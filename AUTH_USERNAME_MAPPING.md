# Existing Owner login identity mapping

The CODEX Flutter login normalizes the entered username to lowercase and signs in with:

`<username>@codex.invalid`

The two existing Auth users were originally created with their real Gmail addresses. Their `public.app_users.email` values should remain real contact addresses, but their **Supabase Auth login emails** must be changed to the synthetic addresses below so username/password login works.

| Username in CODEX | Current Auth email | Required Auth login email | Contact email retained in app_users |
|---|---|---|---|
| KARIM | [REDACTED_OWNER_EMAIL] | karim@codex.invalid | [REDACTED_OWNER_EMAIL] |
| Hema | [REDACTED_OWNER_EMAIL] | hema@codex.invalid | [REDACTED_OWNER_EMAIL] |

## Dashboard steps
1. Open the CODEX SYSTEM project's Authentication → Users page.
2. Edit KARIM's Auth user and change only its Auth email to `karim@codex.invalid`.
3. Edit Hema's Auth user and change only its Auth email to `hema@codex.invalid`.
4. Keep both Auth user IDs unchanged. Do not delete and recreate either user.
5. Do not change the `public.app_users.email` contact values.
6. If the Dashboard requests email confirmation, complete the supported admin confirmation flow; the synthetic domain is intentionally non-deliverable and the accounts are provisioned internally.

## Verify after the email updates
Run in the Supabase SQL Editor:

```sql
select
  u.username,
  u.email as contact_email,
  a.email as auth_login_email,
  lower(u.username) || '@codex.invalid' as expected_auth_login_email,
  (lower(a.email) = lower(u.username) || '@codex.invalid') as login_mapping_ok
from public.app_users u
join auth.users a on a.id::text = u.firebase_uid
where lower(u.email) in (
  '[REDACTED_OWNER_EMAIL]',
  '[REDACTED_OWNER_EMAIL]'
)
order by u.username;
```

Both rows must show `login_mapping_ok = true`. This mapping is required before attempting username/password sign-in.
