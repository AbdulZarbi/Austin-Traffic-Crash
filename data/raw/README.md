# Raw data

The raw crash file is **not committed**. It's large and it changes daily, so
`scripts/01_download.R` rebuilds it from the City of Austin open data portal and
saves it to `data/raw/large/`, which is gitignored.

| Item | Value |
|---|---|
| Dataset | Austin Crash Report Data - Crash Level Records |
| Portal ID | [`y2wy-tgr5`](https://data.austintexas.gov/d/y2wy-tgr5) |
| Publisher | City of Austin, data.austintexas.gov (the same data behind the Vision Zero Viewer) |
| Upstream source | TxDOT Crash Records Information System (CRIS), from peace officer crash reports |
| Coverage | Crashes inside current City of Austin full-purpose limits. The portal text says "last ten years", but the 2026-11-28 download runs from 2010-01-01 to 2026-11-13 (about a 2-week lag) |
| License | Public domain ([City of Austin Open Data Terms of Use](https://data.austintexas.gov/stories/s/ranj-cccq)) |
| Grain | One row per crash |

`01_download.R` also writes `download_manifest.csv` here. It records the portal's
"last updated" time, the download date, row and column counts, flagged rows
(`is_deleted`, `is_temp_record`), the date range and the file's md5, so every number
in the README can be traced to one specific pull of the data.

## Severity codes (`crash_sev_id`)

These are taken from the portal's column description: the most severe injury
to any one person in the crash.

| Code | Label |
|---|---|
| 0 | Unknown |
| 1 | Incapacitating injury |
| 2 | Non-incapacitating injury |
| 3 | Possible injury |
| 4 | Killed |
| 5 | Not injured |
