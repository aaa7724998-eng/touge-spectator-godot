# The new physics

Built outside the game, link by link: tire, car, best lap, driver, wear, pressure, fights, then into the game. One race has the new physics (Fujiwara against Nakazato down
Irohazaka), all others still have the OLD one. The new cars can also be watched alone (hub button).
The person who owns this project judges by eye from films. Their word is the approval. Show them the bad versions too, never
fix something quietly, never call something learned that they have not seen. Answer in plain Traditional Chinese.



## 做到底的順序（2026-12-28 使用者要求列出；每一步使用者看過才走下一步）
先用兩台車、一條路把整條鏈做通，再加車、加路。
1. GT-R「提早踩死」整條路，上手機
2. 車手：每個彎自己選跑法，有習慣、有失誤（藤原、中里）
3. 磨損：輪胎越跑越滑、煞車過熱
4. 壓力：被追、追不上時會怎樣
5. 攻防：跟車、內外線超車、擋車、碰撞（最難）
6. 新物理的第一場比賽進遊戲：藤原對中里，伊呂波坂下山；量手機跑不跑得動
7. 其他 12 台車：先前驅（慎吾），再渦輪後驅（高橋兄弟）、四驅（Evo），然後其餘
8. 其他路和方向：上坡、雪地；秋名的排水溝只給藤原
9. 勝負和戲劇性：每條路該贏的人贏，結果仍不一定
10. 舊物理全部刪掉，出正式版

使用者另外問過（2026-12-29，還沒排進順序）：讓他自己操作跑最速圈，錄下來跟車手比、當參考。車子只吃方向盤、油門、煞車、手煞車、檔位，誰操作都一樣；觸控很難精準，搖桿比較好。

## 攻防（第 5 步，使用者看過，說可以往下）
`tools/fight.py`（Python）、`RoadFight`（遊戲）。按鈕還是「兩台」那一排。沒有誰因為攻防變快，也沒有寫好的橋段。
- **兩台要並排，各走半邊**：每台車多練兩條整條路的線，一條只用右半邊、一條只用左半邊（`lanes.py`）。半邊比整條路慢約 13 秒，這就是並排的代價
- **換邊也要練過**：每 10 公尺試一次，冷靜、緊繃、快一點、慢一點到都要成功才算會（`cross.py 誰 table`）。中里約 13～22 % 的地方能換，藤原約 18～24 %。單獨亂換 8 趟，一次都不能丟
- 後車：貼近後每個彎先算「他轉進去時我在哪」。車頭到他後輪就能搶內線；外線要跟他齊頭。算不成就等下一個彎，不浪費速度。並排後一直留在旁邊，這個彎的外側是下個彎的內側
- 前車：一個彎只擋一次（中里 85 %、藤原 55 % 的彎會擋，憑個性定的）；後車車頭到後輪就讓出半邊
- 反應慢 1/4 秒，所以門會關得太晚，那就會撞到；撞完怎樣由兩台車的物理決定（`knocks.py`）
- 旁邊有車就不甩尾，路不夠兩台用
- 第一個髮夾前不准超車：GT-R 起步太快，不然 100 公尺就過去了
- 遊戲裡各 12 場：藤原在前，6 比 6，8 場有人換到前面；中里在前，中里贏 10 場，其中 8 場藤原在直線上就跟不上、根本沒打起來（第 9 步再看）
- 還不滿意：前段打完、差到 2 秒以上，後面常常各開各的；並排時外側的車有時一直磨護欄

## 壓力（第 4 步，使用者看過，說可以往下）
`tools/pressure.py`（Python）、`RoadNerves`（遊戲）。試車多了「兩台」一排：中里追藤原、藤原追中里。兩台還不會碰到，也不會主動超車，失手才會被超過（那是第 5 步）。
- 一個人冷靜時留一點餘力（藤原 4 %、中里 6 % 的抓地力）。後車貼到 1.6 秒內、或前車跑掉 1.5 秒以上，壓力就上升：先用掉餘力，再來是看錯、踩晚變多，滿了那個彎一定晚踩。不會比練過的更快
- **甩尾留不了餘力**：慢 3 % 就甩不成。餘力只在抓地的地方，甩尾前 100 m 開始用滿。早幾公尺踩也不行（試過，失手變多）
- 各 14 趟、固定壓力 0／一半／滿：中里 262.8／261.8／264.1 秒，失手 .1／1.4／2.1 次（緊一點最快）；藤原 265.1／265.5／266.1 秒，失手 .2／.6／1.2 次（重練後：越緊越慢，餘力留得少，用掉也快不了多少）
- 遊戲裡（甩尾重練後）：中里追藤原 24 場，藤原守到終點 16 場；藤原追中里 8 場，中里全贏（1.5～5.9 秒）。藤原每趟丟車約 1 次，一半是真的踩晚 1 m 以上或接在後面的；四輪漂移仍最容易丟（3700 m 最弱，30 次 9 次）
- 後車保持約半秒到一秒：太近就少踩油門、彎裡少用一點抓地力（`HOLDS_BACK`）
- 邊開邊選彎時抄錯過兩次：方向盤還照抓地的筆記；腳慢半拍的人讀到車後面沒磨損的筆記。單場比對看不出來（丟車後本來就會分開）。
  查法：`pair_lab -- --write=DIR` 寫下遊戲做的決定，`--choices=DIR` 讓遊戲照著電腦版的決定跑；同樣的決定要在同樣的地方丟車（現在 18 場全對）
