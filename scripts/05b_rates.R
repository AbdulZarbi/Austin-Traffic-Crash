# 05b_rates.R
# Turns the step 5 counts into rates per 100,000 residents, so that population growth is not
# read as a change in risk.
#
# Inputs : output/tables/ksi_by_year.csv, people_ksi_by_mode_year.csv, analysis_summary.csv
#          (all from 05_analysis.R) and data/clean/clean_log.csv (from 02_clean.R)
#          U.S. Census Bureau city population estimates (public domain), downloaded here:
#            2010-2019  2010-2020 intercensal estimates   sub-est2020int.csv (all US places)
#            2020-2025  Vintage 2025 estimates            sub-est2025_48.csv (Texas places)
# Outputs: data/raw/large/census/            the two Census files (gitignored, ~10 MB)
#          data/raw/census_manifest.csv      url, bytes and md5 of each Census file
#          data/clean/austin_population.csv  July 1 population by year, and its source
#          output/tables/ksi_rates_by_year.csv
#          output/tables/vision_zero_period_rates.csv
#          output/tables/rates_summary.csv   headline rates for the README
#
# Why these two Census series:
#   * Each series is built on ONE set of city limits for all its years: the intercensal series
#     uses Austin's limits of 2020 for every year back to 2010, Vintage 2025 those of 1 January 2025.
#     You can see it in the file: the intercensal 2010 base is 801,862 people, more than the
#     790,390 the 2010 Census counted, because areas annexed by 2020 are counted back to 2010.
#     The crash data also uses current limits for every year, so the crashes (numerator) and
#     the residents (denominator) cover nearly the same area. Older vintages would not.
#   * The intercensal series replaces the old Vintage 2020 estimates and is adjusted to the
#     2020 Census, so there is no visible jump where the two series meet (2019 -> 2020 +1.2%,
#     next to +1.4% the year before). The remaining mismatch (2020 limits hold ~0.4% more
#     people than 2025 limits) makes the 2010-2015 rates ~0.4% low, i.e. it slightly
#     overstates a rise and understates a fall.
#   * The July 1 estimate is the population for the calendar year (standard practice).
#   * There is no Census estimate yet for 2026 (the partial year), so it has no rate.
#
# Rate for a period = total events / total person-years x 100,000, i.e. the same as the
# yearly average count divided by the yearly average population. It is not the mean of the
# yearly rates. Rates use residents only; visitors and commuters also drive in Austin.
#
# Run from the project root after 05_analysis.R (open the .Rproj in RStudio, then Source).

library(readr)
library(dplyr)
library(tidyr)

if (!file.exists("Austin_Traffic_Crash.Rproj")) {
  stop("Run this from the project root (the folder with the .Rproj file).")
}

census_dir   <- file.path("data", "raw", "large", "census")
manifest_csv <- file.path("data", "raw", "census_manifest.csv")
pop_csv      <- file.path("data", "clean", "austin_population.csv")
log_csv      <- file.path("data", "clean", "clean_log.csv")
table_dir    <- file.path("output", "tables")

census_base <- "https://www2.census.gov/programs-surveys/popest/datasets"
sources <- tibble(
  series     = c("2010-2020 intercensal", "Vintage 2025"),
  file       = c("sub-est2020int.csv", "sub-est2025_48.csv"),
  url        = c(paste0(census_base, "/2010-2020/intercensal/cities/sub-est2020int.csv"),
                 paste0(census_base, "/2020-2025/cities/totals/sub-est2025_48.csv")),
  years_used = list(2010:2019, 2020:2025)
)
# Austin city in the Census files: state 48 (Texas), place 05000.
# SUMLEV 162 = the whole city; 157 = the part of the city inside one county.
austin_state <- "48"
austin_place <- "05000"

# Same periods as 05_analysis.R, so the rates line up with vision_zero_periods.csv.
periods <- tibble(period = c("2010-2015 (before)", "2016 (Action Plan year)",
                             "2017-2019 (after, before COVID)", "2020 (pandemic year)",
                             "2021-2025 (after, recent)",
                             "2021-2024 (after, recent, without 2025)"),
                  first  = c(2010L, 2016L, 2017L, 2020L, 2021L, 2021L),
                  last   = c(2015L, 2016L, 2019L, 2020L, 2025L, 2024L))

