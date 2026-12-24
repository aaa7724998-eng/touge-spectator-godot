# 山道追走 (Touge Spectator)

Personal-use Godot 4.8 Android app: watch AI rivals race a night mountain pass. The viewer never drives.
Not for store release, so the *Initial D* flavour (names, quotes, cars) is intentional: keep it.

The thrill is two cars leaning on each other, not the number of passes or crashes. Experts drive at about 80% and
only go all out at the end; that is where a real crash belongs.

A chase is settled at the finish line only: passes and big gaps on the way never end a race.

A change is good if it makes races more worth watching: distinct drivers, uncertain results, fights that reach
the hairpins, a world that remembers. "All cars finish" is necessary, not sufficient.

## Checks (Godot 4.8-stable; run `godot --headless --path . --import` first)
- `godot --headless --path . --fixed-fps 120 res://tests/mvp_test_runner.tscn`: flow, layout, save, AI rules
- `godot --headless --path . --fixed-fps 120 res://tests/handling_test.tscn`: road, racing lines, gutter, barriers, car differences
- `GODOT=godot tools/run_race_gate.sh 2`: driving quality. Run after touching physics or AI.
- `GODOT=godot tools/run_balance_gate.sh 2`: win rates and drama. Run after touching AI, rules, drivers or vehicles.
  Add a rule substring (`1 sudden`) for a quick tuning run.
- Headless cannot see rendering: for UI or visual work, also take a real screenshot.

## Where balance lives
- `src/ai/race_form.gd`: form spread, stalking, easing/pushing, attack bonus, cruise vs all-out effort
- `src/ai/driver_pressure.gd`: fills for a leader with a car behind and for a chaser losing touch; it adds
  speed and mistakes, any mistake releases it, full means a big one
- `src/ai/overtake_plan.gd`: attack only when faster; outside if the inside is covered, inside otherwise, switch back
  when the leader washes wide
- `AIDriverBrain` `RALLY_*` / `GRIP_AGILITY`: drift cars dance on the wheel in close fights, grip cars are planted but
  slow to change lanes. The race gate allows drift cars busier steering for this reason.
- `SimcadeTireModel` `WEAR_*` / `WORN_*`: rubber per axle. Front = cornering speed, driven wheels = drive out of bends.
  Drifting is quicker into and out of hairpins early on (`DRIFT_HAIRPIN_BONUS`, `SLIDE_*`) but eats the rear tires;
  grip driving and following closely eat the front ones
- `TougeVehicle` `WALL_*` and `GUTTER_*`: a rub is cheap, a hit is not; the drain helps in slow hairpins only
- `TougeTrackBuilder` / `resources/tracks/*.tres`: hairpins, crests and grades
- `RacingLinePlanner.get_style_grip_share()`: drift vs grip, sweepers vs hairpins
- `resources/vehicles/*.tres`: power, grip, hairpin and sweeper multipliers. `resources/drivers/*.tres`: personality

## Conventions
- Statically typed GDScript. UI is built in code; use `set_anchors_and_offsets_preset`
  (`set_anchors_preset` inside `_ready` collapses the control to its minimum size).
- All visible text goes through `localization/touge_strings.csv` (zh_TW and en). Re-import and commit the
  `.translation` files. The fonts are subsets; the tests report missing glyphs.
- Random race behaviour must use the brain's seeded `_rng` so the gates stay reproducible.
- `tools/qa_race_verifier.gd` runs as a `--script`: no project class names in it, or the races silently never start.
- Headless runs never read or write the player's save (`WorldSim.persistence_enabled`).