- **使用者抓到的**：影片裡的「失手」是假的。「ゐ」彎（4310 m）的早甩早收只從一種進彎狀態練過，車頭離內側護欄幾公分；前面換過開法，偏 35 公分就撞，零失誤也撞。
  25 個彎 × 3 種甩法有 33 個這樣。重練：`steady.py`（從很多種進彎狀態、帶誤差、一路看到下一個彎）。檢查：`sure.py` 和 `real_car_test -- --part=sure`，關掉失誤就不准丟車、不准撞
- 壓力的數字（幾秒開始怕、多久撐不住）是憑原作個性定的，沒有研究可抄；只有「比賽時心跳比自己跑高」有量過，見 `SOURCES.md`

## 磨損（第 3 步，使用者看過，說可以往下）
`tools/wear.py`：磨掉的胎皮（力 × 滑動）和煞車碟的溫度。只有 `藤原開`、`中里開` 會磨，單獨跑法的按鈕都是新胎，跟以前一樣。數字的出處在 `SOURCES.md`；磨耗的量沒有根據，是比現實大的。
- 到終點：GT-R 前胎約剩 90 %、前碟 670 度；AE86 前胎約剩 93 %、後胎約 91 %、前碟 580 度，兩台煞車都剩約 76 %
- **抓地只要慢一點**（`follow.fit`）：抓地力剩 g，同一條線就開 √g 快，煞車點往前移、踏板踩重。AE86 多 4 秒，GT-R 多 6 秒，不碰護欄
- **甩尾不能只是慢一點**：拿新胎的動作去開，每趟失手 5 次、慢 22 秒。要在會磨的車上重練（`fight_school/worn.py`，每個彎 30～130 秒），另外車手要會兩件事：尾巴比預期多出去就鬆油門、反打不設小上限
  （原本最多修正 7 度，尾巴出去 10 度就接不回來）。整條路：早甩早收 270.5、一路甩 269.6、四輪漂移 266.2 秒，抓地 260.4 秒；早甩早收有 4 個、另外兩種各 3 個彎練不成，留抓地
- 四輪漂移在磨過的胎上最容易失手，藤原自己就少用（新胎時最常用）。沒有規定，是 `risk` 量出來的
- 各跑 42 和 58 趟，全部開得完：藤原 262.3～270.9、平均 265.2 秒；中里 258.1～264.8、平均 260.8 秒。**沒有拉近**（新胎時差 4.5 秒）：GT-R 磨得比較多，但甩尾在磨過的胎上也比較虧
- 接不接得起來（`unfit`）在會磨的車上看結果：開不完、撞超過 1 m/s、多花半秒以上

## 車手（第 2 步，使用者看過，說可以往下）
`tools/person.py`（Python）→ `tools/export_person.py ae86|r32` → `resources/notes/*_ways.tres`；遊戲裡是 `RoadPerson`＋`NoteDriver`。試車第 5 個（藤原開）和第 8 個按鈕（中里開）。
- **選跑法**：25 段各選一種練過的跑法。權重＝喜好 × 慢多少 × 那裡多容易出事（用日常小誤差各試 16 次量出來的 `risk`）。接不起來的組合（`unfit`，互換後偏超過 .5 m）不選。
  兩種跑法本來就能互換：AE86 288 種組合只有 15 種不合，因為中間都回到同一條抓地路線
- **日常誤差**：晚踩幾公尺、把自己的車速和位置看錯一點。**失誤**：偶爾晚踩 2.5～7 m。沒有指定失誤的樣子，推頭、甩過頭、擦牆都是車自己跑出來的
- **自己救車**（`follow.own_way`）：偏太多就丟開筆記，看前方的點開，回到線上再照筆記。為什麼需要：甩尾筆記的小修正方向跟抓地相反，車一不滑就越修越錯。
  四輪漂移晚踩 2～8 m：只照筆記 100 次失控 26 次，會自己開 0 次。只教他打反方向盤反而更糟（試過）
