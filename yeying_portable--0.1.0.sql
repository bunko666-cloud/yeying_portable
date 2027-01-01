-- 台灣夜鷹可攜版 yeying_portable 0.1.0
-- 純 SQL + PL/pgSQL，不需要 C 擴充、不需要 PostGIS、不需要超級使用者。
-- 函式名稱、參數與回傳語意和 C 版 yeying 0.1.0 相同；物件放在 schema yeying_p。
-- 時區邊界資料：timezone-boundary-builder 2026f（ODbL 1.0，資料源自 OpenStreetMap），
-- 由 C 版 yeying 0.1.0 的 0.25 度網格索引匯出。詳見 安裝說明.md。
-- 安裝：在資料檔所在目錄執行  psql -d 資料庫 -v ON_ERROR_STOP=1 -f yeying_portable--0.1.0.sql

\set ON_ERROR_STOP 1
CREATE SCHEMA IF NOT EXISTS yeying_p;
SET search_path = yeying_p, pg_catalog;

-- ===== 資料表 =====
CREATE TABLE yeying_p.yeying_tz_name (
    tz_id int PRIMARY KEY,
    tzid  text NOT NULL UNIQUE
);
COMMENT ON TABLE yeying_p.yeying_tz_name IS '時區編號（依名稱字母序，C 排序）與 IANA 名稱';

CREATE TABLE yeying_p.yeying_tz_grid_run (
    cell_from int PRIMARY KEY,   -- 連續相同值的起始格號
    v         int NOT NULL       -- 低 14 位元 = 參考點時區（0 = 海洋），0x8000 = 格內有邊，0x4000 = 參考點重疊
);
COMMENT ON TABLE yeying_p.yeying_tz_grid_run IS '0.25 度網格（1440 x 720）以連續段壓縮；格號 = r * 1440 + c';

CREATE TABLE yeying_p.yeying_tz_edge (
    cell_id int NOT NULL,
    tz_id   int NOT NULL,
    nedges  int NOT NULL,
    e       float8[] NOT NULL    -- 每條邊 4 個數：x1, y1, x2, y2
);
COMMENT ON TABLE yeying_p.yeying_tz_edge IS '有邊格子內、依時區分組並裁切到格子的邊';

CREATE TABLE yeying_p.yeying_tz_overlap (
    cell_id int PRIMARY KEY,
    tz_ids  int[] NOT NULL
);
COMMENT ON TABLE yeying_p.yeying_tz_overlap IS '參考點同時落在多個時區的格子（爭議地區）';

CREATE TABLE yeying_p.yeying_tz_meta (
    key   text PRIMARY KEY,
    value text NOT NULL
);

\copy yeying_p.yeying_tz_name FROM 'data/yeying_p_tz_name.tsv'
\copy yeying_p.yeying_tz_grid_run FROM 'data/yeying_p_grid_run.tsv'
\copy yeying_p.yeying_tz_edge FROM 'data/yeying_p_edge.tsv'
\copy yeying_p.yeying_tz_overlap FROM 'data/yeying_p_overlap.tsv'
\copy yeying_p.yeying_tz_meta FROM 'data/yeying_p_meta.tsv'

CREATE INDEX yeying_tz_edge_cell_idx ON yeying_p.yeying_tz_edge (cell_id);
INSERT INTO yeying_p.yeying_tz_meta VALUES
  ('portable_version', 'yeying_portable 0.1.0'),
  ('portable_note', '由 C 版 yeying 0.1.0 的 yeying_tz_grid、yeying_tz_cell、yeying_tz_overlap 匯出；網格 0.25 度'),
  ('attribution', 'Timezone boundary data: timezone-boundary-builder (https://github.com/evansiroky/timezone-boundary-builder), release 2026f, licensed under ODbL 1.0; data derived from OpenStreetMap, (c) OpenStreetMap contributors, ODbL.');
