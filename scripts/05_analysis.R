# 05_analysis.R
# Where and when do crashes that kill or seriously injure people happen in Austin, and has that
# changed since Vision Zero (2016)?
#
# Input  : data/clean/austin_crashes_clean.csv.gz   (from 02_clean.R; version in clean_log.csv)
# Output : output/tables/ (small CSVs, committed)
#   ksi_by_year.csv                   one row per year (2010 - latest; the latest is partial)
#   vision_zero_periods.csv           one row per period: yearly averages before / after 2016
#   people_ksi_by_mode_year.csv       one row per year x travel mode (counts of PEOPLE)
#   ksi_by_weekday_hour_2021_2025.csv one row per weekday x hour (all 168 cells, zeros kept)
#   ksi_by_corridor_2021_2025.csv     one row per corridor (cleaned street name)
#   analysis_summary.csv              headline numbers + which data pull they come from
#
# Definitions (same as 02_clean.R, cite them in the README):
#   KSI crash      = at least one person killed or with a suspected serious injury.
#   Fatal crash    = at least one person killed (death_cnt > 0), not the crash severity code.
#   People KSI     = people killed + people seriously injured (a crash can have several).
#   Years          = Austin local time. The latest year is partial and is left out of every
#                    comparison; 2016 (the year the Vision Zero Action Plan was adopted) is
#                    shown on its own as the transition year.
#   Recent window  = 2021-2025, the last five full years, for "when" and "where".
#
# Caveats found while profiling (put them in the README):
#   * 2025 serious injuries drop by about a quarter (420 -> 307 people) while deaths do not,
#     and the share of crashes coded "incapacitating" falls as "non-incapacitating" rises.
#     That looks like a change in how injuries are coded, not only a real fall. So fatal and
#     serious numbers are always reported separately, not only as KSI, and the periods table
#     also has 2021-2024 (without 2025) for the serious-injury comparison.
#   * Total crashes fell (13,897 -> 12,798 a year) while KSI crashes did not, which suggests
#     fewer minor crashes are reported. Shares "of all crashes" depend on that.
#   * Corridors are built from the street the officer reported. A crash at an intersection
#     counts for one street only, and long roads rank high simply because they are long.
#     Main lanes and frontage roads are one corridor (IH 35 includes its service roads).
#     Named roads that carry a highway number stay separate (Research Blvd is part of
#     US 183; Ben White Blvd is part of US 290 / SH 71); the highway_group column gives the
#     ranking by highway number too. About 50 more KSI crashes in 2021-2025 have IH 35 in
#     address_display but were filed under the cross street.
#   * Counts, not rates. Austin's population grew over the period; rates per 100,000
#     residents come in the next step.
#
# Run from the project root after 02_clean.R (open the .Rproj in RStudio, then Source this file).

library(readr)
library(dplyr)
library(tidyr)

if (!file.exists("Austin_Traffic_Crash.Rproj")) {
  stop("Run this from the project root (the folder with the .Rproj file).")
}

clean_gz  <- file.path("data", "clean", "austin_crashes_clean.csv.gz")
log_csv   <- file.path("data", "clean", "clean_log.csv")
table_dir <- file.path("output", "tables")
recent    <- 2021:2025
periods   <- tibble(period = c("2010-2015 (before)", "2016 (Action Plan year)",
                               "2017-2019 (after, before COVID)", "2020 (pandemic year)",
                               "2021-2025 (after, recent)",
                               # same window without 2025, whose serious-injury coding changed
                               "2021-2024 (after, recent, without 2025)"),
                    first  = c(2010L, 2016L, 2017L, 2020L, 2021L, 2021L),
                    last   = c(2015L, 2016L, 2019L, 2020L, 2025L, 2024L))
modes     <- c("pedestrian", "bicycle", "motorcycle", "micromobility", "motor_vehicle", "other")

if (!file.exists(clean_gz)) stop(clean_gz, " not found. Run scripts/02_clean.R first.")

# Explicit types for every column used; the rest stay text. na = "" so the street literally
# named "NA" stays a street. crash_date is a plain date in Austin local time.
count_cols <- c("death_cnt", "sus_serious_injry_cnt",
                paste0(modes, "_death_count"), paste0(modes, "_serious_injury_count"))
