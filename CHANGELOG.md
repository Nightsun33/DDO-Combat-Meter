# Changelog

## 4.30.4
- Choose Documents, portable or custom storage. Portable installations reuse Data when moved or upgraded.
- Check write access and recognise existing settings and history.

## 4.30.3
- Added Save folder and remembered custom locations.

## 4.30.2
- Added a Local AppData fallback when Documents blocks profile saves.

## 4.30.1
- Keep the dashboard minimised on the taskbar during overlay use.
- Restore from the taskbar, tray or Ctrl+Alt+D even after hiding the overlay.
- Return to the dashboard when placement fails or capture stops with an error.
- Keep Ctrl+Alt+H as a visibility toggle while tracking continues.

## 4.30
- Opt in to local .dcm recordings in OCR settings and results. Recording
  reuses both text masks and timestamps from the selected Combat region.
- Write compressed frames in the background with a bounded queue.
  Report saved masks, size and skips. Limit each file to 256 MiB.
- Replay .dcm without FFmpeg. Keep MP4, MOV, MKV and AVI video replay.
- Link matching segment names in live run JSON. Include MIT licence.

## 4.29
- Rejoin split Combat labels, including consecutive spell crit notices.
- Recognize short physical hits with clipped slash, pierce or bludgeon text.
- Skip briefly cropped sequences already seen in the preceding frame.
- Report recovered crits and suspected duplicates in results and run JSON.
- Open the official download page from OCR settings and results. Choose
  FFmpeg once to remember its local path for optional video replay.

## 4.28
- Separate Cower Undead effects from confirmed Destroy Undead kills.
- Show affected enemies per turn and unconfirmed outcomes in turn
  details. Extend overlay options, history and CSV reporting.
- Read more OCR roll variants and flag likely clipped log lines.
- Widen the DDO log preset and recognize additional abbreviated
  damage types. Reapply the layout or reselect older narrow regions.

## 4.27
- Add Turn Undead roll tracking, HD limits, confirmed destruction totals,
  kills per turn and enemy breakdown. Flag unresolved outcomes separately.
- Separate positive energy damage, healing received and their crits.
- Add optional overlay statistics, turn CSV rows and JSON history details.
- Keep instant destruction counts separate from DPS.

## 4.26
- Check suspicious large numbers against nearby comma-formatted readings.
- Recognise more small damage and healing amounts and retain red log text.
- Flag nearby Death Aura recovery and negative hits for review.
- Track arcane spell failures, incapacitations, deaths and estimated
  combat uptime in results, optional overlay fields and run history.
- Save overlay position, opacity, click-through and selected stats on exit.

## 4.25 test
- Locate the DDO client and objectives panel automatically. Confirm the
  quest or wilderness after three consistent reads. Keep manual selection.

## 4.24.1 test
- React sooner to pending OCR work. Reduce capture to 3 FPS under load.

## 4.24
- Add optional Raid mode in OCR settings and results. Default is off.
- Adapt live capture speed to queue age and recover as the backlog clears.
- Compare overlapping frames before merging queued views. Keep minor
  changes out of the cache under pressure. Raid mode can read a smaller
  region after a detected scroll with full-frame fallback.
- Show queue health in both dashboard and overlay. Save lag periods,
  peak delay, merged frames and scroll matches with each new run.
- Measure live FPS against capture worker time across pauses and resumes.
- Existing history and offline replay retain their original behavior.

## 4.23
- Add optional single-monitor overlay. The full dashboard remains the default.
- Drag to position, choose statistics and opacity, or enable click-through.
- Keep the overlay away from selected log, map and quest capture regions.
- Add tray controls and overlay shortcuts for visibility, dashboard, pause,
  confirmed reset and click-through. See Quick start.txt.
- Ignore hidden dashboard bounds during OCR checks.

## 4.22
- Pace captures using a high-resolution timer where available and reuse
  capture buffers. Show achieved FPS alongside the requested rate.
- Save capture timing, late frames and numeric checks in run history.
- Compare nearby OCR frames to catch changing digits and thousands errors.
- Recognise additional OCR variations in critical confirmation lines.
- Group physical damage candidates by attack and flag ambiguous links
  for review in results, history and CSV. Crit damage remains an estimate.

## 4.21
- Use DDO layout enables automatic title checks using the quest heading,
  minimap and objectives. Tune the log preset for maximum height at 1080p.
- Add live 30/45/60 FPS targets and 5/10/15 second rolling cache options.
- Retain more intermediate masks. Retry compressed replay text at a second
  contrast and scale. Rejoin partial lines and recognize clipped words.
- Compare nearby hits before revising uncertain digits. Reduce repeat
  recovery events and avoid suppressing repeated hits across attack boundaries.
- Add OCR settings and results with capture statistics, spell crit counts,
  named ability damage and best crit. Save breakdowns in new history files.

## 4.20
- Align overlapping event sequences across noisy frames and recent history.
  Use additional anchors and spaced cached frames for OCR recovery.
