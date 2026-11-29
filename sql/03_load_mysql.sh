#!/usr/bin/env bash
# 03_load_mysql.sh: checks the clean file, then runs sql/03_load_mysql.sql.
# Run from the project root:   bash sql/03_load_mysql.sh
# MySQL user: root by default; another one with   MYSQL_USER=me bash sql/03_load_mysql.sh
# The mysql client asks for the password itself (it is never stored in a file).
set -euo pipefail

[ -f Austin_Traffic_Crash.Rproj ] || { echo "Run this from the project root." >&2; exit 1; }
gz=data/clean/austin_crashes_clean.csv.gz
csv=data/clean/austin_crashes_clean.csv
log=data/clean/clean_log.csv
sql=sql/03_load_mysql.sql
[ -f "$gz" ] || { echo "$gz not found. Run scripts/02_clean.R first." >&2; exit 1; }

# 1. Fresh uncompressed copy (-k keeps the .gz, -f replaces an old copy).
gzip -dkf "$gz"

# 2. It must be the exact file 02_clean.R logged (md5 of the uncompressed CSV).
want_md5=$(grep '^clean CSV md5 (uncompressed),' "$log" | cut -d, -f2)
if command -v md5 >/dev/null; then have_md5=$(md5 -q "$csv"); else have_md5=$(md5sum "$csv" | cut -d' ' -f1); fi
[ "$have_md5" = "$want_md5" ] || { echo "md5 $have_md5 does not match clean_log.csv ($want_md5). Rerun scripts/02_clean.R." >&2; exit 1; }

# 3. Its columns must be in the order the SQL loads them: the header has to equal the
#    @variable list in the LOAD DATA statement (from "(@id," to "@sev_death_mismatch)").
want_header=$(awk '/^  \(@id,/,/@sev_death_mismatch\)/' "$sql" | tr -d ' \n()@')
have_header=$(head -1 "$csv")
[ "$have_header" = "$want_header" ] || { echo "CSV header does not match the column list in $sql." >&2; exit 1; }

# 4. LOAD DATA reads an unquoted NULL as SQL NULL, not as text. There must be none.
n_null=$(grep -cE '(^|,)NULL(,|$)' "$csv" || true)
[ "$n_null" = "0" ] || { echo "$n_null line(s) have an unquoted NULL field; it would load as missing." >&2; exit 1; }

echo "Clean file OK (md5 $have_md5). Loading into MySQL..."
mysql -u "${MYSQL_USER:-root}" -p --local-infile=1 < "$sql"
