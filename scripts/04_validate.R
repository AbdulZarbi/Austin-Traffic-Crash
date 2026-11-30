# 04_validate.R
# Checks the clean crash table against the portal itself, by a second, independent route.
#
# Our numbers come from: download every row (01) -> clean and type them in R (02) -> count.
# Here the portal's own server does the counting (SoQL aggregate queries), so the check
# does not reuse any of our paging, parsing, time-zone or flag code. If both routes give the
# same totals for every year, the download and cleaning lost, duplicated or misdated nothing.
#
# Input  : data/clean/austin_crashes_clean.csv.gz (02_clean.R), data/clean/clean_log.csv,
#          data/raw/download_manifest.csv (01_download.R), the portal API (no key needed),
#          output/tables/ksi_by_weekday_hour_2021_2025.csv (05_analysis.R, committed)
# Output : output/tables/portal_validation.csv  one row per year x measure (plus "all years"):
#          clean file vs portal, and the difference
#          output/tables/portal_validation_weekday_hour.csv  the published heatmap table vs
#          the portal, cell by cell (KSI and fatal crashes, 2021-2025)
#
# Measures, defined the same way on both sides (fatal / KSI from people counts, as in 02):
#   crashes, KSI crashes (death_cnt > 0 or sus_serious_injry_cnt > 0), fatal crashes
#   (death_cnt > 0), people killed, people seriously injured, pedestrians killed, crashes
#   with severity code 4 ("Killed"), temporary records. Year = crash_timestamp_ct (Austin
#   local time) on both sides. Rows flagged is_deleted are left out on both sides.
#
# If the version is the same as our download's, any difference stops the script (nothing is
# written). If the portal has refreshed since, differences are expected: the script writes the
# comparison to a temporary file (the committed result stays a check of the version the
# analysis used) and only stops if the crash totals differ by more than 1%.
#
# Run from the project root after 02_clean.R (open the .Rproj in RStudio, then Source).

library(readr)
library(dplyr)
library(tidyr)
library(jsonlite)

if (!file.exists("Austin_Traffic_Crash.Rproj")) {
  stop("Run this from the project root (the folder with the .Rproj file).")
}

dataset_id    <- "y2wy-tgr5"
portal        <- "https://data.austintexas.gov"
clean_gz      <- file.path("data", "clean", "austin_crashes_clean.csv.gz")
log_csv       <- file.path("data", "clean", "clean_log.csv")
manifest_path <- file.path("data", "raw", "download_manifest.csv")
out_csv       <- file.path("output", "tables", "portal_validation.csv")
measures <- c("crashes", "ksi_crashes", "fatal_crashes", "people_killed",
              "people_seriously_injured", "pedestrians_killed", "sev_code_killed_crashes",
              "temp_records")

if (!file.exists(clean_gz)) stop(clean_gz, " not found. Run scripts/02_clean.R first.")

# ---- 1. Our side: count the clean file --------------------------------------------------
count_cols <- c("death_cnt", "sus_serious_injry_cnt", "pedestrian_death_count", "crash_sev_id")
crashes <- read_csv(
  clean_gz, na = "", trim_ws = FALSE, progress = FALSE,
  col_types = cols(id = col_character(), crash_date = col_date(format = "%Y-%m-%d"),
                   year = col_integer(), ksi_crash = col_logical(), fatal_crash = col_logical(),
                   is_temp_record = col_logical(),
                   !!!setNames(rep(list(col_integer()), length(count_cols)), count_cols),
                   .default = col_character())
)
stopifnot(!anyNA(crashes[c("crash_date", "year", "ksi_crash", "fatal_crash", "is_temp_record",
                           count_cols)]),
          !anyDuplicated(crashes$id))

# The file must be the one 02_clean.R logged (exactly-one-row lookups; see 05b_rates.R).
clean_log <- read_csv(log_csv, col_types = cols(.default = col_character()), trim_ws = FALSE)
logged <- function(step) {
  v <- clean_log$value[clean_log$step == step]
  if (length(v) != 1) stop("clean_log.csv has no single row named '", step, "'.")
  v
}
stopifnot(nrow(crashes) == as.integer(logged("clean table (one row per crash)")))
# Same file byte for byte, not just the same row count: md5 of the uncompressed CSV.
tmp <- tempfile(fileext = ".csv")
writeBin(read_file_raw(clean_gz), tmp)
stopifnot(unname(tools::md5sum(tmp)) == logged("clean CSV md5 (uncompressed)"))
unlink(tmp)

