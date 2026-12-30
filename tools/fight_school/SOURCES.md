# 考證：每個填進去的數字，根據在哪裡
## 進度
一環一環來，使用者認證了才算過。
- **輪胎：使用者已認證（2026-12-27）。** `tools/tire.py`，含胎寬、尺寸、胎溫。算法不要改，數值可以調（2026-12-29）
- **AE86：使用者已認證（2026-12-27）。** `tools/car.py`，考題 `car_check.py`。改之前先問
- **四輪漂移（範例和實開）：使用者已認證（2026-12-29）**
- 其他 13 台車（`cars.py`、`gtr.py`）、磨耗、壓力、攻防：做完，沒有逐項認證

  - 實際跑法的標準是文太（使用者 2026-12-27）：可以完美碰牆但不撞；外內外用滿；必要時油門煞車一起踩；整條山路每個細節都背起來（坑、彎），只有路面突然變化要臨機應變；超級髮夾彎會用一檔；特殊情況會踢離合器
  - 做法：背起來的是路和平常怎麼跑（`memory`），每一刻要怎麼走仍從車子現在的位置重新決定
  - 已量：1010 m 六個髮夾彎，從零開始找到 53.18 秒（不用舊跑法）；一格 1 m 是 53.19 秒；拿掉「動作要順」和「不准油門煞車一起踩」的扣分是 53.18 秒，沒有差別，已刪掉
  - 出意外時（使用者 2026-12-27）：他感覺得到質心和車子實際往哪裡跑（不是車頭方向）；重點是讓車走成當下最好的行車線，速度不是重點，到下個彎就接回原本的路線，只有輪胎狀態不一樣。**不是乖乖煞車再重開**
  - 做法：先看走不走得通（不撞牆），再比快；接回的目標用「實際行進方向」，不用車頭方向；時間照算，所以不會停下來
  - 平常照路書開（使用者 2026-12-27）：拉力車手也有領航員和路書，沒有人在馬上想怎麼開。線、方向、車速都先背好，只修正小偏差；只有意外才臨場想，再接回路書。路書要在實車上練出來（跑完一趟就修）
  - 還沒做：踢離合器（示範和實際車手都不會）；一檔要照新的起點重量；路上的坑（路的資料裡沒有）；這條路最緊的髮夾彎中線半徑約 12.5 m，真的伊呂波坂更緊

舊輪胎、舊跑法和舊車手的程式已經清掉（2026-12-27，最後在 commit `202e4c7`）。標記：對得上／對不上／只有參考／沒有根據。
「讀原文」＝打開文件看過；「搜尋摘要」＝只看到搜尋結果的摘錄，沒有打開原頁。