crashes <- read_csv(
  clean_gz, na = "", trim_ws = FALSE, progress = FALSE,
  col_types = cols(
    id = col_character(), crash_date = col_date(format = "%Y-%m-%d"),
    year = col_integer(), hour = col_integer(), weekday = col_character(),
    ksi_crash = col_logical(), fatal_crash = col_logical(), serious_crash = col_logical(),
    is_temp_record = col_logical(),
    !!!setNames(rep(list(col_integer()), length(count_cols)), count_cols),
    .default = col_character()
  )
)

# ---- The file must be the one 02_clean.R logged ---------------------------------------
# trim_ws = FALSE keeps the indented step labels ("  KSI crashes") as written. Without it,
# readr trims them, the lookup finds nothing, and stopifnot() passes on an empty comparison.
clean_log <- read_csv(log_csv, col_types = cols(.default = col_character()), trim_ws = FALSE)
logged <- function(step) {
  v <- clean_log$value[clean_log$step == step]
  if (length(v) != 1) stop("clean_log.csv has no single row named '", step, "'.")
  v
}
stopifnot(
  nrow(crashes) == as.integer(logged("clean table (one row per crash)")),
  sum(crashes$ksi_crash)   == as.integer(logged("  KSI crashes")),
  sum(crashes$fatal_crash) == as.integer(logged("  fatal crashes (death_cnt > 0)")),
  sum(crashes$death_cnt)   == as.integer(logged("  people killed (sum death_cnt)")),
  !anyDuplicated(crashes$id),
  !anyNA(crashes[c("crash_date", "year", "hour", "weekday", "ksi_crash", "fatal_crash",
                   "serious_crash", count_cols)])
)
data_through <- max(crashes$crash_date)
latest_year  <- as.integer(format(data_through, "%Y"))
# The latest year is partial unless the data runs to 31 December.
partial_year <- if (format(data_through, "%m-%d") == "12-31") NA_integer_ else latest_year
full_years   <- setdiff(sort(unique(crashes$year)), partial_year)
stopifnot(all(unlist(periods[c("first", "last")]) %in% full_years), all(recent %in% full_years))

# ---- 1. By year ------------------------------------------------------------------------------
by_year <- crashes |>
  summarise(
    crashes                 = n(),
    ksi_crashes             = sum(ksi_crash),
    fatal_crashes           = sum(fatal_crash),
    people_killed           = sum(death_cnt),
    serious_injury_crashes  = sum(serious_crash),
    people_seriously_injured = sum(sus_serious_injry_cnt),
    temp_record_crashes     = sum(is_temp_record),   # police-reported fatal, not yet in CRIS
    .by = year
  ) |>
  arrange(year) |>
  mutate(ksi_per_1000_crashes = round(1000 * ksi_crashes / crashes, 1),
         partial_year         = year %in% .env$partial_year)   # .env: the variable, not a column
stopifnot(sum(by_year$crashes) == nrow(crashes))     # every crash falls in one year

# ---- 2. Before / after Vision Zero: yearly averages per period -------------------------------
# Average per year (not totals), because the periods have different lengths.
period_rows <- lapply(seq_len(nrow(periods)), function(i) {
  p <- periods[i, ]
  by_year |>
    filter(year >= p$first, year <= p$last) |>
    summarise(period = p$period, years = paste0(p$first, "-", p$last), n_years = n(),
              across(c(crashes, ksi_crashes, fatal_crashes, people_killed,
                       serious_injury_crashes, people_seriously_injured), ~ sum(.x) / n()))
})
vz_periods <- bind_rows(period_rows)
stopifnot(identical(vz_periods$n_years, periods$last - periods$first + 1L))
base <- vz_periods[1, ]                              # 2010-2015
vz_periods <- vz_periods |>
  mutate(pct_change_fatal_vs_before   = round(100 * (fatal_crashes / base$fatal_crashes - 1)) + 0,
         pct_change_serious_vs_before = round(100 * (serious_injury_crashes / base$serious_injury_crashes - 1)) + 0,
         pct_change_ksi_vs_before     = round(100 * (ksi_crashes / base$ksi_crashes - 1)) + 0,  # + 0 turns -0 into 0
         across(c(crashes, ksi_crashes, fatal_crashes, people_killed,
                  serious_injury_crashes, people_seriously_injured), ~ round(.x, 1)))

