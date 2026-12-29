# 山道追走 (Touge Spectator)

Personal-use Godot 4.8 Android app: watch AI rivals race a night mountain pass. The viewer never drives.
Not for store release, so the *Initial D* flavour (names, quotes, cars) is intentional: keep it.

The thrill is two cars leaning on each other, not the number of passes or crashes. Experts drive at about 80% and
only go all out at the end; that is where a real crash belongs.

A chase is settled at the finish line only: passes and big gaps on the way never end a race.

A change is good if it makes races more worth watching: distinct drivers, uncertain results, fights that reach
the hairpins, a world that remembers. "All cars finish" is necessary, not sufficient.

Who is strong is decided by the road, never by a buff. Five passes in the spirit of the arcade game: Akina (both ways),
Myogi (long straights: the GT-R), Usui (up and down), Akagi (climb only), Irohazaka (hairpins down: Takumi), Shomaru (narrow, bend after bend: Wataru) and the
Tsubaki Line (fast above, hairpins below), and two of our own: Shionari (cliffs above the sea, fast bends, both ways) and Shimonaki (snow, up and down). Takumi loses
on climbs and on long straights, and must: keep his advantages in the downhill slide, not in the AE86.

One car first: every driver must be beautiful and fast alone (out-in-out, one clean slide per bend, no wagging, no wall)
before anything about two cars is tuned. Never balance win rates by making a car crawl through bends.

## Checks (Godot 4.8-stable; run `godot --headless --path . --import` first)
- `godot --headless --path . --fixed-fps 120 res://tests/mvp_test_runner.tscn`: flow, layout, save, AI rules
- `godot --headless --path . --fixed-fps 120 res://tests/handling_test.tscn`: road, racing lines, gutter, barriers, car differences
- `GODOT=godot tools/run_race_gate.sh 2`: driving quality. Run after touching physics or AI.
- `GODOT=godot tools/run_balance_gate.sh 1`: win rates and drama. Run after touching AI, rules, drivers or vehicles.
  Fourteen drivers: it plays a rotating quarter of the pairings (more matches than the 112 of twelve drivers).
  Prints wins per driver and road. Add a `track/rule` substring (`2 irohazaka/sudden`) for a quick tuning run.
- `tools/solo_lab.tscn -- --track=myogi --cars=0,1 --direction=0` then `python3 tools/solo_lab.py build/solo` (`--plot` for pictures):
  how each driver takes each bend alone. `--gutter` hooks every hairpin. Run before the gates; it takes a minute or two.
- `GODOT=godot tools/run_duel_lab.sh [tracks] [seed]`: how the car behind drives: when and where it brakes compared with the
  leader (following / passing), bumps, side by side, walls. `duel_lab.tscn -- --tracks=myogi --trace=nakazato,fujiwara`
  prints one chase as text. Use it before the balance gate when touching anything about two cars.
- `tools/camera_lab.tscn -- --mode=1` with `--fixed-fps 90`: does the picture shake? Screenshots cannot show it. Run after touching
  the camera or anything it follows (`tangent_at`, never `sample_at`: that one moves in 2 m steps); under 1 px is smooth
- `tools/look.tscn -- --what=cars|ui|road --out=DIR` (needs a display, e.g. xvfb): pictures of every car, every screen, any metre of
  any road, with draw calls. `--what=road --track=akina --mark=House|Torii|Bridge` looks at a landmark (use `--fixed-fps 60`)
- `tools/showreel.tscn -- --out=DIR --drive --from=600 --mode=1` (needs a display, `--fixed-fps 30`): films the test drive of the new car
- Headless cannot see rendering: for UI or visual work, also take a real screenshot.

