# Authentication

Users can sign in, restore a session, recover a password, and sign out without retaining private routes.

## Sub-features

- AU1 follows onboarding, rejected credentials, retry, Today, Settings, and Log out.
- AU2 covers restored sessions, recovery event precedence, password update, and callback errors.
- AU3 covers request validation, session changes during history requests, and account row isolation.
- AU4 covers three-page onboarding, the startup permission gate, and completion persistence. Host tests and the device runner use debug builds only.

## How to get to it (user POV)

The introduction offers `Continue with Google`. `Log in` and `Sign up` appear only when `SupabaseConfig.emailSignIn` is true, which is off in every build and turned on only by tests. Email sign-in leads to password recovery. Log out is in Settings. Email confirmation, recovery, and Google sign-in return through `app.praymate://login-callback`.

## Driving it with Flutter and PostgreSQL checks

Preconditions: Flutter packages and the local PGlite dependency in `supabase/tests`. Real sign-in on a device also needs `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, and `GOOGLE_WEB_CLIENT_ID` from `.env` (`--dart-define-from-file=.env`), a Google account on the emulator, and the build's signing SHA-1 registered for Google sign-in.

- Run `flutter test --no-pub test/auth_flow_test.dart test/services/supabase_auth_service_test.dart test/services/supabase_prayer_history_test.dart`. Expect UI, service requests, session restoration, and ownership checks to pass.
- The sign-in widget journey turns on `emailSignIn`, taps `Next` three times, grants startup permissions, chooses `Log in`, fills `Key('email-field')` and `Key('password-field')`, and taps `Sign in`. It requires `The email or password is incorrect.` for rejected credentials, then retries successfully. It opens `Settings`, chooses `Log out`, presses Back, and requires the signed-out introduction with no private route restored.
- Run `flutter test --no-pub test/onboarding_test.dart test/permission_setup_test.dart` for completion, interrupted setup, permission return, and the recheck on every launch. These tests require `Set up later` to be absent from startup setup. The host journey grants permissions through a fake service, and the Android runner grants them through the shell, before reaching `Continue with Google`.
- Run `npm test` from `supabase/tests`. Expect `26 PostgreSQL policy and constraint checks passed.`

## Gotchas

The UI journey uses fake authentication at the existing service boundary. Supabase transport tests use a mock HTTP client. PGlite runs the checked-in migration locally. Hosted email delivery, expired deep links, OAuth provider configuration, refresh-token persistence across process death, and production RLS configuration require a test account and real callbacks. Debug preview navigation is not authentication.
