#!/usr/bin/env node
'use strict'
/*
 * Turn a character file from the ComfyCraft website (account page, Export)
 * into a pdump that this server loads with `pdump load`.
 *
 *   node json-to-pdump.js <Name-date.json> [out.pdump]
 *
 * The file's `restore` block holds the raw rows of the tables `pdump write`
 * dumps. This writes each row as one line:
 *
 *   INSERT INTO `table` (`col`, ...) VALUES ('value', ...);
 *
 * `pdump load` (source/src/game/PlayerDump.cpp) finds values by position:
 * the character's guid first, the account second, the name third, `at_login`
 * 35th in `characters`. The columns are kept in the order the file gives,
 * which is the table order of the server that exported them. The loader gives
 * the character, its items, mail and pets new guids, and puts it on the
 * account named in the command. A name that is taken here is asked for again
 * at the first login.
 *
 * Needs node 12 or newer and nothing else.
 */

const fs = require('fs')
const path = require('path')

// pdump load's order (dumpTables). Rows of a table not in this list are an
// error in the loader, so they are left out here.
const ORDER = [
  'characters', 'character_action', 'character_aura', 'character_homebind',
  'character_honor_cp', 'character_inventory', 'character_queststatus',
  'character_pet', 'character_reputation', 'character_skills', 'character_spell',
  'character_spell_cooldown', 'character_ticket', 'mail', 'mail_items', 'pet_aura',
  'pet_spell', 'pet_spell_cooldown', 'character_gifts', 'item_instance', 'item_loot',
  'item_text', 'character_transmogs', 'character_titles', 'character_pvp_currency',
  'character_spell_dual_spec', 'character_forgotten_skills', 'character_variables'
]

// How many values the loader counts into each table's line. It steps from
// quote to quote, so a NULL (no quotes) before that point throws it off.
const COUNTED = { characters: 35, character_inventory: 4, character_pet: 3, mail: 8, mail_items: 4, character_gifts: 2, item_instance: 3, item_loot: 2, item_text: 2 }

// The loader reads a line with fgets into 32,000 bytes.
const MAX_LINE = 31000

// What mysql_real_escape_string escapes, as the core's own dump writes it.
function quote (v) {
  if (v === null || v === undefined) return 'NULL'
  return "'" + String(v).replace(/[\0\n\r\\'"\x1a]/g, function (c) {
    return { '\0': '\\0', '\n': '\\n', '\r': '\\r', '\\': '\\\\', "'": "\\'", '"': '\\"', '\x1a': '\\Z' }[c]
  }) + "'"
}

/*
 * The parsed character file to { name, level, text, rows, skipped }. Throws an
 * Error whose message is fit to show a player.
 */
function convert (file, label) {
  label = label || 'the file'
  const restore = file && file.restore
  if (!restore || !restore.tables) {
    throw new Error(label + ' has no restore part. Export the character again from the account page: ' +
      'files from before December 2026 do not have one.')
  }
  if (restore.format !== 1) throw new Error(label + ' is in a newer format (' + restore.format + '). Update the server.')

  const chars = restore.tables.characters || []
  if (chars.length !== 1) throw new Error(label + ' should hold one character and holds ' + chars.length + '.')
  const ch = chars[0]
  const cols = Object.keys(ch)
  if (cols[0] !== 'guid' || cols[1] !== 'account' || cols[2] !== 'name' || cols[34] !== 'at_login') {
    throw new Error(label + ': the character row is not in the order pdump load counts in.')
  }

  const lines = ['IMPORTANT NOTE: made by json-to-pdump.js. Load it with the pdump load command.', '']
  let rows = 0
  for (const table of ORDER) {
    for (const src of restore.tables[table] || []) {
      const row = Object.assign({}, src)
      if (table === 'characters') { row.account = '0'; row.online = '0' }
      const names = Object.keys(row)
      const counted = names.slice(0, COUNTED[table] || 1)
      if (counted.some(n => row[n] === null)) throw new Error(label + ': ' + table + ' has an empty value where pdump load counts.')
      const line = 'INSERT INTO `' + table + '` (' + names.map(n => '`' + n + '`').join(', ') + ') VALUES (' +
        names.map(n => quote(row[n])).join(', ') + ');'
      if (Buffer.byteLength(line) > MAX_LINE) throw new Error(label + ': a ' + table + ' row is longer than pdump load reads.')
      lines.push(line)
      rows++
    }
  }
  const skipped = Object.keys(restore.tables).filter(t => !ORDER.includes(t))
  return { name: String(ch.name), level: Number(ch.level) || 0, text: lines.join('\n') + '\n', rows, skipped }
}

module.exports = { convert }

if (require.main === module) {
  const [src, dst] = process.argv.slice(2)
  if (!src) {
    process.stderr.write('usage: node json-to-pdump.js <character.json> [out.pdump]\n')
    process.exit(1)
  }
  try {
    const r = convert(JSON.parse(fs.readFileSync(src, 'utf8')), path.basename(src))
    for (const t of r.skipped) process.stderr.write('left out: ' + t + ' (pdump load does not know it)\n')
    const out = dst || path.join(path.dirname(src), r.name + '.pdump')
    fs.writeFileSync(out, r.text)
    process.stdout.write(out + ': ' + r.name + ' level ' + r.level + ', ' + r.rows + ' rows\n')
  } catch (e) {
    process.stderr.write(e.message + '\n')
    process.exit(1)
  }
}
