/* Phone system and everyday apps: lock screen, notifications, light mode, Notes, Calendar, Calculator, Clock, Weather.
   Loaded after app.js and uses its helpers (h, rpc, views, APPS, go, topbar, toast, t). */
S.notifs = []

APPS.splice(APPS.findIndex(a => a.id === 'settings'), 0,
  { id: 'notes', color: '#eab308' },
  { id: 'calendar', color: '#ef4444' },
  { id: 'calculator', color: '#475569' },
  { id: 'clock', color: '#0f766e' },
  { id: 'weather', color: '#0284c7' })

const ask = name => fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: '{}' }).then(r => r.json()).catch(() => ({}))
const pad2 = n => String(n).padStart(2, '0')

/* ------------------------------------------------------------ notifications, light mode, lock screen */
window.addEventListener('message', ({ data }) => {
  if (data.action !== 'notif') return
  S.notifs.unshift({ text: data.text, time: Date.now() })
  S.notifs.length = Math.min(S.notifs.length, 30)
})

views.notifications = ui => {
  ui.body.append(topbar(t('notifications'), 'home', S.notifs.length ? h('button', { class: 'btn small', text: t('clear'), onclick: () => { S.notifs = []; go('notifications') } }) : null))
  if (!S.notifs.length) return ui.body.append(emptyText('no_notifications'))
  for (const n of S.notifs) {
    ui.body.append(h('div', { class: 'row' }, h('div', { class: 'grow' }, h('div', { class: 'title', text: n.text }),
      h('div', { class: 'sub', text: new Date(n.time).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' }) }))))
  }
}

function lockScreen() {
  const screen = root.querySelector('.screen')
  if (!screen || !S.init.locked || S.unlocked) return
  let code = ''
  const dots = h('div', { class: 'dots', 'aria-live': 'polite' })
  const msg = h('div', { class: 'sub', text: t('enter_passcode') })
  const paint = () => { dots.textContent = '●'.repeat(code.length) + '○'.repeat(4 - code.length) }
  const key = async d => {
    if (code.length >= 4) return
    code += d
    paint()
    if (code.length < 4) return
    const r = await rpc('lockCheck', code)
    if (r.ok) { S.unlocked = true; return overlay.remove() }
    code = ''
    paint()
    msg.textContent = t(r.err || 'err_passcode')
  }
  const pad = h('div', { class: 'pad' },
    ['1', '2', '3', '4', '5', '6', '7', '8', '9'].map(k => h('button', { class: 'btn', text: k, onclick: () => key(k) })),
    h('button', { class: 'btn', text: '⌫', title: t('back'), 'aria-label': t('back'), onclick: () => { code = code.slice(0, -1); paint() } }),
    h('button', { class: 'btn', text: '0', onclick: () => key('0') }),
    h('div'))
  const overlay = h('div', { class: 'lock' }, h('div', { class: 'big', text: S.clock }), h('div', { style: 'display:grid;place-items:center' }, svgIcon('lock', 36)), msg, dots, pad)
  paint()
  screen.append(overlay)
}

const baseDraw = draw
draw = function () {
  baseDraw()
  const screen = root.querySelector('.screen')
  if (!screen) return
  if (S.init.settings.theme === 'light') {
    screen.classList.add('light')
    screen.style.background = 'linear-gradient(160deg,#e2e8f0,#cbd5e1)'
  }
  const status = screen.querySelector('.status')
  if (status) {
    status.style.cursor = 'pointer'
    status.title = t('notifications')
    status.onclick = () => go('notifications')
  }
  lockScreen()
}

const baseSettings = views.settings
views.settings = ui => {
  baseSettings(ui)
  const old = h('input', { type: 'password', inputMode: 'numeric', maxLength: 4, placeholder: t('passcode_old'), hidden: !S.init.locked })
  const next = h('input', { type: 'password', inputMode: 'numeric', maxLength: 4, placeholder: t('passcode_new') })
  const submit = async value => {
    const r = await rpc('lockSet', old.value, value)
    if (!r.ok) return toast(r.err)
    S.init.locked = r.locked
    S.unlocked = true
    toast(r.locked ? 'passcode_saved' : 'passcode_removed')
    go('settings')
  }
  ui.body.append(h('div', { class: 'stack', style: 'margin-top:14px' }, h('div', { text: t('passcode') }), old, next,
    h('button', { class: 'btn primary', text: t(S.init.locked ? 'passcode_change' : 'passcode_set'), onclick: () => submit(next.value) }),
    S.init.locked ? h('button', { class: 'btn red', text: t('passcode_remove'), onclick: () => submit('') }) : null))
}

/* ------------------------------------------------------------ Notes */
views.notes = async ui => {
  const list = h('div')
  ui.body.append(topbar(t('app_notes'), 'home', h('button', { class: 'btn small', text: '+', title: t('add'), 'aria-label': t('add'), onclick: () => go('note', {}) })), list)
  const r = await rpc('notes')
  if (S.view !== 'notes') return
  if (!r.ok || !r.list.length) return list.append(emptyText('no_notes'))
  for (const n of r.list) {
    list.append(h('div', { class: 'row', onclick: () => go('note', { note: n }) }, h('div', { class: 'grow' },
      h('div', { class: 'title', text: n.title }), h('div', { class: 'sub', text: n.body.split('\n')[0] }))))
  }
}

views.note = ui => {
  const n = S.params.note || {}
  const title = h('input', { placeholder: t('note_title'), maxLength: 60, value: n.title || '' })
  const body = h('textarea', { placeholder: t('note_text'), maxLength: 2000, style: 'height:250px', value: n.body || '' })
  ui.body.append(topbar(t('app_notes'), 'notes'), h('div', { class: 'stack' }, title, body,
    h('button', { class: 'btn primary', text: t('save'), onclick: async () => {
      const r = await rpc('noteSave', n.id || 0, title.value, body.value)
      if (!r.ok) return toast(r.err)
      go('notes')
    } }),
    n.id ? h('button', { class: 'btn red', icon: 'trash', text: t('delete'), onclick: async () => { await rpc('noteDelete', n.id); go('notes') } }) : null))
}

/* ------------------------------------------------------------ Calendar */
views.calendar = async ui => {
  const now = new Date()
  const month = S.params.month || `${now.getFullYear()}-${pad2(now.getMonth() + 1)}`
  const [year, mon] = month.split('-').map(Number)
  const shift = d => { const x = new Date(year, mon - 1 + d, 1); return `${x.getFullYear()}-${pad2(x.getMonth() + 1)}` }
  const today = `${now.getFullYear()}-${pad2(now.getMonth() + 1)}-${pad2(now.getDate())}`
  const selected = S.params.day || (month === today.slice(0, 7) ? today : `${month}-01`)
  let title
  try { title = new Date(year, mon - 1, 1).toLocaleDateString(t('lang_tag'), { month: 'long', year: 'numeric' }) } catch { title = month }
  const grid = h('div', { class: 'cal' })
  const dayList = h('div')
  ui.body.append(topbar(title, 'home',
    h('button', { class: 'btn small', text: '‹', title: t('back'), 'aria-label': t('back'), onclick: () => go('calendar', { month: shift(-1) }) }),
    h('button', { class: 'btn small', text: '›', onclick: () => go('calendar', { month: shift(1) }), 'aria-label': '>' })), grid, dayList)
  for (const d of t('weekdays').split(',')) grid.append(h('div', { class: 'wd', text: d }))
  const first = (new Date(year, mon - 1, 1).getDay() + 6) % 7
  for (let i = 0; i < first; i++) grid.append(h('div'))
  const count = new Date(year, mon, 0).getDate()
  const cells = {}
  for (let d = 1; d <= count; d++) {
    const key = `${month}-${pad2(d)}`
    const cell = h('button', { class: 'day' + (key === selected ? ' sel' : '') + (key === today ? ' today' : ''), text: String(d), 'aria-label': key,
      onclick: () => go('calendar', { month, day: key }) })
    cells[key] = cell
    grid.append(cell)
  }
  const r = await rpc('events', month)
  if (S.view !== 'calendar') return
  const list = r.ok ? r.list : []
  for (const e of list) if (cells[e.day] && !cells[e.day].textContent.includes('•')) cells[e.day].textContent += '•'
  dayList.append(h('h2', { text: selected }))
  const mine = list.filter(e => e.day === selected)
  if (!mine.length) dayList.append(emptyText('no_events'))
  for (const e of mine) {
    dayList.append(h('div', { class: 'row' }, h('div', { class: 'grow' }, h('div', { class: 'title', text: e.title }), e.at ? h('div', { class: 'sub', text: e.at }) : null),
      h('button', { class: 'btn small', icon: 'trash', title: t('delete'), 'aria-label': t('delete'), onclick: async () => { await rpc('eventDelete', e.id); go('calendar', { month, day: selected }) } })))
  }
  const text = h('input', { placeholder: t('event_title'), maxLength: 60 })
  const at = h('input', { placeholder: t('event_time'), maxLength: 5 })
  dayList.append(h('div', { class: 'stack' }, text, at, h('button', { class: 'btn primary', text: t('add'), onclick: async () => {
    const res = await rpc('eventSave', text.value, selected, at.value)
    if (!res.ok) return toast(res.err)
    go('calendar', { month, day: selected })
  } })))
}

/* ------------------------------------------------------------ Calculator (no eval: plain arithmetic) */
views.calculator = ui => {
  let shown = '0', acc = null, op = null, fresh = true
  const screen = h('div', { class: 'calc', text: shown })
  const show = () => { screen.textContent = shown.length > 12 ? Number(shown).toPrecision(9) : shown }
  const apply = (a, b, o) => (o === '+' ? a + b : o === '−' ? a - b : o === '×' ? a * b : o === '÷' ? (b === 0 ? NaN : a / b) : b)
  const num = d => { shown = fresh || shown === '0' ? d : shown + d; fresh = false; show() }
  const dot = () => { if (fresh) { shown = '0.'; fresh = false } else if (!shown.includes('.')) shown += '.'; show() }
  const operate = o => {
    const v = Number(shown)
    acc = op && !fresh ? apply(acc, v, op) : v
    shown = Number.isFinite(acc) ? String(+acc.toFixed(10)) : 'Error'
    op = o
    fresh = true
    show()
  }
  const equals = () => { if (op === null) return; operate(null); op = null; acc = null }
  const clear = () => { shown = '0'; acc = null; op = null; fresh = true; show() }
  const btn = (label, fn, cls = '') => h('button', { class: 'btn ' + cls, text: label, onclick: fn })
  ui.body.append(topbar(t('app_calculator'), 'home'), screen, h('div', { class: 'pad calcpad' },
    btn('C', clear), btn('±', () => { if (shown !== '0' && shown !== 'Error') { shown = shown.startsWith('-') ? shown.slice(1) : '-' + shown; show() } }),
    btn('%', () => { shown = String(Number(shown) / 100); show() }), btn('÷', () => operate('÷'), 'primary'),
    ['7', '8', '9'].map(d => btn(d, () => num(d))), btn('×', () => operate('×'), 'primary'),
    ['4', '5', '6'].map(d => btn(d, () => num(d))), btn('−', () => operate('−'), 'primary'),
    ['1', '2', '3'].map(d => btn(d, () => num(d))), btn('+', () => operate('+'), 'primary'),
    h('button', { class: 'btn', style: 'grid-column: span 2', text: '0', onclick: () => num('0') }), btn('.', dot), btn('=', equals, 'green')))
}

/* ------------------------------------------------------------ Clock: game time, stopwatch, timer */
const CK = { sw: { run: false, start: 0, acc: 0 }, timer: { end: 0 } }
setInterval(() => {
  if (CK.timer.end && Date.now() >= CK.timer.end) {
    CK.timer.end = 0
    post('timerDone')
    S.notifs.unshift({ text: t('timer_done'), time: Date.now() })
  }
}, 500)

views.clock = ui => {
  const fmt = ms => { const s = Math.floor(ms / 1000); return `${pad2(Math.floor(s / 60))}:${pad2(s % 60)}.${Math.floor((ms % 1000) / 100)}` }
  const swEl = h('div', { class: 'calc', text: '00:00.0' })
  const tmEl = h('div', { class: 'calc', text: '' })
  const minutes = h('input', { type: 'number', min: 1, max: 600, placeholder: t('minutes'), inputMode: 'numeric' })
  const swBtn = h('button', { class: 'btn primary' })
  const tmBtn = h('button', { class: 'btn primary' })
  const refresh = () => {
    const sw = CK.sw
    swEl.textContent = fmt(sw.acc + (sw.run ? Date.now() - sw.start : 0))
    swBtn.textContent = sw.run ? t('stop') : t('start')
    const left = CK.timer.end ? Math.max(0, CK.timer.end - Date.now()) : 0
    tmEl.textContent = CK.timer.end ? fmt(left).slice(0, 5) : '--:--'
    tmBtn.textContent = CK.timer.end ? t('stop') : t('start')
  }
  swBtn.onclick = () => { const sw = CK.sw; if (sw.run) { sw.acc += Date.now() - sw.start; sw.run = false } else { sw.start = Date.now(); sw.run = true } refresh() }
  tmBtn.onclick = () => {
    if (CK.timer.end) CK.timer.end = 0
    else { const m = Math.floor(Number(minutes.value)); if (m >= 1 && m <= 600) CK.timer.end = Date.now() + m * 60000 }
    refresh()
  }
  ui.body.append(topbar(t('app_clock'), 'home'),
    h('div', { class: 'calc', text: S.clock }), h('div', { class: 'muted', text: t('game_time'), style: 'margin:2px 0 12px' }),
    h('h2', { text: t('stopwatch') }), swEl, h('div', { class: 'actions2' }, swBtn, h('button', { class: 'btn', text: t('reset'), onclick: () => { CK.sw = { run: false, start: 0, acc: 0 }; refresh() } })),
    h('h2', { text: t('timer'), style: 'margin-top:16px' }), tmEl, minutes, h('div', { class: 'actions2' }, tmBtn))
  refresh()
  const tick = setInterval(() => { if (S.view !== 'clock') return clearInterval(tick); refresh() }, 200)
}

/* ------------------------------------------------------------ Weather */
views.weather = async ui => {
  ui.body.append(topbar(t('app_weather'), 'home'))
  const r = await ask('weather')
  if (S.view !== 'weather') return
  if (!r.ok) return ui.body.append(emptyText('no_weather'))
  const w = String(r.w).toUpperCase()
  const group = /SNOW|BLIZZARD|XMAS/.test(w) ? ['snow', 'w_snow'] : /THUNDER/.test(w) ? ['storm', 'w_storm'] : /RAIN|CLEARING/.test(w) ? ['rain', 'w_rain']
    : /FOG|SMOG/.test(w) ? ['fog', 'w_fog'] : /OVERCAST|CLOUDS/.test(w) ? ['cloud', 'w_cloudy'] : /EXTRASUNNY/.test(w) ? ['sun', 'w_sunny']
    : /CLEAR/.test(w) ? ['sun', 'w_clear'] : ['temp', 'w_other']
  ui.body.append(h('div', { class: 'weather' }, h('div', { style: 'display:grid;place-items:center' }, svgIcon(group[0], 72)), h('div', { class: 'big', text: t(group[1]) }),
    h('div', { class: 'sub', text: `${t('game_time')}: ${pad2(r.h)}:${pad2(r.m)}` })))
}
