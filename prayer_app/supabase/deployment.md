# Hosted deployment verification

Verified on 2026-10-18 against project `qbxgltsvidqwywofsshz`.

- Applied `20261018125850_create_prayer_records.sql` through the signed-in
  Supabase SQL editor and recorded version `20261018125850` in
  `supabase_migrations.schema_migrations` in the same transaction.
- Confirmed `prayer_records` has row-level security enabled and three owner
  policies. Authenticated users have select, insert, and update privileges.
  They have no delete privilege. Anonymous users have no select privilege.
- The public REST endpoint recognizes the table and rejects anonymous access
  with PostgreSQL code `42501`.
- Email authentication and sign-up are enabled. Google authentication is
  disabled pending Google OAuth client credentials.
- Added `com.konikyt.prayer://login-callback` to the auth redirect allow list
  and verified it persisted after reloading the dashboard.
- On 2026-11-18, after the package ID changed to `app.praymate`, replaced that
  entry with `app.praymate://login-callback` through the Management API and
  read the setting back to confirm it. It is now the only allowed redirect.
- On 2026-11-19, turned off the email provider through the Management API
  because the project has no SMTP server and the app offers only Google
  sign-in. A sign-up request to the public API now fails with
  `email_provider_disabled`. The three existing email accounts remain but can
  no longer sign in with a password.
- Applied `20261018131455_revoke_rls_auto_enable_client_execute.sql` to remove
  execution grants on `public.rls_auto_enable()` from `PUBLIC`, `anon`, and
  `authenticated`. Verified all three have no execution access, while the owner
  retains access and the `ensure_rls` event trigger remains enabled. A table
  created in a rolled-back verification transaction received RLS automatically.
- Reran Security Advisor after the permission fix. It reports no findings.
- On 2026-11-19, found that `20261114120000_add_delete_own_account.sql` and
  `20261115160000_add_alarm_off_outcomes.sql` had never been applied, so
  Delete account failed in the app because `public.delete_own_account()` did
  not exist. Applied both through the Management API, each recording its
  version in `supabase_migrations.schema_migrations` in the same transaction.
  Verified that `authenticated` can execute the function and `anon` cannot, that
  an anonymous REST call to the RPC returns `42501`, and that
  `prayer_records_response_bucket_check` now allows `alarm_off` and
  `self_reported`.
- All 14 local PostgreSQL policy and constraint checks pass against the exact
  migration file. The Flutter integration has 28 passing targeted tests.

The app's public configuration is in the ignored `.env` file. Run from
`prayer_app` with:

```text
flutter run --dart-define-from-file=.env
```

Android sign-up, email confirmation, session restoration, and password recovery
still require a real device check. No test account or invented prayer history
was created in the hosted project. Prayer-response handlers and upload recovery
remain deferred.