# ---- 1. Download the Census files (once; they are final releases) -----------------------
dir.create(census_dir, recursive = TRUE, showWarnings = FALSE)
old_opts <- options(timeout = max(600, getOption("timeout")))  # R's default 60 s can cut off 9 MB
for (i in seq_len(nrow(sources))) {
  dest <- file.path(census_dir, sources$file[i])
  if (file.exists(dest)) next
  tmp <- tempfile(fileext = ".csv")
  download.file(sources$url[i], tmp, mode = "wb", quiet = TRUE)
  # A Census error page would be HTML, not the CSV header.
  if (!startsWith(readLines(tmp, n = 1, warn = FALSE), "SUMLEV,")) {
    stop(sources$url[i], " did not return the expected CSV.")
  }
  stopifnot(file.copy(tmp, dest, overwrite = TRUE))
  unlink(tmp)
}
options(old_opts)
paths <- file.path(census_dir, sources$file)

# No timestamp in the manifest: the md5 identifies the file, and the manifest stays the same
# on every rerun unless the Census Bureau changes a file.
manifest <- tibble(series = sources$series, file = sources$file, url = sources$url,
                   years_used = vapply(sources$years_used,
                                       function(y) paste(range(y), collapse = "-"), ""),
                   bytes = file.size(paths), md5 = unname(tools::md5sum(paths)))
if (file.exists(manifest_csv)) {
  old <- read_csv(manifest_csv, col_types = cols(.default = col_character()))
  changed <- setdiff(manifest$md5, old$md5)
  if (length(changed) > 0) {
    message("Note: a Census file differs from the committed manifest (", changed[1], ").")
  }
}

# ---- 2. Austin's population by year ----------------------------------------------------
# All columns as text, so codes keep their leading zeros ("048" would otherwise become 48).
read_austin <- function(path) {
  read_csv(path, col_types = cols(.default = col_character()), na = "", progress = FALSE) |>
    filter(STATE == austin_state, PLACE == austin_place, SUMLEV %in% c("162", "157"))
}
to_long <- function(x) {
  x |>
    select(SUMLEV, COUNTY, starts_with("POPESTIMATE")) |>
    pivot_longer(starts_with("POPESTIMATE"), names_to = "year", values_to = "population",
                 names_pattern = "POPESTIMATE([0-9]{4})") |>
    mutate(year = as.integer(year), population = as.integer(population))
}

pop_parts <- list()
for (i in seq_len(nrow(sources))) {
  x <- read_austin(paths[i])
  city <- x[x$SUMLEV == "162", ]
  stopifnot(nrow(city) == 1, city$NAME == "Austin city", city$STNAME == "Texas")
  long <- to_long(x)
  stopifnot(!anyNA(long$population), all(sources$years_used[[i]] %in% long$year))
  # The county parts (Travis, Williamson, Hays, Bastrop) must add up to the city total.
  totals <- long |>
    group_by(year) |>
    summarise(city = sum(population[SUMLEV == "162"]), parts = sum(population[SUMLEV == "157"]),
              .groups = "drop")
  stopifnot(all(totals$city == totals$parts))
  pop_parts[[i]] <- long |>
    filter(SUMLEV == "162", year %in% sources$years_used[[i]]) |>
    transmute(year, population, census_series = sources$series[i])
  if (i == 1) census2020_in_2020_limits <- as.integer(city$CENSUS2020POP)
  if (i == 2) census2020_in_2025_limits <- as.integer(city$ESTIMATESBASE2020)
}
population <- bind_rows(pop_parts) |> arrange(year)
stopifnot(identical(population$year, 2010:2025), all(population$population > 0))

# Where the two series meet: the April 2020 Census count on 2020 limits vs the Vintage 2025
# base for April 2020 (2025 limits, plus any corrections to the 2020 count). A big gap would
# mean the two series do not join cleanly. It only catches the NET change: annexations and
# de-annexations in different places could cancel out.
limits_gap_pct <- 100 * (census2020_in_2025_limits / census2020_in_2020_limits - 1)
stopifnot(abs(limits_gap_pct) < 2)

