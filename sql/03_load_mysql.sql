-- 03_load_mysql.sql
-- Load the clean crash table (from scripts/02_clean.R) into MySQL, then check it.
--
-- Input  : data/clean/austin_crashes_clean.csv   uncompressed copy of the .gz (see "Run" below)
--          data/clean/clean_log.csv              row counts and totals written by 02_clean.R
-- Output : schema austin_crash
--            crashes    one row per crash (`id`), 56 columns, same values as the clean file
--            clean_log  the 02_clean.R log, so the database records which data pull it holds
-- Grain  : one row per crash.
--
-- Run it through the wrapper, from the project root (RStudio: Tools > Terminal):
--   bash sql/03_load_mysql.sh
-- The wrapper unzips the clean file, checks its md5 against clean_log.csv and its header
-- against the column list below, then runs this script with the mysql client.
-- Needs MySQL 8.0.17 or later (for utf8mb4_0900_bin) and the server setting local_infile ON.
-- File paths below are relative, so the mysql client has to start in the project root.
--
-- Safe to re-run: it loads into crashes_load, and a stored procedure runs every check and
-- only then swaps the new tables in. If a check fails, crashes and clean_log are unchanged
-- (even in a client that keeps going after an error).

CREATE DATABASE IF NOT EXISTS austin_crash
  CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin;
-- IF NOT EXISTS skips an existing schema, so set its defaults again in case they differ.
ALTER DATABASE austin_crash CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin;
USE austin_crash;
-- Count notes (e.g. extra decimal digits rounded off) in @@warning_count too.
SET SESSION sql_notes = 1;
SET @all_checks = 'NOT RUN';   -- set to PASS only at the end of check_and_swap()

-- Fail the script with a message when a check is false (MySQL has no ASSERT).
DROP PROCEDURE IF EXISTS assert_true;
DELIMITER //
CREATE PROCEDURE assert_true(ok BOOLEAN, what VARCHAR(200))
BEGIN
  IF ok IS NULL OR NOT ok THEN
    SET @msg = CONCAT('CHECK FAILED: ', what);
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @msg;
  END IF;
END //
DELIMITER ;

-- ---- 1. The 02_clean.R log -------------------------------------------------------------
DROP TABLE IF EXISTS clean_log_load;
CREATE TABLE clean_log_load (
  step  VARCHAR(60)  NOT NULL PRIMARY KEY,
  value VARCHAR(60)  NOT NULL
) DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_bin;
-- A LOCAL load turns bad values into warnings instead of errors (e.g. 'x' in a number
-- column loads as 0), so the warning count is saved and checked right after each load.
-- Keep the SET on the line straight after LOAD DATA: the mysql client sends a "--" comment
-- line as a statement of its own, and that resets the warning count to 0.
LOAD DATA LOCAL INFILE 'data/clean/clean_log.csv'
  INTO TABLE clean_log_load
  CHARACTER SET utf8mb4
  FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' ESCAPED BY ''
  LINES TERMINATED BY '\n'
  IGNORE 1 LINES
  (step, value);
SET @log_warnings = @@warning_count;
CALL assert_true(@log_warnings = 0, CONCAT(@log_warnings, ' warning(s) loading clean_log.csv'));

