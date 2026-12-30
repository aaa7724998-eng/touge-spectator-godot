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

## Checks (Godot 4.8-stable; run `godot --headless --path . --import` first; run them side by side, at most four)
- `godot --headless --path . --fixed-fps 120 res://tests/mvp_test_runner.tscn`: flow, layout, save, rules
- `godot --headless --path . --fixed-fps 120 res://tests/handling_test.tscn`: roads, what drivers know, home, drain, brake lamps
- `godot --headless --path . --fixed-fps 120 res://tests/real_car_test.tscn -- --part=car|ways|picture`: the car against Python state for state, the test drives, the wheels in the picture
- `GODOT=godot tools/run_match_gate.sh solo|duels|all [roads] [matches per road] [seed]`: everybody alone on every road (barrier, spins), then races: who wins where, how close, passes.
  `solo` after touching car, notes or `EyeDriver`; `duels` after `RaceDriver`, drivers or vehicles. One road or a few matches while tuning
- `tools/match_lab.tscn -- --track=akina_dh --a=fujiwara --b=nakazato --log [--solo] [--fresh] [--every=12]`: one race as text (gap, speeds, effort, nerves, what they decide), no pictures, seconds
- `tools/race_lab.tscn -- --track=irohazaka_dh --a=fujiwara --b=nakazato --rule=0|1|2`: a whole race with the scene and rules as the game has them, and ms per tick
- `tools/camera_lab.tscn -- --mode=1` with `--fixed-fps 90`: does the picture shake? Screenshots cannot show it. Run after touching
  the camera or anything it follows (`tangent_at`, never `sample_at`: that one moves in 2 m steps); under 1 px is smooth
- `tools/look.tscn -- --what=cars|ui|road --out=DIR` (needs a display, e.g. xvfb): pictures of every car, every screen, any metre of
  any road, with draw calls. `--what=road --track=akina --mark=House|Torii|Bridge` looks at a landmark (use `--fixed-fps 60`)
- `tools/showreel.tscn -- --out=DIR --drive --from=600 --mode=1` (needs a display, `--fixed-fps 30`): films a test drive; without `--drive` a race
- Headless cannot see rendering: for UI or visual work, also take a real screenshot.

## The physics
One car for everything: `tools/test_car.py`, copied line by line to `src/physics/real_car.gd` (change Python first, then copy; `--part=car` compares them). Two wheels in front, two behind, a contact patch
each, springs, differential, turbo, clutch to the front wheels, tread and brake discs that wear. Every number has its source in `tools/fight_school/SOURCES.md`.
How it was built and what the owner taught: `tools/fight_school/README.md`. Read it before touching physics.
- The tire (`tools/tire.py`): the owner approved its form (2026-12-27), numbers may be tuned. The AE86 (`tools/car.py`): ask before changing it. The other thirteen: `tools/cars.py`, `tools/gtr.py`,
  checked against road tests by `fight_school/cars_check.py`
- **100 % static friction is the fastest, on both axles at once.** Below it is grip, above it kinetic. No grip bonus, no helping torque, for nobody. If a lap looks odd, the car or the tire is wrong
- **A four-wheel drift has to be a right one; the owner gives up time for it, never this** (approved 2026-12-29, the limit lap and the real drive): almost the line of grip, but with a slip angle: the most the car can
  hold sideways, front and rear tires at their best at once; the angle is what comes of it, never the aim. Trail braking brings the tail out, no hand brake; so fast in that the front tires are used up; while they are, the
  gas holds the angle; the angle is the brake; when the front holds again the hands take over; the weight flows (water in a cup goes round the rim, none spilled). `four_eye.right()` measures it
- Watch the slip of the rear tires, not the angle of the car: in a hairpin the middle of the car points 6 degrees elsewhere
- **The owner keeps every technique**: a slower one is not a failed one, never delete it for its time. They are in the test drive (`RaceStage.TEST_DRIVES`, `TestDriveHud`)
- A search that stops has found the best nearby, not the limit: shake it from several starts before saying how fast a technique is
- `TougeVehicle` only lays the car on the road and draws it; it is parked without a driver. `RoadDuel` drives both cars together, never in steps longer than 1/120 s (double speed and slow motion change the tick)

## Who drives: by eye, everybody, on all 13 roads (nine passes, four of them both ways)
- `tools/fight_school/school.py` teaches a car a road in about a minute: the line, and for every 2 m how much of the grip can be used there. Data in `data/school/ROAD_CAR.npz`.
  `school.py all`, `school.py ROAD CARS`, `school.py surer ROAD CAR METRE` (takes a little off where the game touches something)