# ---- 3. The step 5 counts, from the same data pull -------------------------------------
# trim_ws = FALSE keeps the indented step labels ("  fatal crashes ...") as written, and each
# lookup must find exactly one row: comparing with an empty result would let stopifnot() pass.
clean_log <- read_csv(log_csv, col_types = cols(.default = col_character()), trim_ws = FALSE)
summary5  <- read_csv(file.path(table_dir, "analysis_summary.csv"),
                      col_types = cols(.default = col_character()), trim_ws = FALSE)
lookup <- function(tbl, key_col, key) {
  v <- tbl$value[tbl[[key_col]] == key]
  if (length(v) != 1) stop("No single row named '", key, "'.")
  v
}
clean_md5 <- lookup(clean_log, "step", "clean CSV md5 (uncompressed)")
stopifnot(lookup(summary5, "item", "clean CSV md5 (uncompressed)") == clean_md5)

count_cols <- c("crashes", "ksi_crashes", "fatal_crashes", "people_killed",
                "serious_injury_crashes", "people_seriously_injured")
by_year <- read_csv(file.path(table_dir, "ksi_by_year.csv"),
                    col_types = cols(year = col_integer(), partial_year = col_logical(),
                                     !!!setNames(rep(list(col_integer()), length(count_cols)),
                                                 count_cols),
                                     .default = col_character()))
mode_year <- read_csv(file.path(table_dir, "people_ksi_by_mode_year.csv"),
                      col_types = cols(year = col_integer(), mode = col_character(),
                                       killed = col_integer(), seriously_injured = col_integer(),
                                       partial_year = col_logical(), .default = col_character()))
stopifnot(sum(by_year$ksi_crashes)   == as.integer(lookup(clean_log, "step", "  KSI crashes")),
          sum(by_year$fatal_crashes) == as.integer(lookup(clean_log, "step",
                                                          "  fatal crashes (death_cnt > 0)")),
          sum(by_year$people_killed) == as.integer(lookup(clean_log, "step",
                                                          "  people killed (sum death_cnt)")),
          sum(mode_year$killed)      == sum(by_year$people_killed))
ped <- mode_year |>
  filter(mode == "pedestrian") |>
  select(year, pedestrians_killed = killed, pedestrians_seriously_injured = seriously_injured)

full_years <- by_year$year[!by_year$partial_year]
stopifnot(all(full_years %in% population$year), all(population$year %in% full_years),
          nrow(ped) == nrow(by_year))

# ---- 4. Rates by year ------------------------------------------------------------------
rate_cols <- c("ksi_crashes", "fatal_crashes", "people_killed", "serious_injury_crashes",
               "people_seriously_injured", "pedestrians_killed")
per_100k <- function(n, pop) 1e5 * n / pop

rates_year <- by_year |>
  filter(!partial_year) |>
  select(year, all_of(count_cols)) |>
  left_join(ped, by = "year") |>
  inner_join(population, by = "year") |>
  mutate(across(all_of(rate_cols), ~ round(per_100k(.x, population), 2),
                .names = "{.col}_per_100k"))
stopifnot(nrow(rates_year) == length(full_years))

# ---- 5. Rates by period (events / person-years) ----------------------------------------
period_rows <- lapply(seq_len(nrow(periods)), function(i) {
  p <- periods[i, ]
  d <- rates_year[rates_year$year >= p$first & rates_year$year <= p$last, ]
  tibble(period = p$period, years = paste(p$first, p$last, sep = "-"), n_years = nrow(d),
         avg_population = sum(d$population) / nrow(d),
         !!!setNames(lapply(rate_cols, function(col) per_100k(sum(d[[col]]), sum(d$population))),
                     paste0(rate_cols, "_per_100k")))
})
period_rates <- bind_rows(period_rows)
stopifnot(identical(period_rates$n_years, periods$last - periods$first + 1L))
base <- period_rates[1, ]                                # 2010-2015
pct_vs_before <- function(col) round(100 * (period_rates[[col]] / base[[col]] - 1)) + 0  # +0: no "-0"
period_rates <- period_rates |>
  mutate(pct_change_fatal_rate_vs_before      = pct_vs_before("fatal_crashes_per_100k"),
         pct_change_killed_rate_vs_before     = pct_vs_before("people_killed_per_100k"),
         pct_change_serious_rate_vs_before    = pct_vs_before("serious_injury_crashes_per_100k"),
         pct_change_ksi_rate_vs_before        = pct_vs_before("ksi_crashes_per_100k"),
         pct_change_pedestrian_rate_vs_before = pct_vs_before("pedestrians_killed_per_100k"),
         avg_population = round(avg_population),
         across(ends_with("_per_100k"), ~ round(.x, 2)))

