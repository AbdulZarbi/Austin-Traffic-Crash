# 07_tableau_export.R
# One map-ready table for Tableau Public: every crash that killed or seriously injured someone
# (KSI) in Austin, 2010-2025, one row per crash.
#
# Input  : data/clean/austin_crashes_clean.csv.gz   (02_clean.R; version in clean_log.csv)
#          output/tables/*.csv                      (05_analysis.R, used only as checks)
# Output : output/tables/tableau_ksi_crashes_2010_2025.csv   (committed, ~8,000 rows)
#
# Why this shape:
#   * One row per KSI crash, so the map can draw a point per crash and every count in Tableau is
#     COUNT of rows or SUM of a person column. Minor crashes are left out: they are 97% of rows
#     and not part of the question.
#   * Full years only (2010-2025). The latest year is partial and is left out of every README
#     comparison, so it is left out of the map too.
#   * Crashes with no location stay in (lat/long empty, has_location = FALSE). Tableau leaves
#     them off the map and shows "N unknown", but the totals still match the README.
#   * Same definitions as 05_analysis.R: KSI / fatal from person counts, periods, night = 8 pm to
#     4:59 am, corridor from scripts/lib/corridors.R. The checks below rebuild 05's committed
#     tables from this file, so the map can't drift from the README.
#   * Text is plain ASCII (checked), so Tableau Public can't garble it. units_involved is left out
#     for that reason (it holds an en dash).
#
# Columns (one row = one KSI crash):
#   crash_id                      portal id (key)
#   crash_date, year, month, weekday, hour   Austin local time; weekday Mon..Sun. Hours 0-4 sit
#                                 on the next calendar day, so 1 am Saturday is Friday night
#   weekday_order                 1 (Mon) .. 7 (Sun): sort weekday by this, not alphabetically
#   period, period_order          Vision Zero periods as in vision_zero_periods.csv (2021-2024 is
#                                 not a separate value: filter year <= 2024 for it)
#   time_of_day                   "Night (8pm-5am)" or "Day (5am-8pm)"
#   severity, severity_order      "Fatal" (someone died) or "Serious injury (no death)"
#   people_killed, people_seriously_injured, pedestrians_killed   person counts; SUM in Tableau
#   pedestrian_ksi, bicycle_ksi, motorcycle_ksi, micromobility_ksi
#                                 TRUE if someone travelling that way was killed or seriously hurt
#   road_user                     one label from those four flags for colour. It names the walker,
#                                 cyclist or rider whenever one was hurt, even if someone in a car
#                                 was hurt too; "More than one of these" when two of the four were
#                                 (4 crashes); "Vehicle occupant or other" when none were
#   corridor, highway_group       road the crash is filed under; highway_group joins named
#                                 sections (Research Blvd -> US 183, Ben White -> US 290 / SH 71)
#                                 and is empty for every other road, IH 35 and MoPac included
#   address, speed_limit, collision   as reported (speed_limit empty if not reported)
#   latitude, longitude, has_location     portal coordinates, unrounded
#   is_temp_record                TRUE for police-reported deaths not yet in the state system
#
# In Tableau (a CSV carries no types, so set these when you connect):
#   * crash_id, year, month, hour, weekday_order, period_order, severity_order and speed_limit
#     load as Measures. Convert them to Dimensions, or Tableau shows SUM(year) and the like.
#   * Map: double-click longitude and latitude, then put crash_id on Detail. Without crash_id
#     Tableau draws one dot at the AVG position.
#   * Count crashes with COUNT(crash_id), or COUNTD(crash_id) in a calculated field (a shelf
#     shows it as CNTD). SUM of the person columns is safe,
#     because each crash is one row.
#   * Put the source in the caption: City of Austin "Austin Crash Report Data" (y2wy-tgr5,
#     public domain), with the portal version and data-through date from clean_log.csv.
#
# Run from the project root after 02 and 05 (open the .Rproj in RStudio, then Source this file).

library(readr)
library(dplyr)
library(tidyr)

if (!file.exists("Austin_Traffic_Crash.Rproj")) {
  stop("Run this from the project root (the folder with the .Rproj file).")
}