ANALYZE yeying_p.yeying_tz_name;
ANALYZE yeying_p.yeying_tz_grid_run;
ANALYZE yeying_p.yeying_tz_edge;
ANALYZE yeying_p.yeying_tz_overlap;

-- ===== 太陽 =====
CREATE TYPE yeying_p.yeying_sun_t AS (
    sunrise    timestamptz,
    solar_noon timestamptz,
    sunset     timestamptz,
    day_length interval,
    status     text
);

-- C 的 fmod：向零取整的餘數
CREATE FUNCTION yeying_p.yeying__fmod(x float8, y float8) RETURNS float8
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
RETURN x - trunc(x / y) * y;

-- 太陽位置參數，內部用；回傳 jd、赤緯（度）、均時差（分）
CREATE FUNCTION yeying_p.yeying__solar(unix_secs float8,
    OUT jd float8, OUT decl float8, OUT eot float8)
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $f$
DECLARE
    t float8; l0 float8; m float8; ecc float8; c float8; true_long float8;
    omega float8; lambda float8; eps0 float8; eps float8; y float8; l0r float8; eotr float8;
BEGIN
    jd := unix_secs / 86400.0 + 2440587.5;
    t := (jd - 2451545.0) / 36525.0;
    l0 := yeying_p.yeying__fmod(280.46646 + t * (36000.76983 + t * 0.0003032), 360.0);
    m := 357.52911 + t * (35999.05029 - 0.0001537 * t);
    ecc := 0.016708634 - t * (0.000042037 + 0.0000001267 * t);
    c := sind(m) * (1.914602 - t * (0.004817 + 0.000014 * t))
       + sind(2 * m) * (0.019993 - 0.000101 * t)
       + sind(3 * m) * 0.000289;
    true_long := l0 + c;
    omega := 125.04 - 1934.136 * t;
    lambda := true_long - 0.00569 - 0.00478 * sind(omega);
    eps0 := 23.0 + (26.0 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60.0) / 60.0;
    eps := eps0 + 0.00256 * cosd(omega);
    decl := asind(sind(eps) * sind(lambda));
    y := tand(eps / 2.0);
    y := y * y;
    l0r := l0;
    eotr := y * sind(2 * l0r) - 2 * ecc * sind(m) + 4 * ecc * y * sind(m) * cosd(2 * l0r)
          - 0.5 * y * y * sind(4 * l0r) - 1.25 * ecc * ecc * sind(2 * m);
    eot := 4.0 * degrees(eotr);
END $f$;

CREATE FUNCTION yeying_p.yeying__cos_ha(lat float8, decl float8, zenith float8) RETURNS float8
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
RETURN cosd(zenith) / (cosd(lat) * cosd(decl)) - tand(lat) * tand(decl);

CREATE FUNCTION yeying_p.yeying__noon_near(lon float8, t0 float8) RETURNS float8
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $f$
DECLARE
    t float8 := t0; i int; eot float8; mm float8; st float8; delta float8;
BEGIN
    FOR i IN 0..3 LOOP
        SELECT s.eot INTO eot FROM yeying_p.yeying__solar(t) s;
        mm := yeying_p.yeying__fmod(t, 86400.0);
        IF mm < 0 THEN mm := mm + 86400.0; END IF;
        st := mm / 60.0 + 4.0 * lon + eot;
        delta := yeying_p.yeying__fmod(720.0 - st, 1440.0);
        IF delta < -720.0 THEN delta := delta + 1440.0;
        ELSIF delta >= 720.0 THEN delta := delta - 1440.0;
        END IF;
        t := t + delta * 60.0;
        EXIT WHEN abs(delta) < 1e-4;
    END LOOP;
    RETURN t;
END $f$;

-- 回傳事件時刻；若第一次迭代就超出範圍（不會發生於 noon 判定為 normal 時）回傳 NULL
CREATE FUNCTION yeying_p.yeying__sun_event(lat float8, lon float8, noon float8, zenith float8, sign int) RETURNS float8
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $f$
DECLARE
    eotn float8; eot float8; decl float8; t float8 := noon; i int;
    ch float8; ha float8; tn float8; tnew float8;
