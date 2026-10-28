# Authentication

Users can sign in, restore a session, recover a password, and sign out without retaining private routes.

## Sub-features

- AU1 follows onboarding, rejected credentials, retry, Today, Settings, and Log out.
- AU2 covers restored sessions, recovery event precedence, password update, and callback errors.
- AU3 covers request validation, session changes during history requests, and account row isolation.
- AU4 covers three-page onboarding, permission setup, and completion persistence in both debug and release builds.

## How to get to it (user POV)

Use Log in or Sign up on the introduction, password recovery on sign-in, or Log out in Settings. Email confirmation, recovery, and Google sign-in return through the Android auth callback.

## Driving it with Flutter and PostgreSQL checks

Preconditions: Flutter packages and the local PGlite dependency in `supabase/tests`.

- Run `flutter test --no-pub test/auth_flow_test.dart test/services/supabase_auth_service_test.dart test/services/supabase_prayer_history_test.dart`. Expect UI, service requests, session restoration, and ownership checks to pass.
- The sign-in widget journey taps `Next` three times, chooses `Log in`, fills `Key('email-field')` and `Key('password-field')`, and taps `Sign in`. It requires `The email or password is incorrect.` for rejected credentials, then retries successfully. It opens `Settings`, chooses `Log out`, presses Back, and requires the signed-out introduction with no private route restored.
- Run `flutter test --no-pub test/onboarding_test.dart test/permission_setup_test.dart` for completion, interrupted setup, permission return, skipping, and persistence failures. Both host and Android journeys select `Set up later` after the three introduction pages to reach `Log in`.
- Run `npm test` from `supabase/tests`. Expect 14 PostgreSQL policy and constraint checks.

## Gotchas

The UI journey uses fake authentication at the existing service boundary. Supabase transport tests use a mock HTTP client. PGlite runs the checked-in migration locally. Hosted email delivery, expired deep links, OAuth provider configuration, refresh-token persistence across process death, and production RLS configuration require a test account and real callbacks. Debug preview navigation is not authentication.
