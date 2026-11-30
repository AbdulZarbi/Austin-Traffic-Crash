# 06_figures.R
# Four README figures: the trend per resident, pedestrians, when, and where.
#
# Input  : output/tables/ksi_rates_by_year.csv, vision_zero_period_rates.csv, rates_summary.csv
#          (05b_rates.R); ksi_by_weekday_hour_2021_2025.csv, ksi_by_corridor_2021_2025.csv,
#          analysis_summary.csv (05_analysis.R); data/clean/clean_log.csv (02_clean.R)
# Output : output/figures/fig1_fatal_serious_rates_by_year.png
#          output/figures/fig2_pedestrian_deaths_by_year.png
#          output/figures/fig3_ksi_weekday_hour_2021_2025.png
#          output/figures/fig4_top_corridors_ksi_2021_2025.png
#          The input tables are each figure's "table view": every plotted value is in a CSV
#          (fig 2's "everyone else" line is people_killed - pedestrians_killed from
#          ksi_rates_by_year.csv; fig 4's light segment is ksi_crashes - fatal_crashes).
#
# Design choices (dataviz skill, same look as the Texas_Air_Polution2025 figures):
#   * One y-axis per panel, never two scales on one plot. Fatal and serious-injury rates
#     differ ~5x in size, so fig 1 has two panels, each starting at 0.
#   * Color = identity within each figure: reference palette slots 1-2 (blue, orange, light
#     mode), a pair that passes the palette's colorblind checks; each figure names its series
#     in a legend or label. The heatmap uses one blue ramp, light -> dark.
#   * Fonts: "sans" is Helvetica on macOS. Another system may pick a wider font, so the PNG
#     bytes (and title widths) can differ there; the md5 checks assume this Mac. Package
#     versions are printed at the end. legend.location needs ggplot2 >= 3.5.0.
#   * Thin marks, hairline grid, labels only where they carry the story.
#   * Text is ink (black/gray), never the series color.
#   * Plain ASCII in all text (hyphens, not dashes) so the figures render the same in any
#     R session encoding.
#
# Run from the project root after 05_analysis.R and 05b_rates.R (open the .Rproj, then Source).

library(readr)
library(dplyr)
library(ggplot2)
library(patchwork)   # stacks the two panels of fig 1

if (!file.exists("Austin_Traffic_Crash.Rproj")) {
  stop("Run this from the project root (the folder with the .Rproj file).")
}

table_dir <- file.path("output", "tables")
fig_dir   <- file.path("output", "figures")
dir.create(fig_dir, recursive = TRUE, showWarnings = FALSE)

in_table <- function(file, ...) {
  path <- file.path(table_dir, file)
  if (!file.exists(path)) stop("Missing ", path, " - run 05_analysis.R and 05b_rates.R first.")
  read_csv(path, progress = FALSE, ...)
}

# ---- Look: palette + theme ---------------------------------------------------------------
col_series <- c(blue = "#2a78d6", orange = "#eb6834")
ink <- c(surface = "#fcfcfb", primary = "#0b0b0b", secondary = "#52514e",
         grid = "#e1e0d9", axis = "#c3c2b7")
ramp_blue <- c("#cde2fb", "#9ec5f4", "#6da7ec", "#3987e5", "#256abf", "#184f95", "#0d366b")

theme_project <- function() {
  theme_minimal(base_size = 11) +
    theme(plot.background   = element_rect(fill = ink[["surface"]], colour = NA),
          panel.background  = element_rect(fill = ink[["surface"]], colour = NA),
          panel.grid.minor  = element_blank(),
          panel.grid.major  = element_line(colour = ink[["grid"]], linewidth = 0.3),
          text              = element_text(colour = ink[["primary"]]),
          axis.text         = element_text(colour = ink[["secondary"]]),
          axis.title        = element_text(colour = ink[["secondary"]], size = 10),
          plot.title        = element_text(face = "bold", size = 13),
          plot.subtitle     = element_text(colour = ink[["secondary"]], lineheight = 1.15),
          plot.caption      = element_text(colour = ink[["secondary"]], size = 8, hjust = 0,
                                           lineheight = 1.15),
          plot.title.position   = "plot",
          plot.caption.position = "plot",
          legend.position   = "top",
          legend.justification = "left",
          legend.location   = "plot",      # line the legend up with the title, not the panel
          legend.title      = element_blank())
}

