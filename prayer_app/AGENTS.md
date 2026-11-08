# Global Project Instructions

These instructions apply to the entire PrayerApp project and all of its subdirectories.

## Git and GitHub permissions

- Never initialize, create, publish, or connect a GitHub repository without the user's explicit permission.
- If a Git or GitHub repository already exists, do not create or switch branches without the user's explicit permission.
- Do not commit, amend, rebase, merge, push, or otherwise change Git history without the user's explicit permission.
- Never commit changes the user made. Treat existing working-tree changes as the user's property; preserve them and ask before an operation would include, overwrite, discard, or modify them.
- When permission is granted for a Git operation, keep the operation limited to the exact scope the user approved.

## Feature checkpoints

- After completing a feature and handing it to the user for testing, ask whether to commit and push the current work.
- Before fixing an issue found during testing, extending that feature, or adding further work to the same branch, check whether the completed work has been committed and pushed. If it has not, ask the user to approve that checkpoint and wait before making further code changes.
- Keep the remote branch up to date at these checkpoints. Commit and push only after explicit approval, within the approved scope and subject to the Git permissions above.

## Change safety

- Read and follow this file before making project changes.
- Preserve unrelated existing work and do not use destructive Git commands unless the user explicitly requests them.

## Android emulator launch

Whenever the user asks to open or start the emulator, start an available Android emulator, wait until Flutter detects it, then launch PrayerApp with its Supabase configuration loaded from `.env`. Use:

```powershell
flutter run -d <detected-emulator-id> --dart-define-from-file=.env
```

Do not use plain `flutter run` for this project because it omits the `.env` configuration and leaves account services unavailable. Check `flutter emulators` for the available emulator ID rather than assuming the default ID in `run-android.ps1` is current.

Every time the user asks to open or restart the emulator, prepare PrayerApp as if it was just installed: first close all running app activities in the emulator, clear data for `com.example.prayer_app`, revoke its runtime permissions, disable its special app access (including Accessibility, Notification Access, and draw-over-other-apps), and leave its account signed out and all PrayerApp settings at their defaults. Then start the emulator, wait for Android to finish booting, and launch PrayerApp with `.env` loaded. Reset only PrayerApp. Keep other apps, including Instagram, Reddit, Facebook, and TikTok, installed with their data, accounts, permissions, and settings intact. Do not factory-reset or wipe the emulator.
