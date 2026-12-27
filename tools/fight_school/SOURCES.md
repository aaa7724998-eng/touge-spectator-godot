# 考證：每個填進去的數字，根據在哪裡
第 1 環輪胎：已照實測做成 `tools/tire.py`（實驗車用 `tire.put_on(model)` 換上；舊的跑法和車手還是用舊胎練的，要等車子那一環定了再重練）。其他項目只查資料，還沒改。標記：對得上／對不上／只有參考／沒有根據。
「讀原文」＝打開文件看過；「搜尋摘要」＝只看到搜尋結果的摘錄，沒有打開原頁。

## 車
| 項目 | 我填的 | 資料 | 判定 |
|---|---|---|---|
| 軸距 | 2.400 m | 2.400 m [Wikipedia AE86](https://en.wikipedia.org/wiki/Toyota_AE86)（搜尋摘要） | 對得上 |
| 輪距 | 1.355 / 1.345 m | 1.355 / 1.350 m [Carfolio](https://www.carfolio.com/toyota-sprinter-trueno-coupe-gt-apex-262493)（搜尋摘要，來自同一批結果） | 對得上（後輪差 5 mm） |
| 車重 | 1010 kg（含車手） | 空車 950～970 kg [AEU86](https://www.aeu86.org/technical/ae86-specifications/)（搜尋摘要） | 對得上（加一個人） |
| 前後配重 | 前 53 % | 53:47 [AEU86](https://www.aeu86.org/technical/ae86-specifications/)（搜尋摘要） | 對得上 |
| 重心高 | 0.50 m | 1976 Corolla 後驅雙門 1066 kg：0.514 m [NHTSA 量測，SAE 1999-01-1336](https://eng.auburn.edu/~dmbevly/mech4420/vehicle_params.pdf)（讀原文） | 對得上 |
| 轉動慣量（甩尾、鐘擺） | 1.46 × 車重 | 同一台 Corolla：1706 kg·m²＝1.60 × 車重；1986 MR2：1.36；1983 Civic：1.38（讀原文，倍數是我除的） | 只有參考，可能偏小約 9 % |
| 前後點頭、左右側傾的慣量 | 1.3、0.38 × 車重 | 同一台 Corolla：1.52、0.28（讀原文） | 對不上 |
| 齒輪 | 3.58 2.02 1.38 1.00 0.86 | 3.587 2.022 1.384 1.000 0.861 [T50](https://en.wikipedia.org/wiki/Toyota_T_transmission)（搜尋摘要） | 對得上 |
| 終傳比 | 4.55 | 原廠 4.30，改裝常見 4.778 [AEU86](https://www.aeu86.org/forum/Thread-5-375-final-drive-ratio-with-stock-T50)（搜尋摘要） | 沒有根據 |
| 引擎 | 168 Nm、紅線 8500（算起來約 175 匹） | 原廠 149 Nm、7600 轉；20 氣門 160 匹、162 Nm [Toyota A engine](https://en.wikipedia.org/wiki/Toyota_A_engine)。拓海第二顆：漫畫說 240 匹、1.1 萬轉左右，讀者推測實際 200～220 匹 [說明](https://detail.chiebukuro.yahoo.co.jp/qa/question_detail/q10119865355)（搜尋摘要） | 對不上：兩顆都不像 |
| 彈簧 | 1.8 / 2.2 kg/mm | 1.8 / 2.2 kg/mm，另有 2.0 / 1.8 的說法 [club4ag](https://club4ag.com/forums/viewtopic.php?t=18373)（搜尋摘要，論壇） | 只有參考 |
| 煞車前後比 | 75 / 25 | 原廠 70 / 30 [AEU86 論壇](https://www.aeu86.org/forum/Thread-Brake-Bias-Questions)（搜尋摘要，論壇） | 對不上 |
| 差速器 | 鎖 72 % | 市售 35～100 % 可調 [KAAZ](https://www.driftshop.com/kaaz-lsd-toyota-corolla-ae86-2-way.html)（搜尋摘要） | 只有參考 |
| 風阻 | 0.42 × 速度平方 | Cd 0.35 [Banpei](https://www.banpei.net/2023/10/03/ae86-trivia-levin-trueno-ae86-drag-coefficients)、面積約 1.95 m²（估）→ 0.41 | 對得上 |
| 滾動阻力 | 0.015 | 0.0136 起 [Wong 第 1 章](https://isy.gitlab-pages.liu.se/fs/en/courses/TSFS02/Lectures/WongChapter1.pdf)（讀原文） | 對得上 |
| 方向盤比 | 16 : 1 | 16.5 : 1 [projectjdm](https://projectjdm.org/blog/toyota-ae86-corolla-trueno-specs)（搜尋摘要） | 對得上 |
| 換檔 | 0.20 秒 | 職業車手 0.2～0.3 秒 [worldofspeed](https://worldofspeed.org/explained/automatic-vs-manual-which-is-faster/)（搜尋摘要，沒附量測） | 只有參考 |
| 離合器、引擎飛輪、防傾桿、側傾中心、避震阻尼、煞車總力 | | 查不到 AE86 的數字 | 沒有根據 |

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
| 每 1000 kJ 少 20 % | | 查不到；使用者說要比現實大 | 沒有根據 |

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
