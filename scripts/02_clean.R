# 02_clean.R
# Turn the raw portal download into one analysis-ready table: real types, local date/time
# parts, severity labels and killed-or-seriously-injured (KSI) flags.
#
# Input  : data/raw/large/austin_crashes.csv   (from 01_download.R; version in download_manifest.csv)
# Output : data/clean/austin_crashes_clean.csv.gz   one row per crash (~15 MB, gitignored:
#                                                   rebuilt in seconds by this script)
#          data/clean/clean_log.csv                 rows kept/flagged at each step (committed)
# Grain  : one row per crash (`id`).
#
# Decisions (each one can be changed in one place below):
#  - Time: crash_timestamp_ct (Austin local time) is used for date, hour and weekday. The
#    script checks it equals the UTC column converted to America/Chicago for every row.
#  - Fatal / serious are counted from PEOPLE (death_cnt, sus_serious_injry_cnt), not from the
#    crash severity code. A few crashes are coded 4 = Killed but have no death recorded;
#    they are kept and flagged sev_death_mismatch.
#  - KSI crash = at least one person killed or with a suspected serious (incapacitating) injury.
#  - Temporary records (is_temp_record): police-reported fatal crashes not yet in TxDOT CRIS.
#    Kept, with the flag, because the deaths are real; 05_analysis.R can test dropping them.
#  - Rows flagged is_deleted are dropped.
#  - Speed limit -1 and 0 mean "not reported" -> NA (0 is used 2010-2014, -1 from 2012 on).
#    About 22% of crashes have no speed limit, and the share changes by year.
#  - private_dr_fl is dropped: it is FALSE on every row.
#
# Run from the project root after 01_download.R.

library(readr)
library(dplyr)

if (!file.exists("Austin_Traffic_Crash.Rproj")) {
  stop("Run this from the project root (the folder with the .Rproj file).")
}

raw_csv   <- file.path("data", "raw", "large", "austin_crashes.csv")
out_csv   <- file.path("data", "clean", "austin_crashes_clean.csv.gz")
log_csv   <- file.path("data", "clean", "clean_log.csv")
local_tz  <- "America/Chicago"
modes     <- c("pedestrian", "bicycle", "motorcycle", "micromobility", "motor_vehicle", "other")

if (!file.exists(raw_csv)) stop(raw_csv, " not found. Run scripts/01_download.R first.")

# Same reading rules as 01_download.R: all text, only empty cells are missing
# (a street literally named "NA" stays text).
raw <- read_csv(raw_csv, col_types = cols(.default = col_character()),
                na = "", trim_ws = FALSE, progress = FALSE)
# Manifest as text, so the "portal last updated" time prints exactly as recorded.
manifest <- read_csv(file.path("data", "raw", "download_manifest.csv"),
                     col_types = cols(.default = col_character()))
# The raw file must be exactly the one the manifest describes.
raw_md5 <- unname(tools::md5sum(raw_csv))
stopifnot(raw_md5 == manifest$file_md5, nrow(raw) == as.integer(manifest$rows))

# The log is committed (the clean table isn't), so it also records which data pull it describes.
log <- tibble(step  = c("portal version (UTC)", "data through", "raw file md5", "raw download"),
              value = c(manifest$portal_updated_utc, manifest$data_through, raw_md5, nrow(raw)))
add_count <- function(log, step, n) add_row(log, step = step, value = as.character(n))

# ---- Checks on the raw values before converting ------------------------------------
flag_cols <- c("crash_fatal_fl", "road_constr_zone_fl", "onsys_fl", "private_dr_fl",
               "is_deleted", "is_temp_record")
for (f in flag_cols) {
  bad <- setdiff(unique(raw[[f]]), c("true", "false", NA))
  if (length(bad) > 0) stop(f, " has unexpected values: ", paste(bad, collapse = ", "))
}
# Timestamps all look like "2014-01-01T16:35:00.000".
ts_pattern <- "^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}\\.\\d{3}$"
stopifnot(all(grepl(ts_pattern, raw$crash_timestamp_ct)),
          all(grepl(ts_pattern, raw$crash_timestamp)))

