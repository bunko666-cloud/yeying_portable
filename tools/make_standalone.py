#!/usr/bin/env python3
"""由 yeying_portable--0.1.0.sql 與 data/ 產生資料內嵌的單一 SQL 檔。

用法：python3 tools/make_standalone.py yeying_portable--0.1.0.sql 輸出.sql
邊資料須先解開：xz -dk data/yeying_p_edge.tsv.xz
"""
import sys

FILES = {
    "yeying_tz_name": "data/yeying_p_tz_name.tsv",
    "yeying_tz_grid_run": "data/yeying_p_grid_run.tsv",
    "yeying_tz_edge": "data/yeying_p_edge.tsv",
    "yeying_tz_overlap": "data/yeying_p_overlap.tsv",
    "yeying_tz_meta": "data/yeying_p_meta.tsv",
}


def main() -> None:
    src, out = sys.argv[1], sys.argv[2]
    n = 0
    with open(src, encoding="utf-8") as f, open(out, "w", encoding="utf-8") as o:
        for line in f:
            if line.startswith("\\copy "):
                parts = line.split()
                tbl = parts[1]
                fn = parts[3].strip("'")
                if FILES[tbl.split(".")[1]] != fn:
                    raise SystemExit(f"unexpected copy: {line}")
                o.write(f"-- 資料內嵌：{fn}\n")
                o.write(f"COPY {tbl} FROM stdin;\n")
                with open(fn, encoding="utf-8") as d:
                    for dl in d:
                        if dl.startswith("\\"):
                            raise SystemExit(f"data line starts with backslash in {fn}")
                        o.write(dl)
                o.write("\\.\n")
                n += 1
            elif line.startswith("-- 安裝："):
                o.write("-- 單一檔案版：資料已內嵌，直接執行  psql -d 資料庫 -v ON_ERROR_STOP=1 -f yeying-portable-0.1.0-standalone.sql\n")
            else:
                o.write(line)
    if n != len(FILES):
        raise SystemExit(f"embedded {n} files, expected {len(FILES)}")
    print(f"embedded {n} data files into {out}")


if __name__ == "__main__":
    main()