save_fig <- function(plot, file, width, height) {
  path <- file.path(fig_dir, file)
  ggsave(path, plot, width = width, height = height, dpi = 200,
         device = ragg::agg_png, bg = ink[["surface"]])
  message("Saved ", path)
}

# ---- Inputs, all from the same data pull -------------------------------------------------
# trim_ws = FALSE and exactly-one-row lookups: see the note in 05b_rates.R.
text_cols <- cols(.default = col_character())
clean_log <- read_csv(file.path("data", "clean", "clean_log.csv"), col_types = text_cols,
                      trim_ws = FALSE)
summary5  <- in_table("analysis_summary.csv", col_types = text_cols, trim_ws = FALSE)
summary5b <- in_table("rates_summary.csv",    col_types = text_cols, trim_ws = FALSE)
lookup <- function(tbl, key_col, key) {
  v <- tbl$value[tbl[[key_col]] == key]
  if (length(v) != 1) stop("No single row named '", key, "'.")
  v
}
clean_md5 <- lookup(clean_log, "step", "clean CSV md5 (uncompressed)")
stopifnot(lookup(summary5,  "item", "clean CSV md5 (uncompressed)") == clean_md5,
          lookup(summary5b, "item", "clean CSV md5 (uncompressed)") == clean_md5)

rates   <- in_table("ksi_rates_by_year.csv", col_types = cols(year = col_integer(),
                                                              census_series = col_character(),
                                                              .default = col_double()))
periods <- in_table("vision_zero_period_rates.csv",
                    col_types = cols(period = col_character(), years = col_character(),
                                     .default = col_double()))
wh      <- in_table("ksi_by_weekday_hour_2021_2025.csv",
                    col_types = cols(weekday = col_character(), .default = col_integer()))
corr    <- in_table("ksi_by_corridor_2021_2025.csv",
                    col_types = cols(corridor = col_character(), highway_group = col_character(),
                                     street_from_address = col_integer(),
                                     share_of_ksi_pct = col_double(), .default = col_integer()),
                    na = c("", "NA"))

stopifnot(identical(rates$year, 2010:2025), nrow(wh) == 7 * 24, !anyDuplicated(corr$corridor))

portal_version <- lookup(summary5, "item", "portal version (UTC)")
data_through   <- lookup(summary5, "item", "data through")
src_crash  <- sprintf("Source: City of Austin crash records (data.austintexas.gov, y2wy-tgr5), version %s, data through %s.",
                      substr(portal_version, 1, 10), data_through)
src_census <- paste("Population: U.S. Census Bureau July 1 estimates (2010-2019 from the 2010-2020",
                    "intercensal series; 2020-2025 from Vintage 2025).")
def_ksi    <- "KSI = at least one person killed or seriously injured. Fatal = at least one person killed."
def_rates  <- paste("Fatal crash = at least one person killed. Serious-injury crash = at least one person",
                    "seriously injured (a crash can be both).")

period_rate <- function(label, col) {
  v <- periods[[col]][periods$period == label]
  stopifnot(length(v) == 1)
  v
}
before <- "2010-2015 (before)"
after  <- "2021-2025 (after, recent)"
after4 <- "2021-2024 (after, recent, without 2025)"

year_axis <- scale_x_continuous(breaks = seq(2010, 2025, 5), minor_breaks = NULL,
                                limits = c(2009.6, 2025.9), expand = expansion(0))
vz_line <- function(y_top) {
  list(geom_vline(xintercept = 2016, colour = ink[["axis"]], linewidth = 0.4),
       annotate("text", x = 2016.15, y = y_top, label = "2016: Vision Zero\nAction Plan",
                hjust = 0, vjust = 1, size = 2.9, colour = ink[["secondary"]], lineheight = 0.95))
}
# A thin gray segment at a period's average rate. Its value is in the subtitle, not on the
# chart, where the yearly line would run through the text.
avg_segment <- function(x0, x1, y) {
  annotate("segment", x = x0 - 0.3, xend = x1 + 0.3, y = y, yend = y,
           colour = ink[["secondary"]], linewidth = 0.5)
}

