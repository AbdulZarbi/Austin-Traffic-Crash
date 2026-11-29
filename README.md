# Austin Traffic Crashes: Where and When People Are Killed or Seriously Hurt

> **Status: rebuild in progress.** This repo is being rebuilt step by step
> (one pull request per step). The findings, figures and dashboard link will be
> added once the analysis is done and checked.

**Question:** Where and when do crashes that kill or seriously injure people
happen in Austin, and has that changed since the city adopted Vision Zero
in 2016?

`R` · `MySQL` · `Tableau Public` · `Quarto`

## Key findings

_To come after the analysis (step 5). Each finding will give a number, the
date range and the filters used._

## Dashboard

_Tableau Public link to come (step 7)._

## Data

| Item | Value |
|---|---|
| Dataset | [Austin Crash Report Data - Crash Level Records](https://data.austintexas.gov/d/y2wy-tgr5) (`y2wy-tgr5`) |
| Source | City of Austin open data, built from TxDOT CRIS peace officer crash reports |
| Coverage | City of Austin full-purpose limits, all public safety jurisdictions (not only APD). Download of 2026-11-28: crashes from 2010-01-01 through 2026-11-13 (the portal lags about 2 weeks) |
| License | Public domain ([City of Austin Open Data Terms of Use](https://data.austintexas.gov/stories/s/ranj-cccq)) |
| Grain | One row per crash |

More detail, including the severity codes, is in [`data/raw/README.md`](data/raw/README.md).

## Method

_Planned pipeline. Each script will be added in its own pull request._

| Step | Script | What it does |
|---|---|---|
| 1 | `scripts/01_download.R` | Downloads the full dataset through the portal API and writes a download manifest |
| 2 | `scripts/02_clean.R` | One row per crash with real types. Austin local date, hour and weekday (checked against the UTC column). Severity labels from the portal codes. Fatal / serious / KSI flags counted from people (`death_cnt`, `sus_serious_injry_cnt`), plus KSI by pedestrian, bicycle, motorcycle and micromobility. Flags temporary records and the 43 crashes coded Killed with no death recorded. Rows kept and flagged at each step are in `data/clean/clean_log.csv` |
| 3 | `sql/03_load_mysql.sh` + `.sql` | Loads the clean table into MySQL (schema `austin_crash`, table `crashes`, plus the clean log). Explicit types: local `DATETIME`, `BOOLEAN` flags, exact `DECIMAL` coordinates, UTF-8 text. Stops if MySQL raised any warning while loading, or if row counts and KSI / fatal / death totals differ from `clean_log.csv`. The new tables replace the old ones only after every check passes |
| 4 | `scripts/04_validate.R` | Checks row counts and totals against the portal |
| 5 | `scripts/05_analysis.R` | Killed or seriously injured (KSI) crashes by year, hour and weekday, corridor, and pedestrian or cyclist involvement; rates per 100,000 residents |
| 6 | `scripts/06_figures.R` | Figures for this README |
| 7 | `scripts/07_tableau_export.R` | Tidy extract for the Tableau Public map |

## Limitations

_To be written with the findings. Known so far:_

- Police-reported crashes only. Minor crashes with no report are missing.
- The latest two weeks or so are not yet in the data, and recent records can
  still change as reports are reviewed.
- Coverage follows *current* city limits, so areas annexed during the period
  count for all years.
- **Fatal crash** here means at least one person recorded killed (`death_cnt > 0`):
  1,341 crashes and 1,415 people in the 2026-11-28 download. The portal's crash
  severity code marks 1,384 crashes as Killed, but 43 of them record no death,
  so they are not counted as fatal (they're flagged `sev_death_mismatch`).
- 3 temporary records are police-reported fatal crashes that aren't in TxDOT CRIS
  yet. They are kept. One of them dates from January 2018.
- Speed limit is not reported for about 22% of crashes, and how it's coded changes
  over the years (0 in 2010–2014, -1 from 2012 on).
- 2026 is a partial year (data through 2026-11-13), and its last weeks are likely
  undercounted while reports are still coming in.

## How to reproduce

_Steps will be filled in as the scripts land._

1. Clone this repo and open `Austin_Traffic_Crash.Rproj` in RStudio.
2. Run the scripts in `scripts/` in number order. `01_download.R` takes about
   1½ minutes; `02_clean.R` about 10 seconds.
3. Optional MySQL copy (MySQL 8.0.17 or later, server setting `local_infile` ON). In a
   terminal at the project root:

   ```bash
   bash sql/03_load_mysql.sh
   ```

   The wrapper unzips the clean file and checks its md5 and column order. It then runs
   `sql/03_load_mysql.sql`, which asks for your MySQL password. The whole run takes about
   5 seconds and ends with a summary table and `all checks PASS`.

## Repository layout

```
Austin_Traffic_Crash/
├── README.md
├── data/
│   ├── raw/          # download manifest + data notes (full file gitignored)
│   └── clean/        # cleaned tables
├── scripts/          # numbered R scripts, run in order
├── sql/              # MySQL load script (step 3)
├── output/
│   ├── figures/
│   └── tables/
├── reports/          # Quarto report
├── archive/          # first draft from 2025, kept for history (not used)
└── LICENSE
```

## Status

- [x] 0. Repo structure, license, data notes
- [x] 1. Download
- [x] 2. Clean
- [x] 3. Load to MySQL
- [ ] 4. Validate
- [ ] 5. Analysis
- [ ] 6. Figures
- [ ] 7. Tableau Public map
- [ ] README findings and limitations

## License

Code: [MIT](LICENSE). Data: City of Austin, public domain (see the Data section above).

## Author

Abdul Zarbi, Data Analyst, Austin, TX ·
[abdulzarbi.com](https://abdulzarbi.com) ·
[GitHub](https://github.com/AbdulZarbi) ·
[Tableau Public](https://public.tableau.com/app/profile/abdul.zarbi)