# ---- 3. People killed or seriously injured, by how they were travelling ---------------------
# Person counts by mode add up to the crash totals (checked in 02_clean.R; checked again here).
mode_year <- crashes |>
  summarise(across(all_of(c(paste0(modes, "_death_count"), paste0(modes, "_serious_injury_count"))), sum),
            .by = year) |>
  pivot_longer(-year, names_to = c("mode", ".value"),
               names_pattern = paste0("^(", paste(modes, collapse = "|"), ")_(death|serious_injury)_count$")) |>
  rename(killed = death, seriously_injured = serious_injury) |>
  mutate(people_ksi = killed + seriously_injured, partial_year = year %in% .env$partial_year) |>
  arrange(year, match(mode, modes))
check <- mode_year |> summarise(k = sum(killed), s = sum(seriously_injured), .by = year) |>
  inner_join(by_year, by = "year")
stopifnot(nrow(check) == nrow(by_year), check$k == check$people_killed,
          check$s == check$people_seriously_injured)

# ---- 4. When: weekday x hour, recent window ---------------------------------------------------
weekdays_en <- c("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
stopifnot(all(crashes$weekday %in% weekdays_en), all(crashes$hour %in% 0:23))
recent_crashes <- crashes |> filter(year %in% recent)
weekday_hour <- recent_crashes |>
  summarise(crashes = n(), ksi_crashes = sum(ksi_crash), fatal_crashes = sum(fatal_crash),
            .by = c(weekday, hour)) |>
  # every weekday x hour cell, with 0 where nothing happened (so a heat map has no gaps)
  complete(weekday = weekdays_en, hour = 0:23,
           fill = list(crashes = 0L, ksi_crashes = 0L, fatal_crashes = 0L)) |>
  mutate(weekday = factor(weekday, levels = weekdays_en)) |>
  arrange(weekday, hour) |>
  mutate(weekday = as.character(weekday))
stopifnot(nrow(weekday_hour) == 7 * 24, sum(weekday_hour$ksi_crashes) == sum(recent_crashes$ksi_crash))

# Night = clock hours 8 pm to 4:59 am (not darkness: sunset moves with the season). Hours 0-4
# sit on the next calendar day, so 1 am Saturday in the table is "Friday night".
# Compare night's share of KSI and fatal crashes with its share of all crashes, now and in
# 2010-2015, to see whether the night pattern is new.
night_hours <- c(20:23, 0:4)
night_shares <- function(df) {
  df |> summarise(share_of_crashes     = mean(hour %in% night_hours),
                  share_of_ksi_crashes = sum(ksi_crash & hour %in% night_hours) / sum(ksi_crash),
                  share_of_fatal       = sum(fatal_crash & hour %in% night_hours) / sum(fatal_crash))
}
night        <- night_shares(recent_crashes)
night_before <- night_shares(filter(crashes, year %in% 2010:2015))

# ---- 5. Where: corridors, recent window -------------------------------------------------------
# One label per road: drop the direction prefix and suffixes (N, BLVD, NB, SVRD ...) and give
# highways one name. If the officer wrote "NOT REPORTED", use the street in address_display.
corridor_of <- function(street, address) {
  x <- ifelse(is.na(street) | street == "NOT REPORTED",
              sub(" & .*$", "", sub("^[0-9]+ ", "", address)),   # "9500 IH 35" -> "IH 35"
              street)
  x <- gsub("\\s+", " ", trimws(toupper(x)))
  # Officers sometimes put the house number in the street field too ("10000 BLOCK OF N IH 35
  # NB", "3701 N IH 35"). Strip it only when a direction or highway word follows, so names
  # that start with a number ("183 TOLL", "130 SB") are kept.
  x <- sub("^[0-9]+ (BLOCK OF |BLK )?(?=([NSEW] |IH|US|SH|STATE|HIGHWAY|LOOP))", "", x, perl = TRUE)
  x <- sub("^(N|S|E|W|NORTH|SOUTH|EAST|WEST) ", "", x)
  x <- sub("^TO ", "", x)                             # ramps: "TO IH 35 NB RAMP"
  highways <- c(                                      # regex on the start of the name -> label
    "^(IH|I|INTERSTATE|INTERSTATE HWY|HIGHWAY|HWY)[ -]?35\\b" = "IH 35",
    "^35( |$)"                                           = "IH 35",
    "(^| )TO (IH|I)[ -]?35\\b"                           = "IH 35",   # "RIVERSIDE TO IH 35 NB RAMP"
    "^(MOPAC|MO-PAC|MO PAC|LOOP 1|SL 1)\\b"               = "MOPAC (LOOP 1)",
    "^(US HWY |US |SH )?183 ?A\\b"                        = "183A (TOLL)",  # its own toll road
    "^(US|IH|HWY|US HWY|SH|STATE HIGHWAY)[ -]?183\\b"     = "US 183",
    "^183( |$)"                                          = "US 183",
    "^(US|HWY|US HWY|TOLL ROAD|SH|STATE HIGHWAY)[ -]?290\\b" = "US 290",
    "^290( |$)"                                          = "US 290",
    "^(SH|STATE HIGHWAY|HWY|IH)[ -]?71\\b"                = "SH 71",
    "^(SH|STATE HIGHWAY)[ -]?45\\b"                       = "SH 45",
    "^(SH|STATE HIGHWAY)[ -]?130\\b"                      = "SH 130",
    "^(LOOP 360|CAPITAL OF TEXAS|CAPITOL OF TEXAS|CAPITAL OF TX)\\b" = "LOOP 360 (CAPITAL OF TEXAS)")
  out <- rep(NA_character_, length(x))
  for (p in names(highways)) out[is.na(out) & grepl(p, x)] <- highways[[p]]
  # Farm / ranch roads: FM 620, RM 2222, RR 620 ... -> "FM/RM 620"
  fm <- is.na(out) & grepl("^(FM|RM|RR|FARM TO MARKET|RANCH TO MARKET|RANCH RD)[ -]?[0-9]+\\b", x)
  out[fm] <- paste("FM/RM", sub("^[^0-9]*([0-9]+).*$", "\\1", x[fm]))
  # Other streets: strip trailing direction / type words (up to 3, e.g. "BLVD SVRD NB").
  rest <- x
  for (i in 1:3) rest <- sub(" (NB|SB|EB|WB|SVRD|SRD|SERVICE RD|FRONTAGE RD|BLVD|DR|ST|RD|AVE|LN|PKWY|HWY|EXPY|EXPWY|FWY|TRL|CIR)$", "", rest)
  out <- ifelse(is.na(out), rest, out)
  out <- ifelse(is.na(out) | out == "" | out == "NOT REPORTED", "(street not reported)", out)
  # Guard: anything that still reads like IH 35 must have landed on IH 35.
  stopifnot(!any(grepl("\\bI(H)? ?35\\b|INTERSTATE (HWY )?35\\b", x) & out != "IH 35"))
  out
}
# Named roads that are sections of a highway. They stay under their street names, and this
# column lets the README also give the ranking by highway number.
highway_group <- c("US 183" = "US 183", "RESEARCH" = "US 183", "ED BLUESTEIN" = "US 183",
                   "US 290" = "US 290 / SH 71", "SH 71" = "US 290 / SH 71",
                   "BEN WHITE" = "US 290 / SH 71")

corridors <- recent_crashes |>
  filter(ksi_crash) |>
  mutate(corridor = corridor_of(rpt_street_name, address_display)) |>
  summarise(ksi_crashes            = n(),
            fatal_crashes          = sum(fatal_crash),
            people_killed          = sum(death_cnt),
            serious_injury_crashes = sum(serious_crash),
            # how many spellings were merged, and how many rows came from address_display
            raw_street_names       = n_distinct(rpt_street_name[rpt_street_name != "NOT REPORTED"]),
            street_from_address    = sum(is.na(rpt_street_name) | rpt_street_name == "NOT REPORTED"),
            .by = corridor) |>
  mutate(share_of_ksi_pct = round(100 * ksi_crashes / sum(ksi_crashes), 1),
         highway_group    = unname(highway_group[corridor])) |>
  arrange(desc(ksi_crashes), corridor)
stopifnot(sum(corridors$ksi_crashes) == sum(recent_crashes$ksi_crash))
by_highway_group <- corridors |>
  filter(!is.na(highway_group)) |>
  summarise(ksi_crashes = sum(ksi_crashes), fatal_crashes = sum(fatal_crashes), .by = highway_group)
corridor_value <- function(name, col) corridors[[col]][corridors$corridor == name]

# ---- 6. Save ---------------------------------------------------------------------------------
dir.create(table_dir, recursive = TRUE, showWarnings = FALSE)
write_csv(by_year,      file.path(table_dir, "ksi_by_year.csv"))
write_csv(vz_periods,   file.path(table_dir, "vision_zero_periods.csv"))
write_csv(mode_year,    file.path(table_dir, "people_ksi_by_mode_year.csv"))
write_csv(weekday_hour, file.path(table_dir, "ksi_by_weekday_hour_2021_2025.csv"))
write_csv(corridors,    file.path(table_dir, "ksi_by_corridor_2021_2025.csv"))

pct <- function(x) round(100 * x, 1)
mode_shares <- function(years) {
  mode_year |> filter(year %in% years) |>
    summarise(killed = sum(killed), .by = mode) |>
    mutate(share_killed = killed / sum(killed))
}
ped_killed <- function(years) {
  m <- mode_shares(years)
  sprintf("%s (%d of %d)", pct(m$share_killed[m$mode == "pedestrian"]),
          m$killed[m$mode == "pedestrian"], sum(m$killed))
}
period_value <- function(label, col) format(vz_periods[[col]][vz_periods$period == label])
before_lbl <- "2010-2015 (before)"; recent_lbl <- "2021-2025 (after, recent)"
no2025_lbl <- "2021-2024 (after, recent, without 2025)"
group_value <- function(g) sprintf("%d KSI, %d fatal", by_highway_group$ksi_crashes[by_highway_group$highway_group == g],
                                   by_highway_group$fatal_crashes[by_highway_group$highway_group == g])
summary_tbl <- tribble(
  ~item, ~value,
  "portal version (UTC)",                          logged("portal version (UTC)"),
  "clean CSV md5 (uncompressed)",                  logged("clean CSV md5 (uncompressed)"),
  "data through",                                  format(data_through),
  "partial year left out of comparisons",          as.character(partial_year),
  "crashes per year, 2010-2015",                   period_value(before_lbl, "crashes"),
  "crashes per year, 2021-2025",                   period_value(recent_lbl, "crashes"),
  "fatal crashes per year, 2010-2015",             period_value(before_lbl, "fatal_crashes"),
  "fatal crashes per year, 2021-2025",             period_value(recent_lbl, "fatal_crashes"),
  "people killed per year, 2010-2015",             period_value(before_lbl, "people_killed"),
  "people killed per year, 2021-2025",             period_value(recent_lbl, "people_killed"),
  "serious-injury crashes per year, 2010-2015",    period_value(before_lbl, "serious_injury_crashes"),
  "serious-injury crashes per year, 2021-2024",    period_value(no2025_lbl, "serious_injury_crashes"),
  "serious-injury crashes, 2025",                  format(by_year$serious_injury_crashes[by_year$year == 2025]),
  "KSI crashes per year, 2010-2015",               period_value(before_lbl, "ksi_crashes"),
  "KSI crashes per year, 2021-2024",               period_value(no2025_lbl, "ksi_crashes"),
  "2010-2015: night (8pm-5am) share of all / KSI / fatal crashes, %",
    paste(pct(unlist(night_before)), collapse = " / "),
  "2021-2025: night (8pm-5am) share of all / KSI / fatal crashes, %",
    paste(pct(unlist(night)), collapse = " / "),
  "2010-2015: pedestrians, share of people killed, %", ped_killed(2010:2015),
  "2021-2025: pedestrians, share of people killed, %", ped_killed(recent),
  "2021-2025: IH 35 KSI crashes / fatal / killed",
    paste(corridor_value("IH 35", "ksi_crashes"), corridor_value("IH 35", "fatal_crashes"),
          corridor_value("IH 35", "people_killed"), sep = " / "),
  "2021-2025: IH 35 share of KSI crashes, %",      format(corridor_value("IH 35", "share_of_ksi_pct")),
  "2021-2025: Lamar KSI crashes",                  format(corridor_value("LAMAR", "ksi_crashes")),
  "2021-2025: MoPac KSI crashes",                  format(corridor_value("MOPAC (LOOP 1)", "ksi_crashes")),
  "2021-2025: US 290 / SH 71 incl. Ben White",     group_value("US 290 / SH 71"),
  "2021-2025: US 183 incl. Research, Ed Bluestein", group_value("US 183"),
  "R / readr / dplyr / tidyr versions",
    paste(getRversion(), packageVersion("readr"), packageVersion("dplyr"), packageVersion("tidyr"), sep = " / ")
)
write_csv(summary_tbl, file.path(table_dir, "analysis_summary.csv"))

print(as.data.frame(vz_periods[c("period", "n_years", "fatal_crashes", "serious_injury_crashes",
                                 "ksi_crashes", "pct_change_fatal_vs_before",
                                 "pct_change_serious_vs_before")]), right = FALSE)
print(as.data.frame(summary_tbl), right = FALSE)
cat("Top 10 corridors, KSI crashes 2021-2025:\n")
print(as.data.frame(head(corridors, 10)), right = FALSE)
