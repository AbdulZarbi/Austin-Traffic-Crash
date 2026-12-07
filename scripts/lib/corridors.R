# scripts/lib/corridors.R
# One definition of "corridor" (the road a crash is filed under), shared by
# 05_analysis.R (corridor table, fig 4) and 07_tableau_export.R (map), so the two always agree.
# Sourced by those scripts; it does nothing on its own.

# One label per road: drop the direction prefix and suffixes (N, BLVD, NB, SVRD ...) and give
# highways one name. Use the street in address_display when the officer wrote "NOT REPORTED"
# or only direction / frontage-road words ("NB", "SVRD SB", "NB PROPER"), common in 2011-2013:
# without this, IH 35 had 23 KSI crashes in 2012 instead of 70.
direction_only <- paste0("^((N|S|E|W|NB|SB|EB|WB|EF|SVRD|SRVD|SVC|SRVC|SERVICE|FRONTAGE|PROPER|",
                         "NORTHBOUND|SOUTHBOUND|BOUND|RAMP|ON|OFF|RD)( |$))+$")
uses_address <- function(street) {                   # TRUE where the road comes from the address
  is.na(street) | street == "NOT REPORTED" | grepl(direction_only, toupper(trimws(street)))
}
corridor_of <- function(street, address) {
  x <- ifelse(uses_address(street),
              sub(" & .*$", "", sub("^[0-9]+ (1/2 )?", "", address)),   # "9500 IH 35", "1300 1/2 IH 35" -> "IH 35"
              street)
  x <- gsub("\\s+", " ", trimws(toupper(x)))
  # Officers sometimes put the house number in the street field too ("10000 BLOCK OF N IH 35
  # NB", "3701 N IH 35"). Strip it only when a direction or highway word follows, so names
  # that start with a number ("183 TOLL", "130 SB") are kept.
  x <- sub("^[0-9]+ (BLOCK OF |BLK OF |BLK )?(?=([NSEW] |IH|US|SH|STATE|HIGHWAY|LOOP))", "", x, perl = TRUE)
  x <- sub("^(N|S|E|W|NORTH|SOUTH|EAST|WEST) ", "", x)
  x <- sub("^TO ", "", x)                             # ramps: "TO IH 35 NB RAMP"
  highways <- c(                                      # regex on the start of the name -> label
    # ([^0-9]|$) after 35: not followed by another digit, so "IH 35SVRD" counts but "IH 350" would not
    "^(IH|I H|I|INTERSTATE|INTERSTATE HWY|INTERSTATE HIGHWAY|HIGHWAY|HWY)[ -]?35([^0-9]|$)" = "IH 35",
    "^35( |$)"                                           = "IH 35",
    # ramps and lanes filed under IH 35: "RIVERSIDE TO IH 35 NB RAMP", "53RD ST TO N IH35 SVRD
    # RAMP", "LNS IH 35 SRVC RD AT ..." (these two examples are 2018-19 KSI crashes)
    "(^| )(TO|LNS) ([NSEW] )?(IH|I H|I)[ -]?35([^0-9]|$)" = "IH 35",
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
  # Guard: anything that still reads like IH 35 must have landed on IH 35. The exception is a
  # U-turn under IH 35 ("BEN WHITE SVRD WB AT IH 35 TRN"): the turnaround belongs to the cross
  # street's frontage road, so it keeps the cross street.
  reads_ih35 <- grepl("\\bI ?H? ?35([^0-9]|$)|INTERSTATE (HWY |HIGHWAY )?35([^0-9]|$)", x)
  turnaround <- grepl(" AT (IH|I H|I) ?35 (TRN|TURNAROUND)\\b", x)
  stopifnot(!any(reads_ih35 & !turnaround & out != "IH 35"))
  out
}

# Named roads that are sections of a highway. They stay under their street names, and this
# lookup lets the README also give the ranking by highway number.
highway_group <- c("US 183" = "US 183", "RESEARCH" = "US 183", "ED BLUESTEIN" = "US 183",
                   "US 290" = "US 290 / SH 71", "SH 71" = "US 290 / SH 71",
                   "BEN WHITE" = "US 290 / SH 71")