# ---- Figure 1: fatal and serious-injury crash rates by year ------------------------------
fatal_before <- period_rate(before, "fatal_crashes_per_100k")
fatal_after  <- period_rate(after,  "fatal_crashes_per_100k")
ser_before   <- period_rate(before, "serious_injury_crashes_per_100k")
ser_after4   <- period_rate(after4, "serious_injury_crashes_per_100k")
# The period averages must be the person-year rates of the yearly rows (05b's definition).
person_year_rate <- function(col, yrs) {
  d <- rates[rates$year %in% yrs, ]
  1e5 * sum(d[[col]]) / sum(d$population)
}
stopifnot(abs(person_year_rate("fatal_crashes", 2010:2015) - fatal_before) < 0.005,
          abs(person_year_rate("fatal_crashes", 2021:2025) - fatal_after)  < 0.005,
          abs(person_year_rate("serious_injury_crashes", 2010:2015) - ser_before) < 0.005,
          abs(person_year_rate("serious_injury_crashes", 2021:2024) - ser_after4) < 0.005)

fatal_top <- max(rates$fatal_crashes_per_100k) * 1.18
p_fatal <- ggplot(rates, aes(year, fatal_crashes_per_100k)) +
  vz_line(fatal_top) +
  avg_segment(2010, 2015, fatal_before) +
  avg_segment(2021, 2025, fatal_after) +
  geom_line(colour = col_series[["blue"]], linewidth = 0.7) +
  geom_point(colour = col_series[["blue"]], size = 1.8) +
  year_axis +
  scale_y_continuous(limits = c(0, fatal_top), expand = expansion(0)) +
  labs(subtitle = "Fatal crashes per 100,000 residents", x = NULL, y = NULL) +
  theme_project() +
  theme(plot.subtitle = element_text(face = "bold", colour = ink[["primary"]]))

ser_top <- max(rates$serious_injury_crashes_per_100k) * 1.18
p_serious <- ggplot(rates, aes(year, serious_injury_crashes_per_100k)) +
  vz_line(ser_top) +
  avg_segment(2010, 2015, ser_before) +
  avg_segment(2021, 2024, ser_after4) +
  geom_line(colour = col_series[["orange"]], linewidth = 0.7) +
  # 2025 drawn hollow: its drop looks like a change in injury coding (see README).
  geom_point(data = filter(rates, year != 2025), colour = col_series[["orange"]], size = 1.8) +
  geom_point(data = filter(rates, year == 2025), shape = 21, fill = ink[["surface"]],
             colour = col_series[["orange"]], size = 2.2, stroke = 0.9) +
  annotate("text", x = 2024.8, y = rates$serious_injury_crashes_per_100k[rates$year == 2025],
           label = "2025: likely change\nin injury coding", hjust = 1, vjust = 1.4, size = 2.9,
           colour = ink[["secondary"]], lineheight = 0.95) +
  year_axis +
  scale_y_continuous(limits = c(0, ser_top), expand = expansion(0)) +
  labs(subtitle = "Serious-injury crashes per 100,000 residents", x = NULL, y = NULL) +
  theme_project() +
  theme(plot.subtitle = element_text(face = "bold", colour = ink[["primary"]]))

fig1 <- (p_fatal / p_serious) +
  plot_annotation(
    title    = "Per resident, fatal crashes rose about 30%; serious-injury crashes did not rise",
    subtitle = sprintf(paste0("Crashes inside Austin city limits per 100,000 residents a year. Gray lines are period averages.",
                              "\nFatal: %.1f in 2010-2015, %.1f in 2021-2025. Serious injury: %.1f in 2010-2015,",
                              " %.1f in 2021-2024\n(a drop within normal year-to-year swings)."),
                       fatal_before, fatal_after, ser_before, ser_after4),
    caption  = paste(def_rates, src_crash, src_census, sep = "\n"),
    theme    = theme_project())
save_fig(fig1, "fig1_fatal_serious_rates_by_year.png", width = 8, height = 7)

# ---- Figure 2: pedestrian deaths vs everyone else -----------------------------------------
peds <- rates |>
  transmute(year,
            Pedestrians      = pedestrians_killed_per_100k,
            `Everyone else`  = 1e5 * (people_killed - pedestrians_killed) / population) |>
  tidyr::pivot_longer(-year, names_to = "group", values_to = "rate") |>
  mutate(group = factor(group, levels = c("Pedestrians", "Everyone else")))