BEGIN
    SELECT s.eot INTO eotn FROM yeying_p.yeying__solar(noon) s;
    FOR i IN 0..4 LOOP
        SELECT s.decl, s.eot INTO decl, eot FROM yeying_p.yeying__solar(t) s;
        ch := yeying_p.yeying__cos_ha(lat, decl, zenith);
        IF ch > 1.0 OR ch < -1.0 THEN
            IF i = 0 THEN RETURN NULL; END IF;
            EXIT;
        END IF;
        ha := acosd(ch);
        tn := noon - (eot - eotn) * 60.0;
        tnew := tn + sign * 4.0 * ha * 60.0;
        IF abs(tnew - t) < 0.01 THEN
            t := tnew;
            EXIT;
        END IF;
        t := tnew;
    END LOOP;
    RETURN t;
END $f$;

CREATE FUNCTION yeying_p.yeying__tstz(t float8) RETURNS timestamptz
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
RETURN '2000-01-01 00:00:00+00'::timestamptz + round(((t - 946684800.0) * 1000000.0)::numeric)::bigint * interval '1 microsecond';

CREATE FUNCTION yeying_p.yeying_sun_core(lat float8, lon float8, anchor timestamptz, zenith float8)
RETURNS yeying_p.yeying_sun_t
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $f$
DECLARE
    la float8; noon float8; decl float8; ch float8;
    status int := 0; rise float8; sett float8; okr boolean; oks boolean;
    r yeying_p.yeying_sun_t;
BEGIN
    IF lat = 'NaN'::float8 OR lon = 'NaN'::float8 OR lat < -90.0 OR lat > 90.0 OR lon < -180.0 OR lon > 180.0 THEN
        RAISE EXCEPTION '經緯度超出範圍：緯度 %、經度 %', lat, lon
            USING ERRCODE = 'numeric_value_out_of_range', HINT = '緯度須在 -90 到 90，經度須在 -180 到 180。';
    END IF;
    IF zenith = 'NaN'::float8 OR zenith <= 0.0 OR zenith >= 180.0 THEN
        RAISE EXCEPTION '天頂角 % 不合理，須大於 0 且小於 180', zenith USING ERRCODE = 'invalid_parameter_value';
    END IF;
    IF NOT isfinite(anchor) THEN
        RAISE EXCEPTION '時間不可為 infinity' USING ERRCODE = 'datetime_field_overflow';
    END IF;
    la := lat;
    IF la > 89.999999 THEN la := 89.999999; END IF;
    IF la < -89.999999 THEN la := -89.999999; END IF;

    noon := yeying_p.yeying__noon_near(lon, extract(epoch FROM anchor)::float8);
    SELECT s.decl INTO decl FROM yeying_p.yeying__solar(noon) s;
    ch := yeying_p.yeying__cos_ha(la, decl, zenith);
    IF ch > 1.0 THEN status := 2;
    ELSIF ch < -1.0 THEN status := 1;
    END IF;

    r.solar_noon := yeying_p.yeying__tstz(noon);
    IF status = 0 THEN
        rise := yeying_p.yeying__sun_event(la, lon, noon, zenith, -1);
        sett := yeying_p.yeying__sun_event(la, lon, noon, zenith, +1);
    END IF;
    okr := rise IS NOT NULL;
    oks := sett IS NOT NULL;
    IF okr THEN r.sunrise := yeying_p.yeying__tstz(rise); END IF;
    IF oks THEN r.sunset := yeying_p.yeying__tstz(sett); END IF;
    IF okr AND oks THEN
        r.day_length := round(((sett - rise) * 1000000.0)::numeric)::bigint * interval '1 microsecond';
    ELSIF status = 1 THEN
        r.day_length := interval '24 hours';
    ELSIF status = 2 THEN
        r.day_length := interval '0';
    END IF;
    r.status := CASE WHEN status = 0 THEN CASE WHEN okr AND oks THEN 'normal' ELSE 'partial' END
                     WHEN status = 1 THEN 'polar_day' ELSE 'polar_night' END;
    RETURN r;
