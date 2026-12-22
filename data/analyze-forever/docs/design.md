# AnalyzeForever design

## Visual direction

AnalyzeForever is a post-pull review tool for Warcraft Logs. Give it a near-black shell, flat charcoal panels, and a narrow amber accent. The replay should feel as dark as the rest of the app, with class markers and mechanic events carrying most of its color. On data-heavy screens, the strongest visual signals should be the selected pull, the values the user is comparing, and the current position in the fight.

Keep the existing triangular mark and wordmark. Set the mark in amber and the name in off-white. Let the report form, player table, and replay canvas carry each page. Use thin rules, compact controls, and small corner radii throughout.

## Color

| Token | Value | Use |
| --- | --- | --- |
| `--bg` | `#09090B` | Page and top bar |
| `--panel` | `#101013` | Tables, report groups, and side panels |
| `--panel-2` | `#17171C` | Headers, overlays, and raised controls |
| `--hover` | `#202026` | Hovered rows and secondary controls |
| `--line` | `#2C2C34` | Dividers and decorative borders |
| `--control-line` | `#6C6C7D` | Boundaries needed to identify inputs and controls |
| `--text` | `#F0EFF2` | Titles, player names, and key values |
| `--secondary` | `#A7A7B2` | Body copy, table headings, and labels |
| `--muted` | `#898995` | Timestamps, supporting metadata, and placeholders |
| `--gold` | `#E4B66B` | Primary actions, focus, active tab underline, and playhead |
| `--gold-hover` | `#F0C783` | Hovered primary actions |
| `--on-gold` | `#17110A` | Text and icons on filled amber controls |
| `--selected` | `#2A2117` | Selected pull and current mechanic backgrounds |
| `--kill` / `--kill-bg` | `#76C99A` / `#14241B` | Kill label and tint, with green also used for successful consumable use |
| `--wipe` / `--wipe-bg` | `#F08B88` / `#2B191C` | Wipe label and tint, with coral also used for deaths, damage from ticked abilities, and errors |

Fill the Analyze and Play buttons in amber. For selection, use a small amber edge or underline with off-white text. Show keyboard focus with a 2 px amber outline and a 2 px gap so it reads separately from selection. Give links a visible underline on hover and focus, and keep inline links in running text underlined. Set `color-scheme: dark` so native controls fit the palette.

## Type and spacing

- Use `"Segoe UI", system-ui, sans-serif`. Set the home title at 40/46 px, page titles at 26/32, section titles at 16/22, body and table text at 14/20, and metadata at 12/16. Use semibold for titles and sorted column headers.
- Use tabular numerals for damage, hit counts, percentages, pull durations, and replay time. Right-align numerical columns and their headings. Left-align names and labels.
- Use a 4 px spacing grid. Set desktop page gutters to 32 px, panel gaps to 16 px, and most panel padding to 16 px. Use 6 px panel radii, 4 px control radii, and 36–40 px desktop data rows. Save shadows for tooltips that overlap data.

## Screens

### Home

Center a form up to 640 px wide with the wordmark, a short description of the analysis, and a field labeled “Warcraft Logs report link.” Give the field and Analyze button a shared row on desktop. Below the field, “Look at our fights” links to two example pulls. Put sign-in and the API setup disclosure under those. Show invalid link errors directly below the field and retain the pasted value.

### Fight selection

Lead with the report title, zone, and date. Each boss expands into a compact list of pulls. Put the boss name first, with pull and kill counts alongside it. Give the open section a raised header and retain the chevron as an expansion cue.

Align pull number, outcome, difficulty, duration, and boss health remaining across rows. Use the words **Kill** and **Wipe** in tinted badges. The wipe bar supplements the exact remaining percentage, with a value only when the log provides one. Keep the same outcome treatment in the fight header and give the active pull switch a visible outline and accessible current-state label. Underline the active Overview or Positioning replay link in amber.

### Overview

Give the player table the wider column and the damage-source checklist a 300–320 px side panel. Default the table to descending damage from ticked abilities, with a sort arrow on the active heading. Keep player names off-white and put the existing Warcraft class color in a swatch beside each name. Use text for potion and healthstone counts. Show a death time and its killing blow when available.

Pair the ticked-damage bars with exact displayed amounts and keep the bars subordinate to the numbers. Keep the damage-source checkbox, ability name, players hit, and share of raid damage together. Checking an ability should update the table in place while preserving the sort and scroll position. Make the saved-per-boss behavior clear in the panel’s existing helper text.

### Positioning replay

Give the map the largest area. Put the mechanics and deaths beside it and the playback controls directly underneath. Use a dark plotting surface throughout, including inside the canvas. Apply the same treatment to DOM overlays and to the shapes and labels drawn by the canvas.

| Canvas element | Treatment |
| --- | --- |
| Stage and grid | Flat `#07090D` with thin `#1B222D` lines at the existing five-yard spacing |
| Boss and range | Larger marker with a coral outline, a subdued facing wedge, and dashed range rings with legible yard labels |
| Players | Class-color core, distinct HP arc whose length shows remaining health, and off-white name labels with a dark halo. Use a light cross for fallen players. |
| Casts and hits | Preserve the ability color mapping across the cast line, impact ring, mechanic list, and timeline. Use dashed lines for targeted casts and rings at logged hit positions. |
| Tooltips and summaries | Use a mostly opaque raised surface with readable names and figures. Keep the active mechanic at the top of the map and avoid covering actor clusters with the damage summary. |

Use a thin amber playhead, a slate played segment over a dark track, vertical ticks for casts, and coral triangles for deaths. The rail should show elapsed and total time, playback speed, and the previous and next mechanic controls. Pair markers with names and times in the list. Keep current events distinct with the selected background and amber edge, and use the explicit muted text color for past timestamps.

Use the existing keyboard shortcuts for play/pause and five-second skips. Give the scrubber and jump actions their own keyboard focus, and keep the global shortcuts from intercepting focused controls. Use static hit rings and a steady current-mechanic indicator when reduced motion is requested. Render boss facing and range as orientation aids. Show mechanic hits and targets from the logged events, with the neutral grid as the map backdrop.

## Narrow screens and states

- Below roughly 1000 px, stack the overview checklist below the table. Give the table its own horizontal scroll region so the page stays within the viewport.
- Stack Replay in reading order as map, transport, then mechanics and deaths. Place the damage summary below the map when it would obstruct play. Below 600 px, use 16 px gutters, stack the report form, let pull metadata wrap, and give the timeline its own row.
- Place loading and error messages where the affected content appears. Keep the fight or report context visible when available. Put sign-in recovery next to the error when authentication is required. For missing positions, show “No position data,” explain the advanced combat logging requirement, and keep Overview available.

## Implementation and review

Put the shell, control, and state tokens in [`src/styles.css`](../src/styles.css). Apply the replay palette to canvas drawing and timeline elements in [`src/components/Replay.tsx`](../src/components/Replay.tsx). Continue using the class palette in [`src/analysis/overview.ts`](../src/analysis/overview.ts) for class swatches and map cores, with neutral labels and visible marker outlines where needed.

Review a real Warcraft Logs report on desktop. Phones are out of scope. Verify Chillhowl before expanding to other encounters. Check a kill and a wipe, sort a numeric column, tick an ability, and scrub through a cast and a death. Verify 4.5:1 contrast for normal text and 3:1 for focus rings and graphics needed to read the data. Check keyboard access for column sorting, ability checkboxes, mechanic jumps, and play/seek controls. Review the empty and error states alongside the data-filled screens.