- Track repeated rows and confirmation rows skipped during overlap repairs.
- Recognize offensive negative-energy aura crits separately from recovery.
- Allow limited OCR substitutions in long targets. Flag fuzzy matches Low.
- Separate resisted confirmations from successful weapon crits.
- Show damage shares by source and type. Add Types and save breakdowns
  and sequence diagnostics to new history records.

## 4.19
- Target 30 fps with bounded rolling capture, duplicate filtering and
  background OCR. Retry changed frames and expose queue and gap counters.
- Match delayed damage when the same confirmation remains visible.
- Improve numeric recognition in rolls and damage, including 1B versus 18.
- Replay local combat-log recordings with optional FFmpeg. Export results
  separately from live quest history. See Quick start.txt for instructions.

## 4.18
- Track HP given by named caster, recipient and companion category.
- Prefer regular hits over tiny or sneak hits in the same attack.
- Flag uncertain weapon links and save overlap gaps and sneak percentage.

## 4.17
- Show sneak attack metrics, save them in history and flag CSV rows.
- Improve weapon matching for misread pierce text and Green Abishai names.

## 4.16
- Track critical healing, repairs and negative-energy recovery separately.
- Tolerate common OCR errors in spell critical notices and recover late
  notices for unique hits in overlapping frames. Add SpellNotice to CSV.
- Keep recovery crits out of Top crit and offensive spell totals.

## 4.15
- Match OCR readings to registered names and selected area aliases.
- Use optional local quest names for close spelling matches. Hold automatic
  switching on ambiguous truncated titles. Resolve selected older area
  labels for display without rewriting saved JSON files.

## 4.14
- Carry weapon confirmations across OCR frames for up to one second.
- Handle common OCR substitutions and some split confirmation messages.
- Match same-target physical sneak attacks. Display unmatched rolls and
  separate weapon and spell totals. Include roll evidence in CSV exports.
- Weapon links are inferred. Missing or ambiguous lines can affect them.

## 4.13
- Spell crit notices can carry over to the next eligible damage entry for
  up to one second when the two lines appear in separate OCR frames.
- New run summaries save the highest hit's text, spell name, critical
  flag and supporting evidence when available.

## 4.12
- Top crit compares the largest spell crit with other critical hits.
- The display marks a winning spell with (spell) and an inferred link
  with ~. Saved runs include the top spell's name.

## 4.11
- Spell crit matching can skip status messages such as Thirst for Blood.
- A clearer OCR reading can update a recent hit without adding it again.

## 4.10
- New history filenames include the character, quest and timestamp.
- Import selected runs from a folder, including older timestamp-only
  saves. The picker displays character names and skips duplicate runs.

## 4.9
- Added spell crit count, damage and highest hit to the meter and history.
- Added spell names and evidence to CSV exports. Critical healing stays
  separate from offensive damage.

## 4.8
- Added a breakdown of healing, repairs and negative-energy recovery.
- Added HP restored per second, recovery history and CSV categories.

## 4.7
- Replaced the region picker to address a .NET drawing exception.
- Added a live Shared Mantle ON/OFF button that recalculates the estimate
  for the current run without changing total damage.

## 4.6
- Introduced optional Shared Mantle estimates and CSV candidate flags.
- Improved recognition of combat text split into columns or clipped at
  the left edge.

## 4.5
- Added separate player, pet and summon damage and DPS.
- Added per-character companion names and attacker details in CSV files.

## 4.4
- Renamed the application DDO Combat Meter for use by multiple players.
- Added local character preferences, character-specific CSV filenames
  and history import.

## 4.3
- Added estimated weapon crit damage by matching a confirmation roll
  to a subsequent physical hit against the same target.

## 4.2
- Added weapon confirmation counts, highest individual hit and recognized
  combat messages in CSV exports.

## 4.1
- Added a DDO layout preset, background filtering and adaptive capture
  timing to help OCR keep up with fast combat.

## 4.0
- Added optional quest-title recognition, automatic run changes, saved
  history, comparisons and compact view.
- Added quest DPS, active DPS, peak 3-second and best 30-second DPS.

## 3.0
- Separated screen capture from OCR and added a frame buffer.
- Added dropped-frame reporting and improved sneak attack recognition.

## 2.0
- Improved wrapped damage messages and separated healing from damage.
- Added Check log, Copy preview and Run demo.

## 1.0
- Initial Windows meter with combat region selection, live and rolling
  DPS, damage breakdowns, pause, reset and CSV export.

## KNOWN LIMITATIONS IN 4.30.1
- OCR can miss or repeat hits. Zero dropped frames does not guarantee
  complete detection.
- Crit matching and Shared Mantle attribution are estimates. Highest hit
  and Top crit can differ. One spell notice links to at most one hit.
- Only events visible in the selected log can be tracked.
- Older summaries retain their original values. New fields apply to new runs.

[Quick start](docs/Quick-Start.md)






