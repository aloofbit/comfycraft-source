'use strict'
// The control page. The server side is tools/panel.js.

const $ = id => document.getElementById(id)
let picked = null

function say (el, text, ok) {
  el.hidden = false
  el.textContent = text
  el.className = 'result ' + (ok ? 'ok' : 'bad')
}

async function post (url, body) {
  try {
    const r = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-Comfy': '1' },
      body: JSON.stringify(body)
    })
    return await r.json()
  } catch (e) {
    return { ok: false, message: 'The panel did not answer. Is the server running?' }
  }
}

function cell (text, cls) {
  const td = document.createElement('td')
  if (cls) td.className = cls
  if (text !== undefined) td.textContent = text
  return td
}

async function refresh () {
  let s
  try {
    s = await (await fetch('/api/state')).json()
  } catch (e) {
    $('world').textContent = 'The panel does not answer.'
    $('world').className = 'world bad'
    return
  }
  if (!s.accounts) {
    $('world').textContent = s.message || 'The panel cannot read the database.'
    $('world').className = 'world bad'
    return
  }
  $('world').textContent = s.world ? 'The world server is up.' : 'The world server is not up. It can still be starting.'
  $('world').className = 'world ' + (s.world ? 'ok' : 'bad')

  const sel = $('account')
  const keep = sel.value
  sel.textContent = ''
  for (const a of s.accounts) {
    const o = document.createElement('option')
    o.value = o.textContent = a.name
    sel.appendChild(o)
  }
  if (keep) sel.value = keep

  const body = $('accounts')
  body.textContent = ''
  for (const a of s.accounts) {
    const tr = document.createElement('tr')
    tr.appendChild(cell(a.name + (a.gm ? ' (GM)' : '')))
    const chars = cell(undefined, 'chars')
    if (!a.characters.length) {
      chars.textContent = 'None'
      chars.classList.add('none')
    }
    for (const c of a.characters) {
      const d = document.createElement('div')
      d.textContent = c.name + ', level ' + c.level + ' ' + c.race + ' ' + c.class
      chars.appendChild(d)
    }
    tr.appendChild(chars)
    body.appendChild(tr)
  }
}

function pick (file) {
  if (!file) return
  $('import-result').hidden = true
  const reader = new FileReader()
  reader.onload = function () {
    let data = null
    try { data = JSON.parse(reader.result) } catch (e) { /* below */ }
    const c = data && data.character
    if (!c) {
      picked = null
      $('preview').hidden = true
      return say($('import-result'), 'That is not a character file.', false)
    }
    if (!data.restore) {
      picked = null
      $('preview').hidden = true
      return say($('import-result'), 'This file is from before December 2026 and cannot be imported. Export the character again.', false)
    }
    picked = data
    $('who').textContent = c.name + ', level ' + c.level + ' ' + c.race + ' ' + c.class +
      (data.exported ? '. Exported ' + data.exported.slice(0, 10) + '.' : '.')
    $('drop-text').textContent = file.name
    $('preview').hidden = false
  }
  reader.readAsText(file)
}

$('file').addEventListener('change', e => pick(e.target.files[0]))
const drop = $('drop')
drop.addEventListener('dragover', function (e) { e.preventDefault(); drop.classList.add('over') })
drop.addEventListener('dragleave', function () { drop.classList.remove('over') })
drop.addEventListener('drop', function (e) {
  e.preventDefault()
  drop.classList.remove('over')
  pick(e.dataTransfer.files[0])
})

$('import').addEventListener('click', async function () {
  if (!picked) return
  const btn = this
  const out = $('import-result')
  btn.disabled = true
  const t0 = Date.now()
  const tick = function () {
    say(out, 'Waiting for the world server. It takes up to a minute. ' + Math.round((Date.now() - t0) / 1000) + ' s', true)
    out.className = 'result'
  }
  tick()
  const timer = setInterval(tick, 1000)
  const r = await post('/api/import', { file: picked, account: $('account').value })
  clearInterval(timer)
  btn.disabled = false
  if (!r.ok) return say(out, r.message, false)
  say(out, r.name + ', level ' + r.level + ', is on ' + r.account + '. Log in to play.' +
    (r.rename ? ' The name is taken on this server, so the game asks for a new one at login.' : ''), true)
  refresh()
})

$('new-account').addEventListener('submit', async function (e) {
  e.preventDefault()
  const out = $('account-result')
  const r = await post('/api/account', { name: $('acc-name').value, password: $('acc-pass').value, gm: $('acc-gm').checked })
  if (!r.ok) return say(out, r.message, false)
  say(out, r.name + ' is made' + (r.gm ? ', as a GM.' : '.'), true)
  this.reset()
  refresh()
})

refresh()
setInterval(refresh, 10000)
