# Design Guidelines

Visual direction based on the reference screenshots: a calm, dark, nighttime aesthetic — sky and moon imagery, minimal chrome, and one warm accent color doing most of the visual work.

## Color palette

| Role | Approx. hex | Used for |
|---|---|---|
| Background (deepest) | `#151A33` | Screen background |
| Surface / card | `#262C4D` | Cards, list rows, widget backgrounds — one step lighter than the screen behind it |
| Primary accent (gold) | `#D9A54B` | Moon icon, key icons, small highlights, borders on emphasis elements |
| Active/success accent (green) | `#3ED598` | The current/active prayer row, confirmed states, positive indicators |
| Text — primary | `#FFFFFF` | Headings, primary values (times, titles) |
| Text — secondary | `#9CA3C4` | Labels, captions, less important detail text |

Only two accent colors are in play at once (gold + green) against the dark navy base — don't introduce a third without a clear reason, and don't use bright saturated colors anywhere else on screen.

## Typography

- Headings: bold, white, sans-serif (system default is fine — e.g. Roboto on Android). Large and confident (24–32px range) for screen titles like "Prayer Times."
- Body/labels: same family, regular weight, smaller (14–16px), in the secondary text color.
- Numbers (times, countdowns) get slightly heavier weight than surrounding labels — they're the thing the user is scanning for.

## Layout patterns

- **List rows** (prayer times list): one row per prayer, laid out as icon/name on the left, time on the right, generous vertical padding (12–16px) between rows, subtle divider or just background-color separation rather than hard lines.
- **The current/active item is visually distinct** — in the reference, the active prayer row gets a solid green background fill and dark text, standing apart from the otherwise uniform dark rows. Use this same pattern for "today's next prayer" or "currently firing" states.
- **Cards, not bare lists.** Group related info (e.g. a widget's mini prayer schedule) inside a rounded-corner container with the surface color, rather than laying elements directly on the background.
- **Top-of-screen hero area** for illustration — the moon/sky artwork sits in its own zone above the functional content, not interleaved with it.
- Rounded corners throughout (roughly 16–20px radius) on cards, buttons, and containers — nothing sharp-edged.

## Iconography & imagery

- Simple, thin-line icons (bell, location pin, checkmark) — outlined style, not filled/solid icons, and not skeuomorphic detail.
- A soft glowing crescent moon and a starfield are the dominant illustrative motif — use restrained, low-detail, semi-transparent star dots against the dark background rather than a busy sky.
- Any silhouette imagery (e.g. a mosque/Kaaba silhouette) stays monochrome/gold-toned against the dark background — it's a mood element, not a focal point competing with the actual data.

## Motion & tone

- Calm, unhurried — no bright flashes, no saturated warning colors even for delayed/urgent states (this is a personal reminder app, not an alarm-clock-app aesthetic of urgency).
- The one place intensity is allowed to rise is the alarm-firing screen itself — even there, prefer the gold accent pulsing/brightening over introducing red, to stay inside this palette.

## Applying this to this project specifically

- The **heatmap's green** should sit in this same green family (`#3ED598`-ish) at its brightest, sliding toward a warm yellow (not the icy or neon yellow of a generic tracker app) as it moves through the gradient — keep it within the "warm, muted" character of the gold accent rather than a cold yellow.
- The **alarm screen** should keep the same dark/card/rounded-corner language as the rest of the app, even though it's full-screen — avoid the temptation to make it look like a generic jarring "alarm clock" screen (bright white, red, harsh sans-serif) just because it's high-stakes.
- The **schedule screen** (today's five times, with the override control) should closely mirror the reference's prayer-times list layout — active/next prayer highlighted in green, everything else in the muted dark rows.