-- ---- 2. The crash table -------------------------------------------------------------------
-- Types follow the clean file. Notes:
--  * crash_datetime_local is Austin LOCAL time. DATETIME stores it as written; TIMESTAMP
--    would treat it as the session time zone and convert it.
--  * TRUE/FALSE columns are BOOLEAN (TINYINT 0/1), so SUM(ksi_crash) counts KSI crashes.
--  * latitude/longitude are DECIMAL, not FLOAT, so the portal's digits are kept exactly
--    (up to 15 decimals in this data).
--  * Text uses a binary collation: 'Lamar' and 'LAMAR' stay different, as they are in R.
DROP TABLE IF EXISTS crashes_load;
CREATE TABLE crashes_load (
  id                         INT UNSIGNED     NOT NULL PRIMARY KEY,  -- portal row id
  cris_crash_id              INT UNSIGNED     NULL,      -- NULL on temporary records
  case_id                    VARCHAR(40)      NULL,     -- police case number, text ("10-0010695")
  crash_datetime_local       DATETIME         NOT NULL,  -- Austin local time, minute precision
  crash_date                 DATE             NOT NULL,
  year                       SMALLINT         NOT NULL,
  month                      TINYINT          NOT NULL,
  weekday                    CHAR(3)          NOT NULL,  -- Sun..Sat
  hour                       TINYINT          NOT NULL,  -- 0-23, local
  crash_sev_id               TINYINT          NOT NULL,  -- 0 unknown .. 4 killed, 5 not injured
  severity                   VARCHAR(30)      NOT NULL,
  ksi_crash                  BOOLEAN          NOT NULL,  -- killed or seriously injured
  fatal_crash                BOOLEAN          NOT NULL,  -- death_cnt > 0
  serious_crash              BOOLEAN          NOT NULL,  -- sus_serious_injry_cnt > 0
  death_cnt                  SMALLINT         NOT NULL,
  sus_serious_injry_cnt      SMALLINT         NOT NULL,
  nonincap_injry_cnt         SMALLINT         NOT NULL,
  poss_injry_cnt             SMALLINT         NOT NULL,
  non_injry_cnt              SMALLINT         NOT NULL,
  unkn_injry_cnt             SMALLINT         NOT NULL,
  tot_injry_cnt              SMALLINT         NOT NULL,
  law_enf_fatality_count     SMALLINT         NOT NULL,
  pedestrian_ksi             BOOLEAN          NOT NULL,
  bicycle_ksi                BOOLEAN          NOT NULL,
  motorcycle_ksi             BOOLEAN          NOT NULL,
  micromobility_ksi          BOOLEAN          NOT NULL,
  pedestrian_death_count             SMALLINT NOT NULL,
  bicycle_death_count                SMALLINT NOT NULL,
  motorcycle_death_count             SMALLINT NOT NULL,
  micromobility_death_count          SMALLINT NOT NULL,
  motor_vehicle_death_count          SMALLINT NOT NULL,
  other_death_count                  SMALLINT NOT NULL,
  pedestrian_serious_injury_count    SMALLINT NOT NULL,
  bicycle_serious_injury_count       SMALLINT NOT NULL,
  motorcycle_serious_injury_count    SMALLINT NOT NULL,
  micromobility_serious_injury_count SMALLINT NOT NULL,
  motor_vehicle_serious_injury_count SMALLINT NOT NULL,
  other_serious_injury_count         SMALLINT NOT NULL,
  units_involved             VARCHAR(120)     NULL,      -- contains an en dash: needs utf8mb4
  collsn_desc                VARCHAR(80)      NULL,
  speed_limit                SMALLINT         NULL,      -- NULL = not reported (-1 / 0 in source)
  onsys_fl                   BOOLEAN          NULL,
  road_constr_zone_fl        BOOLEAN          NULL,
  rpt_block_num              VARCHAR(20)      NULL,      -- text: one value is 2508"1108
  rpt_street_name            VARCHAR(80)      NULL,      -- one street is literally named NA
  rpt_street_sfx             VARCHAR(20)      NULL,
  address_display            VARCHAR(120)     NULL,
  location_id                VARCHAR(20)      NULL,
  location_group             TINYINT          NULL,
  latitude                   DECIMAL(17,15)   NULL,
  longitude                  DECIMAL(17,15)   NULL,
  has_location               BOOLEAN          NOT NULL,
  est_comp_cost_crash_based  INT UNSIGNED     NOT NULL,  -- City's comprehensive cost, dollars
  est_total_person_comp_cost INT UNSIGNED     NOT NULL,
  is_temp_record             BOOLEAN          NOT NULL,
  sev_death_mismatch         BOOLEAN          NOT NULL,
  KEY idx_crash_date (crash_date),
  KEY idx_location_id (location_id)
) DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_bin;

