# 01_download.R
# Download every City of Austin crash record from the open data portal.
#
# Source : Austin Crash Report Data - Crash Level Records, data.austintexas.gov (id y2wy-tgr5)
#          https://data.austintexas.gov/d/y2wy-tgr5 , public domain, built from TxDOT CRIS
# Grain  : one row per crash (`id` is the portal's key; `cris_crash_id` is TxDOT's)
#          Rows and columns are saved as the portal serves them, all values as text (the only
#          change: the portal's 7 empty-string addresses become missing, same as nulls).
#          02_clean.R decides what to drop:
#          rows flagged is_deleted / is_temp_record, and which timestamp to use
#          (crash_timestamp_ct = Central time, crash_timestamp = UTC).
# Output : data/raw/large/austin_crashes.csv   (gitignored, rebuild with this script)
#          data/raw/download_manifest.csv      (committed: which version of the data, when)
#
# Run from the project root (open Austin_Traffic_Crash.Rproj in RStudio, or `Rscript scripts/01_download.R`).
# The portal refreshes once a day, so a rerun can give different numbers. That's why
# redownload is FALSE by default: later scripts keep working on the same copy until you ask
# for a fresh one.

library(readr)
library(dplyr)
library(jsonlite)

if (!file.exists("Austin_Traffic_Crash.Rproj")) {
  stop("Run this from the project root (the folder with the .Rproj file).")
}

# ---- Settings ---------------------------------------------------------------
dataset_id <- "y2wy-tgr5"
portal     <- "https://data.austintexas.gov"
page_size  <- 50000                                # rows per request (SODA API maximum)
out_dir    <- file.path("data", "raw", "large")
out_csv    <- file.path(out_dir, "austin_crashes.csv")
manifest_path <- file.path("data", "raw", "download_manifest.csv")
redownload <- FALSE                                # TRUE to fetch a fresh copy from the portal

dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
old_opts <- options(timeout = 600)                 # restored at the end of the script

# Portal "last updated" time. Read before and after paging: if it changes in between,
# the pages could come from two different versions of the data.
rows_updated_at <- function() {
  meta <- fromJSON(sprintf("%s/api/views/%s.json", portal, dataset_id))
  as.POSIXct(meta$rowsUpdatedAt, origin = "1970-01-01", tz = "UTC")
}

