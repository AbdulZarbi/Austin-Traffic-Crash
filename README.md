# Austin Traffic Crashes: Where and When People Are Killed or Seriously Hurt

> **Status: rebuild in progress.** This repo is being rebuilt step by step,
> one pull request per step. The findings, rates per resident and figures are
> below. The crash counts behind them are checked against the City of Austin open
> data portal. The map extract for Tableau is ready, and the Tableau Public
> dashboard link comes next.

**Question:** Where and when do crashes that kill or seriously injure people
happen in Austin, and has that changed since the city adopted Vision Zero
in 2016?

`R` · `MySQL` · `Tableau Public` · `Quarto`

## Key findings

Police-reported crashes inside current City of Austin limits, one row per crash,
data through 2026-11-13 (download of 2026-11-28). Years are Austin local time; 2026
is partial and left out. "Before" is 2010–2015, "after" is 2021–2025 unless stated;
2016, the year the Vision Zero Action Plan was adopted, is shown on its own.
Austin's population grew 24% from 2010 to 2025, so the main trends are also given
per 100,000 residents (Census Bureau estimates). Numbers come from
[`output/tables/`](output/tables/), mainly `analysis_summary.csv` and `rates_summary.csv`.

![Fatal and serious-injury crashes per 100,000 residents by year, 2010-2025](output/figures/fig1_fatal_serious_rates_by_year.png)

1. **Fatal crashes went up by half.** They rose from 65 a year in 2010–2015 to
   97 a year in 2021–2025 (+50%). That's 69.5 people killed a year before and 103.4
   after. Every year from 2021 to 2025 (86–111 fatal crashes) is above every year
   from 2010 to 2014 (48–73); 2015, Austin's worst year before Vision Zero, had 93.
   Population growth explains only part of it: per 100,000 residents, fatal crashes
   rose about 30%, from 7.6 a year in 2010–2015 to 9.9 in 2021–2025.
2. **Serious-injury crashes were flat.** They averaged 430 a year in 2010–2015 and
   430 a year in 2021–2024. Because the city grew, the rate per 100,000 residents
   fell 13% (50.2 to 43.7, 2010–2015 vs 2021–2024), but that drop is within normal
   year-to-year swings. 2025 is lower again (285), which looks like a change in how
   injuries are coded, not a real drop (see Limitations).
3. **More than half of fatal crashes happen at night.** From 2021 to 2025, crashes between 8 pm and
   5 am (clock time) were 28% of all crashes but 39% of KSI crashes and 56% of
   fatal crashes. This isn't new: in 2010–2015 the shares were 25%, 36% and 55%.
4. **Pedestrians are a growing share of the dead.** They were 38% of the people
   killed in 2021–2025 (195 of 517), up from 29% in 2010–2015 (122 of 417).
   Pedestrian deaths per 100,000 residents rose by about two thirds, from 2.4 a year
   to 4.0, while deaths of everyone else rose 14%. 2025 was lower (3.0), so one more
   year will show whether that is a turn or a dip.
5. **IH 35 stands out.** IH 35, counting its main lanes, service roads and
   ramps, had 372 KSI crashes in 2021–2025. That's 15% of the city total, with
   101 fatal crashes and 114 people killed. About 50 more have an IH 35 address
   but were filed under another street, most of them at an intersection. The next highest are Lamar
   (115) and MoPac (112). Some named roads are sections of highways: Research Blvd
   and Ed Bluestein are US 183, and Ben White is US 290 / SH 71. Grouped by highway
   number, US 290 / SH 71 (214) and US 183 (179) come second and third.

| Who | Where |
|---|---|
| ![Pedestrian deaths per 100,000 residents by year](output/figures/fig2_pedestrian_deaths_by_year.png) | ![Top 10 streets by KSI crashes, 2021-2025](output/figures/fig4_top_corridors_ksi_2021_2025.png) |

![KSI crashes by weekday and hour, 2021-2025](output/figures/fig3_ksi_weekday_hour_2021_2025.png)

These are comparisons over time, not cause and effect: they don't separate
Vision Zero from other trends, such as the rise in traffic deaths seen across the
US after 2020.

## Dashboard

_Tableau Public link to come._ The dashboard will be built from
[`output/tables/tableau_ksi_crashes_2010_2025.csv`](output/tables/tableau_ksi_crashes_2010_2025.csv).
The file has one row per crash that killed or seriously injured someone, 2010–2025:
7,976 crashes in all. Of these, 28 have no location. They are left off the map
but kept in the totals. The columns are listed at the top of `scripts/07_tableau_export.R`.
To check the dashboard, filter to 2021–2025. It should show 2,448 KSI crashes,
487 fatal crashes, 372 crashes filed under IH 35 and 195 pedestrians killed
(the sum of `pedestrians_killed`, which counts people, not crashes).

