# First draft (August 2025): archived

This is my first exploration of the Austin crash data. It's kept here for
history only. **It is not part of the pipeline, and its results should not be
reused.** The rebuild in `scripts/` replaces it.

Known problems, fixed in the rebuild:

- **Wrong severity labels.** It mapped `crash_sev_id` 1 to "Fatal". The
  portal defines **4 = Killed** and 1 = Incapacitating injury
  (see `data/raw/README.md`).
- It read the CSV from `~/Downloads` and used `setwd()` with a full path,
  so nobody else could rerun it.
- `paste(Austin_Crash, Crash.timestamp)` pasted the whole data frame
  instead of one column. `wday(lable = TRUE)` is a typo, so it returned
  weekday numbers instead of names.

The plots (`hist_comprehensive_cost.png`, `scatter_speed_limit_vs_cost.png`)
are raw base-R output, kept unedited.
