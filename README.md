# 台灣夜鷹可攜版 yeying_portable 0.1.0

<p align="center"><img src="assets/yeying-logo.png" alt="台灣夜鷹 yeying Logo" width="220"></p>

![台灣夜鷹可攜版 yeying_portable hero](assets/yeying-hero.jpg)

台灣野生動物 PostgreSQL 擴充系列第 38 號「台灣夜鷹」的可攜版。介紹文章：[台灣夜鷹可攜版 yeying_portable 0.1.0](https://bunko666-cloud.github.io/posts/yeying-portable-pg19-plpgsql-sun-timezone/)。

台灣夜鷹可攜版用**純 SQL 與 PL/pgSQL** 提供日出、日沒、太陽正午、日長、曙暮光與「經緯度判斷時區」，不需要 C 擴充，也不需要 PostGIS。代管 PostgreSQL 通常不能安裝自訂的 C 擴充，可攜版就是為這些環境準備的：只要一個能在資料庫裡建立 schema 的一般角色就能安裝，不需要超級使用者。

C 版台灣夜鷹 `yeying` 仍在開發中，尚未發布。這次先發布可攜版，C 版之後再發布。

- schema：`yeying_p`
- 函式名稱、參數與回傳語意和 C 版 `yeying` 0.1.0 相同
- 太陽計算：NOAA／Meeus 公式，迭代方式與 C 版相同
- 時區判斷：由 C 版的 0.25 度網格索引匯出。整格同一時區的格子直接查表；格內有邊界的格子，保存該格內依時區分組、裁切到格子的邊，用與 C 版相同的規則判斷

## 安裝（一般角色，不需要超級使用者）

需要：PostgreSQL 用戶端 `psql`，以及 `xz`（用來解開邊資料）。安裝者只要能在目標資料庫建立 schema。

### 方式一：SQL 檔加資料檔

1. 下載 Release 的 `yeying-portable-0.1.0.tar.gz` 並解開，或 clone 本 repo：

```sh
tar xzf yeying-portable-0.1.0.tar.gz
cd yeying-portable-0.1.0
```

2. 解開邊資料，並核對資料檔：

```sh
xz -dk data/yeying_p_edge.tsv.xz
(cd data && sha256sum -c SHA256SUMS)
```

3. 在這個目錄（看得到 `data` 目錄的位置）執行：

```sh
psql -d 資料庫 -v ON_ERROR_STOP=1 -f yeying_portable--0.1.0.sql
```

`\copy` 由用戶端讀檔，所以要在放資料檔的目錄執行。代管服務用一般管理帳號連線即可。

### 方式二：單一 SQL 檔

Release 的 `yeying-portable-0.1.0-standalone.sql` 已把資料內嵌在檔案裡，不必另外準備資料檔，也不必在特定目錄執行：

```sh
psql -d 資料庫 -v ON_ERROR_STOP=1 -f yeying-portable-0.1.0-standalone.sql
```

兩種方式安裝出來的資料表內容與函式完全相同。

### 確認安裝

```sql
SELECT yeying_p.yeying_timezone(25.0375, 121.5637);
SELECT (yeying_p.yeying_local_sun(25.0375, 121.5637, DATE '2027-01-01')).*;
```

## 資料檔

| 檔案 | 內容 |
|---|---|
| `yeying_portable--0.1.0.sql` | 建立 schema、資料表、型別與函式，並用 `\copy` 載入資料 |
| `data/yeying_p_tz_name.tsv` | 419 個時區名稱 |
| `data/yeying_p_grid_run.tsv` | 0.25 度網格（1,036,800 格）的連續段，46,922 段 |
| `data/yeying_p_edge.tsv.xz` | 77,402 列有邊格子的邊（解開後為 `data/yeying_p_edge.tsv`） |
| `data/yeying_p_overlap.tsv` | 參考點同時落在多個時區的格子 |
| `data/yeying_p_meta.tsv` | 來源、版本、授權 |

資料庫內：邊資料表含索引約 153 MB，網格連續段約 2.7 MB。

## 函式

呼叫時加上 schema `yeying_p.`，或先 `SET search_path = yeying_p, public;`。

| 函式 | 說明 |
|---|---|
| `yeying_sun(lat, lon, d, kind)` | 日出、太陽正午、日沒、日長與狀態，回傳 `yeying_sun_t`。`kind` 可為 `official`（預設）、`civil`、`nautical`、`astronomical`；也可用天頂角數值 |
| `yeying_sunrise(lat, lon, d, kind)` | 日出時刻 |
| `yeying_sunset(lat, lon, d, kind)` | 日沒時刻 |
| `yeying_solar_noon(lat, lon, d)` | 太陽正午 |
| `yeying_day_length(lat, lon, d, kind)` | 日長 |
| `yeying_sun_status(lat, lon, d, kind)` | `normal`、`polar_day`、`polar_night` 等狀態 |
| `yeying_sun_in_zone(lat, lon, d, tz, kind)` | 以指定時區計算的日出日沒 |
| `yeying_timezone(lat, lon)` | 經緯度所在時區的 IANA 名稱 |
| `yeying_timezones(lat, lon)` | 所有候選時區（爭議地區可能多於一個） |
| `yeying_timezone_detail(lat, lon)` | 時區、判斷來源、格號與候選數 |
| `yeying_local_sun(lat, lon, d, kind)` | 先判斷時區，再以當地時間加上時差與時區名稱輸出，回傳 `yeying_local_sun_t` |
| `yeying_format_local(ts, tz)`、`yeying_utc_offset(ts, tz)` | 當地時間格式與 UTC 時差 |
| `yeying_solar_params`、`yeying_zenith`、`yeying_mean_noon`、`yeying_sun_core` | 太陽位置與中間計算 |

與 C 版介面相同但行為不同的三個函式：

- `yeying_tz_build`：可攜版的索引是預先建好的 0.25 度網格，這個函式只確認索引，不會重建；給其他格子大小會報錯。
- `yeying_tz_cache_stats`、`yeying_tz_cache_reset`：可攜版沒有連線快取，統計欄位改為資料表大小，重設固定回傳 false。

以底線 `yeying__` 開頭的是內部輔助函式。

## 範例

以下輸出是在 PostgreSQL 19.0 以一般角色（非超級使用者）安裝後實際執行的結果。

臺北 2027-01-01 的當地日出日沒：

```sql
SELECT (yeying_p.yeying_local_sun(25.0375, 121.5637, DATE '2027-01-01')).*;
```

```
-[ RECORD 1 ]----+-----------------------------------
tz               | Asia/Taipei
utc_offset       | +08
sunrise          | 2027-01-01 06:38:41.927969+08
solar_noon       | 2027-01-01 11:57:02.268923+08
sunset           | 2027-01-01 17:15:27.305654+08
day_length       | 10:36:45.377685
status           | normal
sunrise_local    | 2027-01-01 06:38:42+08 Asia/Taipei
solar_noon_local | 2027-01-01 11:57:02+08 Asia/Taipei
sunset_local     | 2027-01-01 17:15:27+08 Asia/Taipei
```

高雄 2027-01-01 的日出、日沒與日長：

```sql
SELECT yeying_p.yeying_sunrise(22.6273, 120.3014, DATE '2027-01-01') AS 日出,
       yeying_p.yeying_sunset(22.6273, 120.3014, DATE '2027-01-01') AS 日沒,
       yeying_p.yeying_day_length(22.6273, 120.3014, DATE '2027-01-01') AS 日長;
```

```
            日出              |             日沒              |      日長       
-------------------------------+-------------------------------+-----------------
 2027-01-01 06:38:50.880287+08 | 2027-01-01 17:25:23.993101+08 | 10:46:33.112814
```

爭議地區列出全部候選時區：

```sql
SELECT (yeying_p.yeying_timezone_detail(43.8256, 87.6168)).*,
       yeying_p.yeying_timezones(43.8256, 87.6168) AS 候選;
```

```
     tzid      |  source   | cell_id | candidates |            候選             
---------------+-----------+---------+------------+-----------------------------
 Asia/Shanghai | ambiguous |  771470 |          2 | {Asia/Shanghai,Asia/Urumqi}
```

極區狀態：

```sql
SELECT yeying_p.yeying_sun_status(78.22, 15.65, DATE '2027-06-21') AS 夏至,
       yeying_p.yeying_sun_status(78.22, 15.65, DATE '2027-12-21') AS 冬至;
```

```
 夏至 | 冬至 
-----------+-------------
 polar_day | polar_night
```

## 與 C 版的一致性

在 Rocky2 的 PostgreSQL 19.0 上，可攜版與 C 版 `yeying` 0.1.0（同樣載入 timezone-boundary-builder 2026f、0.25 度網格）逐筆比對：

| 比對 | 樣本 | 結果 |
|---|---|---|
| 時區（時區名稱、候選數、候選清單） | 39 個時區案例 | 不一致 0 |
| 時區 | 100,000 筆臺灣門牌座標 | 不一致 0 |
| 時區 | 20,000 筆全球隨機點 | 不一致 0 |
| 時區 | 16 筆極區與邊界點 | 不一致 0 |
| 日出日沒 | 2,401,100 筆（上述 120,055 點 × 5 個日期 × 4 種天頂角） | 狀態不一致 0，最大差 0.000001192 秒 |

39 個時區案例另外對照預期名稱，39/39 符合。日出日沒的微小差異來自浮點運算與四捨五入到微秒。

介面方面，C 版 25 個函式的名稱、參數與回傳型別都相同；只有 `yeying_tz_cache_stats` 由 VOLATILE 改為 STABLE，因為它改讀資料表。

## 速度

Rocky2、PostgreSQL 19.0、單一連線、10,000 筆臺灣周邊點：

| 項目 | C 版 | 可攜版 | 倍率 |
|---|---|---|---|
| `yeying_timezone` | 0.518 ms | 154.752 ms | 約 299 倍 |
| `yeying_sun` | 20.936 ms | 509.166 ms | 約 24 倍 |
| `yeying_local_sun` | 258.793 ms | 999.678 ms | 約 3.9 倍 |

大量資料：Rocky2 PostgreSQL 19.0，10,531,972 筆臺灣門牌座標，4 個連線同時計算 `yeying_local_sun`。

| 階段 | 開始 | 結束 | 秒 | 筆/秒 |
|---|---|---|---|---|
| 只計算，不寫入 | 17:10:03 | 17:14:41 | 278 | 約 37,885 |
| 計算並寫入結果表 | 17:19:55 | 17:24:32 | 277 | 約 38,022 |
| 讀取結果表彙總 | 17:24:32 | 17:24:35 | 3 | |

寫入階段產生約 2.5 GB WAL；結果表 10,531,972 筆，含索引 1,945 MB。時間為臺北時間。

### 什麼時候用可攜版，什麼時候用 C 版

- 代管 PostgreSQL 不能安裝 C 擴充：用可攜版。
- 一般查詢，以及數十萬筆以內的批次：可攜版足夠，4 個連線每秒約 3.8 萬筆當地日出日沒。
- 數千萬筆的大量批次，或高頻率的逐筆線上查詢：用 C 版。C 版發布前，這類工作可以先把可攜版的批次拆開、用多個連線處理。

## 測試

```sh
xz -dk data/yeying_p_edge.tsv.xz
psql -d 資料庫 -v ON_ERROR_STOP=1 -f yeying_portable--0.1.0.sql
psql -d 資料庫 -f test/verify.sql > verify.out
diff -u test/expected/verify.out verify.out
```

`test/verify.sql` 檢查 schema 擁有者不是超級使用者、物件與資料筆數、資料來源與授權紀錄、臺北 2027-01-01 的日出日沒、39 個時區案例、爭議地區候選、極區狀態、指定時區顯示、曙暮光種類與索引介面。GitHub Actions 每次推送都會以非超級使用者安裝並執行這個比對，PostgreSQL 17、18、19 各一次。

## 限制

- 只提供 0.25 度網格，不能換格子大小。
- 爭議地區若同時屬於多個時區，`yeying_timezone` 回傳名稱字母序最前的一個，`yeying_timezones` 列出全部候選。
- 海上沒有多邊形時，依經度回傳 `Etc/GMT±n`。

## 資料來源與授權

程式碼採 MIT License，見 [LICENSE](LICENSE)。

`data/` 目錄的時區資料，以及單一 SQL 檔中內嵌的同一份資料，是衍生資料庫，授權為 ODbL 1.0，不適用 MIT：

> Timezone boundary data: timezone-boundary-builder (https://github.com/evansiroky/timezone-boundary-builder), release 2026f, licensed under the Open Data Commons Open Database License (ODbL) 1.0. Data derived from OpenStreetMap, © OpenStreetMap contributors, available under ODbL.

詳細說明見 [data/NOTICE](data/NOTICE)。安裝後也可以在資料庫裡查到：

```sql
SELECT key, value FROM yeying_p.yeying_tz_meta WHERE key IN ('source', 'source_version', 'license', 'attribution');
```