END $f$;

CREATE FUNCTION yeying_p.yeying_solar_params(ts timestamptz,
    OUT julian_day float8, OUT declination float8, OUT equation_of_time float8)
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $f$
BEGIN
    IF NOT isfinite(ts) THEN
        RAISE EXCEPTION '時間不可為 infinity' USING ERRCODE = 'datetime_field_overflow';
    END IF;
    SELECT s.jd, s.decl, s.eot INTO julian_day, declination, equation_of_time
    FROM yeying_p.yeying__solar(extract(epoch FROM ts)::float8) s;
END $f$;

CREATE FUNCTION yeying_p.yeying_zenith(kind text) RETURNS float8
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $f$
BEGIN
    CASE lower(kind)
        WHEN 'official', '官方', '日出日沒' THEN RETURN 90.833;
        WHEN 'civil', '民用' THEN RETURN 96;
        WHEN 'nautical', '航海' THEN RETURN 102;
        WHEN 'astronomical', '天文' THEN RETURN 108;
        ELSE RAISE EXCEPTION '不認得的種類：%', kind
            USING HINT = '可用 official（90.833）、civil（96）、nautical（102）、astronomical（108），或直接給天頂角數字。';
    END CASE;
END $f$;

CREATE FUNCTION yeying_p.yeying_mean_noon(lon float8, d date) RETURNS timestamptz
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
RETURN ((d::timestamp + interval '12 hours') - make_interval(secs => lon * 240.0)) AT TIME ZONE 'UTC';

CREATE FUNCTION yeying_p.yeying_sun(lat float8, lon float8, d date, kind text DEFAULT 'official') RETURNS yeying_p.yeying_sun_t
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
RETURN yeying_p.yeying_sun_core(lat, lon, yeying_p.yeying_mean_noon(lon, d), yeying_p.yeying_zenith(kind));

CREATE FUNCTION yeying_p.yeying_sun(lat float8, lon float8, d date, zenith float8) RETURNS yeying_p.yeying_sun_t
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
RETURN yeying_p.yeying_sun_core(lat, lon, yeying_p.yeying_mean_noon(lon, d), zenith);

CREATE FUNCTION yeying_p.yeying_sun_in_zone(lat float8, lon float8, d date, tz text, kind text DEFAULT 'official') RETURNS yeying_p.yeying_sun_t
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
RETURN yeying_p.yeying_sun_core(lat, lon, (d::timestamp + interval '12 hours') AT TIME ZONE tz, yeying_p.yeying_zenith(kind));

CREATE FUNCTION yeying_p.yeying_sunrise(lat float8, lon float8, d date, kind text DEFAULT 'official') RETURNS timestamptz
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE RETURN (yeying_p.yeying_sun(lat, lon, d, kind)).sunrise;
CREATE FUNCTION yeying_p.yeying_sunrise(lat float8, lon float8, d date, zenith float8) RETURNS timestamptz
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE RETURN (yeying_p.yeying_sun(lat, lon, d, zenith)).sunrise;
CREATE FUNCTION yeying_p.yeying_sunset(lat float8, lon float8, d date, kind text DEFAULT 'official') RETURNS timestamptz
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE RETURN (yeying_p.yeying_sun(lat, lon, d, kind)).sunset;
CREATE FUNCTION yeying_p.yeying_sunset(lat float8, lon float8, d date, zenith float8) RETURNS timestamptz
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE RETURN (yeying_p.yeying_sun(lat, lon, d, zenith)).sunset;
CREATE FUNCTION yeying_p.yeying_solar_noon(lat float8, lon float8, d date) RETURNS timestamptz
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE RETURN (yeying_p.yeying_sun(lat, lon, d, 'official')).solar_noon;
CREATE FUNCTION yeying_p.yeying_day_length(lat float8, lon float8, d date, kind text DEFAULT 'official') RETURNS interval
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE RETURN (yeying_p.yeying_sun(lat, lon, d, kind)).day_length;
CREATE FUNCTION yeying_p.yeying_day_length(lat float8, lon float8, d date, zenith float8) RETURNS interval
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE RETURN (yeying_p.yeying_sun(lat, lon, d, zenith)).day_length;
CREATE FUNCTION yeying_p.yeying_sun_status(lat float8, lon float8, d date, kind text DEFAULT 'official') RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE RETURN (yeying_p.yeying_sun(lat, lon, d, kind)).status;
CREATE FUNCTION yeying_p.yeying_sun_status(lat float8, lon float8, d date, zenith float8) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE RETURN (yeying_p.yeying_sun(lat, lon, d, zenith)).status;