- 抓地的筆記自己修得比較好，所以比較晚才放棄（`PATIENCE`）
- 撞到停住：2 秒轉正再起步，一共大約虧 5 秒
- 結果見下面，新的失誤和習慣數字是憑原作印象定的，不是量出來的

## 第二台車：中里的 GT-R（使用者還沒認證）
車在 `tools/gtr.py`，每個數字的出處在 `SOURCES.md`，跟實車測試比：`gtr_check.py`。
整條伊呂波坂下山抓地：遊戲裡 251.80 秒（AE86 抓地 256.57 秒），不碰護欄。髮夾裡慢 2.4 秒，比較快的彎快 0.8 秒，直線快 5.8 秒（其中出髮夾後 50 m 內快 2.3 秒）。沒有任何規定叫它這樣。
學到的：
- 後輪一直用到 110 % 的筆記，AE86 的車手接得住，GT-R 的接不住：車重、渦輪慢半拍，收了油還在推。892～1500 m 和 4528 m 到終點改成前 80 %、後 100 %；其他路段跟 AE86 一樣是 85／110
- 車頭推到極限時手再轉也沒用，要收油讓重量往前（`hands` 最後一個數字）。AE86 沒有這一條，因為它的車頭沒有推成這樣
- 短直線撐在二檔拉到斷油，比升一檔又退回來快
- 它自己的跑法（第一個髮夾，還沒給使用者認證）：進彎多慢 2～3 km/h，提早約 8 m 把油門踩死，前後輪都過 100 %，車尾最多 6 度就被前輪拉直。
  810 m 的車速 108.6 對 106.4 km/h，但彎中慢掉的更多，整條路慢 0.16 秒（251.89 對 251.73，都是電腦上）。要求後輪滑更多（350 %）車尾也只多 1 度，出彎沒有更快。
  推歪 120 次：失控 0，擦牆 2。`CAR=r32` 放在 `drift.py` 前面就是練 GT-R
- 整條路（`CAR=r32 whole.py power ...`，第六個按鈕）：遊戲裡 259.56 秒，抓地 251.80 秒，不碰護欄。後面有直線的彎慢 0.05～0.2 秒，髮夾緊接髮夾的地方每個慢 0.4～0.6 秒
  出彎還彎很久的地方（2866 m）要晚 22 m 才踩，太早踩反而要收兩次。接不起來的時候：起點一點一點搬到車真正到達的樣子，而且要多練到接點後 10 m
- `notes.py` 找不好的段落可以單獨重找：最後加 `FROM TO`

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

Into the game (about ten minutes for a road, on four cores):
1. `notes.py irohazaka_dh .85 1.1 .4`: the fastest lap of the whole road, front tires at 85 % of their best slide at most, rear at 110 % -> `data/notes/`
2. `../export_notes.py fight_school/data/notes/irohazaka_dh_0.85_1.1.pkl` (from `tools/`): works out how hands and feet answer small errors
   (`../follow.py`), drives it from the grid once and writes `resources/notes/*.tres`. Then `tests/real_car_test.tscn`

   Use CLEAR .4: with .2 he touches the barrier in the fast S at 1250 m. AE86 down Irohazaka: notes 256.8 s, driven 256.6 s, no barrier.
   Knocked 30 cm aside or 3.6 km/h too fast or slow in 164 places: lost it once (at 308 m, too fast), touched the barrier three times

**Gears** (the owner saw it on the phone, no test had): a lap searched in too low a gear creeps up to the end of the revs and never past it, so
it never asks for the next gear. `misfits()` looks for that and searches again; never take a lap back quietly that did not come out. And one hand on
the lever: the driver shifts, the gearbox of `test_car.py` is off here. Before, both pulled at it, five times a second.
**One rear wheel spins alone**: always the inner one. Under power the differential makes both rear wheels turn alike, but the inner one has less
road to go (0.84 m/s less in a hairpin), so it must slide; it also carries only a third of what the outer one does. The lock (0 to 100 %) changes
little while the foot lifts for a spinning wheel; how early the foot goes down changes it most. Rear at 130 %: 17 % of the time, at 110 %: 5 %,
for 0 to .4 s a piece. At 130 % he also lost the tail in the fast S, flat out at 90 km/h

What did not work: following the fastest lap at 100 % (spins in the hairpin after the first fast bends, also when the lap only reckons with 97 or 93 %
of the grip: then the car hangs out less than the notes say and is never where they want it); following what `drive.py` really drove: its hands
throw the wheel to full lock and back at 120 km/h (they still do with `04bff9a` of `claude/loving-pascal-gvsd3b`, which was meant to cure that).
The price: this is a grip lap. The tail hangs out 6 degrees at most in the notes, 7 as driven. Nobody has seen a drift of the new car in the game yet.