# Local time column must agree with the UTC column (catches a time-zone change at the source).
utc <- as.POSIXct(raw$crash_timestamp, format = "%Y-%m-%dT%H:%M:%OS", tz = "UTC")
utc_as_local <- format(utc, "%Y-%m-%dT%H:%M:%S", tz = local_tz)
n_tz_mismatch <- sum(substr(raw$crash_timestamp_ct, 1, 19) != utc_as_local)
if (n_tz_mismatch > 0) stop(n_tz_mismatch, " rows: crash_timestamp_ct is not UTC converted to ", local_tz)

# ---- Drop deleted rows ----------------------------------------------------------------
stopifnot(!anyNA(raw$is_deleted))             # an NA would vanish silently in the filter
kept <- raw |> filter(is_deleted == "false")
log <- add_count(log, "after dropping is_deleted", nrow(kept))

# ---- Types and derived columns ------------------------------------------------------
to_int  <- function(x) as.integer(x)
to_flag <- function(x) x == "true"            # "true"/"false"/NA -> TRUE/FALSE/NA
weekdays_en <- c("Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat")  # fixed, not locale-dependent

count_cols <- c("death_cnt", "sus_serious_injry_cnt", "nonincap_injry_cnt", "poss_injry_cnt",
                "non_injry_cnt", "unkn_injry_cnt", "tot_injry_cnt", "law_enf_fatality_count",
                paste0(modes, "_death_count"), paste0(modes, "_serious_injury_count"))

clean <- kept |>
  mutate(
    across(all_of(count_cols), to_int),
    across(all_of(flag_cols), to_flag),
    crash_sev_id = to_int(crash_sev_id),
    # Date parts straight from the local-time text: no time-zone or daylight-saving surprises.
    crash_datetime_local = sub("T", " ", substr(crash_timestamp_ct, 1, 16)),
    crash_date = as.Date(substr(crash_timestamp_ct, 1, 10), format = "%Y-%m-%d"),
    year    = as.integer(substr(crash_timestamp_ct, 1, 4)),
    month   = as.integer(substr(crash_timestamp_ct, 6, 7)),
    hour    = as.integer(substr(crash_timestamp_ct, 12, 13)),
    weekday = weekdays_en[as.POSIXlt(crash_date)$wday + 1],
    # Severity labels, from the portal's crash_sev_id description.
    severity = c("Unknown", "Incapacitating injury", "Non-incapacitating injury",
                 "Possible injury", "Killed", "Not injured")[crash_sev_id + 1],
    fatal_crash   = death_cnt > 0,
    serious_crash = sus_serious_injry_cnt > 0,
    ksi_crash     = fatal_crash | serious_crash,
    sev_death_mismatch = (crash_sev_id == 4) != fatal_crash,
    # Killed or seriously injured, by how the person was travelling.
    pedestrian_ksi    = pedestrian_death_count + pedestrian_serious_injury_count > 0,
    bicycle_ksi       = bicycle_death_count + bicycle_serious_injury_count > 0,
    motorcycle_ksi    = motorcycle_death_count + motorcycle_serious_injury_count > 0,
    micromobility_ksi = micromobility_death_count + micromobility_serious_injury_count > 0,
    speed_limit = if_else(to_int(crash_speed_limit) %in% c(-1L, 0L), NA_integer_,
                          to_int(crash_speed_limit)),
    # latitude/longitude stay as the portal's text: converting to numbers and back would
    # write float noise (30.46264401 -> 30.462644010000002). Numbers only for the checks.
    lat_num = as.numeric(latitude),
    lon_num = as.numeric(longitude),
    has_location = !is.na(lat_num) & !is.na(lon_num),
    est_comp_cost_crash_based  = as.numeric(est_comp_cost_crash_based),
    est_total_person_comp_cost = as.numeric(est_total_person_comp_cost)
  )

