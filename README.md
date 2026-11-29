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
| 2 | `scripts/02_clean.R` | Parses dates and times, labels severity from the portal codes, handles deleted and temporary records |
| 3 | `sql/03_load_mysql.sql` | Loads the clean table into MySQL |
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

## How to reproduce

_Steps will be filled in as the scripts land._

1. Clone this repo and open `Austin_Traffic_Crash.Rproj` in RStudio.
2. Run the scripts in `scripts/` in number order.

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
- [ ] 1. Download
- [ ] 2. Clean
- [ ] 3. Load to MySQL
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