clean_gz  <- file.path("data", "clean", "austin_crashes_clean.csv.gz")
log_csv   <- file.path("data", "clean", "clean_log.csv")
table_dir <- file.path("output", "tables")
out_path  <- file.path(table_dir, "tableau_ksi_crashes_2010_2025.csv")
years     <- 2010:2025
inputs    <- c(clean_gz, log_csv, file.path(table_dir, c(
  "ksi_by_year.csv", "people_ksi_by_mode_year.csv", "ksi_by_weekday_hour_2021_2025.csv",
  "ksi_by_corridor_2021_2025.csv", "analysis_summary.csv")))
missing <- inputs[!file.exists(inputs)]
if (length(missing)) stop("Missing ", paste(missing, collapse = ", "), " - run scripts 02 and 05 first.")

source(file.path("scripts", "lib", "corridors.R"))   # corridor_of(), highway_group (same as 05)

# ---- Read: typed columns, same rules as 05 (na = "" keeps the street named "NA") ----------
modes4     <- c("pedestrian", "bicycle", "motorcycle", "micromobility")
count_cols <- c("death_cnt", "sus_serious_injry_cnt", "pedestrian_death_count")
crashes <- read_csv(
  clean_gz, na = "", trim_ws = FALSE, progress = FALSE,
  col_types = cols(
    id = col_character(), crash_date = col_date(format = "%Y-%m-%d"),
    year = col_integer(), month = col_integer(), hour = col_integer(),
    weekday = col_character(), speed_limit = col_integer(),
    ksi_crash = col_logical(), fatal_crash = col_logical(), serious_crash = col_logical(),
    has_location = col_logical(), is_temp_record = col_logical(),
    # !!!setNames(...) spreads a named list into cols(): pedestrian_ksi = col_logical(), ...
    !!!setNames(rep(list(col_logical()), length(modes4)), paste0(modes4, "_ksi")),
    !!!setNames(rep(list(col_integer()), length(count_cols)), count_cols),
    .default = col_character()     # latitude / longitude stay text: written exactly as published
  )
)

# ---- Same data pull as the committed tables -------------------------------------------------
# The clean file must be the one 02_clean.R logged, and 05's tables must come from that file.
# trim_ws = FALSE keeps indented labels; a lookup must find exactly one row.
clean_log <- read_csv(log_csv, col_types = cols(.default = col_character()), trim_ws = FALSE)
summary05 <- read_csv(file.path(table_dir, "analysis_summary.csv"),
                      col_types = cols(.default = col_character()), trim_ws = FALSE)
lookup <- function(tbl, key_col, key) {
  v <- tbl$value[tbl[[key_col]] == key]
  if (length(v) != 1) stop("No single row named '", key, "'.")
  v
}
clean_md5 <- lookup(clean_log, "step", "clean CSV md5 (uncompressed)")
tmp <- tempfile(fileext = ".csv")
writeBin(read_file_raw(clean_gz), tmp)              # md5 of the uncompressed bytes, as 02 logged
stopifnot(
  unname(tools::md5sum(tmp)) == clean_md5,
  lookup(summary05, "item", "clean CSV md5 (uncompressed)") == clean_md5,
  nrow(crashes) == as.integer(lookup(clean_log, "step", "clean table (one row per crash)")),
  !anyDuplicated(crashes$id)
)
unlink(tmp)

# ---- Build the map table --------------------------------------------------------------------
periods <- tibble(period = c("2010-2015 (before)", "2016 (Action Plan year)",
                             "2017-2019 (after, before COVID)", "2020 (pandemic year)",
                             "2021-2025 (after, recent)"),
                  first  = c(2010L, 2016L, 2017L, 2020L, 2021L),
                  last   = c(2015L, 2016L, 2019L, 2020L, 2025L))
period_of <- function(y) {
  # findInterval() gives, for each year, the number of the last period starting on or before
  # it (2018 -> 3, "2017-2019"). The periods are back to back, so that is the right one.
  i <- findInterval(y, periods$first)
  stopifnot(all(i >= 1), all(y <= periods$last[i]))
  i
}
night_hours <- c(20:23, 0:4)                         # same clock hours as 05
weekdays_en <- c("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")