## The physics is being rebuilt link by link, outside the game (all races but one still have the old one)
Tire, car, best lap, driver, wear, pressure, fights, then into the game: one link at a time, every number with its source in
`tools/fight_school/SOURCES.md`, and the owner approves a link before the next one starts. `tools/fight_school/README.md`: what the
owner taught about passing and defending, how to run everything, and what the old experiments showed. Read it before touching physics.
The programs: `tire.py`, `car.py`, `body.py`, `test_car.py` (second by second), `best_lap.py`, `drive.py`, `knocks.py` (car on car, barrier).
`export_roads.tscn` writes the roads of the game to `tools/roads` for them: run it after changing a road.
- The order of everything that is left is in `tools/fight_school/README.md` (做到底的順序): two cars on one road through the whole chain first, then more cars and roads
- Link 1, the tire (`tools/tire.py`: curve, width, size, heat): **approved by the owner on 2026-12-27. Do not change it without asking.** On 2026-12-29: how it works stays, its numbers may be tuned
- Link 2, the car (`tools/car.py`, `tools/fight_school/car_check.py`: a factory AE86 against a road test of 1984): **approved by the owner on 2026-12-27. Do not change it without asking.**
- The new car is in the game for one drive to judge by eye: hub button "TEST_DRIVE_BTN", AE86 alone down Irohazaka. No race uses it.
  `RealCar` is `test_car.py` line by line (never tune it, change Python and copy), `NoteDriver` is `follow.py`: hands and feet from notes made
  on the computer, small errors corrected, no thinking on the phone. `TougeVehicle.become_real()` lays it on the road.
  New notes: `fight_school/notes.py` (fastest lap with a little in reserve), then `export_notes.py`.
  `godot --headless --path . --fixed-fps 120 res://tests/real_car_test.tscn` compares it with Python, state for state
