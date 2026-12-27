# Fight school

Where two cars learn to fight, on the test car (`tools/test_car.py`), not yet in the game. The game still has the OLD physics.
The person who owns this project judges by eye from films. Their word is the approval. Show them the bad versions too, never
fix something quietly, never call something learned that they have not seen. Answer in plain Traditional Chinese.

Road: 1 km of Irohazaka downhill. Node i is metre 700 + 2 i. Six hairpins, turning right and left in turn, so
**the outside of one hairpin is the inside of the next**.

## What the owner taught (this is the target)
- Slow in, fast out; or fast in, slow out. **Outside pass:** a better car, or fast in: get the nose in front before he turns in
  (a drift entry does it). The slow way out does not matter, because he is stuck behind or beside: beside him to the exit takes
  away his way out, and then this outside is the next inside.
- **Crossover (a real late apex):** go wide, the nose cuts across behind his tail, aim at the apex, open the throttle.
- **Inside:** late braking. It is slow, so whoever does it pays at the exit.
- **Defence:** judge from how far behind and on which side he is: cover the inside or not, brake deeper or earlier, shut the door or
  let him in and cross back. One block per corner. Once his nose is at the leader's rear wheel, leave room.
- **A door shut too late** and the tail is hit: the tail is thrown out and has to be caught. That penalty comes from the
  physics. The chaser leans on the wheel towards him and slows down, or best: brushes past the tail to the outside.
- Not passing: brake a little earlier than he does. Attack and defence are trained together; fine fights come out of that.
- A wall must cost: the centrifugal force presses the car on it, so the faster, the harder it drags. It pulls back the corner that touches.
- No grip bonus, no buffs, nobody is told a slide angle. If a lap looks odd, the physics is wrong.

## Files
- `roads.py` .. `sfread.py`: the road, the car's data and the optimiser. `drivelap.py`: a driver's corrections (LQR). `think.py`, `chase.py`: looking ahead
- `duel.py`: `Driver`, two cars, `bump()` (car on car), `wall()`
- `laps.py NAME@.95`: makes a line, 5 % in reserve (`four` free, `grip`, `left`/`right`, `late`, `cover`, `cuta`, `rush4` fast in and slow out; `g...` = grip driver)
- `drill1` lane changes, `drill2` slow cars, `drill3b` a clone beside, `lessons`; `drill4`, `drill5` moves; `drill6` crossover
- `drill7.py four@.95 grip@.95 3 0`: every attack against every defence in every hairpin (3 nodes = 2 m gap). About 25 minutes
- `drill8`, `drill9`: the answer to a shut door (`resist`, `duck`). `drill10`: round the outside, on through the next hairpin (`drill10.py four@.95 grip@.95 .8 0 pinch10` for a quick look)
- `follow.py`: how much road is wasted behind him
- `feel.py NAME@.95`: can that line be driven alone at all? Run it for every new line before a duel
- `compare_lines.py`: metres won or lost by a line. `wall_test.py`, `knock_*.py`: walls and knocks
- `film_export.py`, `film.sh`: pictures. Needs numpy, scipy, numba, casadi. Use `OMP_NUM_THREADS=1`
- Only the laps are kept in `data/`. Compiled code and learned hands go to a temp folder that belongs to one version of the car.

## Measured so far (one run each, so a match or two means nothing)
- Barrier friction 0.9: a small car hits a steel rail at 97 km/h and 25 degrees and leaves with 47 to 50 (two TTI tests); ours: 50 and 44.
  Car on car 0.6 (studies: 0.3 to 1.1)
- Run these tables again before trusting them: up to and including `drill10`'s first 16 matches the hands had been learned on an older steering wheel.
- Inside, early dive: 13 of 36 passes, 12 clean. Latest braking: 4 of 36, 17 wrecks. Covering early lets 1 of 24 by: too good
- Outside (`rush`): the nose gets to 1..4 m behind his in the middle of the bend, then the longer way loses it again: 2 of 16
- `rush4` cannot be driven alone in most places yet (it runs wide after the middle): too fast in

