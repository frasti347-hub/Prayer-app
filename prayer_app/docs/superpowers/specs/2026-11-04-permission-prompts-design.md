# Permission prompts

Approved behavior: check essential prayer permissions on app launch and successful login. Only show prompts for missing grants. Check Accessibility and Notification Access when the social blocker master switch is enabled, and enable blocking only after both grants are present. Recheck on returning from Android settings. Unknown status offers Retry; it is never treated as denied. Deferral lasts for the current visit only.

Extend the existing permission screens rather than introduce a second setup system. Separate prayer and blocker scopes. A gate silently continues when its scope is already granted. Android retains control of grants and existing blocker disclosures remain required. No dependencies or Git operations are needed.

Battery follow-up (approved November 5): treat allowed background activity as enabled even when battery optimization is active. Skip the prompt if enabled at entry. If enabled while that step is displayed, recheck on return and advance automatically, matching the other permission steps. Open app details so the user can manage App battery usage.
