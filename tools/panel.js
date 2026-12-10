#!/usr/bin/env node
'use strict'
/*
 * The server's control page: bring a character over from the ComfyCraft
 * website, and make accounts. It runs in the image as the `panel` service.
 * docker-compose.yml publishes it on 127.0.0.1:8091, so it answers this
 * computer and no other.
 *
 * Nothing to install: the database is reached with the mariadb client, as in
 * the image's other scripts.
 *
 * HOW A CHARACTER IS LOADED. Only mangosd may add a character while it runs.
 * The core reads tw_logon.pending_commands once a minute
 * (World::LoadPendingCommands) and runs each row as a console line. The page
 * writes the pdump into the import folder, which is mangosd's PDumpDir,
 * queues `pdump load <file> <account>`, waits for the row to go, then looks
 * for the new character on the account.
 *
 * ACCOUNTS are made in SQL, as the setup makes ADMIN. A queued
 * `account create` would put the password in the server log, which logs every
 * queued line. AccountMgr::GetId falls back to the database, and a session
 * reads its rank at login, so mangosd needs no restart.
 *
 * WHO MAY ASK. A request must name this computer in Host, which stops DNS
 * rebinding. A POST must carry X-Comfy: a page on another site cannot send
 * that header without a CORS preflight, and this server never answers one.
 */

const http = require('http')
const fs = require('fs')
const net = require('net')
const path = require('path')
const { execFile } = require('child_process')
const { convert } = require('./json-to-pdump')

const PORT = 8091
const P = '/opt/comfy'
const IMPORT_DIR = P + '/import'
const DB_HOST = process.env.DB_HOST || 'db'
const WORLD_HOST = process.env.WORLD_HOST || 'mangosd'
const MAX_BODY = 8 * 1024 * 1024
// The core reads pending_commands once a minute.
const RUN_WAIT_MS = 75 * 1000
const MAX_CHARACTERS = 10

const RACES = { 1: 'Human', 2: 'Orc', 3: 'Dwarf', 4: 'Night Elf', 5: 'Undead', 6: 'Tauren', 7: 'Gnome', 8: 'Troll', 9: 'Goblin', 10: 'High Elf' }
const CLASSES = { 1: 'Warrior', 2: 'Paladin', 3: 'Hunter', 4: 'Rogue', 5: 'Priest', 7: 'Shaman', 8: 'Mage', 9: 'Warlock', 11: 'Druid' }

// ------------------------------------------------------------------ database

// A value as a hex literal, so there is no quoting to get wrong.
function str (v) {
  const b = Buffer.from(String(v), 'utf8')
  return b.length ? "_utf8mb4 X'" + b.toString('hex') + "'" : "''"
}

function unescapeField (s) {
  if (s === undefined || s === 'NULL') return null
  return s.replace(/\\(.)/g, function (_, c) { return { 0: '\0', n: '\n', t: '\t', r: '\r' }[c] || c })
}

// One call is one connection. Only the last statement may return rows.
function query (sql) {
  return new Promise(function (resolve, reject) {
    const env = Object.assign({}, process.env, { MYSQL_PWD: process.env.DB_ROOT_PASSWORD || '' })
    const args = ['-h', DB_HOST, '-u', 'root', '--batch', '--default-character-set=utf8mb4']
    const child = execFile('mariadb', args, { env, maxBuffer: 16 * 1024 * 1024 }, function (err, out, errOut) {
      if (err) return reject(new Error(String(errOut || err.message).trim()))
      const lines = String(out).split('\n').filter(Boolean)
      if (!lines.length) return resolve([])
      const cols = lines[0].split('\t')
      resolve(lines.slice(1).map(function (line) {
        const parts = line.split('\t')
        const row = {}
        cols.forEach(function (c, i) { row[c] = unescapeField(parts[i]) })
        return row
      }))
    })
    child.stdin.end(sql)
  })
}

function realmId () {
  for (const f of [P + '/etc/mangosd.conf', P + '/conf/mangosd.conf']) {
    try {
      const m = /^RealmID\s*=\s*(\d+)/m.exec(fs.readFileSync(f, 'utf8'))
      if (m) return Number(m[1])
    } catch (e) { /* the next one */ }
  }
  return 1
}

