# 山道追走 (Touge Spectator)

Personal-use Godot 4.8 Android app: watch AI rivals race a night mountain pass. The viewer never drives, but can be the strategist of one of the two.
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

**Races are shown, not reckoned** (the owner, 2026-12-30: "simplify the physics, what the eye sees comes first"; they liked the film of it very much). Slides, moves and the room between two
cars are made for the eye. Who wins stays open and is never scripted. The real physics is for the test drives and for what the cars learned on the roads.

## Checks (Godot 4.8-stable; run `godot --headless --path . --import` first; run them side by side, at most four)
- `godot --headless --path . --fixed-fps 120 res://tests/mvp_test_runner.tscn`: flow, layout, save, rules
- `godot --headless --path . --fixed-fps 120 res://tests/handling_test.tscn`: roads, what drivers know, home, drain, brake lamps
- `godot --headless --path . --fixed-fps 120 res://tests/real_car_test.tscn -- --part=car|ways|picture`: the car against Python state for state, the test drives, the wheels in the picture
- `GODOT=godot tools/run_match_gate.sh solo|duels|all [roads] [matches per road] [seed]`: `solo` prints how fast everybody is alone; `duels` races and judges: nobody touches anybody, nobody wags,
  nobody in the barrier, how close, passes, who wins where. After touching `RaceDriver`, `RoadDuel`, drivers or roads. One road or a few matches while tuning
- `tools/match_lab.tscn -- --track=akina_dh --a=fujiwara --b=nakazato --log [--from=SEED] [--start=2]`: one race as text (gap, moves, room left), no pictures, seconds.
  `--advises=random|book|same|knows|alone`: with a strategist. Run it on all roads after touching `Calls` or a scene (`--sample=14`): calls at random have to win about half, knowing the habits about two thirds
- `tools/race_lab.tscn -- --track=irohazaka_dh --a=fujiwara --b=nakazato --rule=0|1|2`: a whole race with the scene and rules as the game has them, and ms per tick
- `tools/camera_lab.tscn -- --mode=1` with `--fixed-fps 90`: does the picture shake? Screenshots cannot show it. Run after touching
  the camera or anything it follows (`tangent_at`, never `sample_at`: that one moves in 2 m steps); under 1 px is smooth
- `tools/look.tscn -- --what=cars|ui|road --out=DIR` (needs a display, e.g. xvfb): pictures of every car, every screen, any metre of
  any road, with draw calls. `--what=road --track=akina --mark=House|Torii|Bridge` looks at a landmark (use `--fixed-fps 60`)
- `tools/showreel.tscn -- --out=DIR --drive --from=600 --mode=1` (needs a display, `--fixed-fps 30`): films a test drive; without `--drive` a race
  (`--pair=a,b --track=akina --seed=N`): a real one, as the game drives it
- Headless cannot see rendering: for UI or visual work, also take a real screenshot.

## The physics
For the test drives and the learning, not for races. One car for everything: `tools/test_car.py`, copied line by line to `src/physics/real_car.gd` (change Python first, then copy; `--part=car` compares them). Two wheels in front, two behind, a contact patch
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
- `TougeVehicle` only lays the car on the road and draws it; it is parked without a driver. Never in steps longer than 1/120 s (double speed and slow motion change the tick)

## What the cars learned: all 13 roads (nine passes, four of them both ways)
- `tools/fight_school/school.py` teaches a car a road in about a minute: the line, and for every 2 m how much of the grip can be used there. Data in `data/school/ROAD_CAR.npz`.
  `school.py all`, `school.py ROAD CARS`, `school.py surer ROAD CAR METRE` (takes a little off where the game touches something)
- `slides.py` puts four-wheel drifts on top, for Takumi (downhill), Kogashiwa, Ryosuke and Kyoichi, bend by bend, with front and rear tires as worn as the game wears them (`worn.json`: an even wear lost the car);
  a bend where no right one is found stays grip. `slides.py drop ROAD CAR METRE`: grip there, when the game loses the car. `data/school/all_slides/` has every slide that was found; Ryosuke and Kogashiwa
  only use those that cost them next to nothing. Lap in the game and in Python differ? Compare second by second before tuning anything: it was the road once (`NoteRoad`), the wear once
- `half ROAD` in `school.py`: the same road on one half only, for passing and being passed
- Then pack: `pack_skill.py` and `godot --headless --path . res://tools/pack_skill.tscn` write `resources/skill/ROAD.res`. Changed a road, a car or the tire? `export_roads.tscn`, `school.py`, `slides.py`, pack, both gates
- `src/ai/eye_driver.gd` is `four_eye.go()` line by line (change both): hands and feet that look at the road ahead, for the test drives. It lifts when the nose pushes wide (`WIDE_M`) or the tail comes out unasked (`SCARED`)