- Drift entry (`nose0/15/30@.9`, 4 hairpins, 2 defences, hands learned anew): 2 passes in 32, both with a touch, both only in the next hairpin,
  both against a leader who does not cover. A forced slide loses about 2 m by the middle of the bend, a big one (45 degrees) far more.
  Nobody got the nose in front in the middle of the bend: starting 6 m behind (nose to nose), 4 to 5 m are won, then the outside is longer

- **Never waste a metre behind him** (the owner: a real chase does not). `follow.py`: the gap was 2 to 6 m, up to 17 after a bend. Now 1.1 to 1.5 m:
  brakes when he does, uses the reserve to close up. Price: braking a moment late locks the front wheels and he is gone (1 run in 4 of the free car)
- `pinch10@.95` (4 hairpins, 2 defences, 2 seeds each, from 0.8 m): fast in round the outside, and once the nose is there close up to him instead of
  running wide. Out of the bend still on his bumper instead of 8 to 10 m behind, and past him in the next one. With `pinch0`: 6 passes in 32, 3 of them against a leader
  who covers the inside: the first ever. `rush0/nose0/nose15` from the same gap: 2 in 43
- In all six passes the leader's front wheels were locked under braking. Why (`lock.py`, `lock_duel.py`): the lap brakes with 97 to 100 % of what locks a wheel,
  one hair more and it stands, and the driver kept his foot on for 40 m: he looked only at speed and line. Alone he never locks.
  The default for everybody since the owner said yes: he may lift for a moment (`Driver.LIFT`) and hates a standing front wheel (8th number of `WT`: 10).
  Locked per match: leader 1.8 -> 0.7 s, chaser 1.9 -> 0.3 s. Lifting alone did nothing (1.7). Passes 5 -> 3 of 16, all three with the leader locked up
  1.4 to 1.5 s, two of them after he had the other car beside him, one with nobody beside him. No car physics was changed

## Learning from the fights (`habits.py`, `league.py`, `league2.py`)
The owner's task: chaser and leader take turns learning a few habits (numbers, kept for every generation in `data/league/`), against the newest and
earlier opponents, over two hairpins. No physics, no buffs, no new moves, marks not changed. Not yet approved by the owner.
- `league.py` (3 generations): picked habits by luck in too few fights. Both got worse (32 fights each): 0 v 0 1 pass 1 wreck,
  1 v 1 11 passes, 2 v 2 18 wrecks, 3 v 3 0 passes 7 wrecks; leader 3 let the untrained chaser by 10 times. Kept in `habits.json`, do not build on it
- `league2.py train HH:MM` (5 generations, 1440 fights, 66 minutes each): learns from all fights so far, and a new self must beat the old one on 16 fresh fights.
  `league2.py exam 48`: seeds and two hairpins never trained on; 288 fights
- Exam: chaser 0 v leader 0: 1 pass in 48. Newest chaser v leader 0: 1 in 48. Chaser 0 v newest leader: 0. Newest v newest: 0. Differences in passes cannot be seen
- Leader: +1.4 marks (give or take 0.9): touched 15 -> 2 of 48, loses 0.57 -> 0.34 s. Covers earlier (92 -> 109 m) and uses 2 % of his reserve (at the limit of what he may).
  All of it came in the first generation; after that he is at 9.7 of 10 and has nothing left to learn
- Chaser: +0.25 marks (give or take 0.7): learned nothing that can be seen. Three more numbers (reserve, crossing over, staying beside) were tried by him
  and never kept: they brought wrecks, not passes
- Why: on the outside he is 4 to 8 km/h faster but his way is longer, the straights are short, and the cars are equal
- Doubt about the marks, for the owner: covering costs the leader time anyway, so the chaser gets points for doing nothing

## Going slower on purpose (`wear.py`, `solo.py`, `tell_solo.py`; not yet approved by the owner)
The owner: reserve is a skill, not grip marked down. One number, seconds slower than his fastest (0 to 4, anything in between), and those seconds are spent
so that the tires lose the least of what they are worth. Nobody is told to slide or not to slide.
- What a tire loses: force times how fast its tread slides over the road, for each wheel (`test_car.py` counts it, `z[36:40]`). It has no effect on the grip yet
- What an axle is worth: seconds the fastest lap loses for one per cent less grip there (`wear.py worth`). Rear worth compared with front: free driver downhill 0.64,
  the same road uphill 1.00; Akagi (a real climb) 1.10 up and 0.53 down; grip driver downhill 0.32, uphill 0.68