Metre m of the older programs (`lap_new.py`, `really.py`, `compare.py`) is metre 700 + m of Irohazaka downhill: six hairpins, right and left in turn, so **the outside of one hairpin is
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

## One hairpin in a drift (`drift.py`, step 1 of 4: the owner chose `hairpin_730` to go on with)
Irohazaka down, the right hairpin at 730 m, from 660 to 810 m, driven by the driver of the game with other notes:

| | time | tail in the bend | nudged 128 times |
|---|---|---|---|
| grip (the notes of link 3) | 8.54 s | 0 to 2 degrees | lost 0, barrier 1 |
| `hairpin_730`: outer rear at least 150 % | 8.77 s | 3 to 7 degrees | lost 0, barrier 7 |
| `hairpin_730_wide`: at least 200 % | 8.98 s | 5 to 8 degrees | lost 0, barrier 9 (its way out is not worked out to the end) |

- Slower than grip here, on this car, with these tires. The further out, the slower
- Trying blindly (CMA-ES on hands and feet) finds drifts nobody can hold: one hit the barrier when the same drive was worked out in finer steps.
  Asking the car at every tick what a little more would change (iLQR) is quicker and says how to hold it. It does need a drift to begin with
- The front tires past their best (147 %) hold a drift too, but then more wheel turns the car less and it cannot be saved. Front at most 88 %, rear past
  100 %: only then could it be nudged. At 97 % it was still lost now and then
- The answers of `follow.py` (a car set down on the road, 2 m at a time) are wrong for a sliding car; `drift.answers()` takes them from the drift
- Notes every 2 m are coarser than the drift. `practise()` writes what hands and foot add every time into the notes
- `showreel.tscn -- --drive --notes=irohazaka_dh_ae86_drift` films it; the button in the game still drives the grip notes
- Left: the brake drift, the flick and the hand brake (step 2), linked hairpins (3), the whole road (4)

## Three ways into the same hairpin (step 2 of 4; waiting for the owner to look)
Same bend, rear at least 150 %, front at most 88 %, and no gas until the car is in the drift (step 1 still kicked it loose with the throttle).
All of them driven in the game by the driver of the game, no barrier, notes `irohazaka_dh_ae86_drift_<hand|brake|flick>.tres`:

| | 660 to 810 m | the whole road | tail: before the bend, in it | nudged 128 times |
|---|---|---|---|---|
| grip | 8.54 s | 256.57 s | | lost 0 |
| step 1, loose with the gas | 8.77 s | 256.83 s | 0, 4 to 7 | lost 0, barrier 7 |
| `way_in_hand`: hand brake 40 % from 704 to 708 m | 8.60 s | 256.63 s | 0, 5 to 8 | lost 0, barrier 14 |
| `way_in_brake`: only the foot brake | 8.79 s (first 9.15) | 256.88 s (257.21) | 2 to the other side, 5 to 7 | lost 0, barrier 10 |
| `way_in_flick`: tail to the other side first | 8.70 s (first 9.27) | 256.78 s (257.31) | 6 to the other side, 7 to 8 | lost 6, barrier 11 |

- With only the brake the car was not told to swing the other way first, but it did: that is how the tail comes out most easily. A small flick by itself
- The first brake and flick were half a second slower, and it was written here that the line was not the reason. Wrong: the owner saw that they had more in
  them. They began at 660 m, on the outside already, where there is no room left to swing; and the search had stopped at the best nearby.
  From 620 m on the car goes to the inside first, then swings across the road into the bend
- `better_way.py` shakes a drift and lets it settle again. Four starts of the flick and brake each ended within 0.02 s of their kind. Where the
  drift has to begin (706 to 718 m), where gas is allowed again, how far past 100 % the rear is: none of these is what holds them back. A bigger swing or one
  further up the road is slower. Still no proof that nothing quicker exists
- The hand brake got the same treatment and gained nothing (256.63 s): the notes are the first ones
- `way_in.py` gets from one way in to another in small steps; each start needs hands that hold on (`drift.firm()`), or the car is lost at once

## Fast in and far out (the owner asked: did you tell them all how fast to go in?; waiting for the owner to look)
Not told, but led there: all began at 130 km/h at 620 m, the search was often pulled towards the hand brake way, and a term against the tail going to and fro
(weight .8, now .1) made every slide over 9 degrees dear. From there no search got to anything else. `rally.py search` does: a driver with a few habits
(brake late, turn, hand brake, hands hold the front slip, foot holds the tail), some ten thousand tries, then `drift.py`. In the game:

| | 660 to 810 m | in (620 to 716) | bend (to 745) | out (to 790) | at 700 m | tail | nudged 128 times |
|---|---|---|---|---|---|---|---|
| grip | 8.54 s | 4.15 | 2.09 | 2.65 | 56 km/h | | lost 0 |
| `way_in_hand` | 8.60 s | 4.23 | 2.13 | 2.58 | 55 | 8 | lost 0, barrier 14 |
| `way_in_fast` | 8.62 s | 4.17 | 2.18 | 2.62 | 55 | 17, gone by 725 m | lost 9, barrier 22 |
| `way_in_steady` | 8.66 s | | | | | 13, gone by 725 m | lost 0, barrier 6 |
| `way_in_big` | 9.08 s | **4.05** | 2.66 | 2.72 | 59 | 29, until 730 m | lost 21, barrier 21 |

- Coming in sideways and fast is quicker than grip as far as the middle of the bend: all four tires brake, where a car that points forward has its front tires full and
  the rear ones idle (680 to 700 m: only .62 to .75 g of the .85 to .9 there are). Staying sideways costs far more than that brought: 31 km/h instead of 37
- So: out early, back early (`rally.py catch`: in like one, round like another): from 9.48 to 9.00 s (620 to 790 m; grip 8.94). It gives up the higher speed again
- 42 degrees at the way in can be worked out, but the driver of the game spins: not kept
- Three starts of four ended within .01 s of each other. That is a sign, not a proof

## Two hairpins, one after the other (step 3 of 4, `link.py`; waiting for the owner to look)
The owner chose `way_in_fast` (out early, back early) to build on. Irohazaka: right-hander at 4226 m, 34 m, left-hander at 4306 m, and the grip lap brakes for the next
one at 4366 m. In the game, notes `irohazaka_dh_ae86_link*.tres`:

| | 4150 to 4360 m | first bend (from 4236) | between (from 4264) | second (from 4316) | the whole road | tail | nudged 160 times |
|---|---|---|---|---|---|---|---|
| grip | 13.25 s | 2.20 | 3.53 | 3.08 | 256.57 s | | |
| `link_4226` | 13.43 s | 2.29 | 3.60 | 3.03 | 256.79 s | 10, then 10 | lost 0, barrier 6 |
| `link_4226_wide` | 13.89 s | 2.48 | 3.89 | 3.08 | 257.23 s | 15, then 22 | lost 4, barrier 4 |

- The swing out of the first bend is NOT the way into the second here: the tail comes back to 0 for some 15 m, gas, brake, hand brake, out again. 34 m are
  enough for that and nobody told them to do otherwise. For a swing straight across look at 4004 / 4050 m, where only 6 m lie between
- What made it quick: the known bend copied into both (`copy`), good halves joined (`join`), then shaken (`on`). Blind shaking alone was stuck at 13.8 s
- A pull towards a line could cost more than losing the car (100), so spinning was the cheaper way out and many tries were thrown away. Now 1e5
- The end has to be where the next bend begins, at its place and heading: with a straight behind it they left 15 km/h too fast and lost .6 s in the next hairpin
- Three starts ended at 13.33 to 13.39 s (computed)

## A four-wheel drift (`four.py`, `who_steers.py`; the owner's idea, waiting for the owner to look)
The nose pushes wide, the tail comes round, both cancel, and the foot steers. The drifts above never could: their front tires were kept at 88 % for the hands.
Tried where it should fit, a wide and fast bend: Irohazaka, the left-hander at 4148 m, radius 35 m, about 77 km/h. Notes `irohazaka_dh_ae86_four*.tres`:

| | time to 4192 m | front | rear | tail | wheel | nudged 88 times |
|---|---|---|---|---|---|---|
| grip (front at most 88 %) | 3.687 s | 90 % | 50 to 100 % | 2 to 5 | 1 to 4 degrees in | lost 0 |
| nothing asked for | 3.689 s | 110 % | up to 110 % | 6 | 1 to 5 in | lost 0 |
| `four_4148` (both at least 100 %) | 3.699 s | 105 to 110 % | 110 to 120 % | 7 | 1 to 3 in | lost 3 |
| `four_4148_deep` (102 and 105 %) | 3.686 s | 110 % | 150 % | 9 | straight on, within 1 | lost 26 |

- As fast as grip, not faster: .01 s either way is nothing. In the game all three take 5.35 s from 4100 to 4210 m, the whole road 256.57, 256.64 and 256.58 s
- The foot does steer (`who_steers.py`, nobody corrects): 2 degrees more wheel for .4 s moves the path by .1 degrees at most, a fifth more gas swings the
  nose in by 6 to 8 degrees a second while the path runs wide by .5 to 1.1 degrees after 1 s. Less gas: the nose goes out, the path hardly tightens
- With nothing asked for, front and rear both go to about 100 to 110 % in the second half of the bend by themselves
- The deep one is lost when nudged before or early in the bend: nothing is left to save it with. Same time, so there is no reason to go that deep