ours <- crashes |>
  summarise(crashes                  = n(),
            ksi_crashes              = sum(ksi_crash),
            fatal_crashes            = sum(fatal_crash),
            people_killed            = sum(death_cnt),
            people_seriously_injured = sum(sus_serious_injry_cnt),
            pedestrians_killed       = sum(pedestrian_death_count),
            sev_code_killed_crashes  = sum(crash_sev_id == 4L),
            temp_records             = sum(is_temp_record),
            .by = year)

# ---- 2. Portal side: the server counts --------------------------------------------------
manifest <- read_csv(manifest_path, col_types = cols(.default = col_character()))
stopifnot(nrow(manifest) == 1)
download_version <- manifest$portal_updated_utc        # "2026-11-27 10:10:57"
stopifnot(download_version == logged("portal version (UTC)"))

portal_version <- function() {
  meta <- fromJSON(sprintf("%s/api/views/%s.json", portal, dataset_id))
  format(as.POSIXct(meta$rowsUpdatedAt, origin = "1970-01-01", tz = "UTC"),
         "%Y-%m-%d %H:%M:%S", tz = "UTC")
}
soql <- function(...) {
  params <- c(...)
  url <- sprintf("%s/resource/%s.json?%s", portal, dataset_id,
                 paste(names(params), vapply(params, URLencode, "", reserved = TRUE),
                       sep = "=", collapse = "&"))
  fromJSON(url)
}
count_if <- function(cond) sprintf("sum(case(%s, 1, true, 0))", cond)

version_before <- portal_version()
by_year_portal <- soql(
  `$select` = paste(
    "date_extract_y(crash_timestamp_ct) as year",
    "count(*) as crashes",
    paste(count_if("death_cnt > 0 OR sus_serious_injry_cnt > 0"), "as ksi_crashes"),
    paste(count_if("death_cnt > 0"), "as fatal_crashes"),
    "sum(death_cnt) as people_killed",
    "sum(sus_serious_injry_cnt) as people_seriously_injured",
    "sum(pedestrian_death_count) as pedestrians_killed",
    paste(count_if("crash_sev_id = 4"), "as sev_code_killed_crashes"),
    paste(count_if("is_temp_record"), "as temp_records"),
    sep = ", "),
  `$where` = "is_deleted = false",
  `$group` = "year", `$order` = "year",
  `$limit` = "1000")                                 # grouped queries are cut at 1,000 rows
# The all-years totals straight from the server (not a sum of the groups above), so a
# group lost from the grouped answer would show up as a difference.
all_portal <- soql(`$select` = "count(*) as crashes, sum(death_cnt) as people_killed",
                   `$where` = "is_deleted = false")
# Weekday x hour, 2021-2025: checks the published heatmap table (fig 3) cell by cell.
# date_extract_dow: 0 = Sunday ... 6 = Saturday (checked on 2026-11-01, a Sunday).
wh_portal <- soql(
  `$select` = paste("date_extract_dow(crash_timestamp_ct) as dow",
                    "date_extract_hh(crash_timestamp_ct) as hour",
                    paste(count_if("death_cnt > 0 OR sus_serious_injry_cnt > 0"), "as ksi_crashes"),
                    paste(count_if("death_cnt > 0"), "as fatal_crashes"), sep = ", "),
  `$where` = paste("is_deleted = false AND crash_timestamp_ct >= '2021-01-01T00:00:00'",
                   "AND crash_timestamp_ct < '2026-01-01T00:00:00'"),
  `$group` = "dow, hour", `$limit` = "1000")
# Nulls would make the two sides count differently (R would stop on them in step 1).
portal_nulls <- soql(`$select` = "count(*) as n",
                     `$where` = paste("is_deleted = false AND (crash_timestamp_ct IS NULL",
                                      "OR death_cnt IS NULL OR sus_serious_injry_cnt IS NULL",
                                      "OR pedestrian_death_count IS NULL OR crash_sev_id IS NULL)"))
portal_range <- soql(`$select` = "min(crash_timestamp_ct) as first, max(crash_timestamp_ct) as last",
                     `$where` = "is_deleted = false")
version_after <- portal_version()
if (version_after != version_before) {
  stop("The portal refreshed while it was being queried. Nothing was written; run again.")
}
same_version <- version_before == download_version

# identical() and nrow() checks, not ==: an empty API answer must fail, not pass.
stopifnot(is.data.frame(by_year_portal), nrow(by_year_portal) < 1000,
          setequal(names(by_year_portal), c("year", measures)),
          identical(as.integer(portal_nulls$n), 0L),
          is.data.frame(portal_range), nrow(portal_range) == 1,
          is.data.frame(all_portal), nrow(all_portal) == 1,
          is.data.frame(wh_portal), nrow(wh_portal) == 7 * 24)
