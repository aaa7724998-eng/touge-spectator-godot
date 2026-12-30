# 山道追走 (Touge Spectator) — Godot 4.8 Android App

*Initial D*-inspired **Touge Autonomous Racing Simulation & Spectator App** built with **Godot 4.8-stable** (pure strictly-typed GDScript 2.0, **Mobile Vulkan Renderer**, **Jolt Physics 3D**), targeting **Android ARM64 (`arm64-v8a`)** with **POCO X8 Pro Max** performance and thermal budgets in mind.

## Core Pillars & Features
- **Spectator-First Live Broadcast Loop**: Rivalry hub → VS cut-in → tale of the tape → live race → results, then **autoplay** rolls on to the next challenge by itself. Excitement-scored auto camera cuts (`自動導播`, `追尾視角`, `空拍視角`, `路邊彎道`, `輪胎特寫`) and dramatic slow-motion bursts (`SimClock`).
- **A car worked out from its tires (`RealCar`)**: four wheels with a contact patch each, springs, differential, turbo lag, tread and brakes that wear, at 960 steps a second. The same rubber for everybody and no hidden help:
  who wins is decided by the road. Fourteen cars after their factory data and road tests (sources in `tools/fight_school/SOURCES.md`): **FR** (`AE86`, `FC3S`, `FD3S`, `S15`, `RPS13`, `NA6CE`), **4WD** (`BNR32`, `CE9A`, `CN9A`, `GC8`), **FF** (`EG6`, `DC2`), **MR** (`SW20`).
- **Races made for the eye (`RoadDuel`, `RaceDriver`)**: both cars share one pace and fight over tenths of a second: feints, outside then inside, slipstream, lights off, long slides through the hairpins. What decides is how fast each really is on each stretch of road, home, nerves and a little luck; nothing is scripted.
- **Real physics in the test drives (`RealCar`, `EyeDriver`)**: tire, weight, turbo, differential, and every way of taking a road that was learned.
  Four of them take hairpins in a four-wheel drift begun by trail braking. **水溝蓋跑法 (Gutter Hook)**, **關燈偷襲 (Blind Attack)** and a last gamble before the finish.
- **Nine Mountain Passes**, seven in the spirit of the arcade game and two of our own, each with a character of its own (Akina, Shionari, Shomaru and the Tsubaki Line both ways, the others one way):
  - **秋名 Akina** — descent with five hairpins; **妙義 Myogi** — long straights and fast bends; **碓氷 Usui** — up and down through medium bends; **赤城 Akagi** — a climb all the way; **伊呂波坂 Irohazaka** — eleven hairpins downhill; **正丸峠 Shomaru** — narrow, bend after bend; **椿線 Tsubaki Line** — fast above, hairpins below; and two roads of our own: **潮鳴崖 Shionari Cliffs** — fast bends above the sea; **霜鳴峠 Shimonaki Pass** — over a snowy ridge.
  - Procedural `Path3D` → chunked `ArrayMesh` road, smooth guardrails, vertex-colored gutter zones, and batched `MultiMeshInstance3D` scenery.
  - Full **下坡賽 (Downhill)** and **上坡賽 (Uphill)** physics & spline reversal.
- **Multi-Format Race Rules (`RaceRuleController`)**:
  - **一次性追走** (Cat & Mouse Sudden Death)
  - **輪流領跑追走** (Alternating Lead-Chase; a tie goes to whoever followed closer as chaser)
  - **並排起跑比賽** (Side-by-Side Standing Start)
- **Emergent Rivalry World Loop (`WorldSim`)**: Rivalry Matrix, Home Turf ownership (taken only by beating the owner on a streak), win streaks, head-to-head records, and live `山道戰帖` challenge prompts. Saved to `user://world_state.json`. Tension feeds back into races as impatience and mistakes.
- **100% Traditional Chinese (`zh_TW`) Localization**:
  - `TranslationServer` powered by `localization/touge_strings.csv`.
  - Bundled subsetted **Noto Sans TC** (`Regular` & `Bold`, ~3.5 MB each, 5,912 glyphs, zero missing characters on Android).
- **Thermal & Mobile Performance Governance (`ThermalGovernor`)**:
  - Dynamic 3-tier visual scaler (`0.85` → `0.75` → `0.65` 3D scale, particle/shadow scaling) keeping continuous spectator sessions cool on Dimensity 9500s / Immortalis-G925.
  - Optional 60 / 90 / 120 FPS selector in `對戰設定`.

