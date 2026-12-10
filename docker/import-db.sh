#!/usr/bin/env bash
# Builds the four game databases from nothing. Run by `comfy.sh setup`, once,
# against an empty MariaDB. Every error is written to $LOG; the import goes on
# past errors, because upstream's base data and its migrations overlap.
set -u

SQL=/opt/comfy/sql
LOG=/opt/comfy/logs/import-errors.log
: > "$LOG"
fails=0

db() { mariadb -h "$DB_HOST" -u root -p"$DB_ROOT_PASSWORD" --default-character-set=utf8mb4 "$@"; }

run() { # <database or ""> <file>
    local out
    out=$(db --force ${1:+"$1"} < "$2" 2>&1 | grep -E '^ERROR' || true)
    if [ -n "$out" ]; then
        printf '== %s (%s)\n%s\n' "${2#$SQL/}" "${1:-none}" "$out" >> "$LOG"
        fails=$((fails + 1))
    fi
}

# The database a sql/custom file goes to is named in its header: in the line
# that shows how to apply it ("-u root tw_char"), or else at the end of its
# first line ("(tw_char)"). A file that names neither is tw_world.
target() {
    local d
    d=$(head -c 4000 "$1" | grep -o -m1 -- '-u root tw_[a-z]*' | awk '{ print $3 }')
    [ -n "$d" ] || d=$(head -1 "$1" | grep -o -m1 '(tw_[a-z]*)' | tr -d '()')
    echo "${d:-tw_world}"
}

echo "   schemas"
run "" "$SQL/upstream/create_databases.sql"

echo "   world content ($(ls "$SQL"/upstream/base/*.sql | wc -l) files)"
for f in "$SQL"/upstream/base/*.sql; do run tw_world "$f"; done

# sql/custom carries some of upstream's world migrations as one file each
# (the "#### <name>" markers). Those are left to sql/custom.
carried=$(grep -ho '#\{10,\} [0-9]\{14\}_world' "$SQL"/custom/*.sql | awk '{ print $2 }' | sort -u)
echo "   world migrations"
for f in "$SQL"/upstream/database_updates/world/*.sql; do
    n=$(basename "$f" .sql)
    echo "$carried" | grep -qx "$n" && continue
    run tw_world "$f"
    db -e "INSERT IGNORE INTO tw_world.migrations (Name, Hash, AppliedAt) VALUES ('$n', 'manual', NOW())"
done

echo "   playerbot tables"
for f in "$SQL"/playerbots/world/*.sql "$SQL"/playerbots/world/classic/*.sql; do run tw_world "$f"; done
for f in "$SQL"/playerbots/characters/*.sql; do run tw_char "$f"; done

# After the playerbot tables: one of these indexes a playerbot table.
echo "   character and login updates"
for f in "$SQL"/upstream/database_updates/character/*.sql "$SQL"/upstream/character_updates/*.sql; do run tw_char "$f"; done
for f in "$SQL"/upstream/logon/*.sql; do run tw_logon "$f"; done

echo "   ComfyCraft changes ($(ls "$SQL"/custom/*.sql | wc -l) files)"
for f in "$SQL"/custom/*.sql; do run "$(target "$f")" "$f"; done

echo "   import done: $fails files reported errors, listed in logs/import-errors.log"