### In a hairpin too, and there it is the fastest slide so far
It was first said here that a hairpin does not suit it, reckoned and not tried. The owner said it should work everywhere: tried, and that was wrong.
The hairpin at 712 m, everything trained again for about as long, in the game from the grid, notes `_grip_hairpin`, `_drift_fast`, `_four_hairpin`:

| | 660 to 810 m | the whole road | tail | nudged 128 times |
|---|---|---|---|---|
| grip, the notes of the test drive | 8.54 s | 256.57 s | 2 | |
| grip, trained again (`grip_712`) | 8.48 s | 256.50 s | 2 | lost 1 |
| `way_in_fast`, the best slide before | 8.62 s | 256.70 s | 16 | lost 9 |
| `four_712` | **8.45 s** | 256.48 s | 6 | lost 1 |

- .03 s on grip is little, about what another round of training moves. Computed 8.19 against 8.23 s, and 8.21 s for a grip lap whose front may push past 100 %
- What it does: a short hand brake (696 to 708 m) sets the tail out 6 degrees, all four past 100 % up to the middle of the bend, wheel 3 to 7 degrees in
  (grip: 13), then the front recovers and the rear alone drives out. Front past 100 % all through the bend: 8.30 s computed, and the notes could not hold it
- The foot steers less purely here: a fifth more gas turns the nose in by 5 to 14 degrees a second from the first third on, but letting the wheel go still opens the path
- **Not in a bend that needs no more grip than there is.** The left-hander at 4668 m (radius 40 m) is taken with the foot nearly flat and the front at 50 %:
  the engine is the limit. Grip 6.02 s, four wheels sliding 6.24 s
- Why it cannot win much: the tire holds 99.6 % of its best at 88 %, 99.9 % at 105 % and 99.3 % at 120 %. Grip driving is at the top already
- Two traps. The notes have a row every 2 m, a hand brake let go in between is let go elsewhere on the phone: `lever.py`. And the brakes need a reserve
  (`braking`, front at most 88 % until the bend): without it .4 km/h too much grew to 4 km/h and the slide never began, though it was fine
  from 50 m before the bend. Notes are now practised from the grid, and a time only counts driven from the grid

## Step 4: three ways to drive the whole road (`whole.py`), to choose from on the phone
The owner: "three ways to the phone first". The same car, the same Irohazaka, 28 hairpins; the bends between them are driven with grip in all three.

| in the game, from the grid | time | tail in the hairpins | hairpins that slide |
|---|---|---|---|
| grip | 256.57 s | 2 | |
| `way_fast`, out early and back early | 261.63 s | 7 to 19, 12 on average | 27 of 28 |
| `way_four`, all four wheels | 256.98 s | 4 to 8 | 27 of 28 |

- Nobody touches the barrier. 3110 m stays grip in both: the slide there could not be held by the notes, or cost .3 s and moved with the last digit
- Each hairpin is trained by itself (`train`), from one that already goes well: the way in at its distance from the beginning of the bend, the way out at its
  distance from the end, mirrored for left-handers, a little at a time. The four-wheel drift could be carried from 712 m nearly everywhere at once.
  The early one could not; it worked **from the four-wheel drift of the same bend** (`METRE:4`), the tail further out and the hand brake harder in small steps
- `join` puts them into one drive. A bend that does not fit how the car really arrives is trained for some seconds from there, then the notes are practised
- `tender()`: the notes reckoned with an error in the fifth digit. If that alone makes another drive of it, the phone will drive something else than Python
- `one_shift()`: up and down again within a second before a bend; the gear is held, or taken sooner
- Slowest against grip was 4008 and 4052 m, two hairpins 12 m apart (+.6 s for `way_fast`, +.35 for `way_four`): see the swing below. Then 912 m

### One swing through two hairpins (`swing.py`)
Before: the tail came back half, went out again, changed sides, and the hand brake was pulled a second time. Now it stays out until the first is over and
sweeps across in one go, thrown by the weight of the car: no hand brake for the second.

| seconds to grip, driven in one go from the grid | before | now | tail |
|---|---|---|---|
| `way_fast` 4008 + 4052 m | +.60 | +.25 | 10, then 12 the other way |
| `way_fast` 3692 + 3742 m | +.34 | +.02 | 10, 7 |
| `way_fast` 3408 + 3464 m | +.33 | +.18 | 8, 5 |
| `way_four` 4008 + 4052 m | +.34 | +.21 | 6, 6 |

The whole road in the game: `way_fast` 260.88 s (was 261.63), `way_four` 256.79 s (was 256.98), grip 256.57 s.
- **The swing itself won nothing** (`swing`): most was lost before the first bend, by braking early, and going on from the old drive (`later`) stayed near it.
  What won was where it began: `fresh` starts **from the grip drive**, keeps its line and its late brakes, and only lets the tail out, a little at a time.
  Carried over from another bend (`whole.py train`) comes the line of the other bend too. The single hairpins of `way_fast` are still made that way