// Queue a console line; its row id.
async function queue (command) {
  const rows = await query('INSERT INTO tw_logon.pending_commands (realm_id, command, run_at_time) VALUES (' +
    realmId() + ', ' + str(command) + ', UNIX_TIMESTAMP()); SELECT LAST_INSERT_ID() AS id;')
  return Number(rows[0].id)
}

const sleep = ms => new Promise(function (resolve) { setTimeout(resolve, ms) })

// True once mangosd has taken the row. After RUN_WAIT_MS the row is taken
// back, so a stopped server does not run it unseen later; if it went in the
// meantime, it ran.
async function waitRun (id) {
  const until = Date.now() + RUN_WAIT_MS
  while (Date.now() < until) {
    const r = await query('SELECT COUNT(*) AS n FROM tw_logon.pending_commands WHERE id = ' + id + ';')
    if (Number(r[0].n) === 0) return true
    await sleep(2000)
  }
  const r = await query('DELETE FROM tw_logon.pending_commands WHERE id = ' + id + '; SELECT ROW_COUNT() AS n;')
  return Number(r[0].n) === 0
}

function worldUp () {
  return new Promise(function (resolve) {
    const s = net.connect({ host: WORLD_HOST, port: 8090 })
    const done = function (ok) { s.destroy(); resolve(ok) }
    s.setTimeout(1500, function () { done(false) })
    s.on('connect', function () { done(true) })
    s.on('error', function () { done(false) })
  })
}

// ------------------------------------------------------------------- actions

class UserError extends Error {}

// The bot accounts are the playerbot module's, not people's.
const PLAYERS = "a.username NOT LIKE 'RNDBOT%' AND a.username NOT LIKE 'COMPANION%'"

async function state () {
  const [accounts, chars, world] = await Promise.all([
    query('SELECT a.id, a.username, a.`rank` FROM tw_logon.account a WHERE ' + PLAYERS + ' ORDER BY a.id;'),
    query('SELECT c.account, c.name, c.level, c.race, c.class FROM tw_char.characters c ' +
      'JOIN tw_logon.account a ON a.id = c.account WHERE ' + PLAYERS +
      ' AND (c.deleteDate IS NULL OR c.deleteDate = 0) ORDER BY c.name;'),
    worldUp()
  ])
  return {
    world,
    accounts: accounts.map(function (a) {
      return {
        name: a.username,
        gm: Number(a.rank) >= 3,
        characters: chars.filter(c => c.account === a.id).map(function (c) {
          return { name: c.name, level: Number(c.level), race: RACES[c.race] || '', class: CLASSES[c.class] || '' }
        })
      }
    })
  }
}

async function accountNamed (name) {
  const rows = await query('SELECT id, username FROM tw_logon.account WHERE username = UPPER(' + str(name) + ');')
  return rows[0] || null
}

// One import at a time: each one looks for the newest character on its account.
let busy = Promise.resolve()
function oneAtATime (fn) {
  const run = busy.then(fn, fn)
  busy = run.catch(function () {})
  return run
}

async function importCharacter (body) {
  const acct = await accountNamed(body.account || '')
  if (!acct) throw new UserError('There is no account named ' + (body.account || '') + '.')
  const before = (await query('SELECT COUNT(*) AS n, COALESCE(MAX(guid), 0) AS g FROM tw_char.characters ' +
    'WHERE account = ' + Number(acct.id) + ';'))[0]
  if (Number(before.n) >= MAX_CHARACTERS) throw new UserError(acct.username + ' has ' + MAX_CHARACTERS + ' characters, the most an account holds.')

  let dump
  try { dump = convert(body.file, 'The file') } catch (e) { throw new UserError(e.message) }
  const file = 'import-' + Date.now() + '.pdump'
  const full = path.join(IMPORT_DIR, file)
  fs.writeFileSync(full, dump.text)
  try {
    const id = await queue('pdump load ' + file + ' ' + acct.username)
    if (!await waitRun(id)) {
      throw new UserError('The world server did not take it. Start the server, wait until it is up, then import again.')
    }
    for (let i = 0; i < 10; i++) {
      const found = await query('SELECT name, level, at_login FROM tw_char.characters WHERE account = ' + Number(acct.id) +
        ' AND guid > ' + Number(before.g) + ' ORDER BY guid DESC LIMIT 1;')
      if (found.length) {
        const c = found[0]
        return {
          ok: true,
          name: c.name,
          level: Number(c.level),
          account: acct.username,
          rename: (Number(c.at_login) & 1) === 1
        }
      }
      await sleep(1000)
    }
    throw new UserError('The world server did not load it. Its log gives the reason: docker compose logs mangosd')
  } finally {
    fs.rmSync(full, { force: true })
  }
}