-- ===== 時區 =====
CREATE FUNCTION yeying_p.yeying__ocean(lon float8) RETURNS text
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $f$
DECLARE n int := floor((lon + 7.5) / 15.0);
BEGIN
    IF n > 12 THEN n := 12; END IF;
    IF n < -12 THEN n := -12; END IF;
    IF n = 0 THEN RETURN 'Etc/GMT'; END IF;
    RETURN 'Etc/GMT' || CASE WHEN n > 0 THEN '-' ELSE '+' END || abs(n)::text;
END $f$;

-- 內部查詢：回傳 tzid、source、cell_id、候選數、候選編號
CREATE FUNCTION yeying_p.yeying__tz_lookup(lat float8, lon float8,
    OUT tzid text, OUT source text, OUT cell_id int, OUT candidates int, OUT cand int[])
LANGUAGE plpgsql STABLE STRICT PARALLEL SAFE AS $f$
DECLARE
    x float8 := lon; c int; rr int; cell int; gv int; center int;
    nref int[]; reftz int; i int; g record; k int; n int;
    x1 float8; y1 float8; x2 float8; y2 float8; xi float8; yi float8;
    cx float8; cy float8; xlo float8; xhi float8; ylo float8; yhi float8;
    cnt int; ref_in boolean; best int := 0; ncand int := 0; cs int[] := '{}';
    has boolean; groups int[];
