# The new physics

Built outside the game, link by link: tire, car, best lap, driver, wear, pressure, fights, then into the game. The game still has the OLD physics.
The person who owns this project judges by eye from films. Their word is the approval. Show them the bad versions too, never
fix something quietly, never call something learned that they have not seen. Answer in plain Traditional Chinese.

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

## Files (needs numpy, scipy, numba, casadi, gcc; use `OMP_NUM_THREADS=1`)
In `tools/`: `tire.py` and `car.py` (approved), `body.py` (what both programs of the car share), `test_car.py` (the car, second by second),
`best_lap.py` (the fastest lap, metre by metre), `drive.py` (somebody drives it by the notes), `knocks.py` (car on car, barrier), `roads/` (from the game).
Here:
- `tire_check.py`, `car_check.py`, `wall_check.py`: next to real measurements. Run after touching anything above; seconds each
- `same_car.py`: do `best_lap.py` and `test_car.py` have the same car?
- `lap_new.py middle`: the notes, from nothing (about 6 minutes) -> `data/lap3/new_middle.pkl`. In git; make it anew when tire, car or road change
- `really.py NAME memory=new_middle look=.1`: drives them -> `data/lap3/real_NAME.npy`. `compare.py new_middle NAME`: bend by bend
- `really_film.py`, `film.sh`: a film of a drive
Metre m of these programs is metre 700 + m of Irohazaka downhill: six hairpins, right and left in turn, so **the outside of one hairpin is
the inside of the next**.

## What the old experiments showed
Drills, two leagues of drivers who learned from their fights, driving slower to save tires, the whole pass on wearing tires. All of it ran on the old
tire and old laps, none of it was approved, and the owner wants nothing taken over from it. The programs and laps are in commit `202e4c7`
(`git show 202e4c7:tools/fight_school/README.md` for the full tables). Worth knowing before doing any of it again:
- Two equal cars hardly ever pass: 0 or 1 in 48. On the outside the chaser is 4 to 8 km/h faster, but the way is longer and the straights are short.
  Learning did not change that (5 generations, 1440 fights). A pass needs a mistake: in all six passes of one drill the leader's front wheels were locked
- What worked best round the outside: fast in, close up to him instead of running wide, and past him in the next hairpin
- **Never waste a metre behind him**: the gap went from 2 to 6 m down to 1.1 to 1.5 m by braking when he does
- The lap brakes with 97 to 100 % of what locks a wheel. A driver must feel a standing front wheel and lift, or he slides on for 40 m
- The fastest lap cannot be driven at 100 %; planned half a second slower was the fastest as driven
- Driving to save tires saved 14 to 25 % of what they lose at the same pace, but was not steadier: braking too late is nearly every mistake
- A driver who knows that tires wear beats one who does not, by 2 to 4 s over the whole pass (20 % of the grip per 1000 kJ)
- How far a good driver's braking point wanders has no source. With 4 m and 8 % of the pedal hardly anybody reached the bottom
- Hands learned on one car are worth nothing on another: change the car and everything learned has to be made again
