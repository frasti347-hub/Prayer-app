# Supabase setup

The app uses hosted project `qbxgltsvidqwywofsshz`. Local `.env` configuration is
present and ignored by Git. See [deployment verification](deployment.md) for the
applied migration, auth settings, and remaining device checks.

## Create the project

1. Open https://supabase.com/dashboard and create a project in your organization.
2. Choose a project name, a database password, and a region near your users.
   Keep the database password private.
3. Wait until the project is ready. In the project's Connect panel, copy the
   project URL and publishable key. A legacy anon key is also supported.
4. In `prayer_app`, copy `.env.example` to `.env` and replace both values:

   ```powershell
   Copy-Item .env.example .env
   ```

   `.env` is ignored by Git. The publishable key is public client configuration;
   row-level security protects user data. Never put a service-role key, secret
   key, database password, or personal access token in this file.

## Apply the schema migration

The current project's migrations are already applied and recorded. For a new
project, use the Supabase CLI from the `prayer_app` directory:

```text
supabase login
supabase link --project-ref YOUR_PROJECT_REF
supabase db push
```

The project reference is the identifier in your Supabase project dashboard URL.
This applies the files in `migrations/` and records them in Supabase migration
history. `20261018125850_create_prayer_records.sql` creates `prayer_records`, its unique
constraint, data checks, indexes, and select/insert/update policies. Anonymous
clients have no table access. Authenticated clients can access only rows where
`user_id = auth.uid()`. No delete API is granted to the app.

`20261018131455_revoke_rls_auto_enable_client_execute.sql` removes client
execution access to Supabase's optional `rls_auto_enable()` helper, if present.
Its internal event trigger continues to enable RLS on new tables.

Do not run the migration a second time manually. Future schema changes should
be separate migration files.

## Configure authentication

- Enable email/password authentication. Keep email confirmation enabled if you
  want new users to confirm their address before signing in.
- Under Authentication > URL Configuration, add this redirect URL exactly:

  ```text
  com.konikyt.prayer://login-callback
  ```

- The Android manifest handles that callback for account confirmation, Google
  sign-in, and password recovery. Password recovery opens the new-password form.
- To enable Google sign-in, configure the Google provider in Supabase with your
  Google OAuth client ID and secret. In Google Cloud, use the Supabase callback
  URL shown in the provider configuration as an authorized redirect URI.
  These provider secrets belong in Supabase, never in the app's `.env`.
- Configure email delivery in Supabase for your intended users. Default hosted
  email delivery has restrictions; use your own SMTP configuration for release.

## Run the Android app

```text
flutter pub get
flutter run --dart-define-from-file=.env
```

Use the same `--dart-define-from-file=.env` flag for release builds.
Without configuration, debug builds retain the existing visual-preview flow.
With configuration, debug and release sign-in both require real authentication.
Release builds never create a fake authenticated session.

Sign up with a test account, open the confirmation link on the same Android
device, sign out, and sign in again. Relaunch to verify session restoration.
Test password recovery and Google callbacks on that device as well.

The heatmap reads cloud history and total missed counts for the signed-in user.
With no records, it shows an empty history state. `upsertOutcome` is available
for future prayer-response handlers. Those handlers, local upload-failure flags,
and a user-initiated upload Retry action are still deferred. This phase does not
write invented prayer outcomes or add an automatic upload queue.

## Run the tests

```text
flutter analyze
flutter test
npm ci --prefix supabase/tests
npm test --prefix supabase/tests
```

The PostgreSQL tests execute the exact migration in PGlite with two test users,
the authenticated/anon roles, and an `auth.uid()` fixture. They check actual RLS
behavior, conflict handling, and constraints. Flutter tests use mocked Supabase
HTTP responses and session events; they do not contact your hosted project.
Live callbacks and hosted configuration require the device check above.

The existing onboarding test that expects debug relaunch to skip onboarding
still conflicts with the app's deliberate debug replay behavior.

## Reference documentation

- https://supabase.com/docs/guides/getting-started/quickstarts/flutter
- https://supabase.com/docs/guides/deployment/database-migrations
- https://supabase.com/docs/guides/auth/social-login/auth-google
- https://supabase.com/docs/guides/database/postgres/row-level-security