- **Driving by eye** (the owner's choice on 2026-12-29: notes for every metre took hours per road). `fight_school/by_eye.py` finds the line in seconds, `skill.py` / `four_eye.py` are hands and feet that look at the
  road, `EyeDriver` is `four_eye.go()` line by line (change both), `RoadNotes.slides` its habits per bend. `four_road.py ROAD CAR` practises a whole road, then `export_eye.py`. Test: `real_car_test -- --part=ways --way=eye`.
  **A four-wheel drift has to be a right one; the owner gives up time for it, never this:** almost the line of grip, but with a slip angle: the most the car can hold sideways, so front and rear tires at their best
  at once; the angle is what comes of it, never the aim. Trail braking is the base of grip and drift alike and brings the tail out, no hand brake; so fast in that the front tires are used up; while they are, the gas holds the
  angle; the angle is the brake; when the front holds again the hands take over; the weight flows (water in a cup goes round the rim, none spilled). `four_eye.right()` measures it. `_way_four` uses the hand brake: kept, but not this.
  Watch the slip of the rear tires, not the angle of the car: in a hairpin the middle of the car points 6 degrees elsewhere. Not judged by the owner yet: 18 of 32 bends slide, 14 of them right in one go from the grid,
  264.9 s in the game (263.0 s by eye with grip, 256.6 s by notes). Worst: close hairpins from 3400 to 4310 m, feet .7 m early
- **The limit by mathematics, and driven** (not judged by the owner yet; buttons 極限 四輪 範例 / 四輪 實開): `fight_school/limit.py ROAD four|grip|real` is optimal control with the approved tire and car, no hand brake.
  Irohazaka to the finish line: four-wheel drift in all 32 bends 251.3 s, grip .4 s slower: equal in practice. Begun by trail braking, rear axle 8 to 13 degrees, the car 8, wheel nearly straight, gas from the middle.
  範例 (`limit_shown`, `ReplayDriver`) only shows the lap that was reckoned out from a rolling start, nobody drives it. 實開 (`limit_real`) is the real car from the grid by notes: 254.74 s, no barrier, the fastest AE86 so far.
  At the limit itself the front tires have nothing left for corrections and the car is lost; `real` never asks them for more than their best (`TAKES`), 1.2 s slower. Notes in 2 m steps are a little wrong at the
  same places every time: `fight_school/settle.py` practises that away (256.8 to 254.7 s), stretch by stretch. In order: `limit.py ROAD four`, `limit.py ROAD real`, stretches again with less, `tools/export_limit.py ROAD`. About ten minutes in all.
  It is by notes, fresh tires, no mistakes: by eye it is 264.9 s
- The first drift (`fight_school/drift.py`): one hairpin of Irohazaka, notes `irohazaka_dh_ae86_drift*.tres`, driven by the same `NoteDriver`. No button yet.
  The owner chose `_drift`; step 2 has three ways in (`_hand`, `_brake`, `_flick`; `way_in.py`).
  A search that stops has found the best nearby, not the limit: shake it with `better_way.py` from several starts before saying how fast a technique is.
  Fast and sideways into the bend: `_fast` (17 degrees, caught early), `_steady` (13, never lost), `_big` (29, slow); found by `rally.py`, a driver of a few habits.
  Step 3, two hairpins in a row (4226 and 4306 m): `irohazaka_dh_ae86_link*.tres`, `link.py`. A stretch must end where the next bend begins, or they arrive too fast.
  Four-wheel drift, front and rear past 100 %, the foot steers (fast left-hander at 4148 m): `_four`, `_four_deep`; `four.py`, `who_steers.py`. As fast as grip, harder to save.
  Also in the hairpin at 712 m: `_four_hairpin`, 8.45 s against 8.48 s for grip trained as long (`_grip_hairpin`). Not where the engine is the limit.
  **The owner keeps every technique** (grip, out early and back early, four-wheel drift, and more to come): Initial D has many ways to drive.
  A slower one is not a failed one, never delete it for its time. Who drives which is not decided yet.
  A time counts only when driven from the grid in the game: from just before the bend a slide can look fine that never happens on the phone.
  Rear past 100 %, front at most 88 % so that the hands can still save it. Not approved yet; see the README there
- **Four ways to drive the whole road** in the test drive (`RaceStage.TEST_DRIVES`, buttons of `TestDriveHud`): grip, `_way_fast` (out early, back early), `_way_hold` (out all through the bend), `_way_four`. Made by
  `fight_school/whole.py STYLE train|again|join|patch` (28 hairpins one by one, then into one drive, each practised from how the car really arrives); the
  bends between are grip. In the game 256.57 / 259.62 / 258.17 / 256.79 s, no barrier. Pairs of hairpins are one swing (`swing.py fresh`): begun from the grip drive
  with only the tail let out, which is faster than carrying another bend over; single ones `swing.py one`, then `early`. A technique that is slower needs a rule that keeps its look, or the search gives it away. 3110 m stays grip in `_way_four`. Another way: train, join, export as `way_NAME`, add it to
  `TEST_DRIVES`; `real_car_test` drives them all
- **The second car, Nakazato's GT-R** (`tools/gtr.py`, every number in SOURCES.md, `fight_school/gtr_check.py` against road tests): in the test drive (fifth button). The owner on 2026-12-28 after the film: "不錯".
  Its own way, `_way_power` (sixth button, 提早踩死, not judged by the owner yet; `CAR=r32 whole.py power train|patch|join`): slower in, foot down early, all four wheels past 100 %,
  the front pulls it straight at 5 to 6 degrees. All 28 hairpins, 259.56 s in the game against 251.80 s for grip. It costs .05 to .2 s where a straight follows and .4 to .6 s where the
  next hairpin follows at once: a driver who chooses would only use it before a straight. `real_car_test` drives it too
  `test_car.py` has a clutch to the front wheels and turbos for it, off for every car whose numbers do not ask for them: an AE86 must stay the same to the last digit.
  What its driver does otherwise is in `hands` and `foot` of `gtr.py` (holds a gear to the limiter, lifts when the nose does not take what the hands want).
  Made by `notes.py irohazaka_dh .8 1.0 .25 r32 FROM TO` on top of a lap at .85 / 1.1, then `export_notes.py ... - r32`. 251.80 s; loses 2.4 s to the AE86 in the hairpins, wins 5.8 s on the straights
- **The first race with the new physics** (step 6; the owner has not seen it yet): Fujiwara against Nakazato down Irohazaka, all three rules. `RaceStage.REAL_RACES` says which road, direction and drivers; hub button REAL_RACE_BTN,
  or the pairing itself. The brains sleep, `TougeVehicle.race_really()`. `RoadDuel` drives both cars together, never in steps longer than 1/120 s (double speed and slow motion change the tick of the game).
  `RaceRuleController` puts them on the grid with `line_up_real()`; a pass counts from 2 m on. `TougeVehicle._tell_race()` fills tires, brakes, pressure of the HUD and tells what is worth telling; header shows ms per tick (8.3 is all there is).
  `tools/race_lab.tscn -- --rule=0|1|2 --from=1 --count=1 [--swap] [--speed=2]` plays whole races as the game does, a minute each
- **Fights** (step 5; the owner let step 6 begin after seeing them): `tools/fight.py`, in the game `RoadFight` (constants and habits `GUARDS` stand twice, change both). Following, passing inside and outside, one block per bend, knocks
  (`knocks.bump` / `RealCar.meet_car`). Every car knows two more laps, each on one half of the road (`fight_school/lanes.py CAR right|left`, about 13 s slower): two cars fit only when each keeps to a half.
  `weave` goes over from one line to another; where that can be done was practised every 10 m (`cross.py PERSON table`: calm, tense, faster, slower -> `..._crossings.npy`). `cross.py PERSON 0 8` alone, no mistakes: nothing may be lost.
  Nobody passes before the first hairpin (the leader goes first there, as on a real pass). Lanes, wear, person or car changed? In this order: `lanes.py`, answers, `worn.py right|left`, `cross.py ... table`, `export_person.py`, `export_pair.py`, `export_fight.py 1`.
  `pair_lab` plays fights (`--follow`: nobody passes); `real_car_test -- --part=fight` compares with Python up to the first knock, after it the two drift apart
- **Pressure** (step 4; the owner let step 5 begin after seeing it): `tools/pressure.py`, in the game `RoadNerves` (constants stand twice, change both). Two on one road, buttons 中里追藤原 and 藤原追中里. Calm they keep a little grip in hand (`cruise`), tense they use it up, never beyond what they practised, and misjudge more; at 1.0 one bend goes wrong ("feet late").
  A slide cannot be driven with something in hand (`IN_HAND`). They choose bend by bend while driving, so `NoteDriver.take_up_plan()` must renew every column of the rows.
  `tools/pair_lab.tscn -- --front=fujiwara --rear=nakazato --from=1 --count=6` plays chases in the game without pictures, `--alone=four --effort=.96` one way: averages must match `pressure.py`.
  **A slide lost without a mistake is badly practised, not a slip**: `fight_school/sure.py` and `--part=sure` play without mistakes, nothing may be lost or hit.
  `fight_school/steady.py arrive|table|better|take` practises a slide on the worn car from many arrivals; then delete `person_ae86_worn.pkl`, `export_person.py`, `export_pair.py`.
  Game and Python differ? `pair_lab -- --write=DIR` / `--choices=DIR` hands the choices over: the same choices must lose the same bends.
  `real_car_test.tscn -- --part=car|ways|people|sure|pair|fight|picture` runs one part. `export_pair.py` after new notes or habits
- **Wear** (step 3; the owner let step 4 begin after seeing it): `tools/wear.py`, tread (`TREAD`, larger than life by the owner's word) and brake discs. Only a car with `wears` has it: in the test drive 藤原開 and 中里開,
  the buttons for one way stay fresh. `follow.fit` / `NoteDriver._judge()`: every 40 m the notes are fitted to what is left; a slide cannot just be driven slower, it is practised again
  on the worn car (`fight_school/worn.py`, grip first, then `export_person.py`). After new notes run it again and delete `person_*_worn.pkl`
- **Somebody drives** (step 2; the owner let step 3 begin after seeing it): `tools/person.py`, in the game `RoadPerson` (choices, habits, errors) and `NoteDriver` (`is_on_their_own`: off the notes they find
  the way back by looking ahead). Buttons 藤原開 and 中里開. A mistake is only "feet some metres late"; what becomes of it (washing wide, tail, barrier) is up to the car: never script it.
  Habits stand twice, in `person.PEOPLE` and `RoadPerson.PEOPLE`: change both. After new notes delete `fight_school/data/person_CAR_worn.pkl` and run `tools/export_person.py CAR` (minutes)
- Link 3, the best lap (`tools/best_lap.py`) and the real drive (`tools/drive.py`): in progress. Both written new on links 1 and 2,
  nothing taken over from the old laps; the driver has notes for every metre
  like a rally crew and drives them, correcting small differences; only an accident makes them find a way by themselves

## Where balance lives
- `tools/draw_road.py`: the outlines of the passes. Akina (7552 m), Akagi (5804 m) and Irohazaka (5130 m) are traced from
  the arcade maps at their official length; Myogi and Usui are drawn after their character (no map found). It writes sectors
  and segments; then run `export_roads.tscn`. A race takes three to five minutes: tires, brakes and nerves are tuned for that
- `resources/tracks/<id>.tres`: a road is data: `segments` (sector, length, radius, grade), direction(s), tactic, tires,
  owner. `RaceRule.on_track()` puts a rule on a road; the rule then carries the road through every signal and rematch.
- `LiveLine`: the line when the road is not free. A detour from the practised line, solved again every few ticks inside
  the room the other car leaves (B-spline: no kinks). `AIDriverBrain._update_live_line()` decides the room. The speed plan
  uses its real curvature, so the braking point follows from the line driven: never add speed on top to win a fight.
- Following: brake a car length sooner (`_get_early_m`), i.e. at the same moment as the leader. Passing: move to the empty
  side and brake as late as that line allows. On a straight, `SPARE_POWER_S` on part throttle behind somebody: drive past.
- `DriverProfile.car_feel`: how well they judge the limit on a line made up on the spot
- The basis of driving: **100 % static friction is the fastest, on both axles at once.** Below it is grip, above it is kinetic.
  Grip drivers come up to it from below (their mistake: the front goes past it and pushes). Drifters come down to it from
  above (their mistake: the tail leaves before the front has built up its load). A four-wheel drift is front and rear at 100
  together, between sliding and not sliding. Without the rear past 100 nothing drifts: if a car hangs out within 100, the
  tire is wrong
- Swinging the tail out takes the load off the nose; the front tires grab for the inside, the rear only slips where it is. So
  the hands hold the slip of the front tires (opposite lock comes by itself) and the right foot holds the angle
- Nobody is told an angle or a style on the best lap: the road decides. The looser it is the further the car hangs out, until
  the wheel points straight on (zero counter). No grip bonus anywhere. The telemetry has to look like a real driver's: brake
  hard and straight, let go while turning in, gas from the middle, one pedal at a time, no sawing. It must come out
  of the physics, never out of a rule for the laps: if a lap looks odd, the car or the tire is wrong. `test_car.py` has four
  wheels in their own places, one contact patch each, a differential, springs and the driver's weight. The game's car does not yet
- `*_practiced.tres`: what the first eight drivers practised with the old physics. Frozen: the tools that made them no longer ran
  and are gone, so newer drivers and roads use planned lines (`NOT_PRACTICED_*`) until the new physics is in the game
- `AIDriverBrain._drive_by_heart()` drives it. Nothing else may limit it while on their own line (old "do not slide" rules made
  it slow and unstable). Off the line (`LiveLine`, mistakes) `RacingLinePlanner` and `_compute_steer()` take over
- When the nose cannot grab what it needs, lift: weight goes forward, the tail comes round and scrubs the speed off
- `DriverProfile.four_wheel_drift` (Takumi, Kogashiwa, Ryosuke, Kyoichi; Keisuke only off his practised line): may go past
  100 at the rear. No extra grip. Never test for slide angles, test the clock and how full both axles are
- Drain covers: only Akina's five lower hairpins have them and only Takumi hooks them, downhill (`gutter_hook_affinity`).
  He barely brakes, and the drain pulls the car round like a rail (`TougeVehicle` `GUTTER_*`). Do not spread it: it is worth seconds
- A new driver: a `.tres` in `resources/drivers` and `resources/vehicles`, both listed in `WorldSim`, honest car data, a style
  and `car_feel`; then solo lab, gates
- `RacingLinePlanner.compute_target_state()`: backward speed profile on the friction circle. It is the dearest code in the
  game, so the brain replans every `PLAN_EVERY_TICKS` only. Phones have about 8 ms per tick for everything.
- `AIDriverBrain._get_wall_ease()`: lift when the tail is carried towards the barrier
- `DrivetrainSolver.FIRST_GEAR_BELOW_MPS`: nobody drops into first on the move, so out of a hairpin every engine pulls from
  low revs in second and a turbo is still asleep. This is why the AE86 wins hairpins downhill and the GT-R straights
- `src/ai/race_form.gd`: form spread, stalking, cruise vs all-out effort. Effort is a share of what the car can do
  (`AIDriverBrain._get_effort()`): pressure and a pass eat into the reserve, nothing goes beyond it, no leader waits
- `src/ai/driver_pressure.gd`: fills for a leader with a car behind and for a chaser losing touch; it adds
  speed and mistakes, any mistake releases it, full means a big one
- `src/ai/overtake_plan.gd`: attack only when faster; outside if the inside is covered, inside otherwise, switch back
  when the leader washes wide
- `AIDriverBrain` `RALLY_*` / `LANE_CHANGE_*`: drift cars dance on the wheel in close fights, grip cars are planted but
  slow to change lanes. The race gate allows drift cars busier steering for this reason.
- `SimcadeTireModel` `WEAR_*` / `WORN_*`: rubber per axle. Front = cornering speed, driven wheels = drive out of bends.
  Drifting is quicker through hairpins on a descent but eats the rear tires;
  grip driving and following closely eat the front ones
- `SimcadeTireModel` `get_force()` / `get_side_share()` / `get_axle_grip()` / `get_corner_limit()`: the base everything rests
  on, the same rubber for everybody. Every wheel has its own load (weight, centre of gravity, slope, braking, cornering),
  one budget for driving, braking and cornering. At `PEAK_SLIP_RAD` (8 degrees) all static friction is used; past it static
  turns into kinetic friction, at first hardly any loss, all of it at 18 degrees. Understeer and
  oversteer follow from that; there are no helping torques. Heavy tires hold less per kilo (`LOAD_SENSITIVITY`).
  Drive and brake force go to the two wheels of an axle by the grip each has: shared out evenly, the light inside wheel spun
- No personal buffs. If somebody wins the wrong road, look for physics or a rule that is wrong, then at the car's data
  (weight, balance, tires, brakes, torque). A driver differs in style, nerves and `get_limit_share()` (from `car_feel`)
- Ryosuke (FC) is the ceiling: always on the limit, and his car is rebuilt for every road (`VehicleSpec.setups`, chosen by the
  clock). Every part in `SETUPS` must cost
  something somewhere; if one wins on every road, the part is wrong. Keisuke (FD): a loose car on the grip line, `throttle_blip`
  keeps his turbos spinning through bends. Kyoichi (Evo III): `anti_lag`, and an AWD holds a four-wheel drift more easily
  (`EDGE_LOST_AWD`). Kiyoji (Evo IV): the strongest engine and a low `car_feel`, he never finds the car's limit
- The first four, on purpose: Takumi drifts downhill only (`drifts_downhill_only`, by the slope under
  the car on mixed roads: `get_slide_will()`), always in a four-wheel drift, is slow to
  gain speed but keeps it (light car, short braking). Nakazato's GT-R washes out unless
  slowed (59 % of a heavy car on its front tires) and wins it back on the straights. Shingo's FF shrugs off knocks (`knock_resistance`) and cures
  understeer with the handbrake, then throttle; climbing, neither works (the slope takes weight off the nose), so he is weak uphill.
  Kogashiwa four-wheel drifts everywhere, up and down, but not as close to the limit
- `AIDriverBrain._shut_the_door()`: one block per corner, over once the chaser's nose reaches the leader's rear wheel;
  drift drivers shut hairpins by going sideways
- Judge passing by the side-by-side numbers in the balance gate (measured from positions), not by move counts:
  those are only intentions
- `TougeVehicle.ROLLING_LOSS` is the only linear damping (mode REPLACE): Godot otherwise adds its own 0.1 and the cars
  hunt between two gears on every straight. Tune engines against this value
- `TougeVehicle` `WALL_*`: a rub is cheap, a hit is not
- `TougeTrackBuilder`: turns `segments` into a road and its mountain
- `resources/vehicles/*.tres`: weight, balance, wheelbase, tires, brakes (`brake_heat_kj_per_k`), torque.
  `resources/drivers/*.tres`: personality


## Where the looks live
- `CarBodyShapes.SHAPES`: the measures of every body, `CarBodyBuilder` and `WheelBuilder` turn them into meshes. A new car needs
  an entry there. `ProceduralCarMesh` puts the car together; few materials, no shadows from small parts
- A tail of its own for every car: `tail_art` (panels and lamps), `tail_tuck`, `hips`; `marks` is the lettering on the doors
  (the tofu shop on the AE86), `plate` the number. Shingo drives the red EG6: body and name only, the file is still `ek9_ff`
- `tools/draw_drivers.py`: the busts in `assets/drivers/<driver_id>.svg`, drawn by us; `DriverPortrait` shows them. A new
  driver needs one, plus `QUOTE_<ID>_ATK|DEF|WIN|LOSE`, `SIG_<ID>` and the `TALK_<ID>_*` lines
- `Landmarks`: name boards, the tofu shop (Akina), brick bridge (Usui), torii, the kana of Irohazaka's hairpins. No collision
- `MountainScenery.SKIES`: skyline, the mountain that stands out, towns in the valley; drawn by `night_sky.gdshader`
- `MountainScenery.LOOKS`: trees, ground, leaves, sea or snow per pass. Everything is a MultiMesh per 240 m with a visibility range
- Street lamps are not lights: `shaders/street_lamps.gdshaderinc` works out their light for road, walls and hillside, and
  `MountainScenery.get_lamp_light()` for the cars. Both must know the same lamps (every 42 m, right, left, right)
- `TougeUIStyle` and `src/ui/manga/`: the comic look (slanted panels, speed lines, cut-out cars, sound words, maps). Drawn by us:
  never copy panels, lettering or logos of a real comic. Heavy titles from 36 px up, plain bold below
- `RaceTalk`: what drivers say while racing (`TALK_<ID>_PASS|PASSED|PUSHED_1|2`, `_SLIP_1`, `_LAST_1`; a new driver needs all eight).
  Each line once a race, quiet in between, never over a cut-in
- The last spurt (`RaceRuleController.LAST_SPURT_M`, `EventBus.last_spurt_started`) is for the show: header, big word, words, a closer
  camera. No driver listens to it and nobody gets faster (the arcade's Boost is not for us)
- `Jukebox` (autoload): the arcade's songs per pass (`SONGS`). The files are the owner's, on the phone in `Music/touge`.
  Never commit them: the repository and its APK releases are public
- `src/effects/`: `RaceEffects` only watches the cars, nothing in it may change how they drive. `SkidMarks` (one draw call, stays for the
  next rounds), `shaders/chase_light.gdshaderinc` (headlights of the chaser on paint and glass: the gap can be seen, and a blind attack
  goes dark), `EventBus.car_knocked` (shakes the camera; without a knock it never shakes), `CarVoice` (engine, turbo, tires, wind, barrier)
- `CarSenses`: the only place where sound and pictures ask the car anything. New physics: give the vehicle `wheel_rub` (four numbers, the `rub` of
  `test_car.py`) and marks and squeal follow, locked wheels too; if revs, shifting or boost move elsewhere, change it there
- Cameras beside the road stand on the hillside, not in it, and `TougeTrackBuilder.get_camera_for()` only gives one that sees the car (no hill between); none: the shot is one from behind
- `RoadWake`: leaves or snow behind a car, as much as `MountainScenery.LOOKS` says lies there. `DrainPanel`: live close-up of the wheel in the
  drain (`EventBus.drain_hooked`; rests 22 s, never on a hot phone). `MangaMoment`: a pass stands still as a drawn page
  (`EventBus.manga_moment`, `SimClock.hold()`); at most two a race, keep it rare
- `tools/make_sounds.py`: every car sound is computed, no recordings. A new car needs an entry in `CarVoice.ENGINES`
- `DriverProfile.page_color`: paper behind a driver whose accent colour is white or grey
- After adding text: `python3 tools/make_fonts.py` (title fonts are cut down to the characters in use), then re-import
- Not practiced yet: the drivers and roads in `NOT_PRACTICED_*` of `tests/handling_test.gd` (planned lines only)

## Conventions
- Statically typed GDScript. UI is built in code; use `set_anchors_and_offsets_preset`
  (`set_anchors_preset` inside `_ready` collapses the control to its minimum size).
- All visible text goes through `localization/touge_strings.csv` (zh_TW and en). Re-import and commit the
  `.translation` files. The fonts are subsets; the tests report missing glyphs.
- Random race behaviour must use the brain's seeded `_rng` so the gates stay reproducible.
- `tools/qa_race_verifier.gd` runs as a `--script`: no project class names in it, or the races silently never start.
- Headless runs never read or write the player's save (`WorldSim.persistence_enabled`).
