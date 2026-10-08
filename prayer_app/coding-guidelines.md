# Coding Practice Guidelines

Applies to all code written for this project, local or cloud-facing.

## Security

- **Never hardcode secrets.** Supabase URL/key, and later any signing credentials, load from `.env` (or platform-appropriate secure storage) — never inline in a `.dart` file that gets committed.
- **Every Supabase table must have row-level security (RLS) enabled**, with an explicit policy scoping reads/writes to `auth.uid() = user_id`. A table with RLS off, or a permissive `using (true)` policy, is not acceptable even temporarily during development.
- **Validate on the way in, not just the way out.** Any value coming from user input (an override time, a settings field) gets checked for a sane range/type before it's written to a table — don't trust that the UI layer alone will prevent bad values.
- **Least-privilege permissions.** Only request the exact Android permissions the feature in front of you needs, at the point it's needed — not everything up front "in case."
- **Don't log sensitive values.** Debug logs are fine for timestamps and status strings; never print full Supabase keys or auth tokens to console output.

## Scalability & future-proofing

- **Keep layers separate**, per the file layout already established: UI code never runs SQL or Supabase calls directly — it always goes through the provider/state layer. This means the storage layer can be swapped or extended later without touching every screen.
- **Design tables to be additive.** New columns and new tables should be addable without rewriting existing ones — avoid packing multiple unrelated values into a single text/JSON blob column just to avoid a migration later.
- **Every schema change is a migration, not a manual edit.** Once the app has real user data, changes to local tables or Supabase tables go through a versioned migration path, not an ad hoc `ALTER TABLE` run once and forgotten.
- **No magic numbers/strings.** Status values (`pending`, `confirmed`, `missed`), response buckets, and similar fixed sets belong in a single shared enum/constants file — not typed as raw strings scattered across multiple files, which breaks silently on a typo.
- **Write functions that assume more will be added later.** For example, the prayer sequence (Fajr → Isha) should be defined as an ordered list in one place, not hardcoded as five separate if/else branches — so adding a data point later doesn't mean hunting through the codebase.

## General code quality

- **One function, one responsibility.** A function that fires an alarm shouldn't also be the one deciding UI colors — keep the boundary from the wiring section of the spec intact in the actual code, not just on paper.
- **Name things for what they store, not how they're used today.** `response_bucket`, not `color` — the underlying meaning survives even if the actual color values change later.
- **Guard against re-entrancy.** Anything triggered by an alarm or a background callback should check current state before acting (e.g. don't double-mark a prayer confirmed if the callback somehow fires twice).
- **Comment the *why*, not the *what*.** Especially around any behavior that isn't obvious from the code itself — e.g. why a missed-prayer check happens at the *next* alarm's fire time rather than on a timer.
- **Every new phase gets tested on a real device before merging**, per the build-order plan — untested background/alarm code is treated as unfinished, not "probably fine."

## Git hygiene

- One feature/phase per branch, merged only after real-device testing.
- No secrets, keystores, or `.env` files ever committed — confirmed via `.gitignore` before every push, not after.
- Commit messages describe the behavior added, not "fix" or "update."