stopifnot(all(peds$rate >= 0))
ends <- filter(peds, year == 2025)
ped_before <- period_rate(before, "pedestrians_killed_per_100k")
ped_after  <- period_rate(after,  "pedestrians_killed_per_100k")
ped_top    <- max(peds$rate) * 1.15
others_rate <- function(yrs) person_year_rate("people_killed", yrs) -
  person_year_rate("pedestrians_killed", yrs)
others_change <- round(100 * (others_rate(2021:2025) / others_rate(2010:2015) - 1))
ped_2025 <- peds$rate[peds$group == "Pedestrians" & peds$year == 2025]

fig2 <- ggplot(peds, aes(year, rate, colour = group)) +
  vz_line(ped_top) +
  geom_line(linewidth = 0.7) +
  geom_point(size = 1.8) +
  # Direct labels at the line ends (the legend stays for colorblind readers).
  geom_text(data = ends, aes(label = group), hjust = 0, nudge_x = 0.25, size = 3.2,
            colour = ink[["primary"]], show.legend = FALSE) +
  scale_colour_manual(values = c(Pedestrians = col_series[["blue"]],
                                 `Everyone else` = col_series[["orange"]])) +
  scale_x_continuous(breaks = seq(2010, 2025, 5), minor_breaks = NULL,
                     limits = c(2009.6, 2028.2), expand = expansion(0)) +
  scale_y_continuous(limits = c(0, ped_top), expand = expansion(0)) +
  labs(title = "Pedestrian deaths per resident rose by about two thirds",
       subtitle = sprintf(paste0("People killed in crashes per 100,000 residents a year. Pedestrians:",
                                 " %.1f in 2010-2015, %.1f in 2021-2025\n(%.1f in 2025);",
                                 " everyone else %+d%%. Pedestrians were %s of the people killed",
                                 " in 2021-2025."),
                          ped_before, ped_after, ped_2025, others_change,
                          sub(" .*", "%", lookup(summary5, "item",
                                                 "2021-2025: pedestrians, share of people killed, %"))),
       x = NULL, y = NULL,
       caption = paste(src_crash, src_census, sep = "\n")) +
  theme_project()
save_fig(fig2, "fig2_pedestrian_deaths_by_year.png", width = 8, height = 4.6)