-- Every field is read into a @variable first, so an empty cell (how 02_clean.R writes a
-- missing value) becomes NULL instead of 0 or ''. ESCAPED BY '' because the file has no
-- backslash escapes: R writes a quote inside a field as two quotes ("").
-- Any warning (text in a number column, a NULL forced into NOT NULL, digits cut off) means
-- a value didn't load as written, so the script stops (same warning rule as above).
LOAD DATA LOCAL INFILE 'data/clean/austin_crashes_clean.csv'
  INTO TABLE crashes_load
  CHARACTER SET utf8mb4
  FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' ESCAPED BY ''
  LINES TERMINATED BY '\n'
  IGNORE 1 LINES
  (@id, @cris_crash_id, @case_id, @crash_datetime_local, @crash_date, @year, @month,
   @weekday, @hour, @crash_sev_id, @severity, @ksi_crash, @fatal_crash, @serious_crash,
   @death_cnt, @sus_serious_injry_cnt, @nonincap_injry_cnt, @poss_injry_cnt,
   @non_injry_cnt, @unkn_injry_cnt, @tot_injry_cnt, @law_enf_fatality_count,
   @pedestrian_ksi, @bicycle_ksi, @motorcycle_ksi, @micromobility_ksi,
   @pedestrian_death_count, @bicycle_death_count, @motorcycle_death_count,
   @micromobility_death_count, @motor_vehicle_death_count, @other_death_count,
   @pedestrian_serious_injury_count, @bicycle_serious_injury_count,
   @motorcycle_serious_injury_count, @micromobility_serious_injury_count,
   @motor_vehicle_serious_injury_count, @other_serious_injury_count,
   @units_involved, @collsn_desc, @speed_limit, @onsys_fl, @road_constr_zone_fl,
   @rpt_block_num, @rpt_street_name, @rpt_street_sfx, @address_display,
   @location_id, @location_group, @latitude, @longitude, @has_location,
   @est_comp_cost_crash_based, @est_total_person_comp_cost,
   @is_temp_record, @sev_death_mismatch)
  SET
    id                    = NULLIF(@id, ''),
    cris_crash_id         = NULLIF(@cris_crash_id, ''),
    case_id               = NULLIF(@case_id, ''),
    crash_datetime_local  = STR_TO_DATE(NULLIF(@crash_datetime_local, ''), '%Y-%m-%d %H:%i'),
    crash_date            = STR_TO_DATE(NULLIF(@crash_date, ''), '%Y-%m-%d'),
    year                  = NULLIF(@year, ''),
    month                 = NULLIF(@month, ''),
    weekday               = NULLIF(@weekday, ''),
    hour                  = NULLIF(@hour, ''),
    crash_sev_id          = NULLIF(@crash_sev_id, ''),
    severity              = NULLIF(@severity, ''),
    -- TRUE -> 1, FALSE -> 0, anything else (including empty) -> NULL, which a NOT NULL
    -- column rejects with a warning: the warning check below then stops the script.
    ksi_crash             = CASE @ksi_crash     WHEN 'TRUE' THEN 1 WHEN 'FALSE' THEN 0 END,
    fatal_crash           = CASE @fatal_crash   WHEN 'TRUE' THEN 1 WHEN 'FALSE' THEN 0 END,
    serious_crash         = CASE @serious_crash WHEN 'TRUE' THEN 1 WHEN 'FALSE' THEN 0 END,
    death_cnt             = NULLIF(@death_cnt, ''),
    sus_serious_injry_cnt = NULLIF(@sus_serious_injry_cnt, ''),
    nonincap_injry_cnt    = NULLIF(@nonincap_injry_cnt, ''),
    poss_injry_cnt        = NULLIF(@poss_injry_cnt, ''),
    non_injry_cnt         = NULLIF(@non_injry_cnt, ''),
    unkn_injry_cnt        = NULLIF(@unkn_injry_cnt, ''),
    tot_injry_cnt         = NULLIF(@tot_injry_cnt, ''),
    law_enf_fatality_count = NULLIF(@law_enf_fatality_count, ''),
    pedestrian_ksi        = CASE @pedestrian_ksi    WHEN 'TRUE' THEN 1 WHEN 'FALSE' THEN 0 END,
    bicycle_ksi           = CASE @bicycle_ksi       WHEN 'TRUE' THEN 1 WHEN 'FALSE' THEN 0 END,
    motorcycle_ksi        = CASE @motorcycle_ksi    WHEN 'TRUE' THEN 1 WHEN 'FALSE' THEN 0 END,
    micromobility_ksi     = CASE @micromobility_ksi WHEN 'TRUE' THEN 1 WHEN 'FALSE' THEN 0 END,
    pedestrian_death_count             = NULLIF(@pedestrian_death_count, ''),
    bicycle_death_count                = NULLIF(@bicycle_death_count, ''),
    motorcycle_death_count             = NULLIF(@motorcycle_death_count, ''),
    micromobility_death_count          = NULLIF(@micromobility_death_count, ''),
    motor_vehicle_death_count          = NULLIF(@motor_vehicle_death_count, ''),
    other_death_count                  = NULLIF(@other_death_count, ''),
    pedestrian_serious_injury_count    = NULLIF(@pedestrian_serious_injury_count, ''),
    bicycle_serious_injury_count       = NULLIF(@bicycle_serious_injury_count, ''),
    motorcycle_serious_injury_count    = NULLIF(@motorcycle_serious_injury_count, ''),
    micromobility_serious_injury_count = NULLIF(@micromobility_serious_injury_count, ''),
    motor_vehicle_serious_injury_count = NULLIF(@motor_vehicle_serious_injury_count, ''),
    other_serious_injury_count         = NULLIF(@other_serious_injury_count, ''),
    units_involved        = NULLIF(@units_involved, ''),
    collsn_desc           = NULLIF(@collsn_desc, ''),
    speed_limit           = NULLIF(@speed_limit, ''),
    -- These two may be missing in the source, so empty -> NULL. They allow NULL, so any
    -- other value is turned into text that raises a warning instead of a silent NULL.
    onsys_fl              = CASE @onsys_fl WHEN '' THEN NULL WHEN 'TRUE' THEN 1
                                           WHEN 'FALSE' THEN 0 ELSE 'not TRUE/FALSE' END,
    road_constr_zone_fl   = CASE @road_constr_zone_fl WHEN '' THEN NULL WHEN 'TRUE' THEN 1
                                           WHEN 'FALSE' THEN 0 ELSE 'not TRUE/FALSE' END,
    rpt_block_num         = NULLIF(@rpt_block_num, ''),
    rpt_street_name       = NULLIF(@rpt_street_name, ''),
    rpt_street_sfx        = NULLIF(@rpt_street_sfx, ''),
    address_display       = NULLIF(@address_display, ''),
    location_id           = NULLIF(@location_id, ''),
    location_group        = NULLIF(@location_group, ''),
    latitude              = NULLIF(@latitude, ''),
    longitude             = NULLIF(@longitude, ''),
    has_location          = CASE @has_location   WHEN 'TRUE' THEN 1 WHEN 'FALSE' THEN 0 END,
    est_comp_cost_crash_based  = NULLIF(@est_comp_cost_crash_based, ''),
    est_total_person_comp_cost = NULLIF(@est_total_person_comp_cost, ''),
    is_temp_record        = CASE @is_temp_record     WHEN 'TRUE' THEN 1 WHEN 'FALSE' THEN 0 END,
    sev_death_mismatch    = CASE @sev_death_mismatch WHEN 'TRUE' THEN 1 WHEN 'FALSE' THEN 0 END;