## Project Structure
- `localization/touge_strings.csv` — Master `zh_TW` & `en` localization table
- `assets/fonts/` — Subsetted Noto Sans TC fonts
- `resources/schemas/` — `DriverProfile`, `VehicleSpec`, `TrackSector`, `TougeTrackData`, `RaceRule`
- `resources/{drivers,vehicles,tracks,rules}/` — `.tres` data assets
- `shaders/` — Cel-shaded night car, brake disc glow, additive headlight cone, touge asphalt
- `src/autoload/` — `EventBus`, `SimClock`, `LocaleManager`, `ThermalGovernor`, `WorldSim`
- `src/track/` — `TougeTrackBuilder`, `TrackQueryService`
- `src/physics/` — `RealCar` (the physics), `TougeVehicle` (the car in the scene), `ProceduralCarMesh`
- `src/ai/` — `RoadDuel` (a race), `RaceDriver` (one of the two), `EyeDriver` / `NoteDriver` / `ReplayDriver` (test drives)
- `resources/skill/` — what everybody has practised on every road
- `src/rules/` — `RaceRuleController`
- `src/camera/` — `BroadcastDirector`
- `src/ui/` — `GameFlowController`, `HubFeedScreen`, `VSCutInScreen`, `TaleOfTapeScreen`, `SpectatorHUD`, `PostRaceScreen`, `RivalryAlertModal`
- `tests/` — flow and rules, roads and drivers, the car against its Python original
- `tools/fight_school/` — Where the physics was built and where drivers practise (start with its README)
- `tools/run_match_gate.sh` — How fast everybody is alone, then races: is it clean, is it close?
- `tools/draw_road.py` — Traces the passes from overhead maps into road data (`--plot` draws them)

## Local Verification (Godot 4.8-stable)
```bash
godot --headless --path . --import
godot --headless --fixed-fps 120 --path . res://tests/mvp_test_runner.tscn
godot --headless --fixed-fps 120 --path . res://tests/handling_test.tscn
godot --headless --fixed-fps 120 --path . res://tests/real_car_test.tscn
GODOT=godot tools/run_match_gate.sh all                  # every road, half an hour
GODOT=godot tools/run_match_gate.sh duels myogi_dh 8     # quick run while tuning
```

## GitHub Actions Android APK Pipeline
`.github/workflows/build-apk.yml` automatically builds an `arm64-v8a` **Debug APK** on every push/PR to `main` using pinned **Godot 4.8-stable** and cached export templates on `ubuntu-latest`, and publishes the APK directly to **GitHub Releases** (`latest-debug` rolling pre-release on `main` pushes/manual dispatch, and versioned releases on `v*` tags).

### Fixed debug signature
Android only updates an installed app when the new APK has the same signature. Store one debug keystore as the
repository secret `ANDROID_DEBUG_KEYSTORE_BASE64` (`base64 -w0 debug.keystore`; alias `androiddebugkey`,
password `android`). Without it every build gets a throwaway key, and the old app (with its save) must be
uninstalled first. Keep a private backup of the keystore and never commit it.

### Optional Signed Release APK
To enable signed Release APKs on version tags (`v*`) or manual `workflow_dispatch`, configure these GitHub Repository Secrets:
1. `ANDROID_RELEASE_KEYSTORE_BASE64` — `base64 -w0 release.keystore`
2. `ANDROID_KEY_ALIAS` — Keystore key alias
3. `ANDROID_KEYSTORE_PASSWORD` — Keystore / key password

## 音樂 (Music)

歌曲檔不在專案和 APK 裡，請放自己的 mp3 / ogg / wav 到手機的 `Music/touge` 資料夾，再按主頁的「加入音樂」。
檔名含有英文歌名就會自動配到山道；也可以直接用山道代號命名（`akina.mp3`、`menu 2.mp3`）。同一條山道有多首時隨機播。

| 場合 | 歌曲 |
|---|---|
| 主選單 | Live in Tokyo (Kelly Wright) |
| 結算 | The Race Is Over (Dave Rodgers) |
| 秋名 | Grand Prix (Mega NRG Man)、Over the Rainbow (Powerful T.)、Stop Your Self Control (Marko Polo) |
| 妙義 | Space Boy (Dave Rodgers)、Night of Fire (Niko)、Speedy Speed Boy (Marko Polo) |
| 碓氷 | Love Is in Danger (Priscilla)、Don't Stop the Music (Lou Grant)、Remember Me (Leslie Parrish) |
| 赤城 | Killing My Love (Leslie Parrish)、Running in the 90's (Max Coveri)、Save Me (Leslie Parrish) |
| 伊呂波坂 | Rock Me to the Top (Dusty)、Station to Station (Derreck Simons)、Crazy for Love (Dusty) |
| 正丸峠 | Get Me Power (Mega NRG Man)、Black Out (Overload) |
| 椿線 | The Top (Ken Blast)、Euronight (Eurogroove)、Mad Desire (Stephy Martini) |
| 潮鳴崖 | Heartbeat (Nathalie)、Express Love (Mega NRG Man) |
| 霜鳴峠 | Prayer (Ducky Chix)、Power Two (Hotblade) |