## How a race is driven
- `src/ai/road_duel.gd`: both cars share one pace (`_reckon_pace`: bends a third faster than the tires would hold, `PACE_G`); each is only some tenths of a second before or behind it (`_aim_s`),
  so nobody can run into anybody. That time drifts with what each car and driver are really worth on these metres (`RaceDriver.get_slowness`, from the learned data)
  - A leader with no lights in the mirror eases (`EASES`); not in the last 700 m. That is no buff: it is what experts do
  - How close somebody follows is skill (`RaceDriver.follows_s`: focus, nerves, feeling for the car): the best 0.41 s, the shakiest 0.74 s
  - **A move is a scene for two, and a sum chooses it** (the owner, 2026-12-30): `_edge` is how many m/s the one behind is really faster on these metres (learned worth, how well each gets it right
    this time, nerves, gamble, dark, defence). `_think_of_the_bend`: enough for `_outside` (inside at the next bend), `_inside`, `_fake` (shows himself inside, goes outside) or `_switch`, as the owner
    defines it: the leader holds the inside, is too fast and runs wide; the one outside, still sliding, lets his nose brush past the other one's tail (`_cuts_in`) and passes on the inside: it begins at once with the turn-in, they change sides in the
    middle of the bend, at its end he is past (`AHEAD_AT_EXIT_M`), never later. `_cross`: the same after a dive. Not enough, but it itches (`_itch`): `_feint`, the door is shut. `_slips`: a mistake opens it. A new move: a plan of halves and times like these, and the gate
  - `_think_of_the_straight`: the slipstream draws him in (`TOW_MPS`), he pulls out only from `TOW_TO_M` (one metre of air, the owner's number; so never before both are out of the last bend and straight) and goes past evenly, never more than `STRAIGHT_MPS` faster (at a bend: `CLOSES_MPS`); too little road:
    beside each other into the bend. The owner found the old one far too fast: keep it slow
  - Moves of their own (`DriverProfile.own_moves`): `late_brake` (Nakazato, Kiyoji, Shingo), `cross` (Ryosuke, Kyoichi: more often), `shadow` (Kyoichi, Toma: sits there until the other one cracks),
    `linked` (Mako: `RaceDriver.links`, one slide flows into the next)
  - Beside each other everyone keeps a half, but they lean on each other: `AIR_M` between the doors, worked out from how far each one is round (`_get_apart`; the learned lines of the two halves alone would be 2.5 m apart); behind, the distance stretches in slow bends (`SQUEEZES_MPS`)
- **The strategist** (the owner, 2026-12-30: "rock, paper, scissors, and I am the strategist of one driver"): `Calls` (three attacks, three defences, each beats one and fears one), `Strategist` (who is asked, what was said),
  `RoadDuel._find_question` / `_ask` / `answer` / `_play_out`, `CallPanel`. Chosen on the tape screen, kept in the save (`WorldSim.advised_id`, `advice`, `book`: the notes about the others)
  - No buff and no speed: read right, the move works unless the car is hopelessly slower there (`HOPELESS_MPS`), read wrong it never does, else `_edge` decides as always. Who is seen through gets nervous (`FOOLED`)
  - The other one calls after their own habits (`Calls.get_habit`, from the numbers in their `.tres`), a clear head also watches what you keep calling, nerves leave only the habits. Their call is made before the viewer answers
  - Without a strategist (gates, plain watching) nothing of this exists, and `_think_of_the_bend` chooses as before. Straights, mistakes and drains stay with the driver. Nobody reads Bunta: no strategist there
- Two cars never go back to their own lines while they are beside each other (`_stay_apart`); behind each other `_get_need` works out how far apart they have to be in a bend. All of it with the bodies as drawn (`RaceDriver.measure`)
- How far a body leans: `VehicleSpec.leans_deg` per g (an FD 1.7, an AE86 2.9; estimates). Only races; the test drives have the real springs
- **Fujiwara Bunta is the hidden boss and the one exception** (the owner, 2026-12-30: everything full, the most beautiful drift, exactly on the best line, the brake neither too much nor too little, even his pass perfect).
  `MasterDriver` and `MasterDuel` drive him (`DriverProfile.is_master`); nobody else gets any of it. His lap is worked out along his own line; the other one makes the whole gap (`_gives`).
  He goes second, stays 0.34 s behind, passes once at one of the three best places, is never passed, always wins. `handling_test` measures it, `match_lab -- --boss` races him against all
  - Hidden: `WorldSim.boss`, not in `drivers`. Comes for whoever won three in a row, or when the hub title is tapped seven times; then in `get_roster()`. Takes no pass, starts no feud. His GC8 shares Toma's numbers (`drives_as`)
- `src/ai/race_driver.gd`: one of the two. Where he is on the road, how far the tail is out (`_let_the_tail_out`: the nose stays on the line; `DriverProfile.slide_deg` in a hairpin, half in fast bends),
  springs, pedals, gears, smoke, wear, all for the eye
  - Home (`_dares()`): on somebody else's road everybody keeps a little in hand (`STRANGER`, `DriverProfile.learns_roads`), and what they cannot feel (`car_feel`)
  - Nerves: chased or losing touch they fill (`composure_under_pressure`)
  - Drain covers: only Akina's five lower hairpins and only Takumi, downhill (`DRAIN_*`), hunting or hunted (`RoadDuel._hooks_in`). Do not spread it
  - Lights off (`_go_dark`), the last gamble (`is_gambling`): behind near the end, everything on one card
- Judge a race by a film, never by numbers alone: does he slide, can both cars be seen, do they keep apart?
- `BroadcastDirector`: close on both cars. From behind the second one, from above in hairpins, from in front (`AHEAD`) when they are beside each other; beside the road only when that camera is near.
  Every shot looks between the two; a cut only when the shot changes. The buttons of the race go away after 4 s without a touch

## Where balance lives
- Nobody has a buff (but the boss, see above). If somebody wins the wrong road, look for physics or a rule that is wrong, then at the car's data (weight, tires, brakes, torque, with a source), then at how well the driver knows the road
- `resources/drivers/*.tres`: personality, home, `learns_roads`, `car_feel`, `slide_deg`, `four_wheel_drift` (who learned real ones). `resources/vehicles/*.tres`: only what the screens show; the car itself is in `tools/cars.py`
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
- Cameras beside the road (every 90 m) stand on the hillside, not in it. `_look_around` works out what each one sees: hills, rails, trees and landmarks hide a car. The director takes one only if it sees both cars for the
  whole shot (`_find_camera_for_a_while`), zooms so that they stay big, and goes back behind them when it loses one. Something new that stands beside the road has to be known there too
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