- `slides.py` puts four-wheel drifts on top, for Takumi (downhill), Kogashiwa, Ryosuke and Kyoichi, bend by bend, with front and rear tires as worn as the game wears them (`worn.json`: an even wear lost the car);
  a bend where no right one is found stays grip. `slides.py drop ROAD CAR METRE`: grip there, when the `solo` gate loses the car. `data/school/all_slides/` has every slide that was found; Ryosuke and Kogashiwa
  only use those that cost them next to nothing. Lap in the game and in Python differ? Compare second by second before tuning anything: it was the road once (`NoteRoad`), the wear once
- `half ROAD` in `school.py`: the same road on one half only, for passing and being passed
- Then pack: `pack_skill.py` and `godot --headless --path . res://tools/pack_skill.tscn` write `resources/skill/ROAD.res`. Changed a road, a car or the tire? `export_roads.tscn`, `school.py`, `slides.py`, pack, `solo` gate
- `src/ai/eye_driver.gd` is `four_eye.go()` line by line (change both): hands and feet that look at the road ahead. It lifts when the nose pushes wide (`WIDE_M`) or the tail comes out unasked (`SCARED`)
- `src/ai/race_driver.gd` is the head, in the game only. It plans the speed 300 m ahead from the line it is on, the tread and discs left and its effort (never on top of what it practised).
  - Effort: a leader with no lights in the mirror drives at eight tenths (`EASY`), all of it when chased, behind, or in the last 700 m
  - Home (`_dares()`): on somebody else's road everybody keeps a little in hand (`STRANGER`, `DriverProfile.learns_roads`), and what they cannot feel (`car_feel`)
  - Nerves: chased or losing touch they fill (`composure_under_pressure`); a mistake is only feet some metres late or a line some centimetres wide: what becomes of it is up to the car. Never script it
  - Two cars: `_reckon()` runs ahead who reaches the bend first, then `go()` over to one half; one block per bend; a nose beside the rear wheel gets its half; knocks are physics (`touch()`)
  - Drain covers: only Akina's five lower hairpins and only Takumi, downhill (`DRAIN_*`). Do not spread it
  - Lights off (`_go_dark`): the one in front notices later. The last gamble (`is_gambling`): behind near the end, everything on one card

## Where balance lives
- Nobody has a buff. If somebody wins the wrong road, look for physics or a rule that is wrong, then at the car's data (weight, tires, brakes, torque, with a source), then at how well the driver knows the road
- `resources/drivers/*.tres`: personality, home, `learns_roads`, `car_feel`, `four_wheel_drift`. `resources/vehicles/*.tres`: only what the screens show; the car itself is in `tools/cars.py`
- `resources/tracks/<id>.tres`: a road is data: `segments` (sector, length, radius, grade), direction(s), owner. `RaceRule.on_track()` puts a rule on a road; the rule then carries it through every signal and rematch
- `tools/draw_road.py`: the outlines of the passes. Akina (7552 m), Akagi (5804 m) and Irohazaka (5130 m) are traced from the arcade maps at their official length; Myogi and Usui are drawn after their
  character. It writes sectors and segments; then `export_roads.tscn`. A race takes three to five minutes
- Phones have about 8 ms per tick for everything; the header of a race shows it
- A new driver: a `.tres` in `resources/drivers` and `resources/vehicles`, both listed in `WorldSim`, an honest car in `tools/cars.py`, school on all roads; then the gates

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
- `CarSenses`: the only place where sound and pictures ask the car anything (`wheel_rub`: four numbers, the `rub` of the car)
- Cameras beside the road stand on the hillside, not in it, and `TougeTrackBuilder.get_camera_for()` only gives one that sees the car (no hill between); none: the shot is one from behind
- `RoadWake`: leaves or snow behind a car, as much as `MountainScenery.LOOKS` says lies there. `DrainPanel`: live close-up of the wheel in the
  drain (`EventBus.drain_hooked`; rests 22 s, never on a hot phone). `MangaMoment`: a pass stands still as a drawn page
  (`EventBus.manga_moment`, `SimClock.hold()`); at most two a race, keep it rare
- `tools/make_sounds.py`: every car sound is computed, no recordings. A new car needs an entry in `CarVoice.ENGINES`
- `DriverProfile.page_color`: paper behind a driver whose accent colour is white or grey
- After adding text: `python3 tools/make_fonts.py` (title fonts are cut down to the characters in use), then re-import

## Conventions
- Statically typed GDScript. UI is built in code; use `set_anchors_and_offsets_preset`
  (`set_anchors_preset` inside `_ready` collapses the control to its minimum size).
- All visible text goes through `localization/touge_strings.csv` (zh_TW and en). Re-import and commit the
  `.translation` files. The fonts are subsets; the tests report missing glyphs.
- Random race behaviour must use the driver's seeded `_rng` so the gates stay reproducible.
- Headless runs never read or write the player's save (`WorldSim.persistence_enabled`).
