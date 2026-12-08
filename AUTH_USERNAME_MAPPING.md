# CODEX username/password login mapping

The login screen accepts a CODEX username and password. It does **not** ask users to enter their Gmail address.

The Flutter client calls the `codex-username-login` Supabase Edge Function. The function:
1. Finds the active `public.app_users` row by username (case-insensitive).
2. Resolves the row's `firebase_uid` to the corresponding Supabase Auth user.
3. Uses that Auth user's current email internally to validate the submitted password with Supabase Auth.
4. Returns the normal Supabase session to the Flutter client.

This means usernames can authenticate regardless of whether their Auth email is a real contact Gmail or a reserved synthetic `@codex.invalid` address. The Auth email is not exposed as a login requirement.

## Current Owner usernames

| CODEX username | Auth identity email | Contact email in app_users |
|---|---|---|
| KARIM | `karimmohammedkadry@gmail.com` | `karimmohammedkadry@gmail.com` |
| Hema | `codexwork59@gmail.com` | `codexwork59@gmail.com` |

Do not change these Owner Auth emails to `@codex.invalid`. Their existing Auth user IDs and passwords remain the same after the username-link migration.

Admin and Member accounts created by `codex-create-user` continue to use synthetic `<username>@codex.invalid` Auth emails internally. Those addresses are not used for communication.

## Security requirements

- Keep `SUPABASE_SERVICE_ROLE_KEY` only in Supabase Edge Function secrets.
- Never query or expose Auth emails from the Flutter client.
- Keep the login endpoint's generic failure message for unknown usernames, disabled accounts, and invalid passwords.
- Supabase Auth remains responsible for password verification and its normal sign-in rate limits.
