-- 台灣夜鷹可攜版 0.1.0 驗證測試
-- 執行：psql -d 資料庫 -f test/verify.sql > 輸出.txt，再與 test/expected/verify.out 比對。
\set ON_ERROR_STOP 1
\pset footer off
SET timezone = 'Asia/Taipei';
SET DateStyle = 'ISO, YMD';

\echo '=== T1 安裝者不是超級使用者'
SELECT r.rolname AS schema擁有者, r.rolsuper AS 超級使用者
FROM pg_namespace n JOIN pg_roles r ON r.oid = n.nspowner WHERE n.nspname = 'yeying_p';

\echo '=== T2 物件數量'
SELECT count(*) AS 函式數 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE nspname = 'yeying_p';
SELECT count(*) AS 資料表數 FROM pg_tables WHERE schemaname = 'yeying_p';
SELECT 'yeying_tz_name' AS 資料表, count(*) AS 筆數 FROM yeying_p.yeying_tz_name
UNION ALL SELECT 'yeying_tz_grid_run', count(*) FROM yeying_p.yeying_tz_grid_run
UNION ALL SELECT 'yeying_tz_edge', count(*) FROM yeying_p.yeying_tz_edge
UNION ALL SELECT 'yeying_tz_overlap', count(*) FROM yeying_p.yeying_tz_overlap
UNION ALL SELECT 'yeying_tz_meta', count(*) FROM yeying_p.yeying_tz_meta
ORDER BY 1;
SELECT count(*) AS 時區名稱數 FROM yeying_p.yeying_tz_name;

\echo '=== T3 資料來源與授權紀錄'
SELECT key, value FROM yeying_p.yeying_tz_meta WHERE key <> 'loaded_at' ORDER BY key;

\echo '=== T4 臺北 2027-01-01'
SELECT yeying_p.yeying_timezone(25.0375, 121.5637) AS 臺北時區;
SELECT (yeying_p.yeying_local_sun(25.0375, 121.5637, DATE '2027-01-01')).*;
SELECT yeying_p.yeying_sunrise(25.0375, 121.5637, DATE '2027-01-01') AS 日出,
       yeying_p.yeying_solar_noon(25.0375, 121.5637, DATE '2027-01-01') AS 太陽正午,
       yeying_p.yeying_sunset(25.0375, 121.5637, DATE '2027-01-01') AS 日沒,
       yeying_p.yeying_day_length(25.0375, 121.5637, DATE '2027-01-01') AS 日長,
       yeying_p.yeying_sun_status(25.0375, 121.5637, DATE '2027-01-01') AS 狀態;