# ---- Figure 3: weekday x hour heatmap ------------------------------------------------------
weekdays_en <- c("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
stopifnot(setequal(wh$weekday, weekdays_en), all(wh$hour %in% 0:23),
          sum(wh$ksi_crashes) == sum(rates$ksi_crashes[rates$year %in% 2021:2025]))
# 0 -> "12 am", 13 -> "1 pm"
hour_lab <- function(h) paste(ifelse(h %% 12 == 0, 12, h %% 12), ifelse(h < 12, "am", "pm"))
peak <- slice_max(wh, ksi_crashes, n = 1, with_ties = TRUE)
# Hours 0-4 belong to the night before: Sun 2 am is Saturday night.
night_of  <- c(Mon = "Sunday", Tue = "Monday", Wed = "Tuesday", Thu = "Wednesday",
               Fri = "Thursday", Sat = "Friday", Sun = "Saturday")
peak_text <- paste(paste0(peak$weekday, " ", hour_lab(peak$hour),
                          ifelse(peak$hour <= 4, paste0(" (", night_of[peak$weekday], " night)"), "")),
                   collapse = " and ")

fig3 <- ggplot(wh, aes(hour, factor(weekday, levels = rev(weekdays_en)), fill = ksi_crashes)) +
  geom_tile(colour = ink[["surface"]], linewidth = 0.6) +          # surface gap between cells
  geom_text(data = peak, aes(label = ksi_crashes), size = 3, colour = "#ffffff") +
  scale_fill_gradientn(colours = ramp_blue, limits = c(0, max(wh$ksi_crashes)),
                       name = "KSI crashes, 2021-2025") +
  scale_x_continuous(breaks = seq(0, 21, 3), labels = hour_lab, expand = expansion(0)) +
  labs(title = "KSI crashes peak on weekend nights",
       subtitle = paste0("Crashes that killed or seriously injured someone, by weekday and hour",
                         " (Austin local time), 2021-2025.\nThe darkest cell is ", peak_text,
                         ": ", peak$ksi_crashes[1], " crashes over the five years."),
       x = NULL, y = NULL,
       caption = paste("Hours after midnight sit on the next calendar day: 1 am Saturday is Friday night.",
                       def_ksi, src_crash, sep = "\n")) +
  theme_project() +
  theme(panel.grid.major = element_blank(),
        legend.title = element_text(colour = ink[["secondary"]], size = 9),
        legend.key.width = unit(1.6, "cm"), legend.key.height = unit(0.3, "cm")) +
  guides(fill = guide_colourbar(title.position = "top"))
save_fig(fig3, "fig3_ksi_weekday_hour_2021_2025.png", width = 8, height = 4.4)

# ---- Figure 4: top corridors ---------------------------------------------------------------
pretty_corridor <- function(x) {
  out <- ifelse(grepl("^(IH|US|SH|FM/RM|LOOP) ", x), x, tools::toTitleCase(tolower(x)))
  out[x == "MOPAC (LOOP 1)"] <- "MoPac (Loop 1)"
  out
}
# 05_analysis.R writes unresolved streets as "(street not reported)"; never rank that as a road.
no_street <- c("(street not reported)", "NOT REPORTED")
top <- corr |>
  filter(!corridor %in% no_street) |>
  slice_max(ksi_crashes, n = 10, with_ties = FALSE) |>
  mutate(label = pretty_corridor(corridor),
         label = factor(label, levels = rev(label)))
stopifnot(nrow(top) == 10, all(top$fatal_crashes <= top$ksi_crashes))
bars <- bind_rows(
  transmute(top, label, part = "Fatal crash", n = fatal_crashes),
  transmute(top, label, part = "Serious injury, no death", n = ksi_crashes - fatal_crashes)) |>
  mutate(part = factor(part, levels = c("Serious injury, no death", "Fatal crash")))  # fatal at the baseline
ih35 <- top[top$corridor == "IH 35", ]
stopifnot(nrow(ih35) == 1)
# The title must hold however roads are counted: by reported street name AND with highway
# sections grouped (Ben White + US 290 + SH 71 = US 290 / SH 71, etc., as in the README).
by_road <- corr |>
  filter(!corridor %in% no_street) |>
  mutate(road = coalesce(highway_group, corridor)) |>
  summarise(ksi_crashes = sum(ksi_crashes), .by = road) |>
  arrange(desc(ksi_crashes))
next_road <- by_road[by_road$road != "IH 35", ][1, ]
stopifnot(by_road$road[1] == "IH 35", top$corridor[1] == "IH 35")

fig4 <- ggplot(bars, aes(n, label, fill = part)) +
  geom_col(width = 0.7, colour = ink[["surface"]], linewidth = 0.5) +   # surface gap between parts
  geom_text(data = top, aes(x = ksi_crashes, y = label, label = ksi_crashes), inherit.aes = FALSE,
            hjust = -0.25, size = 3.1, colour = ink[["primary"]]) +
  scale_fill_manual(values = c(`Fatal crash` = col_series[["blue"]],
                               `Serious injury, no death` = col_series[["orange"]]),
                    breaks = c("Fatal crash", "Serious injury, no death")) +
  scale_x_continuous(limits = c(0, max(top$ksi_crashes) * 1.1), expand = expansion(0)) +
  labs(title = "IH 35 has the most KSI crashes of any road in Austin",
       subtitle = sprintf(paste0("KSI crashes by reported street, 2021-2025: the 10 highest. IH 35 (main lanes,",
                                 " service roads, ramps):\n%d, %s%% of the city total, %d of them fatal.",
                                 " With highway sections grouped, the next is %s (%d)."),
                          ih35$ksi_crashes, format(ih35$share_of_ksi_pct), ih35$fatal_crashes,
                          next_road$road, next_road$ksi_crashes),
       x = "KSI crashes, 2021-2025", y = NULL,
       caption = paste("Counts by the street the officer reported; an intersection crash counts for one street only.",
                       "Ben White and US 290 are both part of US 290 / SH 71; Research is part of US 183.",
                       def_ksi, src_crash, sep = "\n")) +
  theme_project() +
  theme(panel.grid.major.y = element_blank())
save_fig(fig4, "fig4_top_corridors_ksi_2021_2025.png", width = 8, height = 5)

# The PNG bytes depend on these versions (and the system fonts).
message("R ", getRversion(), " / ggplot2 ", packageVersion("ggplot2"), " / patchwork ",
        packageVersion("patchwork"), " / ragg ", packageVersion("ragg"), " / systemfonts ",
        packageVersion("systemfonts"))