# ---- Checks after converting --------------------------------------------------------
stopifnot(
  !anyDuplicated(clean$id),
  !anyNA(clean[count_cols]),                   # every count converted (no stray text)
  !anyNA(clean$crash_date), !anyNA(clean$hour), !anyNA(clean$severity),
  all(clean$crash_sev_id %in% 0:5),
  # deaths and serious injuries by mode add up to the crash totals
  rowSums(clean[paste0(modes, "_death_count")]) == clean$death_cnt,
  rowSums(clean[paste0(modes, "_serious_injury_count")]) == clean$sus_serious_injry_cnt,
  # every crash with a person killed is coded Killed (the reverse can fail: see mismatch flag)
  all(clean$crash_sev_id[clean$fatal_crash] == 4),
  # a serious injury with no death is coded 1, or 4 on a mismatch row
  all(clean$crash_sev_id[clean$serious_crash & !clean$fatal_crash] %in% c(1, 4))
)
# Coordinates, where present, sit in a box around Austin.
with(clean[clean$has_location, ],
     stopifnot(all(between(lat_num, 29.9, 30.7)), all(between(lon_num, -98.2, -97.4))))
# private_dr_fl is FALSE on every row (no private-drive crashes in this dataset): nothing to keep.
stopifnot(!any(clean$private_dr_fl, na.rm = TRUE))

# ---- Select, order and save -----------------------------------------------------------
clean <- clean |>
  select(
    id, cris_crash_id, case_id,
    crash_datetime_local, crash_date, year, month, weekday, hour,
    crash_sev_id, severity, ksi_crash, fatal_crash, serious_crash,
    death_cnt, sus_serious_injry_cnt, nonincap_injry_cnt, poss_injry_cnt,
    non_injry_cnt, unkn_injry_cnt, tot_injry_cnt, law_enf_fatality_count,
    pedestrian_ksi, bicycle_ksi, motorcycle_ksi, micromobility_ksi,
    all_of(paste0(modes, "_death_count")), all_of(paste0(modes, "_serious_injury_count")),
    units_involved, collsn_desc, speed_limit,
    onsys_fl, road_constr_zone_fl,
    rpt_block_num, rpt_street_name, rpt_street_sfx, address_display,
    location_id, location_group, latitude, longitude, has_location,
    est_comp_cost_crash_based, est_total_person_comp_cost,
    is_temp_record, sev_death_mismatch
  ) |>
  arrange(crash_datetime_local, id)

dir.create(dirname(out_csv), recursive = TRUE, showWarnings = FALSE)
# md5 of the UNcompressed CSV: a fair check across machines (gzip bytes can differ by OS).
tmp_csv <- tempfile(fileext = ".csv")
write_csv(clean, tmp_csv, na = "")
clean_md5 <- unname(tools::md5sum(tmp_csv))
unlink(tmp_csv)
write_csv(clean, out_csv, na = "")

log <- log |>
  add_count("clean table (one row per crash)",  nrow(clean)) |>
  add_count("  flagged: is_temp_record",        sum(clean$is_temp_record)) |>
  add_count("  flagged: sev_death_mismatch",    sum(clean$sev_death_mismatch)) |>
  add_count("  no location (lat/long missing)", sum(!clean$has_location)) |>
  add_count("  speed limit not reported",       sum(is.na(clean$speed_limit))) |>
  add_count("  KSI crashes",                    sum(clean$ksi_crash)) |>
  add_count("  fatal crashes (death_cnt > 0)",  sum(clean$fatal_crash)) |>
  add_count("  people killed (sum death_cnt)",  sum(clean$death_cnt)) |>
  add_count("clean CSV md5 (uncompressed)",     clean_md5)
write_csv(log, log_csv)

print(as.data.frame(log), right = FALSE)
cat("Crash dates", format(min(clean$crash_date)), "to", format(max(clean$crash_date)), "\n")
# Reading this file later: use explicit col_types and na = "" (see 05_analysis.R). readr's
# guesses would label crash_datetime_local as UTC and turn the street named "NA" into missing.