\echo '=== T5 39 個時區案例'
CREATE TEMP TABLE tzcase(grp text, place text, lat float8, lon float8, expect text);
INSERT INTO tzcase VALUES
 ('臺灣','臺北',25.0375,121.5637,'Asia/Taipei'),('臺灣','高雄',22.6273,120.3014,'Asia/Taipei'),('臺灣','花蓮',23.9871,121.6015,'Asia/Taipei'),
 ('臺灣','蘭嶼',22.0440,121.5480,'Asia/Taipei'),('臺灣','澎湖馬公',23.5655,119.5863,'Asia/Taipei'),
 ('金馬','金門金城',24.4365,118.3187,'Asia/Taipei'),('金馬','小金門',24.4300,118.2300,'Asia/Taipei'),('金馬','馬祖南竿',26.1577,119.9515,'Asia/Taipei'),('金馬','東引',26.3670,120.4900,'Asia/Taipei'),
 ('兩岸','廈門',24.4798,118.0894,'Asia/Shanghai'),('兩岸','福州',26.0745,119.2965,'Asia/Shanghai'),('兩岸','黃岐半島',26.3300,119.9000,'Asia/Shanghai'),
 ('港澳','香港中環',22.2819,114.1582,'Asia/Hong_Kong'),('港澳','落馬洲（港側）',22.5100,114.0650,'Asia/Hong_Kong'),('港澳','深圳福田',22.5330,114.0550,'Asia/Shanghai'),
 ('港澳','澳門',22.1987,113.5439,'Asia/Macau'),('港澳','珠海市區',22.2707,113.5767,'Asia/Shanghai'),
 ('南亞','新德里',28.6139,77.2090,'Asia/Kolkata'),('南亞','加德滿都',27.7172,85.3240,'Asia/Kathmandu'),
 ('紐西蘭','查塔姆群島',-43.9535,-176.5597,'Pacific/Chatham'),('紐西蘭','威靈頓',-41.2865,174.7762,'Pacific/Auckland'),
 ('美國','紐約',40.7128,-74.0060,'America/New_York'),('美國','鳳凰城',33.4484,-112.0740,'America/Phoenix'),
 ('美國','納瓦霍 Window Rock',35.6672,-109.0526,'America/Denver'),('美國','霍皮 Kykotsmovi',35.8747,-110.6243,'America/Phoenix'),
 ('換日線','斐濟蘇瓦',-18.1416,178.4419,'Pacific/Fiji'),('換日線','斐濟 Lau 群島',-17.2000,-178.9500,'Pacific/Fiji'),
 ('換日線','吉里巴斯塔拉瓦',1.4518,173.0000,'Pacific/Tarawa'),('換日線','吉里巴斯坎頓',-2.8100,-171.6700,'Pacific/Kanton'),('換日線','聖誕島 Kiritimati',1.8700,-157.4300,'Pacific/Kiritimati'),
 ('換日線','薩摩亞 Apia',-13.8333,-171.7500,'Pacific/Apia'),('換日線','美屬薩摩亞',-14.2756,-170.7020,'Pacific/Pago_Pago'),
 ('海上','太平洋 0,-140',0,-140,'Etc/GMT+9'),('海上','南大西洋 -30,-20',-30,-20,'Etc/GMT+1'),('海上','印度洋 -30,80',-30,80,'Etc/GMT-5'),
 ('海上','臺灣東方 23.5,125',23.5,125,'Etc/GMT-8'),('海上','換日線東側 -30,-179.9',-30,-179.9,'Etc/GMT+12'),('海上','換日線西側 -30,179.9',-30,179.9,'Etc/GMT-12'),
 ('爭議','烏魯木齊',43.8256,87.6168,'Asia/Shanghai');
SELECT grp AS 分組, place AS 地點, yeying_p.yeying_timezone(lat, lon) AS 時區,
       yeying_p.yeying_timezone(lat, lon) = expect AS 符合預期
FROM tzcase ORDER BY grp COLLATE "C", place COLLATE "C";
SELECT count(*) AS 案例, count(*) FILTER (WHERE yeying_p.yeying_timezone(lat, lon) = expect) AS 符合預期 FROM tzcase;

\echo '=== T6 爭議地區列出全部候選'
SELECT (yeying_p.yeying_timezone_detail(43.8256, 87.6168)).*, yeying_p.yeying_timezones(43.8256, 87.6168) AS 候選;

\echo '=== T7 極區狀態'
SELECT yeying_p.yeying_sun_status(78.22, 15.65, DATE '2027-06-21') AS 朗伊爾城_夏至,
       yeying_p.yeying_sun_status(78.22, 15.65, DATE '2027-12-21') AS 朗伊爾城_冬至;

\echo '=== T8 指定時區顯示'
SELECT (yeying_p.yeying_sun_in_zone(40.7128, -74.0060, DATE '2027-01-01', 'America/New_York')).*;
SELECT yeying_p.yeying_format_local(yeying_p.yeying_sunrise(40.7128, -74.0060, DATE '2027-07-01'), 'America/New_York') AS 紐約夏令時間日出;

\echo '=== T9 曙暮光種類'
SELECT k.kind AS 種類, (yeying_p.yeying_sun(25.0375, 121.5637, DATE '2027-01-01', k.kind)).sunrise AS 開始,
       (yeying_p.yeying_sun(25.0375, 121.5637, DATE '2027-01-01', k.kind)).sunset AS 結束
FROM (VALUES ('official'), ('civil'), ('nautical'), ('astronomical')) k(kind);

\echo '=== T10 索引介面'
SELECT yeying_p.yeying_tz_build() AS 建置;
SELECT yeying_p.yeying_tz_cache_reset() AS 重設;