- `way_four` in the other two pairs was as fast as grip already and stays as it was
- The tail can be asked for further out (16 degrees), it comes back to 8 to 12 when nothing pulls at it any more

### The single hairpins again, and a fourth way (`swing.py one`, `early`)
All of them begun from the grip drive. What comes out of that is **another way to drive**, not a better early drift: 8 to 12 degrees all through the bend
instead of 15 to 19 on the way in. It is kept as a way of its own, `way_hold` ("一路甩"). The early drift the owner chose was then trained from it (`early`):
further out on the way in, back soon, with a rule for the least angle on the way in (`drift.py`, `want[13]` below 0). Without that rule the search gives the
angle away for a few hundredths of a second (tried: 7 degrees were left). From grip straight to 15 degrees it stopped at a third of the way.

| the whole road in the game | before | now | tail in the hairpins | hairpins that slide |
|---|---|---|---|---|
| grip | 256.57 s | 256.57 s | 2 | |
| `way_four` | 256.79 s | 256.79 s | 4 to 8 | 27 of 28 |
| `way_hold` | | 258.17 s | 6 to 13 | 28 of 28 |
| `way_fast` | 260.88 s | 259.62 s | 14 to 17; 5 to 12 in the pairs, at 3110 and at 4230 m | 28 of 28 |

- Joining: when a bend in the middle is changed, put those after it back to grip first (`patch METRE... -METRE...`) and join them again in order.
  A bend that leaves the car a little wrong is paid for in the next three (4230 m: .4 to .6 s each)
- 4230 m in `way_fast` is the one of `way_hold` (7 degrees): the early one was not steady there

## 第一場比賽（第 6 步，使用者還沒看過）

藤原對中里，伊呂波坂下山，三種賽制都是新物理。25 場（每場都從倒數跑到結算）：藤原贏 14、中里贏 11。
兩台一起算，電腦上中位數約 0.3 到 0.45 毫秒，最慢一下 3 到 8 毫秒（四場同時跑的時候）；手機還沒量，比賽畫面右上角會顯示。
慢動作會改變每一步的長度，所以同一個種子在有慢動作和沒有慢動作時不是同一場。
還沒解決（留給第 9 步）：有些場一台直接跑掉，沒有攻防。

## 看路開車（2026-12-29，試驗；使用者嫌背一條路太久）

`tools/fight_school/by_eye.py ROAD CAR LAPS`：不背手腳。先用十幾秒找最快的線（考慮車的馬力和抓地力），車手只看線和前面的彎開，再練幾圈，每個彎自己加減速度。
目前只有抓地跑法，一台車，新胎，只在 Python。電腦同時跑四個工作時量的：

| 路 | 車 | 第一圈（算線＋開約 23 秒） | 練過最好 | 背路 |
|---|---|---|---|---|
| 伊呂波坂下山 | AE86 | 264.2 | 262.8 | 256.8 |
| 伊呂波坂下山 | GT-R | 259.8（碰護欄 3 次） | 259.0 | 251.4 |
| 秋名下坡 | AE86 | 311.1 | 305.3 | 沒做過 |
| 秋名下坡 | GT-R | 297.6 | 294.7 | 沒做過 |
| 妙義下坡 | AE86 | 159.7 | 157.8 | 沒做過 |

- 毛病：練過頭會在 931 和 4029 m 的髮夾丟車，而且學不會退回來。還沒查原因
- 路面抓地力 `ROAD_GRIP=.8`（只改數值，算法不變；預設 1.0）：AE86 285.5 秒、GT-R 約 282 秒（都有碰護欄）。差距跟 1.0 時一樣約 3 到 4 秒：**光把抓地力調低，幫不到藤原**
- 還沒試：用這個方法甩尾、磨耗、兩台車

### 四輪甩尾的理論最速，和實開（2026-12-29，使用者還沒看過）
使用者問：這真的是最速嗎，數學算得出來嗎？算得出來（`limit.py`，最佳控制，同一台車同一種輪胎，不用手煞車）。伊呂波坂下坡，到終點線：

| | 秒 |
|---|---|
| 理論最速，32 個彎全部四輪甩尾（範例） | 251.3 |
| 理論最速，抓地 | 約 251.7 |
| 實開：從起跑線、完整物理、照筆記，沒碰護欄 | 254.74 |
| 原本的抓地筆記，實開 | 256.57 |
| 看路開的四輪甩尾 | 264.9 |

