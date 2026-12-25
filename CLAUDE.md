# 山道追走 (Touge Spectator)

Personal-use Godot 4.8 Android app: watch AI rivals race a night mountain pass. The viewer never drives.
Not for store release, so the *Initial D* flavour (names, quotes, cars) is intentional: keep it.

The thrill is two cars leaning on each other, not the number of passes or crashes. Experts drive at about 80% and
only go all out at the end; that is where a real crash belongs.

A chase is settled at the finish line only: passes and big gaps on the way never end a race.

A change is good if it makes races more worth watching: distinct drivers, uncertain results, fights that reach
the hairpins, a world that remembers. "All cars finish" is necessary, not sufficient.

Who is strong is decided by the road, never by a buff. Five passes in the spirit of the arcade game: Akina (both ways),
Myogi (long straights: the GT-R), Usui (up and down), Akagi (climb only), Irohazaka (hairpins down: Takumi). Takumi loses
on climbs and on long straights, and must: keep his advantages in the downhill slide, not in the AE86.

One car first: every driver must be beautiful and fast alone (out-in-out, one clean slide per bend, no wagging, no wall)
before anything about two cars is tuned. Never balance win rates by making a car crawl through bends.

## Checks (Godot 4.8-stable; run `godot --headless --path . --import` first)
- `godot --headless --path . --fixed-fps 120 res://tests/mvp_test_runner.tscn`: flow, layout, save, AI rules
- `godot --headless --path . --fixed-fps 120 res://tests/handling_test.tscn`: road, racing lines, gutter, barriers, car differences
- `GODOT=godot tools/run_race_gate.sh 2`: driving quality. Run after touching physics or AI.
- `GODOT=godot tools/run_balance_gate.sh 1`: win rates and drama. Run after touching AI, rules, drivers or vehicles.
  Prints wins per driver and road. Add a `track/rule` substring (`2 irohazaka/sudden`) for a quick tuning run.
- `tools/solo_lab.tscn -- --track=myogi --cars=0,1 --direction=0` then `python3 tools/solo_lab.py build/solo` (`--plot` for pictures):
  how each driver takes each bend alone. `--gutter` hooks every hairpin. Run before the gates; it takes seconds.
- `GODOT=godot tools/run_duel_lab.sh [tracks] [seed]`: how the car behind drives: when and where it brakes compared with the
  leader (following / passing), bumps, side by side, walls. `duel_lab.tscn -- --tracks=myogi --trace=nakazato,fujiwara`
  prints one chase as text. Use it before the balance gate when touching anything about two cars.
- `GODOT=godot tools/run_practice.sh` (numpy, numba): each driver relearns their own fastest line on every road
  (3 minutes; add a driver id for one of them). Re-run after changing a road, a car's grip/power/brakes or a style, and
  commit the `*_practiced.tres`.
- Headless cannot see rendering: for UI or visual work, also take a real screenshot.

## Where balance lives
- `resources/tracks/<id>.tres`: a road is data: `segments` (sector, length, radius, grade), direction(s), tactic, tires,
  owner. `RaceRule.on_track()` puts a rule on a road; the rule then carries the road through every signal and rematch.
- `LiveLine`: the line when the road is not free. A detour from the practised line, solved again every few ticks inside
  the room the other car leaves (B-spline: no kinks). `AIDriverBrain._update_live_line()` decides the room. The speed plan
  uses its real curvature, so the braking point follows from the line driven: never add speed on top to win a fight.
- Following: brake a car length sooner (`_get_early_m`), i.e. at the same moment as the leader. Passing: move to the empty
  side and brake as late as that line allows. On a straight, `SPARE_POWER_S` on part throttle behind somebody: drive past.
- `DriverProfile.car_feel`: how well they judge the limit on a line made up on the spot
- `PracticedLines` / `*_practiced.tres` (generated): per driver and direction, one line for normal driving and one for
  hooking the drain. A kink in a line shows up as a snatched wheel.
- `DriftPlan`: the slide angle over distance, planned per bend, so a slide is one movement. The car holds it with damping
  and by trading rear side grip (`SLIDE_HOLD_*`), as a driver does with the throttle. No sliding while hooked in the drain.
- `RacingLinePlanner.compute_target_state()`: backward speed profile on the friction circle. It is the dearest code in the
  game, so the brain replans every `PLAN_EVERY_TICKS` only. Phones have about 8 ms per tick for everything.
- `AIDriverBrain._get_wall_ease()`: lift when the tail is carried towards the barrier
- `src/ai/race_form.gd`: form spread, stalking, easing/pushing, attack bonus, cruise vs all-out effort
- `src/ai/driver_pressure.gd`: fills for a leader with a car behind and for a chaser losing touch; it adds
  speed and mistakes, any mistake releases it, full means a big one
- `src/ai/overtake_plan.gd`: attack only when faster; outside if the inside is covered, inside otherwise, switch back
  when the leader washes wide
- `AIDriverBrain` `RALLY_*` / `GRIP_AGILITY`: drift cars dance on the wheel in close fights, grip cars are planted but
  slow to change lanes. The race gate allows drift cars busier steering for this reason.
- `SimcadeTireModel` `WEAR_*` / `WORN_*`: rubber per axle. Front = cornering speed, driven wheels = drive out of bends.
  Drifting is quicker through hairpins early on (`DRIFT_HAIRPIN_BONUS`, `SLIDE_*`) but eats the rear tires;
  grip driving and following closely eat the front ones
- `SimcadeTireModel.share_grip()` / `get_slide_amount()` / `get_kinetic_grip()`: the base everything rests on. A tire
  has one budget for driving, braking and cornering, so every lane change costs speed. Over the limit it slides:
  static becomes kinetic friction. A sliding rear (oversteer) is nearly free for a drifter (`drift_bias`); a sliding
  front (understeer) costs everyone, and only slowing down and unwinding the wheel ends it
- The four, on purpose: Takumi drifts downhill only (`drifts_downhill_only`, by the slope under
  the car on mixed roads: `get_slide_will()`), starts slides by left-foot braking, is slow to
  gain speed but keeps it (`slide_speed_keep`: average speed, never extra engine power). Nakazato's GT-R washes out unless
  slowed (`front_push`) and wins it back on the straights. Shingo's FF shrugs off knocks (`knock_resistance`) and cures
  understeer with the handbrake, then throttle; climbing, neither works (`GRADE_LOAD_SHIFT`), so he is weak uphill.
  Kogashiwa slides or grips as needed, at big angles without losing speed
- `AIDriverBrain._shut_the_door()`: one block per corner, over once the chaser's nose reaches the leader's rear wheel;
  drift drivers shut hairpins by going sideways
- Judge passing by the side-by-side numbers in the balance gate (measured from positions), not by move counts:
  those are only intentions
- `TougeVehicle.ROLLING_LOSS` is the only linear damping (mode REPLACE): Godot otherwise adds its own 0.1 and the cars
  hunt between two gears on every straight. Tune engines against this value
- `TougeVehicle` `WALL_*` and `GUTTER_*`: a rub is cheap, a hit is not; the drain helps in slow hairpins only
- `TougeTrackBuilder`: turns `segments` into a road and its mountain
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