if (file.exists(out_csv) && !redownload) {
  # Only reuse the file if it's the one the manifest describes (not a half-written copy).
  if (!file.exists(manifest_path) ||
      unname(tools::md5sum(out_csv)) != read_csv(manifest_path, show_col_types = FALSE)$file_md5) {
    stop(out_csv, " doesn't match ", manifest_path, ". Set redownload <- TRUE and run again.")
  }
  message("Using existing ", out_csv, " (set redownload <- TRUE for a fresh copy).")
  message("Its version is recorded in ", manifest_path, ".")
} else {

  meta <- fromJSON(sprintf("%s/api/views/%s.json", portal, dataset_id))
  updated_before <- as.POSIXct(meta$rowsUpdatedAt, origin = "1970-01-01", tz = "UTC")

  # Row count according to the API, to check the download against.
  portal_rows <- as.integer(
    fromJSON(sprintf("%s/resource/%s.json?$select=count(*)", portal, dataset_id))$count
  )
  stopifnot(length(portal_rows) == 1, !is.na(portal_rows))  # API answer had the expected shape
  message("Portal says ", format(portal_rows, big.mark = ","), " rows, last updated ",
          format(updated_before, "%Y-%m-%d %H:%M UTC"))

  # ---- Download in pages ------------------------------------------------------
  # $order=id gives a stable sort, so pages never overlap or skip rows.
  pages  <- list()
  offset <- 0
  repeat {
    url <- sprintf("%s/resource/%s.csv?$limit=%d&$offset=%d&$order=id",
                   portal, dataset_id, page_size, offset)
    tmp <- tempfile(fileext = ".csv")
    download.file(url, tmp, mode = "wb", quiet = TRUE)
    # All columns as text: IDs and codes keep their exact form; 02_clean.R sets the types.
    # na = "" (not the default c("", "NA")): a street literally named "NA" stays text.
    # trim_ws = FALSE: keep values exactly, spaces included.
    page <- read_csv(tmp, col_types = cols(.default = col_character()),
                     na = "", trim_ws = FALSE, progress = FALSE)
    unlink(tmp)

    if (length(pages) > 0) stopifnot(identical(names(page), names(pages[[1]])))
    pages[[length(pages) + 1]] <- page
    message(sprintf("  page %d: %s rows", length(pages), format(nrow(page), big.mark = ",")))

    if (nrow(page) < page_size) break              # a short page is the last page
    offset <- offset + page_size
  }
  crashes <- bind_rows(pages)
  rm(pages)

  updated_after <- rows_updated_at()
  if (updated_after != updated_before) {
    stop("The portal refreshed while downloading (", updated_before, " -> ", updated_after,
         "). Nothing was saved; just run the script again.")
  }

  # ---- Checks: fail loudly before anything is written ----------------------------
  if (nrow(crashes) != portal_rows) {
    stop("Downloaded ", nrow(crashes), " rows but the portal says ", portal_rows, ".")
  }
  needed <- c("id", "cris_crash_id", "crash_sev_id", "crash_fatal_fl", "death_cnt",
              "sus_serious_injry_cnt", "crash_timestamp_ct", "crash_timestamp",
              "is_deleted", "is_temp_record", "latitude", "longitude")
  missing_cols <- setdiff(needed, names(crashes))
  if (length(missing_cols) > 0) stop("Columns missing: ", paste(missing_cols, collapse = ", "))
  if (anyNA(crashes$id) || anyDuplicated(crashes$id) > 0) stop("`id` is missing or not unique.")
  # Flags must be plain true/false, or the counts below would quietly come out as 0.
  stopifnot(all(crashes$is_deleted %in% c("true", "false")),
            all(crashes$is_temp_record %in% c("true", "false")))

  # Write to a temp name, then rename: an interrupted run never leaves a half file behind.
  write_csv(crashes, paste0(out_csv, ".tmp"), na = "")
  stopifnot(file.rename(paste0(out_csv, ".tmp"), out_csv))

  # Crash dates in Austin local time ("2014-01-01T16:35:00.000" -> "2014-01-01").
  crash_date <- substr(crashes$crash_timestamp_ct, 1, 10)

  manifest <- tibble(
    dataset_id            = dataset_id,
    dataset_name          = meta$name,
    source_url            = sprintf("%s/d/%s", portal, dataset_id),
    license               = meta$license$name,
    portal_updated_utc    = format(updated_before, "%Y-%m-%d %H:%M:%S"),
    downloaded_utc        = format(Sys.time(), "%Y-%m-%d %H:%M:%S", tz = "UTC"),
    rows                  = nrow(crashes),
    columns               = ncol(crashes),
    rows_is_deleted       = sum(crashes$is_deleted == "true", na.rm = TRUE),
    rows_is_temp_record   = sum(crashes$is_temp_record == "true", na.rm = TRUE),
    rows_no_timestamp     = sum(is.na(crash_date)),
    first_crash_date      = min(crash_date, na.rm = TRUE),             # ISO text sorts like dates
    data_through          = max(crash_date, na.rm = TRUE),
    file_md5              = unname(tools::md5sum(out_csv)),            # changes when the portal does
    r_version             = paste(R.version$major, R.version$minor, sep = "."),
    readr_version         = as.character(packageVersion("readr"))     # md5 can shift with readr
  )
  write_csv(manifest, manifest_path)
  print(as.data.frame(t(manifest)))                # one field per line: easier to read
}

options(old_opts)