ksi <- crashes |>
  filter(ksi_crash, year %in% years) |>
  mutate(
    weekday_order  = match(weekday, weekdays_en),
    period_order   = period_of(year),
    period         = periods$period[period_order],
    time_of_day    = if_else(hour %in% night_hours, "Night (8pm-5am)", "Day (5am-8pm)"),
    severity       = if_else(fatal_crash, "Fatal", "Serious injury (no death)"),
    severity_order = if_else(fatal_crash, 1L, 2L),
    n_modes        = pedestrian_ksi + bicycle_ksi + motorcycle_ksi + micromobility_ksi,
    road_user      = case_when(n_modes > 1     ~ "More than one of these",
                               pedestrian_ksi  ~ "Pedestrian",
                               bicycle_ksi     ~ "Bicycle",
                               motorcycle_ksi  ~ "Motorcycle",
                               micromobility_ksi ~ "Micromobility (scooter etc.)",
                               TRUE            ~ "Vehicle occupant or other"),
    corridor       = corridor_of(rpt_street_name, address_display),
    highway_group  = unname(highway_group[corridor])
  ) |>
  select(crash_id = id, crash_date, year, month, weekday, weekday_order, hour, period, period_order,
         time_of_day, severity, severity_order,
         people_killed = death_cnt, people_seriously_injured = sus_serious_injry_cnt,
         pedestrians_killed = pedestrian_death_count,
         pedestrian_ksi, bicycle_ksi, motorcycle_ksi, micromobility_ksi, road_user,
         corridor, highway_group, address = address_display, speed_limit,
         collision = collsn_desc, latitude, longitude, has_location, is_temp_record) |>
  arrange(crash_date, crash_id)

# ---- Checks: rebuild 05's committed tables from the map table -------------------------------
read_tbl <- function(f) read_csv(file.path(table_dir, f), na = "", show_col_types = FALSE,
                                 progress = FALSE)          # na = "": a street is named "NA"
by_year_05  <- read_tbl("ksi_by_year.csv")
mode_05     <- read_tbl("people_ksi_by_mode_year.csv")
wh_05       <- read_tbl("ksi_by_weekday_hour_2021_2025.csv")
corr_05     <- read_tbl("ksi_by_corridor_2021_2025.csv")

# 1. By year: KSI crashes, fatal crashes, people killed, people seriously injured.
#    (Every death and serious injury is in a KSI crash, so the person totals must match too.)
by_year_map <- ksi |>
  summarise(ksi_crashes = n(), fatal_crashes = sum(severity == "Fatal"),
            people_killed = sum(people_killed),
            people_seriously_injured = sum(people_seriously_injured), .by = year)
cmp_year <- by_year_05 |>
  filter(year %in% years) |>
  select(year, ksi_crashes, fatal_crashes, people_killed, people_seriously_injured) |>
  full_join(by_year_map, by = "year", suffix = c("_05", "_map"), relationship = "one-to-one")

# 2. Pedestrians killed by year.
ped_cmp <- mode_05 |> filter(mode == "pedestrian", year %in% years) |>
  select(year, killed) |>
  full_join(summarise(ksi, ped = sum(pedestrians_killed), .by = year),
            by = "year", relationship = "one-to-one")

# 3. Weekday x hour, 2021-2025 (all 168 cells; zeros filled on both sides).
recent <- filter(ksi, year %in% 2021:2025)
wh_map <- recent |>
  summarise(ksi_map = n(), fatal_map = sum(severity == "Fatal"), .by = c(weekday, hour)) |>
  complete(weekday = weekdays_en, hour = 0:23, fill = list(ksi_map = 0L, fatal_map = 0L))
wh_cmp <- wh_05 |> select(weekday, hour, ksi_crashes, fatal_crashes) |>
  full_join(wh_map, by = c("weekday", "hour"), relationship = "one-to-one")

# 4. Corridors, 2021-2025 (every corridor, not only the top 10).
corr_cmp <- corr_05 |> select(corridor, ksi_crashes, fatal_crashes, people_killed) |>
  full_join(summarise(recent, ksi_map = n(), fatal_map = sum(severity == "Fatal"),
                      killed_map = sum(people_killed), .by = corridor),
            by = "corridor", relationship = "one-to-one")

