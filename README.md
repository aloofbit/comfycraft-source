# ComfyCraft source

**Bugs, questions and screenshots: [join our Discord](https://discord.gg/uhefX2efB7).**

[![Discord](https://img.shields.io/badge/Discord-ComfyCraft-5865F2?logo=discord&logoColor=white&style=for-the-badge)](https://discord.gg/uhefX2efB7)

The server source for ComfyCraft, a small World of Warcraft 1.18.1 server
(build 7272) built around companions and player housing.

This repository is a published copy, updated each time the server is deployed.
Every commit is the source of the server as it ran from that deploy onwards.
Development happens elsewhere, so pull requests here will not be merged.

## What is here

- **`source/`**: the world and login server. A fork of
  [Tortoise WoW](https://github.com/tortoise-wow/tortoise-wow), by way of
  [Shyalya's playerbots branch](https://github.com/Shyalya/tortoise-wow/tree/playerbots-integration-gh),
  with ComfyCraft's changes on top: housing, companions, bot NPCs, custom shops
  and quests, and many fixes.
- **`sql/custom/`**: ComfyCraft's world and character database changes. Apply
  them in filename order after the base database. Each file says in its header
  which database it targets; a file that says nothing targets `tw_world`.

- **`conf/`**: the server settings ComfyCraft runs with.
- **`docker-compose.yml`, `docker/`**: run the server in Docker.
- **`tools/`**: the control page, and the converter that turns a character
  file from the ComfyCraft website into a pdump.

## Running it with Docker

You need:

- Docker: Docker Desktop on Windows and macOS.
- A Turtle WoW 1.18.1 client, build 7272. The server makes its map data from
  it.
- About 15 GB of free disk: 4 GB of map data, 8 GB for the server image and
  its build files, 1 GB for the database.
- About 6 GB of free memory. The world server uses about 4 GB.

1. Get this repository, and open a terminal in its folder.

   ```
   git clone https://github.com/aloofbit/comfycraft-source
   cd comfycraft-source
   ```

2. Copy `.env.example` to `.env`. Set `CLIENT_DIR` to your client folder and
   `DB_ROOT_PASSWORD` to a new password.
3. Make the map data from the client. This is done one time. It takes several
   hours, most of it for `mmaps`. If you stop it, run it again: it continues
   where it stopped.

   ```
   docker compose run --rm extract
   ```

4. Start the server. The first start compiles the server (6 minutes on 16
   cores, longer on fewer) and builds the databases (about 1 minute). The
   world server then builds its bot gear cache. That is done one time and
   takes about 17 minutes. Later starts take less than a minute.
   Follow it with `docker compose logs -f mangosd`.

   ```
   docker compose up -d
   ```

5. In the client folder, set `realmlist.wtf` to `set realmlist 127.0.0.1`.
   Log in with the account `admin`, password `admin`. Change the password in
   the console (below).
6. To bring a character from ComfyCraft, or to make accounts for friends, use
   the control page (below).

ComfyCraft's client patches are not in this repository. On a stock Turtle WoW
client, the parts of ComfyCraft that need a client patch do not show. For
example, character creation offers only the classes each race has in Turtle
WoW.

## The control page

Open <http://localhost:8091> on the computer that runs the server. The page
answers that computer only.

- **Import** brings a character over from ComfyCraft. On the ComfyCraft
  website, open your account page and press Export beside the character. Put
  the file on the page, pick the account, and press Import. The world server
  loads it within a minute. A name that is taken here is asked for again at the
  first login.
- **Accounts** lists the accounts and their characters, and makes new ones.

An imported character keeps its gear, bags, bank, spells, talents, skills,
reputation, quests, mail, pets, transmogs and titles. Friends, guild,
instance saves and the house stay on ComfyCraft.

To convert a file without the page, run `node tools/json-to-pdump.js <file>`,
put the `.pdump` in `import/`, and load it in the console with
`pdump load <file> <account>`.

## The console

The world server console is in its container:

```
docker attach comfycraft-mangosd-1
account set password admin <new password> <new password>
```

Leave the console with Ctrl+P, then Ctrl+Q. Ctrl+C stops the world server.

## Other facts

- Stop the server with `docker compose stop`. The world server saves and
  closes. Do not remove the `db` volume: it holds every account and character.
- The settings are in `config/`. The first start copies them there, and your
  changes are kept. Restart with `docker compose restart mangosd`.
- `import/` is where the world server reads pdump files.
- The logs are in `logs/`. The errors from the database import are in
  `logs/import-errors.log`. One error from `122_realm_brill.sql` is expected:
  it writes to the website's database, which this repository does not include.
- For players on other computers, set `REALM_ADDRESS` in `.env` to an address
  they can reach, then run `docker compose up -d` again. Open the ports 3724
  and 8090.
- If you have extracted data already, set `DATA_DIR` to the folder that holds
  `dbc`, `maps`, `vmaps` and `mmaps`, and skip step 3.
- Apple Silicon Macs are not tested: the server was never compiled for arm64.

## Building by hand

See `source/INSTALL-LINUX.md` and `source/INSTALL-WINDOWS.md`. ComfyCraft is
built with `-DBUILD_PLAYERBOTS=ON`. `docker/import-db.sh` shows the order in
which the SQL files go into the databases.

## Licence

`source/` is licensed under the GNU Affero General Public License v3, the
licence of the project it forks (`LICENSE`). Third party code under
`source/dep/` carries its own notices.

## Credits

ComfyCraft stands on the work of the Turtle WoW team, the Tortoise WoW
contributors, and the MaNGOS, vMaNGOS, Elysium, Nostalrius, AzerothCore and
playerbots projects. `source/AUTHORS.md` sets out the lineage.

World of Warcraft is a trademark of Blizzard Entertainment. ComfyCraft is not
affiliated with or endorsed by Blizzard Entertainment.