async function makeAccount (body) {
  const name = String(body.name || '')
  const pass = String(body.password || '')
  if (!/^[A-Za-z0-9]{3,16}$/.test(name)) throw new UserError('A name is 3 to 16 letters and digits.')
  if (!/^[\x21-\x7e]{1,16}$/.test(pass)) throw new UserError('A password is 1 to 16 characters, with no spaces.')
  if (await accountNamed(name)) throw new UserError('There is already an account named ' + name.toUpperCase() + '.')
  const rank = body.gm ? 3 : 0
  await query('INSERT INTO tw_logon.account (username, sha_pass_hash, `rank`, joindate) VALUES (UPPER(' + str(name) +
    '), UPPER(SHA1(CONCAT(UPPER(' + str(name) + "), ':', UPPER(" + str(pass) + ')))), ' + rank + ', NOW());')
  // The core keeps its own copy of the GM ranks; this updates it too.
  if (rank) await queue('account set gmlevel ' + name.toUpperCase() + ' ' + rank + ' -1')
  return { ok: true, name: name.toUpperCase(), gm: rank > 0 }
}

// ---------------------------------------------------------------------- http

const FILES = {
  '/': ['index.html', 'text/html; charset=utf-8'],
  '/app.js': ['app.js', 'text/javascript; charset=utf-8']
}

function hostOk (req) {
  const host = String(req.headers.host || '').replace(/:\d+$/, '')
  return host === 'localhost' || host === '127.0.0.1' || host === '[::1]'
}

function send (res, code, type, body) {
  res.writeHead(code, {
    'Content-Type': type,
    'Cache-Control': 'no-store',
    'X-Frame-Options': 'DENY',
    'X-Content-Type-Options': 'nosniff',
    'Content-Security-Policy': "default-src 'self'; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'"
  })
  res.end(body)
}

const json = (res, code, obj) => send(res, code, 'application/json', JSON.stringify(obj))

function readJson (req) {
  return new Promise(function (resolve, reject) {
    const parts = []
    let size = 0
    req.on('data', function (c) {
      size += c.length
      if (size > MAX_BODY) { reject(new UserError('The file is too large.')); req.destroy() } else parts.push(c)
    })
    req.on('end', function () {
      try { resolve(JSON.parse(Buffer.concat(parts).toString('utf8'))) } catch (e) { reject(new UserError('That is not a character file.')) }
    })
    req.on('error', reject)
  })
}

const server = http.createServer(async function (req, res) {
  try {
    if (!hostOk(req)) return send(res, 403, 'text/plain', 'Open this page as http://localhost:' + PORT)
    const url = new URL(req.url, 'http://localhost')
    if (req.method === 'GET' && FILES[url.pathname]) {
      const [file, type] = FILES[url.pathname]
      return send(res, 200, type, fs.readFileSync(path.join(__dirname, 'panel', file)))
    }
    if (req.method === 'GET' && url.pathname === '/api/state') return json(res, 200, await state())
    if (req.method === 'POST' && (url.pathname === '/api/import' || url.pathname === '/api/account')) {
      if (req.headers['x-comfy'] !== '1') return send(res, 403, 'text/plain', 'Forbidden')
      const body = await readJson(req)
      if (url.pathname === '/api/import') return json(res, 200, await oneAtATime(() => importCharacter(body)))
      return json(res, 200, await makeAccount(body))
    }
    send(res, 404, 'text/plain', 'Not found')
  } catch (e) {
    if (e instanceof UserError) return json(res, 400, { ok: false, message: e.message })
    console.error(e)
    json(res, 500, { ok: false, message: 'Something went wrong: ' + e.message })
  }
})

server.listen(PORT, '0.0.0.0', function () { console.log('panel: http://localhost:' + PORT) })
// As PID 1, node gets no default signal handling: without this, docker stop
// waits its full grace period.
for (const sig of ['SIGTERM', 'SIGINT']) process.on(sig, function () { process.exit(0) })