## 車
`tools/car.py` 的數字（`car.put_on(model)`、`car.engine()`）。
考試：裝原廠引擎，跟 Autocar 1984-04-21 實測比（0-97 km/h 8.6 秒、402 m 16.4 秒、過線 134 km/h、最高 190 km/h；[Honest John](https://classics.honestjohn.co.uk/reviews/toyota/corolla-ae86/buying/)、[AEU86 論壇](https://www.aeu86.org/forum/Thread-0-60?page=4)，轉述）。
我們：一個人 8.1／16.3 秒，兩個人 8.7／16.7 秒，過線 141／138，最高 202。起步到中速對得上；**高速偏快約 5 %**，沒有為了考題調數字。彎中抓地、煞車距離、側傾沒找到當年的實測。

| 項目 | 我填的 | 資料 | 判定 |
|---|---|---|---|
| 軸距 | 2.400 m | 2.400 m [Wikipedia AE86](https://en.wikipedia.org/wiki/Toyota_AE86)（搜尋摘要） | 對得上 |
| 輪距 | 1.355 / 1.350 m | [Carfolio](https://www.carfolio.com/toyota-sprinter-trueno-coupe-gt-apex-262493)（搜尋摘要） | 對得上 |
| 車重 | 950 kg ＋ 車手 60 kg | 空車 950 kg [AEU86](https://www.aeu86.org/technical/ae86-specifications/)（讀原文）；車手是估的 | 對得上 |
| 前後配重 | 前 53 % | 53:47 [AEU86](https://www.aeu86.org/technical/ae86-specifications/)（搜尋摘要） | 對得上 |
| 重心高 | 0.50 m | 1976 Corolla 後驅雙門 1066 kg：0.514 m [NHTSA 量測，SAE 1999-01-1336](https://eng.auburn.edu/~dmbevly/mech4420/vehicle_params.pdf)（讀原文） | 對得上 |
| 轉動慣量（甩尾、鐘擺） | 1.60 × 車重 | 1976 Corolla 後驅 1706 kg·m² [NHTSA](https://eng.auburn.edu/~dmbevly/mech4420/vehicle_params.pdf)（讀原文，倍數是我除的） | 拿最像的車代替，不是 AE86 本人 |
| 前後點頭、左右側傾的慣量 | 1.52、0.28 × 車重 | 同一台 Corolla（讀原文） | 同上 |
| 齒輪 | 3.587 2.022 1.384 1.000 0.861 | [T50](https://en.wikipedia.org/wiki/Toyota_T_transmission)（搜尋摘要） | 對得上 |
| 終傳比 | 4.30 | 原廠 4.30 [AEU86](https://www.aeu86.org/technical/ae86-specifications/)（讀原文）。拓海的查不到 | 原廠值 |
| 引擎（文太改的第一顆） | 167 Nm／5000 轉，約 150 匹／7000 轉，7700 斷油 | 真的改裝 4A-GE 上車、後輪實測曲線 134.8 匹、150.4 Nm [馬力圖](https://www.aeu86.org/forum/Thread-Tuned-4AGE-results)（讀原圖，2200～7600 轉）；除以傳動 0.90 約 150 匹。官方網站：作品裡寫過「150馬力くらい」[頭文字D公式](https://initiald.bestcarweb.jp/initiald/3927)（讀原文） | 對得上。7000 轉的凹洞是那台車油氣太稀，拿掉了；傳動 0.90 是估的 |
| 原廠引擎（只用來考試） | 145 Nm、91 kW | [AEU86](https://www.aeu86.org/technical/ae86-specifications/)；曲線用上面那張縮小 | 最大值對得上，形狀是借的 |
| 彈簧 | 1.8 / 2.2 kg/mm | 1.8 / 2.2 kg/mm，另有 2.0 / 1.8 的說法 [club4ag](https://club4ag.com/forums/viewtopic.php?t=18373)（搜尋摘要，論壇） | 只有參考 |
| 煞車前後比 | 70 / 30 | 活塞 50.8、34.9 mm，算出來 68/32 [AE86DC](https://www.ae86drivingclub.com.au/forums/showthread.php/61837-JDM-AE86-Brake-spec)（搜尋摘要）；另有人說 70/30 [AEU86 論壇](https://www.aeu86.org/forum/Thread-Brake-Bias-Questions) | 對得上 |
| 煞車踩到底多大 | 夠把四輪鎖死 | 沒有根據，照沒有 ABS 的車該有的樣子 | 估的 |
| 差速器 | 鎖 72 % | 市售 35～100 % 可調 [KAAZ](https://www.driftshop.com/kaaz-lsd-toyota-corolla-ae86-2-way.html)（搜尋摘要） | 只有參考 |
| 風阻 | 0.42 × 速度平方 | Cd 0.35 [Banpei](https://www.banpei.net/2023/10/03/ae86-trivia-levin-trueno-ae86-drag-coefficients)、面積約 1.95 m²（估）→ 0.41 | 對得上 |
| 滾動阻力 | 0.015 | 0.0136 起 [Wong 第 1 章](https://isy.gitlab-pages.liu.se/fs/en/courses/TSFS02/Lectures/WongChapter1.pdf)（讀原文） | 對得上 |
| 方向盤比 | 16 : 1 | 16.5 : 1 [projectjdm](https://projectjdm.org/blog/toyota-ae86-corolla-trueno-specs)（搜尋摘要） | 對得上 |
| 換檔 | 0.20 秒 | 職業車手 0.2～0.3 秒 [worldofspeed](https://worldofspeed.org/explained/automatic-vs-manual-which-is-faster/)（搜尋摘要，沒附量測） | 只有參考 |
| 離合器能傳多少力 | 230 Nm | Exedy 強化片 230 Nm，一般片 200 [Driftworks](https://www.driftworks.com/eu/exedy-clutch-for-toyota-corolla-ae86-4a-geu-stage-2-sports-tk01t201.html)（搜尋摘要） | 對得上 |
| 避震阻尼 | 臨界的 0.35 | 一般車平均約 0.3，抓地最好約 0.45（Milliken）[eng-tips](https://www.eng-tips.com/viewthread.cfm?qid=471668)（搜尋摘要） | 範圍內，AE86 本人查不到 |
| 側傾中心 | 前 0.08、後 0.28 m | 一般車前 0～0.13、後 0.08～0.25 [Verkline](https://verkline.com/blogs/guides/what-is-roll-centre-lowered-car)；整根後軸的車更高（搜尋摘要） | 估的，範圍合理 |
| 防傾桿硬度、前後分配 | 14000 Nm/rad、前 54 % | 只查到粗細：前 22、後 16 mm [Whiteline](https://whiteline.com.au/front-and-rear-sway-bar-vehicle-kit-to-suit-toyota-corolla-ae86-9986-btk001.html)（搜尋摘要） | 估的 |
| 引擎飛輪和輪子要多少力才轉得動 | | 查不到 | 沒有根據 |

## 車：中里的 GT-R（BNR32）
`tools/gtr.py`，考題 `gtr_check.py`。**使用者還沒認證。** 跟 AE86 共用輪胎和整台車的算法；多出來的（中央離合器、渦輪）在 `test_car.py`，沒有這些的車一個位數都不會變。
考試：原廠引擎跟當年實測比。0-60 2.2 秒、0-100 5.4 秒、0-160 13.8 秒、400 m 13.7 秒 160 km/h [Wheels 1991](https://whichcar.com.au/features/gt-r-retrospective-the-g-force---nissan-skyline-gt-r)；0-100 4.8 秒、400 m 13.1 秒 [Wheels 1990](https://www.whichcar.com.au/?p=565474)（都是搜尋摘要；哪台車哪一年沒有寫清楚）；最高約 250。
我們（一個人／兩個人）：0-60 2.8／3.0、0-100 5.7／6.0、0-160 13.1／13.8、402 m 14.0 秒 166／14.3 秒 163。**起步慢半秒，後面偏快**，沒有為了考題調數字。中里的：0-100 5.0 秒、402 m 13.2 秒。
另一題是 [CAR 1990](https://carmagazine.co.uk/car-reviews/magazine-reviews/the-worlds-most-advanced-road-car-nissan-skyline-gt-r-driven-car-1990)（讀原文）的描述：緊的彎基本上是推頭；油門踩到底，車尾先出來，前輪分到力以後自己拉直，油門不用放。同一個彎、同樣的手：AE86 甩到 35 度救不回來，GT-R 到 24 度就自己拉直。

| 項目 | 我填的 | 資料 | 判定 |
|---|---|---|---|
| 軸距、輪距、車重 | 2.615、1.480／1.480 m、1430 kg ＋ 車手 60 | [日產](https://www.nissan-global.com/EN/HERITAGE/skyline_gt-r_1989.html)（搜尋摘要） | 對得上 |
| 前後配重 | 前 59 % | 車主量四輪：415＋444／291＋309 kg，含車手和滿油＝58.9 % [SAU](https://sau.com.au/forums/topic/254119-r32-gtr-weights-splits)（搜尋摘要；同一篇裡另一組總和對不起來，算出來是 58 %）；規格網站寫 56 % [Motrs](https://motrs.au/nissan/skyline-r32-r34/specs/)（讀原文，同頁的終傳比是錯的） | 有根據，差 3 % |
| 引擎（中里的） | 380 匹 | 官方網站：380 馬力 [頭文字D公式](https://bestcarweb.jp/initiald/533205)（讀原文） | 對得上 |
| 引擎曲線 | 4608 轉到頂，約 4000 轉以下沒什麼力 | 同樣改法的實車：原廠引擎和渦輪、增壓 1.2 kg，386.7 匹／6238、48.95 kgm／4608 [Rise Up](https://www.do-blog.jp/riseup/article/5431/)（讀原圖，馬力和扭力兩張圖互相對過）；乘 380/386.7 | 對得上。7200 轉以後沒有量，往下畫的 |
| 原廠引擎（只用來考試） | 280 匹／6800、353 Nm／4400 | [Wikipedia](https://en.wikipedia.org/wiki/Nissan_Skyline_GT-R)（讀原文） | 最大值對得上，形狀是我畫的 |
| 沒有增壓時 | 205 Nm | 查不到，排氣量每公升 80 Nm 推的 | 估的 |
| 渦輪多久轉起來 | 4500 轉時 0.35 秒，越低越久（2000 轉 1.2 秒） | 汽油渦輪引擎 2000 轉重踩，2.785 秒升到位 [Energies 2013](https://doi.org/10.3390/en6031746)（搜尋摘要）＝時間常數約 1.2 秒；隨轉速變化的方式是估的 | 只有參考，不是這顆引擎 |
| 齒輪、終傳比 | 3.214 1.925 1.302 1.000 0.752、4.111 | [gtrusablog](https://www.gtrusablog.com/2020/05/gear-ratios-speeds-in-gears-when-to.html)（讀原文確認 4.111，齒輪是搜尋摘要） | 對得上 |
| 重心高、轉動慣量 | 0.52 m；1.78、點頭 1.75、側傾 0.31 × 車重 | 1988 Mustang GT 後驅雙門 1469 kg、軸距 2.559：0.532 m（車高 1.37，GT-R 1.34）；2620、2568、453 kg·m² [NHTSA](https://eng.auburn.edu/~dmbevly/mech4420/vehicle_params.pdf)（讀原文，除法是我做的） | 拿最像的車代替 |
| 輪胎 | 225/50R16 | [CAR 1990](https://carmagazine.co.uk/car-reviews/magazine-reviews/the-worlds-most-advanced-road-car-nissan-skyline-gt-r-driven-car-1990)（讀原文）；載重指數 92 是這個尺寸一般的值 | 對得上。胎面的膠跟 AE86 一樣 |
| 前輪最多分到 | 中央離合器 600 Nm（二檔以上夠分到一半） | 0～50 %；一般乾地快開不超過 20 %（CAR 1990，日產工程師說的）；離合器多少 Nm 查不到 | 比例對得上，Nm 是估的 |
| 什麼時候分 | 後輪比前輪快 8 % 時壓到四分之三；約 0.12 秒 | 後輪快 5 % 以上算打滑、每秒看 10 次 [Wikipedia](https://en.wikipedia.org/wiki/ATTESA)（搜尋摘要）；油壓可以是零，要先建壓 [DSPORT](https://dsportmag.com/the-tech/education/attesa-explained-understanding-nissans-electronic-torque-split-technology/2/)（讀原文） | 方向對，數字是估的 |
| 彎中分得少 | 1 g 時剩 40 % | 橫向越大前輪分越少 [Modern Motor 1989](https://www.whichcar.com.au/features/modern-motor-first-look-1989-nissan-r32-skyline-gt-r)（搜尋摘要） | 方向對，多少是估的 |
| 前差速器 | 沒有鎖定 | 原廠是開放式 [gtrusablog](https://www.gtrusablog.com/2019/09/nissan-skyline-gt-r-differential-front.html)（讀原文） | 對得上 |
| 後差速器 | 鎖 50 % | 查不到 | 沒有根據 |
| 煞車前後比 | 76 / 24 | 活塞和碟盤算出來 69/31 [SAU](https://www.sau.com.au/forums/topic/283417-skyline-brake-specs)（搜尋摘要）；後面還有比例閥，會再少，閥的數字查不到 | 估的 |
| 彈簧、防傾桿、側傾中心 | 前 33、後 24 N/mm、22000 Nm/rad、0.06／0.10 m | 原廠數字查不到，照 AE86 的晃動快慢換算 | 沒有根據 |
| 風阻 | 0.48 × 速度平方 | 照車身大小估的 | 估的 |
| 引擎飛輪 | 0.25 kg·m² | 查不到 | 沒有根據 |
| 沒有做 | | 後輪會跟著轉 1 度左右（Super HICAS）、ABS（車手的腳會自己放） | |

Evo IV 的輪胎：RS（競技基本款）原廠 205/60R15 91，跟 Evo III 一樣；GSR 是 205/50R16，照載重指數算抓地比較差，會變成比 Evo III 慢很多。選 RS 是我們決定的，沒有開原文確認。

## 輪胎
| 項目 | 我填的 | 資料 | 判定 |
|---|---|---|---|
| 最大抓地力 | 1.0 | 乾柏油平均 0.8～0.9 [Wong 表 1.2](https://isy.gitlab-pages.liu.se/fs/en/courses/TSFS02/Lectures/WongChapter1.pdf)（讀原文）；好的街胎可以更高 | 使用者指定，等於好的街胎 |
| 過了最大之後 | 8 度到頂，16 度剩 89 %，20 度剩 81 %，24 度起剩 78 % | **現代街胎 225/60R16 實測**：10～11 度到頂，16 度剩 95～97 %，20 度剩 89～94 %，28 度剩 86～90 %（輪重 4100～2050 N；從 [SAE 2009-01-0102](https://www.brachengineering.com/content/publications/SAE-2009-01-0102-Brach-Engineering.pdf) 圖 4 的向量線抽出，原始量測是 Salaani, SAE 2007-01-0816） | 對不上：我的掉太多、太早 |
| 煞車打滑 | 12 % 到頂，鎖死剩 78 % | 同一顆胎：約 15 % 到頂（10～20 % 都在 95 % 以上），快鎖死時剩 80～88 %（圖 3，讀原圖） | 到頂大致對，掉太多 |
| 舊胎對照 | | 1971 年的輻射層胎到 16 度還沒往下掉 [Wong 圖 1.23](https://isy.gitlab-pages.liu.se/fs/en/courses/TSFS02/Lectures/WongChapter1.pdf) | 太舊，不採用 |
| 胎熱了少多少抓地力 | 每度 0.18 %，36 度以下不再變 | TÜV：36→116 度剩 88 %（我們 86 %）[Chalmers 碩論 2011:02 圖 18](https://odr.chalmers.se/server/api/core/bitstreams/c53ded03-5afa-448f-a975-cb2954633b78/content)（讀原圖）；**另一份不同**：豐田、史丹佛的甩尾車每度約 0.4 % [2024](https://arxiv.org/pdf/2407.12989) | 對得上 TÜV；兩份差一倍，用 TÜV（只量輪胎）。36 度以下沒有根據 |
| 胎熱了變軟 | 36→116 度剩 57 % | TÜV：剩 59 %（同上，圖 19） | 對得上 |
| 胎熱得多快 | 兩層：表面 0.90、胎身 12.4 kJ/K；往裡 438、往空氣 99 W/K（275/35R18 一顆） | 三條實測溫度曲線：甩尾車後輪、前輪（豐田、史丹佛圖 4）、試驗機（Chalmers 圖 20），平均差約 2、2.5、2 度；前輪一個短尖峰實測 61 度，我們只有 48 度 | 四個數字就是照這三條調的，沒有留別的資料再考一次。當天氣溫（取 25 度）、試驗機上的熱全留在胎裡，是估的；別的尺寸照胎面大小換算，沒有根據 |
| 胎寬、尺寸：硬度 | 除以輪胎能載的重量後，所有尺寸同一條曲線 | 185/60R15 和 235/40R18，500～8500 N [本田，JSME 2025 圖 11](https://www.jstage.jst.go.jp/article/mej/advpub/0/advpub_25-00242/_pdf)（讀原圖） | 多半差 1 % 內，載重很輕時最多差 20 %。論文沒寫載重指數，取 84 和 95 |
| 胎寬、尺寸：抓地力 | 只看能載多重：185→225 多 5 % | 同一台車 195/65R15→225/45R17，側向 .83→.85 g，多約 2 % [Car and Driver](https://www.caranddriver.com/features/a15123883/effects-of-upsized-wheels-and-tires-tested/)（數字是論壇轉抄） | 方向對，只有參考 |
| 幾度抓最多 | AE86 的 185/60R14 約 6 度（從硬度算出來） | 225/60R16 實測 9.5～11 度 | **對不上**：本田量的兩顆胎比 Salaani 那顆硬約 25 %，加上抓地力定 1.0 比那顆低。兩份都是實測，取本田 |
| 滾動半徑 | 沒壓扁時的 0.97 倍 | 沒找到能打開的原文 | 估的 |
| 壓得越重，每公斤抓地越少 | 重量加倍少 12～16 %（AE86 的輪重） | 同一顆實測胎：2050 N 時 1.19，4096 N 時 1.05，加倍少 12 %（讀原圖；圖上印 3110 N，照其他幾條的間隔判斷是 4096 的誤植）；另有 1.10 → 0.97 [Milliken，引自 Wikipedia](https://en.wikipedia.org/wiki/Tire_load_sensitivity)（搜尋摘要） | 對得上 |
| 胎滾多遠才咬住 | 0.30 / 0.40 m | 0.12～0.45 m；輪重 2000 N 時約 0.3 m [回顧](https://www.researchgate.net/publication/281321108_Relaxation_Length_Review_and_Time_Constant_Analysis_for_Agile_Tire_Dynamics_Control)（搜尋摘要） | 對得上 |
| 回正力臂（胎） | 30 mm，滑動後變 0 | 滑到極限變 0 [Wikipedia](https://en.wikipedia.org/wiki/Self_aligning_torque)；轎車胎的 mm 數查不到 | 原理有，數字沒有 |
| 四輪甩尾時前後輪 | 後輪滑滿、前輪接近滿 | 穩定甩尾：後輪飽和，前輪沒飽和但「接近飽和」[Hindiyeh, Stanford 2013](https://ddl.stanford.edu/sites/g/files/sbiybj25996/files/media/file/2013_thesis_hindiyeh_dynamics_and_control_of_drifting_in_automobiles_0.pdf)（讀原文） | 對得上，跟使用者說的一樣 |

## 磨耗
| 項目 | 我填的 | 資料 | 判定 |
|---|---|---|---|
| 算法 | 力 × 滑動速度 | 磨耗跟摩擦功率有關 [米蘭理工](https://re.public.polimi.it/retrieve/dc52ad8b-b2ae-488a-b12f-c0e9a7c0cff4/[2023%20VSD%20(preprint)]%20Radrizzani,%20et%20al.%20-%20A%20tyre%20wear%20modelling%20approach%20for%20vehicle%20dynamics%20simulation%20and%20control%20oriented%20analyses%20with%20application%20to%20motorcycles.pdf)；賽車胎研究說不是直線，跟溫度很有關 [MDPI](https://doi.org/10.3390/machines13080635)（搜尋摘要） | 對得上，但少了溫度 |
| 每 1000 kJ 少 8 %（275/35R18 的胎面；小胎照比例更多），最多少 30 % | | 街胎乾地「磨掉多少、少多少抓地」查不到數字；查到的反而說乾地幾乎不變：一篇雪地研究說乾地抓地隨磨耗變好 [2021](https://www.researchgate.net/publication/354863407_Analytical_snow_grip_testing_of_worn_tires)、西班牙測試也這樣說 [actualidadmotor](https://en.actualidadmotor.com/comparative-test-behavior-cheap-tires-vs-normal-brands/)（都是搜尋摘要） | **沒有根據，比現實大**：使用者說磨耗要比現實大。舊實驗是 20 % |
| 碟盤重 | GT-R 前 8.8、後 5.4 kg；AE86 前 3.7、後 3.0 kg | GT-R 前 296 mm：8.79 kg [DBA](https://thrashgaragenz.com/products/nissan-skyline-r33-front-brake-rotor-dba-4000-series-dba4926s)、原廠約 8.76 kg [GTR USA](https://www.gtrusablog.com/2017/05/r32-skyline-gt-r-brake-rotors-weight.html)；AE86 前 234 mm：3.7 kg [AUTODOC](https://www.autodoc.parts/car-parts/brake-disc-10132/toyota/corolla/corolla-coupe-ae86)（都是搜尋摘要） | 前面對得上；**後面是估的** |
| 碟盤散熱 | 每秒散掉（比空氣熱的）0.16 % 加上每 km/h 0.0039 % | 實車（Volvo）：18 km/h 時 500→118 度要 680 秒，90 km/h 時 550→95 度要 375 秒 [Chalmers 碩論 2012，圖 4.11、4.12](https://publications.lib.chalmers.se/records/fulltext/162888.pdf)（讀原圖），散熱跟車速成正比（原文） | 對得上那台；換成別的碟照「重量 ÷ 直徑²」算，那台碟的大小是估的 |
| 煞車熱了少多少 | 200 度以下不變，450 度以上剩 74 % | 同一篇圖 4.7，連煞 15 次：前煞車片摩擦係數 0.45 → 0.33，之後不再掉（讀原圖） | 前片對得上；用在兩台車、前後都一樣，是估的。同一張圖的後片高溫時一次煞車裡就掉到 0.2，沒有做。更熱會不會更糟（賽車片、煞車油沸騰）沒有做 |
| 全部的熱都進碟盤 | | 同一篇：碟盤吸的熱是煞車片的約 100 倍 | 對得上 |
| 出發時碟盤 150 度 | | | 估的：開到起點路上煞過車 |

## 人
| 項目 | 我填的 | 資料 | 判定 |
|---|---|---|---|
| 轉方向盤的速度 | 最多約 730 度/秒 | NHTSA 測真人：有人能維持 900 以上，最高一秒 963 度/秒 [報告副本](https://www.scribd.com/document/435867983/NHTSA-forkenbrock-driversteeringcapabilityrpt-pdf)（搜尋摘要） | 對不上：太慢 |
| 手的力氣 | 15 Nm | 緊急時最多約 15 Nm [Stanford](http://www-cdr.stanford.edu/dynamic/bywire/steering)（搜尋摘要） | 對得上 |
| 踩踏板時間 | 0.12～0.35 秒 | 只查到踏板平均 24 cm/秒 [NHTSA 811251](https://www.nhtsa.gov/sites/nhtsa.gov/files/811251.pdf)（搜尋摘要） | 只有參考 |
| 煞車點差 4 m、力道差 8 % | | 只有教練說 3～5 m [部落格](https://almeidaracingacademy.com/blog/happens-you-coach-pro-racing-driver-iracing) | 沒有根據 |
| 往前想 1.3 秒、每 0.1 秒、評分 | | | 沒有根據，我自己訂的 |

## 路
| 項目 | 我填的 | 資料 | 判定 |
|---|---|---|---|
| 伊呂波坂長度 | 5130 m | 街機第二版 5130 m [官網備份](http://backup.segakore.fr/hitmaker/game/INITIALD/ss/course/c_iroha.html)；真實第一伊呂波坂約 6.5 km [Wikipedia](https://ja.wikipedia.org/wiki/%E3%81%84%E3%82%8D%E3%81%AF%E5%9D%82)（搜尋摘要） | 跟遊戲一樣 |
| 髮夾彎 | 28 個 | 28 個彎（同上） | 對得上 |
| 平均坡度 | 7.1 % | 落差 440 m ÷ 6.5 km＝6.8 %（落差是整個伊呂波坂的，除法是我做的） | 對得上 |
| 最陡 | 10 % | 11 % 以上 [日光土木事務所](https://www.ktr.mlit.go.jp/ktr_content/content/000831897.pdf)（搜尋摘要） | 偏緩 |
| 最急的彎 | 半徑約 13 m | 最小 4.5 m（同上；是路中心還是內側沒確認） | 對不上：太鬆 |
| 路寬 | 約 9 m | 1954 年完工時 6 m [土木學會](https://www.jsce.or.jp/branch/kanto/04_isan/r2/r2_2.html)（搜尋摘要） | 對不上：太寬 |

## 撞擊
| 項目 | 我填的 | 資料 | 判定 |
|---|---|---|---|
| 撞牆摩擦 | 0.9 | 之前對過兩次 TTI 撞擊測試（9-1002-4、405160-20），這次沒重查 | 之前對過 |
| 車碰車摩擦 | 0.6 | 之前記過 0.3～1.1，但沒留出處，這次也找不到 | 沒有根據 |
| 車碰車彈性 | 0.2 | 約 0.1（時速 24 以上），越慢越高 [專利](https://image-ppubs.uspto.gov/dirsearch-public/print/downloadPdf/6381561)（搜尋摘要） | 只有參考 |

## 壓力（第 4 步）
| 數字 | 值 | 出處 |
|---|---|---|
| 有對手時比較緊張 | 卡丁車：比賽平均心跳約 169，自己計時約 141 | The effect of competition on heart rate during kart driving, 2011, PMC3180469 |
| 壓力讓動作變差多少 | 沒找到可用的數字；有的研究變差，有的變好 | Springer s00426-016-0791-0 等，只看了搜尋摘要 |
| 後車多近開始有感（1.6 秒）、最重（.6 秒）、前車多遠開始急（1.5～3.5 秒） | 我們定的 | 估計 |
| 撐多久（藤原 160 秒、中里 60 秒）、緊張時多看錯多少（+50 %、+100 %） | 我們定的，照原作個性 | 估計 |
| 平常留多少（藤原 4 %、中里 6 %） | 抓地可以更多，但甩尾前接不上：多留就失手 | 自己試跑 |