- `wear.py ladder WHO down`: from the fastest lap in steps of 0.25 s, each from the one before. `wear.py even`: the same line, every speed lowered by the same share
- `solo.py practise | exam | more`: he practises 4 laps (0, about 1, 2, 4.5 s), mixes the two next to any pace asked for, once per bend. Goes on where it was stopped
- The fastest there is (100 % of the grip everywhere) cannot be driven: he runs 2 to 5 m wide and is slower. Planned 0.5 s slower is the fastest as driven: that is 0
- Without errors the time is right to 0.1 s (free driver under 1 s: 0.2 to 0.3). With errors (braking point 4 m, foot 8 %, drawn once a bend) he is 0.3 to 1.7 s slower than asked
- Tires at the same pace asked, against the even lap, with errors: free driver 16 to 25 % less worth lost, grip driver 5 to 21 %. The saver gets slower through his
  mistakes, so at the same seconds really driven (about 3) it is 14 to 15 %. All four tires lose less, none is sacrificed
- Mistakes (12 laps each pace): saving tires is NOT steadier. Free driver 27 % of the bends against 22 % even (5.5 more, give or take 2.6), grip driver no difference
  to be seen. Nearly all of it is braking too late. The saver brakes more softly but turns in as fast and goes 2 to 3 km/h slower through the middle, so he has more
  speed left to lose while he turns. That is the likely reason, not proved
- Four-wheel drift, fastest lap: 156, 153, 157, 155 kJ, though the front tires carry 13 to 15 % more weight. The slide goes away by itself: rear tires both past 100 for
  12.5 s of the lap at 0, 3.5 s at 0.5, 1.8 s at 1, 0.5 s at 2
- Less grip behind (3, 6, 10 %) did not make him spin more (8 laps each); 6 % less in front did: 7 of 8 laps lost at full pace, 2 of 8 at 2 s
- The floor under cheap rear tires is there by itself: with 10 % less grip behind the rear is worth 2.6 (free) and 2.3 (grip) times the front, with 20 % less over 5 times.
  The worth is worked out for fresh tires only; it has to be looked up again as they wear once wear costs grip

## The whole pass, everything at once (`race.py`, `race_drive.py`, `tell_race.py`; not yet approved by the owner)
All of Irohazaka downhill (5.1 km, 28 hairpins). What a tire has lost now costs it grip, the same rule for all four and for everybody. The owner: tires wear faster than in reality,
as in the comic. Tried 5, 10 and 20 % of the grip for every 1000 kJ; the drives below are with 20 %, so the tires reach the bottom with 77 to 87 % of their grip.
- Two ways of planning: "now" goes as fast as the tires allow at that moment and never thinks of later, "ahead" knows that they wear and spends them where he likes. Nobody tells him where
- On paper, "ahead" wins by 0.3, 0.8 and 2.4 s (5, 10, 20 %). It is up to 0.4 s behind in the first quarter and comes back from the middle on
- Driven, no human errors (3 runs each; both plan with 3 % less grip than there is, because the hands cannot hold the last bit): ahead wins by 1.8 to 4.6 s (free) and 1.8 to 2.4 s (grip)
- Half the errors of solo.py (6 runs each): free 4 of 6 finish with "now", 6 of 6 with "ahead"; grip 6 of 6 and 5 of 6. Ahead wins 3 of the 4 free pairs where both finish and all 5 of the grip pairs
- The full errors of solo.py: 2 of 24 reach the bottom. Mostly bend 5, after the longest straight: 5 m late at 110 km/h and it is over. Nobody can go flat out with those errors
- No source found for how far a good driver's braking point wanders; only a coach who speaks of 3 to 5 m. The size of the errors is still a guess
- The free driver still runs wide in too many bends (a third to two thirds) over the whole pass

## Next
- The next hairpin as a move of its own (inside, from the bumper). Runs with more seeds
- Defence against the crossover. Double apex. Then a table of who does what, with the seeded rng, nerves, and the port to the game