# ---- 6. Write ---------------------------------------------------------------------------
write_csv(manifest,     manifest_csv)
write_csv(population,   pop_csv)
write_csv(rates_year,   file.path(table_dir, "ksi_rates_by_year.csv"))
write_csv(period_rates, file.path(table_dir, "vision_zero_period_rates.csv"))

period_value <- function(label, col) format(period_rates[[col]][period_rates$period == label])
before <- "2010-2015 (before)"
after  <- "2021-2025 (after, recent)"
after4 <- "2021-2024 (after, recent, without 2025)"
pop_of <- function(y) population$population[population$year == y]
summary_tbl <- tribble(
  ~item, ~value,
  "clean CSV md5 (uncompressed)",                       clean_md5,
  "Census files (md5)",                                 paste(manifest$file, manifest$md5,
                                                              sep = " ", collapse = "; "),
  "population July 1: 2010 / 2015 / 2025",              paste(pop_of(2010), pop_of(2015),
                                                              pop_of(2025), sep = " / "),
  "population growth 2010-2025, %",                     format(round(100 * (pop_of(2025) /
                                                                      pop_of(2010) - 1), 1)),
  "average population: 2010-2015 / 2021-2025",          paste(period_value(before, "avg_population"),
                                                              period_value(after, "avg_population"),
                                                              sep = " / "),
  "fatal crashes per 100k: 2010-2015 / 2021-2025",      paste(period_value(before, "fatal_crashes_per_100k"),
                                                              period_value(after, "fatal_crashes_per_100k"),
                                                              sep = " / "),
  "fatal crash rate change 2021-2025 vs 2010-2015, %",  period_value(after, "pct_change_fatal_rate_vs_before"),
  "people killed per 100k: 2010-2015 / 2021-2025",      paste(period_value(before, "people_killed_per_100k"),
                                                              period_value(after, "people_killed_per_100k"),
                                                              sep = " / "),
  "serious-injury crashes per 100k: 2010-2015 / 2021-2024",
                                                        paste(period_value(before, "serious_injury_crashes_per_100k"),
                                                              period_value(after4, "serious_injury_crashes_per_100k"),
                                                              sep = " / "),
  "serious-injury crash rate change 2021-2024 vs 2010-2015, %",
                                                        period_value(after4, "pct_change_serious_rate_vs_before"),
  "KSI crashes per 100k: 2010-2015 / 2021-2024",        paste(period_value(before, "ksi_crashes_per_100k"),
                                                              period_value(after4, "ksi_crashes_per_100k"),
                                                              sep = " / "),
  "KSI crash rate change 2021-2024 vs 2010-2015, %",    period_value(after4, "pct_change_ksi_rate_vs_before"),
  "pedestrians killed per 100k: 2010-2015 / 2021-2025", paste(period_value(before, "pedestrians_killed_per_100k"),
                                                              period_value(after, "pedestrians_killed_per_100k"),
                                                              sep = " / "),
  "pedestrian death rate change 2021-2025 vs 2010-2015, %",
                                                        period_value(after, "pct_change_pedestrian_rate_vs_before"),
  "April 2020 population: Census on 2020 limits / V2025 base on 2025 limits", paste(census2020_in_2020_limits,
                                                              census2020_in_2025_limits, sep = " / "),
  "R / readr / dplyr / tidyr versions",                 paste(getRversion(), packageVersion("readr"),
                                                              packageVersion("dplyr"),
                                                              packageVersion("tidyr"), sep = " / ")
)
write_csv(summary_tbl, file.path(table_dir, "rates_summary.csv"))

print(as.data.frame(period_rates[c("period", "avg_population", "fatal_crashes_per_100k",
                                   "serious_injury_crashes_per_100k", "pedestrians_killed_per_100k",
                                   "pct_change_fatal_rate_vs_before",
                                   "pct_change_serious_rate_vs_before")]))
print(as.data.frame(summary_tbl))