BEGIN
    IF lat = 'NaN'::float8 OR lon = 'NaN'::float8 OR lat < -90.0 OR lat > 90.0 OR lon < -180.0 OR lon > 180.0 THEN
        RAISE EXCEPTION '經緯度超出範圍：緯度 %、經度 %', lat, lon
            USING ERRCODE = 'numeric_value_out_of_range', HINT = '緯度須在 -90 到 90，經度須在 -180 到 180。';
    END IF;
    IF x >= 180.0 THEN x := x - 360.0; END IF;
    c := floor((x + 180.0) / 0.25);
    rr := floor((lat + 90.0) / 0.25);
    IF c < 0 THEN c := 0; END IF;
    IF c >= 1440 THEN c := 1439; END IF;
    IF rr < 0 THEN rr := 0; END IF;
    IF rr >= 720 THEN rr := 719; END IF;
    cell := rr * 1440 + c;
    SELECT gr.v INTO gv FROM yeying_p.yeying_tz_grid_run gr WHERE gr.cell_from <= cell ORDER BY gr.cell_from DESC LIMIT 1;
    center := gv & 16383;
    cell_id := cell;

    IF (gv & 16384) <> 0 THEN
        SELECT o.tz_ids INTO nref FROM yeying_p.yeying_tz_overlap o WHERE o.cell_id = cell;
    ELSIF center <> 0 THEN
        nref := ARRAY[center];
    ELSE
        nref := '{}';
    END IF;

    IF (gv & 32768) = 0 THEN
        cs := nref;
        ncand := coalesce(array_length(cs, 1), 0);
        source := CASE WHEN ncand > 1 THEN 'ambiguous' WHEN ncand = 1 THEN 'polygon-uniform' ELSE 'ocean' END;
    ELSE
        cx := -180.0 + (c + 0.5) * 0.25 + 1.234567e-7;
        cy := -90.0 + (rr + 0.5) * 0.25 + 7.654321e-8;
        xlo := least(cx, x); xhi := greatest(cx, x);
        ylo := least(cy, lat); yhi := greatest(cy, lat);
        groups := '{}';
        FOR g IN SELECT ed.tz_id, ed.e FROM yeying_p.yeying_tz_edge ed WHERE ed.cell_id = cell ORDER BY ed.tz_id LOOP
            groups := groups || g.tz_id;
            cnt := 0;
            n := coalesce(array_length(g.e, 1), 0);
            k := 1;
            WHILE k < n LOOP
                x1 := g.e[k]; y1 := g.e[k+1]; x2 := g.e[k+2]; y2 := g.e[k+3];
                IF (y1 > cy) <> (y2 > cy) THEN
                    xi := x1 + (cy - y1) * (x2 - x1) / (y2 - y1);
                    IF xi > xlo AND xi <= xhi THEN cnt := cnt + 1; END IF;
                END IF;
                IF (x1 > x) <> (x2 > x) THEN
                    yi := y1 + (x - x1) * (y2 - y1) / (x2 - x1);
                    IF yi > ylo AND yi <= yhi THEN cnt := cnt + 1; END IF;
                END IF;
                k := k + 4;
            END LOOP;
            ref_in := g.tz_id = ANY (nref);
            IF ref_in <> ((cnt & 1) = 1) THEN
                IF NOT (g.tz_id = ANY (cs)) THEN cs := cs || g.tz_id; ncand := ncand + 1; END IF;
            END IF;
        END LOOP;
        FOREACH reftz IN ARRAY nref LOOP
            has := reftz = ANY (groups);
            IF NOT has AND NOT (reftz = ANY (cs)) THEN cs := cs || reftz; ncand := ncand + 1; END IF;
        END LOOP;
        source := CASE WHEN ncand > 1 THEN 'ambiguous' WHEN ncand = 1 THEN 'polygon' ELSE 'ocean' END;
    END IF;

    candidates := ncand;
    cand := cs;
    IF ncand = 0 THEN
        tzid := yeying_p.yeying__ocean(lon);
    ELSE
        SELECT min(u) INTO best FROM unnest(cs) u;
        SELECT nm.tzid INTO tzid FROM yeying_p.yeying_tz_name nm WHERE nm.tz_id = best;
    END IF;
END $f$;

CREATE FUNCTION yeying_p.yeying_timezone(lat float8, lon float8) RETURNS text
LANGUAGE sql STABLE STRICT PARALLEL SAFE
RETURN (yeying_p.yeying__tz_lookup(lat, lon)).tzid;

CREATE FUNCTION yeying_p.yeying_timezone_detail(lat float8, lon float8,
    OUT tzid text, OUT source text, OUT cell_id int, OUT candidates int)
LANGUAGE plpgsql STABLE STRICT PARALLEL SAFE AS $f$
DECLARE l record;
BEGIN
    SELECT * INTO l FROM yeying_p.yeying__tz_lookup(lat, lon);
    tzid := l.tzid; source := l.source; cell_id := l.cell_id; candidates := l.candidates;
END $f$;

CREATE FUNCTION yeying_p.yeying_timezones(lat float8, lon float8) RETURNS text[]
LANGUAGE plpgsql STABLE STRICT PARALLEL SAFE AS $f$
DECLARE l record;
BEGIN
    SELECT * INTO l FROM yeying_p.yeying__tz_lookup(lat, lon);
    IF l.candidates = 0 THEN RETURN ARRAY[l.tzid]; END IF;
    RETURN ARRAY(SELECT nm.tzid FROM yeying_p.yeying_tz_name nm WHERE nm.tz_id = ANY (l.cand) ORDER BY nm.tz_id);
END $f$;