theirs <- by_year_portal |>
  mutate(across(everything(), as.integer))           # the API returns numbers as text
stopifnot(identical(sum(theirs$crashes), as.integer(all_portal$crashes)),
          identical(sum(theirs$people_killed), as.integer(all_portal$people_killed)))

# Published heatmap table (05_analysis.R) vs the portal, cell by cell.
dow_names <- c("Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat")
wh_check <- read_csv(file.path("output", "tables", "ksi_by_weekday_hour_2021_2025.csv"),
                     col_types = cols(weekday = col_character(), .default = col_integer())) |>
  select(weekday, hour, ksi_published = ksi_crashes, fatal_published = fatal_crashes) |>
  full_join(wh_portal |>
              transmute(weekday = dow_names[as.integer(dow) + 1], hour = as.integer(hour),
                        ksi_portal = as.integer(ksi_crashes),
                        fatal_portal = as.integer(fatal_crashes)),
            by = c("weekday", "hour"), relationship = "one-to-one")
wh_cells_differing <- sum(is.na(wh_check$ksi_published) | is.na(wh_check$ksi_portal) |
                            wh_check$ksi_published != wh_check$ksi_portal |
                            wh_check$fatal_published != wh_check$fatal_portal, na.rm = TRUE)

# ---- 3. Compare -------------------------------------------------------------------------
long <- function(d, side) {
  d |>
    mutate(year = as.character(year)) |>
    bind_rows(summarise(d, across(all_of(measures), sum)) |> mutate(year = "all years")) |>
    pivot_longer(all_of(measures), names_to = "measure", values_to = side)
}
validation <- full_join(long(ours, "clean_file"), long(theirs, "portal"),
                        by = c("year", "measure"), relationship = "one-to-one") |>
  mutate(difference = clean_file - portal,           # NA = a year on one side only
         measure = factor(measure, levels = measures)) |>
  arrange(year == "all years", year, measure) |>
  mutate(measure = as.character(measure),
         download_version = download_version, portal_version_checked = version_before,
         versions_match = same_version)

ours_range  <- format(range(crashes$crash_date))
their_range <- substr(c(portal_range$first, portal_range$last), 1, 10)
mismatch <- validation[is.na(validation$difference) | validation$difference != 0, ]

if (same_version) {
  if (nrow(mismatch) > 0 || !identical(ours_range, their_range) || wh_cells_differing > 0) {
    print(as.data.frame(mismatch))
    message("Date range: clean ", paste(ours_range, collapse = " to "),
            ", portal ", paste(their_range, collapse = " to "))
    message("Weekday x hour cells differing from the published table: ", wh_cells_differing)
    stop("The clean file and the portal disagree on the same data version. Nothing was written.")
  }
  status <- paste("PASS: same portal version; every measure matches in every year, and all",
                  "168 weekday x hour cells match the published table")
  write_csv(validation, out_csv)
  write_csv(wh_check, sub("\\.csv$", "_weekday_hour.csv", out_csv))
} else {
  # The portal moved on, so differences are expected. Don't overwrite the committed result
  # (it documents a check on the version the analysis used); write to a temporary file.
  # Still stop on gross breakage, e.g. a lost page of 50,000 rows.
  all_years <- validation[validation$year == "all years" & validation$measure == "crashes", ]
  if (abs(all_years$difference) > 0.01 * all_years$portal) {
    stop("Crash totals differ by more than 1% (", all_years$clean_file, " vs ",
         all_years$portal, "): more than a portal refresh would explain.")
  }
  out_csv <- file.path(tempdir(), basename(out_csv))
  write_csv(validation, out_csv)
  status <- sprintf(paste("NOTE: the portal was updated (%s) after our download (%s).",
                          "%s The comparison is in %s (not committed). To validate a fresh copy,",
                          "rerun 01_download.R with redownload <- TRUE, then 02 and 04."),
                    version_before, download_version,
                    if (nrow(mismatch) == 0) "Everything still matches." else
                      sprintf("%d differences, as expected.", nrow(mismatch)),
                    out_csv)
}

message(status)
message("Years compared: ", sum(validation$year != "all years") / length(measures),
        "; date range ", paste(ours_range, collapse = " to "), " (clean) vs ",
        paste(their_range, collapse = " to "), " (portal)")
print(as.data.frame(filter(validation, year == "all years")[c("measure", "clean_file",
                                                              "portal", "difference")]))
