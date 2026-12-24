# 山道追走 (Touge Spectator)

Personal-use Godot 4.8 Android app: watch AI rivals race a night mountain pass. The viewer never drives.
Not for store release, so the *Initial D* flavour (names, quotes, cars) is intentional: keep it.

A change is good if it makes races more worth watching: distinct drivers, uncertain results, fights that reach
the hairpins, a world that remembers. "All cars finish" is necessary, not sufficient.

## Checks (Godot 4.8-stable; run `godot --headless --path . --import` first)
- `godot --headless --path . --fixed-fps 120 res://tests/mvp_test_runner.tscn`: flow, layout, save, AI rules
- `GODOT=godot tools/run_race_gate.sh 2`: driving quality. Run after touching physics or AI.
- `GODOT=godot tools/run_balance_gate.sh 2`: win rates and drama. Run after touching AI, rules, drivers or vehicles.
  Add a rule substring (`1 sudden`) for a quick tuning run.
- Headless cannot see rendering: for UI or visual work, also take a real screenshot.

## Where balance lives
- `src/ai/race_form.gd`: form spread, stalking, easing/pushing, attack bonus
- `RacingLinePlanner.get_style_grip_share()`: drift vs grip, sweepers vs hairpins
- `resources/vehicles/*.tres`: power and grip. `resources/drivers/*.tres`: personality

## Conventions
- Statically typed GDScript. UI is built in code; use `set_anchors_and_offsets_preset`
  (`set_anchors_preset` inside `_ready` collapses the control to its minimum size).
- All visible text goes through `localization/touge_strings.csv` (zh_TW and en). Re-import and commit the
  `.translation` files. The fonts are subsets; the tests report missing glyphs.
- Random race behaviour must use the brain's seeded `_rng` so the gates stay reproducible.
- Headless runs never read or write the player's save (`WorldSim.persistence_enabled`).
