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
  Tried, NOT yet the default, waiting for the owner's word: he may lift for a moment (`Driver.LIFT`) and hates a standing front wheel (8th number of `WT`: 10).
  Locked per match: leader 1.8 -> 0.7 s, chaser 1.9 -> 0.3 s. Lifting alone did nothing (1.7). Passes 5 -> 3 of 16, all three with the leader locked up
  1.4 to 1.5 s, two of them after he had the other car beside him, one with nobody beside him. No car physics was changed

## Next
- The next hairpin as a move of its own (inside, from the bumper). Runs with more seeds
- Defence against the crossover. Double apex. Then a table of who does what, with the seeded rng, nerves, and the port to the game