CREATE FUNCTION yeying_p.yeying_tz_build(cell_deg float8 DEFAULT 0.25) RETURNS text
LANGUAGE plpgsql VOLATILE STRICT PARALLEL UNSAFE AS $f$
BEGIN
    IF cell_deg <> 0.25 THEN
        RAISE EXCEPTION '可攜版的時區索引是預先建好的 0.25 度網格，不能用 % 度重建', cell_deg;
    END IF;
    RETURN '可攜版使用預先建好的 0.25 度網格索引，不需要重建';
END $f$;

CREATE FUNCTION yeying_p.yeying_tz_cache_stats(OUT loaded bool, OUT cell_deg float8, OUT grid_bytes bigint,
    OUT cells_loaded bigint, OUT edge_bytes bigint, OUT lookups bigint, OUT ambiguous bigint, OUT load_ms float8)
LANGUAGE sql STABLE PARALLEL RESTRICTED AS $f$
    SELECT true, 0.25::float8, pg_total_relation_size('yeying_p.yeying_tz_grid_run'),
           (SELECT count(DISTINCT cell_id) FROM yeying_p.yeying_tz_edge),
           pg_total_relation_size('yeying_p.yeying_tz_edge'),
           NULL::bigint, NULL::bigint, 0::float8
$f$;

CREATE FUNCTION yeying_p.yeying_tz_cache_reset() RETURNS bool
LANGUAGE sql VOLATILE PARALLEL RESTRICTED
RETURN false;

-- ===== 帶時區的當地時間 =====
CREATE FUNCTION yeying_p.yeying_utc_offset(ts timestamptz, tz text) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
RETURN (
    SELECT CASE WHEN s < 0 THEN '-' ELSE '+' END
        || lpad((abs(s) / 3600)::text, 2, '0')
        || CASE WHEN abs(s) % 3600 = 0 THEN ''
                ELSE ':' || lpad((abs(s) % 3600 / 60)::text, 2, '0') END
    FROM (SELECT extract(epoch FROM (ts AT TIME ZONE tz) - (ts AT TIME ZONE 'UTC'))::int AS s) x
);

CREATE FUNCTION yeying_p.yeying_format_local(ts timestamptz, tz text) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
RETURN to_char(date_trunc('second', (ts AT TIME ZONE tz) + interval '0.5 second'), 'YYYY-MM-DD HH24:MI:SS') || yeying_p.yeying_utc_offset(ts, tz) || ' ' || tz;

CREATE TYPE yeying_p.yeying_local_sun_t AS (
    tz               text,
    utc_offset       text,
    sunrise          timestamptz,
    solar_noon       timestamptz,
    sunset           timestamptz,
    day_length       interval,
    status           text,
    sunrise_local    text,
    solar_noon_local text,
    sunset_local     text
);

CREATE FUNCTION yeying_p.yeying_local_sun(lat float8, lon float8, d date, kind text DEFAULT 'official')
RETURNS yeying_p.yeying_local_sun_t
LANGUAGE plpgsql STABLE STRICT PARALLEL SAFE AS $f$
DECLARE
    z text := yeying_p.yeying_timezone(lat, lon);
    s yeying_p.yeying_sun_t;
    r yeying_p.yeying_local_sun_t;
BEGIN
    s := yeying_p.yeying_sun_core(lat, lon, (d::timestamp + interval '12 hours') AT TIME ZONE z, yeying_p.yeying_zenith(kind));
    r.tz := z;
    r.utc_offset := yeying_p.yeying_utc_offset(s.solar_noon, z);
    r.sunrise := s.sunrise;
    r.solar_noon := s.solar_noon;
    r.sunset := s.sunset;
    r.day_length := s.day_length;
    r.status := s.status;
    r.sunrise_local := yeying_p.yeying_format_local(s.sunrise, z);
    r.solar_noon_local := yeying_p.yeying_format_local(s.solar_noon, z);
    r.sunset_local := yeying_p.yeying_format_local(s.sunset, z);
    RETURN r;
END $f$;

RESET search_path;
