#!/usr/bin/env bash
# Entry point of the ComfyCraft image.
#
#   comfy.sh setup     build the databases on the first run; set the realm on every run
#   comfy.sh extract   make dbc, maps, vmaps and mmaps from the client in /client
#   comfy.sh realmd    run the login server
#   comfy.sh mangosd   run the world server
#   comfy.sh panel     run the control page (tools/panel.js)
set -euo pipefail

P=/opt/comfy
DATA=$P/data
: "${DB_HOST:=db}" "${DB_ROOT_PASSWORD:?set DB_ROOT_PASSWORD in .env}"
: "${DB_PASSWORD:=mangos}" "${REALM_NAME:=ComfyCraft}" "${REALM_ADDRESS:=127.0.0.1}"
export DB_HOST DB_ROOT_PASSWORD

say() { echo "== $*"; }
db()  { mariadb -h "$DB_HOST" -u root -p"$DB_ROOT_PASSWORD" "$@"; }

wait_db() {
    local i
    for i in $(seq 1 60); do
        db -e 'SELECT 1' >/dev/null 2>&1 && return 0
        sleep 2
    done
    echo "the database at $DB_HOST does not answer"; exit 1
}

# key = value in a conf file. The files keep their CRLF line ends.
setkey() { # <file> <key> <value>
    grep -q "^$2 *=" "$1" || { printf '%s = %s\r\n' "$2" "$3" >> "$1"; return; }
    sed -i "s|^$2 *=.*|$2 = $3\r|" "$1"
}

# The confs live in /opt/comfy/etc, which is ./config on the host. The first
# start copies ComfyCraft's own; after that, edits there are kept. The lines
# that tie a conf to this container are written on every start. realmd and
# mangosd start at the same time, so each one touches only its own confs.
copy_confs() { # <name>...
    local n
    mkdir -p $P/etc $P/logs
    for n in "$@"; do
        [ -f "$P/etc/$n.conf" ] || cp "$P/conf/$n.conf" $P/etc/
    done
}

info() { echo "\"$DB_HOST;3306;mangos;$DB_PASSWORD;$1\""; }

realmd_conf() {
    copy_confs realmd
    setkey $P/etc/realmd.conf LoginDatabaseInfo "$(info tw_logon)"
    setkey $P/etc/realmd.conf LogsDir "\"$P/logs/\""
    setkey $P/etc/realmd.conf PidFile '""'
    setkey $P/etc/realmd.conf RealmServerPort 3724
}

mangosd_conf() {
    copy_confs mangosd aiplayerbot ahbot anticheat
    setkey $P/etc/mangosd.conf LoginDatabase.Info     "$(info tw_logon)"
    setkey $P/etc/mangosd.conf WorldDatabase.Info     "$(info tw_world)"
    setkey $P/etc/mangosd.conf CharacterDatabase.Info "$(info tw_char)"
    setkey $P/etc/mangosd.conf LogsDatabase.Info      "$(info tw_logs)"
    setkey $P/etc/mangosd.conf DataDir  "\"$DATA\""
    setkey $P/etc/mangosd.conf LogsDir  "\"$P/logs\""
    setkey $P/etc/mangosd.conf HonorDir "\"$P/logs\""
    setkey $P/etc/mangosd.conf PDumpDir "\"$P/import\""
    setkey $P/etc/mangosd.conf PidFile  '""'
    setkey $P/etc/mangosd.conf WorldServerPort 8090
    setkey $P/etc/mangosd.conf Console.Enable 1
    setkey $P/etc/mangosd.conf DiscordBridge.Port 0
    setkey $P/etc/mangosd.conf Database.AutoUpdate.Enabled 0
}

setup() {
    wait_db
    local done
    done=$(db -N -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = 'tw_logs' AND table_name = 'comfy_setup'")
    if [ "$done" = 0 ]; then
        if [ "$(db -N -e "SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name = 'tw_world'")" != 0 ]; then
            echo "an earlier database import did not finish. Remove the database and start again:"
            echo "    docker compose down -v"
            exit 1
        fi
        say "building the databases (a few minutes)"
        bash $P/docker/import-db.sh
        db -e "
            CREATE USER IF NOT EXISTS 'mangos'@'%' IDENTIFIED BY '$DB_PASSWORD';
            GRANT ALL ON tw_world.* TO 'mangos'@'%'; GRANT ALL ON tw_char.* TO 'mangos'@'%';
            GRANT ALL ON tw_logon.* TO 'mangos'@'%'; GRANT ALL ON tw_logs.* TO 'mangos'@'%';
            INSERT INTO tw_logon.account (username, sha_pass_hash, \`rank\`, joindate)
              VALUES ('ADMIN', UPPER(SHA1('ADMIN:ADMIN')), 3, NOW());
            CREATE TABLE tw_logs.comfy_setup (done_at DATETIME NOT NULL);
            INSERT INTO tw_logs.comfy_setup VALUES (NOW());"
    fi
    # Every run, so a change to REALM_NAME or REALM_ADDRESS in .env takes effect.
    db -e "
        DELETE FROM tw_logon.realmlist WHERE id <> 1;
        INSERT INTO tw_logon.realmlist (id, name, address, port, icon, realmflags, timezone, allowedSecurityLevel)
          VALUES (1, '$REALM_NAME', '$REALM_ADDRESS', 8090, 0, 0, 1, 0)
          ON DUPLICATE KEY UPDATE name = VALUES(name), address = VALUES(address), port = 8090;"
    say "databases ready; realm '$REALM_NAME' at $REALM_ADDRESS"
}

# Each step is skipped when its output is there, so a stopped run resumes.
extract() {
    local client=/client
    [ -d "$client/Data" ] || { echo "no client at CLIENT_DIR: $client/Data is missing"; exit 1; }
    mkdir -p $DATA && cd $DATA
    if [ ! -d dbc ] || [ ! -d maps ]; then
        say "dbc and maps (a few minutes)"
        $P/bin/mapextractor -i "$client" -o $DATA -f 0
    fi
    if [ ! -d vmaps ]; then
        say "vmaps (about 10 minutes)"
        mkdir -p work && cd work
        $P/bin/vmapextractor -l -d "$client/Data"
        mkdir -p ../vmaps.part && $P/bin/vmap_assembler Buildings ../vmaps.part
        cd $DATA && mv vmaps.part vmaps && rm -rf work
    fi
    if [ ! -f mmaps/.done ]; then
        say "mmaps (several hours; a stopped run goes on where it stopped)"
        mkdir -p mmaps
        $P/bin/MoveMapGen --silent --offMeshInput $P/share/offmesh.txt
        touch mmaps/.done
    fi
    say "client data ready"
}

need_data() {
    local d
    for d in dbc maps vmaps mmaps; do
        [ -d "$DATA/$d" ] || { echo "no $d in the data volume: run the extract step (README)"; exit 1; }
    done
}

case "${1:-}" in
    setup)   setup ;;
    extract) extract ;;
    panel)   mkdir -p $P/import; exec node $P/tools/panel.js ;;
    realmd)  realmd_conf; wait_db; exec $P/bin/realmd -c $P/etc/realmd.conf ;;
    mangosd) mangosd_conf; need_data; wait_db; cd $P/etc; exec $P/bin/mangosd -c $P/etc/mangosd.conf ;;
    *) echo "usage: comfy.sh setup | extract | realmd | mangosd | panel"; exit 1 ;;
esac