## Data

| Item | Value |
|---|---|
| Dataset | [Austin Crash Report Data - Crash Level Records](https://data.austintexas.gov/d/y2wy-tgr5) (`y2wy-tgr5`) |
| Source | City of Austin open data, built from TxDOT CRIS peace officer crash reports |
| Coverage | City of Austin full-purpose limits, all public safety jurisdictions (not only APD). Download of 2026-11-28: crashes from 2010-01-01 through 2026-11-13 (the portal lags about 2 weeks) |
| License | Public domain ([City of Austin Open Data Terms of Use](https://data.austintexas.gov/stories/s/ranj-cccq)) |
| Grain | One row per crash |
| Population | U.S. Census Bureau city estimates for July 1 of each year (public domain): [2010–2020 intercensal](https://www2.census.gov/programs-surveys/popest/datasets/2010-2020/intercensal/cities/) for 2010–2019, [Vintage 2025](https://www2.census.gov/programs-surveys/popest/datasets/2020-2025/cities/totals/) for 2020–2025. Files and md5s in [`data/raw/census_manifest.csv`](data/raw/census_manifest.csv) |

More detail, including the severity codes, is in [`data/raw/README.md`](data/raw/README.md).

## Method

_Planned pipeline. Each script will be added in its own pull request._

| Step | Script | What it does |
|---|---|---|
| 1 | `scripts/01_download.R` | Downloads the full dataset through the portal API and writes a download manifest |
| 2 | `scripts/02_clean.R` | One row per crash with real types. Austin local date, hour and weekday (checked against the UTC column). Severity labels from the portal codes. Fatal / serious / KSI flags counted from people (`death_cnt`, `sus_serious_injry_cnt`), plus KSI by pedestrian, bicycle, motorcycle and micromobility. Flags temporary records and the 43 crashes coded Killed with no death recorded. Rows kept and flagged at each step are in `data/clean/clean_log.csv` |
| 3 | `sql/03_load_mysql.sh` + `.sql` | Loads the clean table into MySQL (schema `austin_crash`, table `crashes`, plus the clean log). Explicit types: local `DATETIME`, `BOOLEAN` flags, exact `DECIMAL` coordinates, UTF-8 text. Stops if MySQL raised any warning while loading, or if row counts and KSI / fatal / death totals differ from `clean_log.csv`. The new tables replace the old ones only after every check passes |
| 4 | `scripts/04_validate.R` | Checks the clean table against the portal by a second route: the portal's own server counts crashes, KSI and fatal crashes, people killed and seriously injured, pedestrians killed, severity code 4 and temporary records for each year (SoQL queries), and R counts the same from the clean file. It also checks all 168 weekday × hour cells of the published heatmap table against the portal. On the 2026-11-27 version every measure matches in all 17 years, and every cell matches. If the portal has refreshed since the download, it writes the differences to a temporary file instead of stopping. Results in `output/tables/portal_validation.csv` and `portal_validation_weekday_hour.csv` |
| 5 | `scripts/05_analysis.R` | Killed or seriously injured (KSI) crashes by year and by period before and after 2016. People killed or seriously injured by travel mode. KSI crashes by weekday × hour and by corridor for 2021–2025. Corridors come from cleaning the reported street name: directions and suffixes dropped, highway spellings merged, and the street in `address_display` used when the officer wrote "NOT REPORTED" or only a direction such as "NB" or "SVRD SB" (rules in `scripts/lib/corridors.R`, shared with step 7). Checks totals against `clean_log.csv` and writes six tables to `output/tables/` |
| 5b | `scripts/05b_rates.R` | Downloads Austin's population from the Census Bureau and turns the step 5 counts into rates per 100,000 residents, by year and by period. A period's rate is its total count divided by its total person-years. Checks that the county parts of Austin add up to the city total and that the step 5 tables come from the same data pull |
| 6 | `scripts/06_figures.R` | The four figures in this README (ggplot2 + patchwork), saved to `output/figures/`. Every plotted value is in the step 5 and 5b tables, which act as each figure's data table. Checks that all inputs come from the same data pull and that the period averages drawn match `vision_zero_period_rates.csv` |
| 7 | `scripts/07_tableau_export.R` | The extract for the Tableau Public dashboard: one row per KSI crash, 2010–2025, with date, hour, period, severity, who was hurt (pedestrian, bicycle, motorcycle, micromobility), corridor, address and coordinates. It uses the same definitions as step 5, and the corridor rules are shared in `scripts/lib/corridors.R`. As a check, it rebuilds step 5's tables from the extract (by year, pedestrians killed, weekday × hour and every corridor) and stops before writing if any number differs |

## Limitations

- **Rates are per resident.** Commuters and visitors drive in Austin too, and
  how much people drive (vehicle miles) isn't in these rates. The population is the
  Census estimate for July 1, so it's an estimate, not a count. There is no
  estimate for 2026 yet, so the partial year has no rate.
- **Same area for crashes and residents.** The crash data covers current city
  limits for every year. Each Census series is also rebuilt on one recent set of
  limits (2020 limits for 2010–2019, 2025 limits for 2020–2025), so the 2010 figure
  (805,468) already includes areas annexed later; the 2010 Census itself counted
  790,390 inside the limits of the time. Where the two series meet, April 2020 has
  961,889 people on 2020 limits and 958,151 on 2025 limits (0.4% apart; the second
  figure also includes corrections to the Census count). That small gap makes the
  2010–2015 rates about 0.4% low.
- **2025 serious injuries.** The number of people seriously injured falls by about
  a quarter in 2025 (420 to 307) while deaths don't. In the same year, crashes coded
  "incapacitating" shrink and "non-incapacitating" grow. That looks like a change
  in injury coding, so fatal and serious numbers are reported separately, and the
  serious-injury comparison uses 2021–2024. For every crash with a
  non-incapacitating injury, 2025 has 0.10 serious-injury crashes, below every
  earlier year (0.13–0.18). 2023 and 2024 (0.15 and 0.14) are back in the
  2010–2020 range after a high 2021–2022, so the shift looks limited to 2025.
- **Total crashes fell** (13,897 a year in 2010–2015, 12,798 in 2021–2025) while
  KSI crashes didn't. That suggests fewer minor crashes are being reported. Any
  "share of all crashes" depends on it.
- **"Night" means clock hours** (8 pm to 4:59 am), not darkness: sunset moves with
  the season. In the weekday × hour table, hours 0–4 sit on the next calendar day,
  so 1 am Saturday is Friday night.
- **Corridor counts come from the street the officer reported.** A crash at an
  intersection counts for one street only, and long roads rank high partly
  because they are long.
- Police-reported crashes only. Minor crashes with no report are missing.
- The latest two weeks or so are not yet in the data, and recent records can
  still change as reports are reviewed.
- **Fatal crash** here means at least one person recorded killed (`death_cnt > 0`):
  1,341 crashes and 1,415 people in the 2026-11-28 download. The portal's crash
  severity code marks 1,384 crashes as Killed, but 43 of them record no death,
  so they are not counted as fatal (they're flagged `sev_death_mismatch`).
- 3 temporary records are police-reported fatal crashes that aren't in TxDOT CRIS
  yet. They are kept. One of them dates from January 2018; none falls in 2021–2025.
- Speed limit is not reported for about 22% of crashes, and how it's coded changes
  over the years (0 in 2010–2014, -1 from 2012 on).
- 2026 is a partial year (data through 2026-11-13), and its last weeks are likely
  undercounted while reports are still coming in.

## How to reproduce

_Steps will be filled in as the scripts land._

1. Clone this repo and open `Austin_Traffic_Crash.Rproj` in RStudio.
2. Run the scripts in `scripts/` in number order. `01_download.R` takes about
   1½ minutes; `02_clean.R` about 10 seconds; `04_validate.R`, `05_analysis.R`,
   `05b_rates.R`, `06_figures.R` and `07_tableau_export.R` a few seconds each (`04_validate.R` queries the
   portal; `05b_rates.R` downloads about 10 MB from the Census Bureau the first time).
   Step 5 reads the clean file directly, so the MySQL copy (next step) is optional.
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
│   └── lib/          # helpers sourced by the scripts (corridor rules)
├── sql/              # MySQL load script (step 3)
├── output/
│   ├── figures/
│   └── tables/       # analysis results (small CSVs, committed)
├── reports/          # Quarto report
├── archive/          # first draft from 2025, kept for history (not used)
└── LICENSE
```

## Status

- [x] 0. Repo structure, license, data notes
- [x] 1. Download
- [x] 2. Clean
- [x] 3. Load to MySQL
- [x] 4. Validate against the portal
- [x] 5. Analysis: counts by year, period, mode, weekday × hour and corridor
- [x] 5b. Rates per 100,000 residents (Census population)
- [x] 6. Figures
- [x] 7. Tableau extract (`output/tables/tableau_ksi_crashes_2010_2025.csv`)
- [ ] 7b. Tableau Public dashboard (built in Tableau Public, linked here)
- [ ] README findings and limitations (findings, rates and figures in; final pass after the dashboard)

## License

Code: [MIT](LICENSE). Data: City of Austin, public domain (see the Data section above).

## Author

Abdul Zarbi, Data Analyst, Austin, TX ·
[abdulzarbi.com](https://abdulzarbi.com) ·
[GitHub](https://github.com/AbdulZarbi) ·
[Tableau Public](https://public.tableau.com/app/profile/abdul.zarbi)
