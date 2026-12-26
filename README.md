# 山道追走 (Touge Spectator) — Godot 4.8 Android App

*Initial D*-inspired **Touge Autonomous Racing Simulation & Spectator App** built with **Godot 4.8-stable** (pure strictly-typed GDScript 2.0, **Mobile Vulkan Renderer**, **Jolt Physics 3D**), targeting **Android ARM64 (`arm64-v8a`)** with **POCO X8 Pro Max** performance and thermal budgets in mind.

## Core Pillars & Features
- **Spectator-First Live Broadcast Loop**: Rivalry hub → VS cut-in → tale of the tape → live race → results, then **autoplay** rolls on to the next challenge by itself. Excitement-scored auto camera cuts (`自動導播`, `追尾視角`, `空拍視角`, `路邊彎道`, `輪胎特寫`) and dramatic slow-motion bursts (`SimClock`).
- **Custom 4-Wheel Raycast Simcade Physics (`TougeVehicle`)**:
  - Built on `RigidBody3D` + Jolt 3D at **120 Hz** with physics interpolation.
  - Distinct drivetrain behavior: **FR (`AE86`)**, **4WD (`BNR32`)**, **FF (`EG6`)**, **MR (`SW20`)**, plus the rotary FRs (`FC3S`, `FD3S`) the turbo 4WDs (`CE9A`, `CN9A`, `GC8`), a light roadster (`NA6CE`), turbo FRs (`S15`, `RPS13`, an `AE86` Levin turbo) and a second FF (`DC2`).
  - Tunable **Drift Assist Envelope**, tire thermal degradation, brake fade (with emissive glowing rotors), exaggerated anime body roll/pitch/squat, rear tire smoke GPU particles, and **Godot 4.8 native `Trail3D`** taillight ribbons.
- **Autonomous Driver AI & Persona Engine (`AIDriverBrain`)**:
  - Utility AI + `RacingLinePlanner` + `ManeuverEvaluator` driven by `DriverProfile` resources.
  - Situational maneuvers: **水溝蓋跑法 (Gutter Hook)**, **關燈偷襲 (Blind Attack)**, **晚煞車切內線 (Late-Braking Dive)**, and **路線封鎖 (Defensive Blocking)**. Going dark is real: the leader cannot cover a line it cannot see, and may flinch when the lights come back.
  - `RaceForm` decides how a night unfolds: per-match and per-sector form, a chaser that studies the leader before committing (`看穿了！開始進攻！`), and a leader that eases off until the showdown.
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
- `src/physics/` — `TougeVehicle`, `DrivetrainSolver`, `SimcadeTireModel`, `ProceduralCarMesh`
- `src/ai/` — `AIDriverBrain`, `RaceForm`, `RacingLinePlanner`, `DriftPlan`, `ManeuverEvaluator`
- `src/rules/` — `RaceRuleController`
- `src/camera/` — `BroadcastDirector`
- `src/ui/` — `GameFlowController`, `HubFeedScreen`, `VSCutInScreen`, `TaleOfTapeScreen`, `SpectatorHUD`, `PostRaceScreen`, `RivalryAlertModal`
- `tests/run_mvp_tests.gd` — Flow, layout, save and AI-rule checks
- `tests/handling_test.gd` — Road shape, racing lines, gutter, barriers, car differences, overtaking and pressure rules
- `tools/run_practice.sh` — Lets every driver find their own fastest line on every road (writes `resources/tracks/*_practiced.tres`)
- `tools/solo_lab.gd` / `.py` — One car alone: line, speed, slide angle and steering, bend by bend
- `tools/run_race_gate.sh` — Does every car drive cleanly? (spins, walls, busy hands)
- `tools/run_duel_lab.sh` — How the car behind drives: braking points, side by side, bumps
- `tools/draw_road.py` — Traces the passes from overhead maps into road data (`--plot` draws them)
- `tools/run_tuning.sh` / `tune_car.py` — Rebuilds a car for every road, part by part, by the clock
- `tools/four_wheel.py` / `merge_four_wheel.py` — The fastest lap with the whole car: line, angle, front wheels, pedals (part of `run_practice.sh`)
- `tools/drift_experiment.py` — From a big slide to the point where the nose pushes
- `tools/run_balance_gate.sh` — Is it worth watching? (win rates, time spent fighting, pressure, hairpins reached)

## Local Verification (Godot 4.8-stable)
```bash
godot --headless --path . --import
godot --headless --fixed-fps 120 --path . res://tests/mvp_test_runner.tscn
godot --headless --fixed-fps 120 --path . res://tests/handling_test.tscn
GODOT=godot tools/run_race_gate.sh 2
GODOT=godot tools/run_balance_gate.sh 1           # every road and rule
GODOT=godot tools/run_balance_gate.sh 1 myogi     # quick run while tuning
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

## Roadmap Next Steps
- **Phase 2**: Swap procedural car bodies for stylized `.glb` meshes via `VisualChassis`, expand drift/grip camera polish & slipstream VFX.
- **Phase 3**: Additional mountain passes (narrow technical pass, high-speed blind crest ridge).
- **Phase 4**: Dynamic RPM-pitched engine/turbo BOV audio, tire screech modulation, and intensity-layered night synth/eurobeat music.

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