- 兩種跑法實際上打平，甩尾領先 .4 秒（.2 %）。只算兩個髮夾時抓地還快 .06 秒，所以不能說「甩尾一定比較快」，只能說「不會比較慢」。
- 數學給的都是附近最好的一圈，不是「世上沒有更快」的證明。
- 算出來的樣子跟使用者講的一樣，沒有人規定：循跡剎車起甩，後輪滑移角順順升到 8～13 度再回來，車身約 8 度，前輪用到九成，方向盤幾乎打直，彎中開始給油。
- 真正的極限開不了：前輪已經用過頭，手沒有東西可以修正，1200 公尺就失控。`real` 規定前輪最多剛好用滿，慢 1.2 秒，就守得住。
- 做法：`limit.py irohazaka_dh four`，`TAKES="1.0 2.2 .15" limit.py irohazaka_dh real`，`TAKES=".93 1.9 .20" limit.py irohazaka_dh real 230 760 1000 1560 3150 3960`，`export_limit.py irohazaka_dh`。
  接縫一定要在直線上；3280 到 3900 再收緊反而更差。
- `settle.py`：每 2 公尺一格的算法跟完整物理有一點固定的差，開一次就知道差在哪，下一次先算進手腳。一段一段練，變好的留，變壞的退回：256.8 → 254.7 秒，護欄 45 個 tick → 0。
- 實開 32 個彎裡 28 個由循跡剎車起甩（油門放掉）；448 和 4652 公尺踩著油門過，3044 帶一點油門，4040 接著上一個彎。新輪胎、沒有失手、一台車。
- 有多穩：路面抓地多 1 % 是 253.4 秒，少 1 % 256.3，少 2 % 258.0，都沒碰護欄；少 3 % 在 571 公尺失控。
- 看路開後來又練到 21 個彎會滑（`data/skill/irohazaka_dh_ae86_four.pkl`，264.26 秒），但在遊戲裡擦到護欄，沒有放進去；遊戲裡還是 18 個彎的那版。

### 四輪漂移，第二版：抓地的路線加上滑移角（2026-12-29，使用者還沒看過結果）

使用者看了第一版：「四輪漂移的路線會跟抓地幾乎一樣，但是有滑移角，最大化橫向抓地力，你的範例完全無關」；又說「循跡剎車是最速理論的基礎，起甩也靠它」。

- **循跡剎車**：轉向用掉多少前輪，剩下的拿來煞車，重心留在前面，車尾自己出來。出來後煞車跟著角度放掉，否則前輪沒空帶車頭，車尾縮回去
- **看後輪的滑移角，不看車身角度**：髮夾彎裡車身中心的角度天生差 5 到 6 度，照它控制，車尾會被拉回去
- **右腳要夠敏感**（`foot` 至少 2）：太弱等於沒用油門控制角度，彎的後三分之一會縮回去
- 評分直接量整個彎後輪有沒有滿載（`short`），分段打分會被練習鑽空隙。從練成的彎開始練別的彎（`HAIRPIN`、`FAST`）
- 結果：32 個彎裡 18 個用甩的，從起點一次開完 14 個六項全過。Python 264.89 秒，遊戲 264.91 秒，不碰護欄；看路抓地 263.0 秒，背筆記抓地 256.6 秒
- 腳早 0.7 公尺只剩 5 個合格，晚 0.7 公尺 9 個（碰一次護欄），都開得完。弱點：3400 到 4310 公尺的連續髮夾；3044 公尺單獨練合格，接起來會丟車，先用抓地
- `real_car_test` 對看路開的車改量「紅線一次最久停多久」（3 秒內），左右差放寬到 0.5 公尺：每段直路都把二檔拉滿，加總沒有意義

### 四輪漂移，照使用者的六個條件（2026-12-29，第一版：方向錯了，角度太大）

靠重心起甩（不用手煞車）；快到用滿前輪；前輪用滿時油門控制角度；角度當煞車；前輪抓回來換雙手；水沿著杯緣轉不灑出來。

- `weight.py METRE`：這台 AE86 光靠重心就甩得出去：往外晃約 0.4 秒，彎前約 20 公尺轉進去，煞車慢慢放。放著不管會轉到 50 度以上
- `four_eye.py`：一個彎一個彎練，`right()` 逐條檢查。`four_road.py`：整條路。32 個彎裡 22 個單獨練時六條全過（448 公尺是 100 km/h 的高速彎）
- 整條路一次開完只剩 15 個合格，279.7 秒，看路抓地 263.0 秒。遊戲裡到 3340 公尺丟車：接連的髮夾，前一個彎差一點，後一個就接不起來
- 慢在哪：彎中心比抓地快（約 40 對 34 km/h），輸在太早減速、後半角度太大（20 到 38 度）、出彎慢
- `four_road.py` 現在每次練都加入小誤差、角度超過 20 度扣分、時間算重一點；還沒跑過