SET @crash_warnings = @@warning_count;
CALL assert_true(@crash_warnings = 0, CONCAT(@crash_warnings, ' warning(s) loading austin_crashes_clean.csv'));


-- ---- 3. Check, then swap in the new tables ---------------------------------------------------
-- The checks and the swap sit in one procedure: a failed check (SIGNAL) ends it before the
-- RENAME, whatever the client does after an error. Expected totals come from clean_log, so
-- the checks follow each new data pull. A failed run leaves crashes_load / clean_log_load
-- behind for a look; the next run replaces them.
DROP PROCEDURE IF EXISTS check_and_swap;
DELIMITER //
CREATE PROCEDURE check_and_swap()
BEGIN
  -- The load warnings again, in case the client carried on past the first check.
  CALL assert_true(@log_warnings = 0,   'clean_log.csv loaded with warnings');
  CALL assert_true(@crash_warnings = 0, 'austin_crashes_clean.csv loaded with warnings');

  -- Expected values, one per clean_log step (a missing step gives NULL, which fails).
  SELECT MAX(CASE WHEN step = 'clean table (one row per crash)' THEN CAST(value AS UNSIGNED) END),
         MAX(CASE WHEN step = '  flagged: is_temp_record'       THEN CAST(value AS UNSIGNED) END),
         MAX(CASE WHEN step = '  flagged: sev_death_mismatch'   THEN CAST(value AS UNSIGNED) END),
         MAX(CASE WHEN step = '  no location (lat/long missing)' THEN CAST(value AS UNSIGNED) END),
         MAX(CASE WHEN step = '  speed limit not reported'      THEN CAST(value AS UNSIGNED) END),
         MAX(CASE WHEN step = '  KSI crashes'                   THEN CAST(value AS UNSIGNED) END),
         MAX(CASE WHEN step = '  fatal crashes (death_cnt > 0)' THEN CAST(value AS UNSIGNED) END),
         MAX(CASE WHEN step = '  people killed (sum death_cnt)' THEN CAST(value AS UNSIGNED) END),
         MAX(CASE WHEN step = 'data through'                    THEN CAST(value AS DATE) END)
    INTO @exp_rows, @exp_temp, @exp_mism, @exp_noloc, @exp_nospd,
         @exp_ksi, @exp_fatal, @exp_killed, @exp_through
    FROM clean_log_load;

  SELECT COUNT(*), SUM(is_temp_record), SUM(sev_death_mismatch), SUM(NOT has_location),
         SUM(speed_limit IS NULL), SUM(ksi_crash), SUM(fatal_crash), SUM(death_cnt),
         MAX(crash_date)
    INTO @n_rows, @n_temp, @n_mism, @n_noloc, @n_nospd, @n_ksi, @n_fatal, @n_killed,
         @n_last_date
    FROM crashes_load;

  CALL assert_true(@n_rows   = @exp_rows,   'row count differs from clean_log');
  CALL assert_true(@n_temp   = @exp_temp,   'is_temp_record count differs from clean_log');
  CALL assert_true(@n_mism   = @exp_mism,   'sev_death_mismatch count differs from clean_log');
  CALL assert_true(@n_noloc  = @exp_noloc,  'no-location count differs from clean_log');
  CALL assert_true(@n_nospd  = @exp_nospd,  'speed-limit-missing count differs from clean_log');
  CALL assert_true(@n_ksi    = @exp_ksi,    'KSI crash count differs from clean_log');
  CALL assert_true(@n_fatal  = @exp_fatal,  'fatal crash count differs from clean_log');
  CALL assert_true(@n_killed = @exp_killed, 'people killed differs from clean_log');
  CALL assert_true(@n_last_date <= @exp_through, 'a crash is dated after "data through"');

  -- Flags agree with the counts they come from (same rules as 02_clean.R).
  CALL assert_true((SELECT COUNT(*) FROM crashes_load
                    WHERE fatal_crash        <> (death_cnt > 0)
                       OR serious_crash      <> (sus_serious_injry_cnt > 0)
                       OR ksi_crash          <> (fatal_crash OR serious_crash)
                       OR sev_death_mismatch <> ((crash_sev_id = 4) <> fatal_crash)
                       OR pedestrian_ksi     <> (pedestrian_death_count + pedestrian_serious_injury_count > 0)
                       OR bicycle_ksi        <> (bicycle_death_count + bicycle_serious_injury_count > 0)
                       OR motorcycle_ksi     <> (motorcycle_death_count + motorcycle_serious_injury_count > 0)
                       OR micromobility_ksi  <> (micromobility_death_count + micromobility_serious_injury_count > 0)
                       OR has_location       <> (latitude IS NOT NULL AND longitude IS NOT NULL)) = 0,
                   'a flag disagrees with its source counts');
  -- Values in range: severity code, speed limit (-1 / 0 were made NULL), Austin area box.
  CALL assert_true((SELECT COUNT(*) FROM crashes_load
                    WHERE crash_sev_id NOT BETWEEN 0 AND 5
                       OR speed_limit <= 0
                       OR latitude  NOT BETWEEN 29.9 AND 30.7
                       OR longitude NOT BETWEEN -98.2 AND -97.4) = 0,
                   'a severity code, speed limit or coordinate is out of range');
  -- Date parts agree with the local datetime (DAYOFWEEK: 1 = Sunday).
  CALL assert_true((SELECT COUNT(*) FROM crashes_load
                    WHERE crash_date <> DATE(crash_datetime_local)
                       OR year  <> YEAR(crash_datetime_local)
                       OR month <> MONTH(crash_datetime_local)
                       OR hour  <> HOUR(crash_datetime_local)
                       OR weekday <> ELT(DAYOFWEEK(crash_datetime_local),
                                         'Sun','Mon','Tue','Wed','Thu','Fri','Sat')) = 0,
                   'date parts disagree with crash_datetime_local');

  -- Every check passed: swap both tables in one RENAME.
  DROP TABLE IF EXISTS crashes_old, clean_log_old;
  CREATE TABLE IF NOT EXISTS crashes   LIKE crashes_load;    -- first run: placeholders to swap
  CREATE TABLE IF NOT EXISTS clean_log LIKE clean_log_load;
  RENAME TABLE crashes   TO crashes_old,   crashes_load   TO crashes,
               clean_log TO clean_log_old, clean_log_load TO clean_log;
  DROP TABLE crashes_old, clean_log_old;
  SET @all_checks = 'PASS';
END //
DELIMITER ;

CALL check_and_swap();
DROP PROCEDURE check_and_swap;
DROP PROCEDURE assert_true;

-- ---- 4. Summary (compare with data/clean/clean_log.csv) -------------------------------------
SELECT 'portal version (UTC)' AS item, value FROM clean_log WHERE step = 'portal version (UTC)'
UNION ALL SELECT 'crashes loaded',      COUNT(*)             FROM crashes
UNION ALL SELECT 'first crash date',    MIN(crash_date)      FROM crashes
UNION ALL SELECT 'last crash date',     MAX(crash_date)      FROM crashes
UNION ALL SELECT 'KSI crashes',         SUM(ksi_crash)       FROM crashes
UNION ALL SELECT 'fatal crashes',       SUM(fatal_crash)     FROM crashes
UNION ALL SELECT 'people killed',       SUM(death_cnt)       FROM crashes
UNION ALL SELECT 'all checks',          @all_checks;