# [^ -~] matches any character outside space..tilde, the printable ASCII range
is_ascii <- function(x) all(is.na(x) | !grepl("[^ -~]", x))
lat <- as.numeric(ksi$latitude); lon <- as.numeric(ksi$longitude)
stopifnot(
  nrow(ksi) == sum(by_year_05$ksi_crashes[by_year_05$year %in% years]),
  !anyDuplicated(ksi$crash_id),
  nrow(cmp_year) == length(years), !anyNA(cmp_year),
  # (one comparison per line: with(df, a == b, c == d) would silently check only the first)
  cmp_year$ksi_crashes_05   == cmp_year$ksi_crashes_map,
  cmp_year$fatal_crashes_05 == cmp_year$fatal_crashes_map,
  cmp_year$people_killed_05 == cmp_year$people_killed_map,
  cmp_year$people_seriously_injured_05 == cmp_year$people_seriously_injured_map,
  nrow(ped_cmp) == length(years), !anyNA(ped_cmp), ped_cmp$killed == ped_cmp$ped,
  nrow(wh_cmp) == 168, !anyNA(wh_cmp),
  wh_cmp$ksi_crashes == wh_cmp$ksi_map, wh_cmp$fatal_crashes == wh_cmp$fatal_map,
  nrow(corr_cmp) == nrow(corr_05), !anyNA(corr_cmp),
  corr_cmp$ksi_crashes == corr_cmp$ksi_map, corr_cmp$fatal_crashes == corr_cmp$fatal_map,
  corr_cmp$people_killed == corr_cmp$killed_map,
  # severity, period and road_user are complete and mean what they say
  !anyNA(ksi[c("crash_date", "weekday_order", "hour", "period", "time_of_day", "severity",
               "road_user", "corridor", "has_location", "is_temp_record", "people_killed",
               "people_seriously_injured", "pedestrians_killed", paste0(modes4, "_ksi"))]),
  all(ksi$hour %in% 0:23), all(ksi$weekday %in% weekdays_en),   # an NA hour would become "Day"
  identical(ksi$severity == "Fatal", ksi$people_killed > 0),
  all(ksi$people_killed > 0 | ksi$people_seriously_injured > 0),
  # coordinates: present exactly when has_location, parse as numbers, and fall in the Austin area
  identical(is.na(ksi$latitude), !ksi$has_location), identical(is.na(ksi$longitude), !ksi$has_location),
  identical(is.na(lat), is.na(ksi$latitude)), identical(is.na(lon), is.na(ksi$longitude)),
  any(ksi$has_location),                              # else the range checks below test nothing
  all(between(lat, 29.9, 30.7), na.rm = TRUE), all(between(lon, -98.2, -97.3), na.rm = TRUE),
  # plain ASCII text, so Tableau Public can't garble it
  is_ascii(ksi$address), is_ascii(ksi$corridor), is_ascii(ksi$collision)
)

write_csv(ksi, out_path, na = "")                    # empty cells read as NULL in Tableau

# ---- Short report: numbers to reconcile in Tableau --------------------------------------
cat("\nWrote", out_path, "-", nrow(ksi), "KSI crashes,", min(years), "-", max(years),
    "(", sum(!ksi$has_location), "without a location )\n")
cat("Same data pull: portal version", lookup(clean_log, "step", "portal version (UTC)"),
    "| data through", lookup(clean_log, "step", "data through"), "\n")
cat("\n== By period (yearly averages = these totals / years in the period) ==\n")
print(as.data.frame(ksi |> summarise(ksi_crashes = n(), fatal_crashes = sum(severity == "Fatal"),
                                     people_killed = sum(people_killed), .by = c(period_order, period)) |>
                      arrange(period_order) |> select(-period_order)), right = FALSE)
cat("\n== Who was killed or seriously injured (road_user) ==\n")
print(as.data.frame(count(ksi, road_user, sort = TRUE)), right = FALSE)
cat("\n== Check in Tableau (filter year 2021-2025) ==\n")
print(as.data.frame(recent |> summarise(ksi_crashes = n(), fatal_crashes = sum(severity == "Fatal"),
                                        ih35_ksi = sum(corridor == "IH 35"),
                                        pedestrians_killed = sum(pedestrians_killed))), right = FALSE)
