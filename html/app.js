const root = document.getElementById('phone')
const S = { unreadBy: {}, labels: {}, init: null, money: {}, view: 'home', params: {}, call: null, clock: '', backgrounds: [], services: false, taxi: false, ui: null, media: false }
let callTimer = null
let gridQueue = Promise.resolve()
const mediaCache = new Map()
const sleep = ms => new Promise(r => setTimeout(r, ms))

// Pictures and videos come from the server in chunks (the page cannot load them over http).
async function loadMedia(item, progress) {
  if (mediaCache.has(item.id)) return mediaCache.get(item.id)
  const parts = []
  let total = 1
  for (let i = 0; i < total; i++) {
    let r
    for (let tries = 0; tries < 4; tries++) {
      r = await rpc('mediaChunk', item.id, i)
      if (r.ok) break
      await sleep(150)
    }
    if (!r.ok) throw new Error(r.err)
    total = r.n
    const bin = atob(r.data)
    const arr = new Uint8Array(bin.length)
    for (let k = 0; k < bin.length; k++) arr[k] = bin.charCodeAt(k)
    parts.push(arr)
    if (progress) progress(Math.round(((i + 1) / total) * 100))
  }
  const url = URL.createObjectURL(new Blob(parts, { type: item.kind === 'video' ? 'video/webm' : 'image/webp' }))
  mediaCache.set(item.id, url)
  return url
}
function forgetMedia(id) {
  if (id !== undefined) { const u = mediaCache.get(id); if (u) URL.revokeObjectURL(u); mediaCache.delete(id); return }
  for (const u of mediaCache.values()) URL.revokeObjectURL(u)
  mediaCache.clear()
}

const t = (key, ...args) => {
  let text = S.labels[key] ?? key
  for (const a of args) text = text.replace('%s', a)
  return text
}

function h(tag, props, ...kids) {
  const el = document.createElement(tag)
  for (const [k, v] of Object.entries(props || {})) {
    if (v === undefined || v === null || v === false) continue
    if (k === 'class') el.className = v
    else if (k === 'text') el.textContent = v
    else if (k === 'style') el.style.cssText = v
    else if (k.startsWith('on')) el.addEventListener(k.slice(2), v)
    else if (k.includes('-')) el.setAttribute(k, v)
    else el[k] = v
  }
  for (const kid of kids.flat()) if (kid !== null && kid !== undefined && kid !== false) el.append(kid)
  return el
}

async function rpc(name, ...args) {
  try {
    const res = await fetch(`https://${GetParentResourceName()}/rpc`, { method: 'POST', body: JSON.stringify({ name, args }) })
    return (await res.json()) || { ok: false, err: 'err_generic' }
  } catch {
    return { ok: false, err: 'err_generic' }
  }
}

function post(name, data = {}) {
  fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(data) })
}

const fmtNum = n => String(n).replace(/^(\d{3})(\d{3})(\d+)$/, '$1-$2-$3')
const money = n => `$${Number(n || 0).toLocaleString()}`
function fmtTime(unix) {
  const d = new Date(unix * 1000)
  const same = d.toDateString() === new Date().toDateString()
  return same ? d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' }) : d.toLocaleDateString([], { day: 'numeric', month: 'short' })
}
const nameFor = number => (S.init.contacts.find(c => c.number === number) || {}).name || fmtNum(number)

function toast(key) {
  const screen = root.querySelector('.screen')
  if (!screen) return
  const el = h('div', { class: 'toast', text: t(key) })
  screen.append(el)
  setTimeout(() => el.remove(), 2200)
}

const APPS = [
  { id: 'phone', icon: '📞', color: '#16a34a' },
  { id: 'contacts', icon: '👤', color: '#f59e0b' },
  { id: 'messages', icon: '💬', color: '#22c55e' },
  { id: 'mail', icon: '✉️', color: '#3b82f6' },
  { id: 'bank', icon: '🏦', color: '#0ea5e9' },
  { id: 'chirp', icon: '🐦', color: '#38bdf8' },
  { id: 'services', icon: '🚨', color: '#ef4444' },
  { id: 'taxi', icon: '🚕', color: '#eab308' },
  { id: 'camera', icon: '📷', color: '#64748b' },
  { id: 'gallery', icon: '🖼', color: '#a855f7' },
  { id: 'settings', icon: '⚙️', color: '#6b7280' },
]

function go(view, params = {}) {
  S.view = view
  S.params = params
  draw()
}

function topbar(title, back, ...actions) {
  return h('div', { class: 'topbar' },
    back ? h('button', { class: 'btn small', text: '‹', onclick: () => go(back) }) : null,
    h('h2', { text: title }), ...actions)
}

const emptyText = key => h('div', { class: 'muted', text: t(key) })

/* ------------------------------------------------------------ views */
const views = {
  home(ui) {
    const badge = { messages: S.init.unreadMessages, mail: S.init.unreadMail }
    ui.body.append(h('div', { class: 'apps' }, APPS.filter(a => (a.id !== 'services' || S.services) && (a.id !== 'taxi' || S.taxi) && (!['camera', 'gallery'].includes(a.id) || S.media)).map(a =>
      h('div', { class: 'app', onclick: () => (a.id === 'taxi' ? post('taxi') : a.id === 'camera' ? post('camera') : go(a.id)) },
        h('div', { class: 'icon', style: `background:${a.color}`, text: a.icon }),
        h('span', { text: t('app_' + a.id) }),
        badge[a.id] > 0 ? h('div', { class: 'badge', text: String(badge[a.id]) }) : null))))
    ui.body.append(h('div', { class: 'muted', text: `${t('my_number')}: ${fmtNum(S.init.number)}` }))
  },

  async phone(ui) {
    let number = S.params.number || ''
    const display = h('div', { class: 'dial', text: fmtNum(number) })
    const set = value => { number = value.slice(0, 15); display.textContent = fmtNum(number) }
    const keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9']
    const pad = h('div', { class: 'pad' },
      keys.map(k => h('button', { class: 'btn', text: k, onclick: () => set(number + k) })),
      h('button', { class: 'btn', text: '⌫', onclick: () => set(number.slice(0, -1)) }),
      h('button', { class: 'btn', text: '0', onclick: () => set(number + '0') }),
      h('button', { class: 'btn green', text: '📞', title: t('app_phone'), 'aria-label': t('app_phone'), onclick: () => startCall(number) }))
    const recents = h('div')
    ui.body.append(topbar(t('app_phone'), 'home'), display, pad, h('h2', { text: t('recents') }), recents)
    const r = await rpc('history')
    if (S.view !== 'phone') return
    if (!r.ok || !r.list.length) return recents.append(emptyText('no_recents'))
    const symbol = { out: '↗', in: '↙', missed: '✖' }
    for (const c of r.list) {
      recents.append(h('div', { class: 'row', onclick: () => set(c.number) },
        h('div', { text: symbol[c.kind] || '•', style: c.kind === 'missed' ? 'color:#f87171' : '' }),
        h('div', { class: 'grow' }, h('div', { class: 'title', text: nameFor(c.number) }), h('div', { class: 'sub', text: fmtTime(c.created) }))))
    }
  },

  contacts(ui) {
    const list = h('div')
    const form = h('div', { class: 'stack', hidden: !S.params.number })
    const name = h('input', { placeholder: t('name'), maxLength: 24 })
    const number = h('input', { placeholder: t('number'), maxLength: 15, value: S.params.number || '' })
    form.append(name, number, h('button', { class: 'btn primary', text: t('save'), onclick: async () => {
      const r = await rpc('contactAdd', name.value, number.value)
      if (!r.ok) return toast(r.err)
      S.init.contacts = r.contacts
      go('contacts')
    } }))
    ui.body.append(topbar(t('app_contacts'), 'home', h('button', { class: 'btn small', text: '+', onclick: () => { form.hidden = !form.hidden } })), form, h('div', { style: 'height:8px' }), list)
    if (!S.init.contacts.length) return list.append(emptyText('no_contacts'))
    for (const c of S.init.contacts) {
      list.append(h('div', { class: 'row' },
        h('div', { class: 'grow' }, h('div', { class: 'title', text: c.name }), h('div', { class: 'sub', text: fmtNum(c.number) })),
        h('button', { class: 'btn small', text: '📞', onclick: () => startCall(c.number) }),
        h('button', { class: 'btn small', text: '💬', onclick: () => go('thread', { number: c.number }) }),
        h('button', { class: 'btn small', text: '🗑', onclick: async () => {
          const r = await rpc('contactDelete', c.id)
          if (!r.ok) return toast(r.err)
          S.init.contacts = r.contacts
          go('contacts')
        } })))
    }
  },

  async messages(ui) {
    const list = h('div')
    const form = h('div', { class: 'stack', hidden: true })
    const number = h('input', { placeholder: t('number'), maxLength: 15 })
    form.append(number, h('button', { class: 'btn primary', text: t('message'), onclick: () => {
      const n = number.value.replace(/\D/g, '')
      if (n.length >= 3) go('thread', { number: n })
    } }))
    ui.body.append(topbar(t('app_messages'), 'home', h('button', { class: 'btn small', text: '✎', onclick: () => { form.hidden = !form.hidden } })), form, h('div', { style: 'height:8px' }), list)
    const r = await rpc('conversations')
    if (S.view !== 'messages') return
    if (!r.ok || !r.list.length) return list.append(emptyText('no_messages'))
    S.init.unreadMessages = r.list.reduce((sum, c) => sum + Number(c.unread), 0)
    S.unreadBy = Object.fromEntries(r.list.map(c => [c.other, Number(c.unread)]))
    for (const c of r.list) {
      list.append(h('div', { class: 'row' + (c.unread > 0 ? ' unread' : ''), onclick: () => go('thread', { number: c.other }) },
        h('div', { class: 'grow' }, h('div', { class: 'title', text: nameFor(c.other) }), h('div', { class: 'sub', text: c.body })),
        h('div', { class: 'sub', text: fmtTime(c.sent) })))
    }
  },

  async thread(ui) {
    const other = S.params.number
    const thread = h('div', { class: 'thread' })
    ui.body.append(topbar(nameFor(other), 'messages', h('button', { class: 'btn small', text: '📞', onclick: () => startCall(other) })), thread)
    S.ui.thread = thread
    const input = h('input', { placeholder: t('type_message'), maxLength: 300 })
    const send = async () => {
      const text = input.value.trim()
      if (!text) return
      const r = await rpc('send', other, text)
      if (!r.ok) return toast(r.err)
      input.value = ''
      addBubble(thread, text, true)
    }
    input.addEventListener('keydown', e => { if (e.key === 'Enter') send() })
    ui.footer.append(h('div', { class: 'compose' }, input, h('button', { class: 'btn primary', text: t('send'), onclick: send })))
    const r = await rpc('thread', other)
    if (S.view !== 'thread' || S.params.number !== other) return
    S.init.unreadMessages = Math.max(0, S.init.unreadMessages - (S.unreadBy[other] || 0))
    S.unreadBy[other] = 0
    for (const m of r.list || []) addBubble(thread, m.body, !!m.mine)
  },

  async mail(ui) {
    const list = h('div')
    ui.body.append(topbar(t('app_mail'), 'home'), list)
    const r = await rpc('mails')
    if (S.view !== 'mail') return
    if (!r.ok || !r.list.length) { S.init.unreadMail = 0; return list.append(emptyText('no_mail')) }
    S.init.unreadMail = r.list.filter(m => !m.is_read).length
    for (const m of r.list) {
      list.append(h('div', { class: 'row' + (m.is_read ? '' : ' unread'), onclick: () => go('mailview', { id: m.id, read: !!m.is_read }) },
        h('div', { class: 'grow' }, h('div', { class: 'title', text: m.subject }), h('div', { class: 'sub', text: m.sender })),
        h('div', { class: 'sub', text: fmtTime(m.sent) })))
    }
  },

  async mailview(ui) {
    const box = h('div', { class: 'stack' })
    ui.body.append(topbar(t('app_mail'), 'mail'), box)
    const r = await rpc('mailRead', S.params.id)
    if (S.view !== 'mailview') return
    if (!r.ok) return box.append(emptyText(r.err || 'err_generic'))
    if (!S.params.read) S.init.unreadMail = Math.max(0, S.init.unreadMail - 1)
    box.append(h('h2', { text: r.mail.subject }),
      h('div', { class: 'sub', text: `${t('mail_from')}: ${r.mail.sender} · ${fmtTime(r.mail.sent)}` }),
      h('div', { class: 'mailbody', text: r.mail.body }),
      h('button', { class: 'btn red', text: t('delete'), onclick: async () => { await rpc('mailDelete', r.mail.id); go('mail') } }))
  },

  bank(ui) {
    const cash = h('b', { text: money(S.money.cash) }), bank = h('b', { text: money(S.money.bank) })
    S.ui.cash = cash
    S.ui.bank = bank
    const number = h('input', { placeholder: t('transfer_to'), maxLength: 15 })
    const amount = h('input', { placeholder: t('amount'), maxLength: 9 })
    const history = h('div')
    const loadHistory = async () => {
      const r = await rpc('transactions')
      if (S.view !== 'bank') return
      history.replaceChildren()
      if (!r.ok || !r.list.length) return history.append(emptyText('no_transactions'))
      for (const x of r.list) {
        const out = x.kind === 'out'
        history.append(h('div', { class: 'row' },
          h('div', { class: 'grow' }, h('div', { class: 'title', text: t(out ? 'tx_out' : 'tx_in', nameFor(x.number)) }), h('div', { class: 'sub', text: fmtTime(x.created) })),
          h('b', { text: (out ? '-' : '+') + money(x.amount), style: `color:${out ? '#f87171' : '#4ade80'}` })))
      }
    }
    ui.body.append(topbar(t('app_bank'), 'home'),
      h('div', { class: 'money' }, h('div', { class: 'box' }, t('cash'), cash), h('div', { class: 'box' }, t('bank_balance'), bank)),
      h('h2', { text: t('transfer'), style: 'margin-top:18px' }),
      h('div', { class: 'stack' }, number, amount, h('button', { class: 'btn primary', text: t('transfer'), onclick: async () => {
        const r = await rpc('transfer', number.value, amount.value)
        if (!r.ok) return toast(r.err)
        number.value = amount.value = ''
        toast('transfer_sent')
        loadHistory()
      } })),
      h('h2', { text: t('transactions'), style: 'margin-top:18px' }), history)
    loadHistory()
  },

  async chirp(ui) {
    const feed = h('div')
    S.ui.feed = feed
    const text = h('textarea', { placeholder: t('whats_happening'), maxLength: 200 })
    ui.body.append(topbar(t('app_chirp'), 'home'), h('div', { class: 'stack' }, text, h('button', { class: 'btn primary', text: t('post'), onclick: async () => {
      const r = await rpc('chirpPost', text.value)
      if (!r.ok) return toast(r.err)
      text.value = ''
    } })), h('div', { style: 'height:10px' }), feed)
    const r = await rpc('chirps')
    if (S.view !== 'chirp') return
    if (!r.ok || !r.list.length) return feed.append(emptyText('no_chirps'))
    for (const c of r.list) feed.append(chirpRow(c))
  },

  async services(ui) {
    const list = h('div')
    const text = h('input', { placeholder: t('alert_text'), maxLength: 140 })
    ui.body.append(topbar(t('app_services'), 'home'), text, h('div', { style: 'height:10px' }), list)
    const r = await rpc('services')
    if (S.view !== 'services') return
    for (const s of (r.ok ? r.list : [])) {
      list.append(h('div', { class: 'row' },
        h('div', { class: 'grow' }, h('div', { class: 'title', text: s.label }), h('div', { class: 'sub', text: `${t('on_duty')}: ${s.count}` })),
        h('button', { class: 'btn small red', text: t('send_alert'), onclick: async () => {
          const res = await rpc('alert', s.job, text.value)
          if (!res.ok) return toast(res.err)
          text.value = ''
          toast('alert_sent')
        } })))
    }
  },

  async gallery(ui) {
    const grid = h('div', { class: 'grid3' })
    const count = h('div', { class: 'muted' })
    ui.body.append(topbar(t('app_gallery'), 'home', h('button', { class: 'btn small', text: '📷', title: t('app_camera'), 'aria-label': t('app_camera'), onclick: () => post('camera') })), grid, count)
    const r = await rpc('gallery')
    if (S.view !== 'gallery') return
    if (!r.ok) return toast(r.err)
    S.gallery = r.list
    if (!r.list.length) return count.replaceChildren(t('no_media'))
    for (const item of r.list) grid.append(thumb(item))
    count.textContent = `${r.list.length} / ${r.limit}`
    function thumb(item) {
      const cell = h('button', { class: 'cell', 'aria-label': t(item.kind === 'video' ? 'media_video' : 'media_photo') + ' ' + fmtTime(item.created), onclick: () => view(item) })
      if (item.kind === 'video') {
        cell.append(h('div', { class: 'thumb ph', text: '▶' }), h('span', { class: 'tag', text: '▶ ' + t('media_video') }))
      } else {
        const img = h('img', { class: 'thumb', alt: t('media_photo') })
        cell.append(img)
        gridQueue = gridQueue.then(async () => { if (S.view === 'gallery') img.src = await loadMedia(item) }).catch(() => {})
      }
      return cell
    }
    function view(item) {
      const screen = root.querySelector('.screen')
      let confirm = false
      const holder = h('div', { class: 'sub', text: t('media_loading') })
      const del = h('button', { class: 'btn red', text: '🗑 ' + t('delete'), onclick: async () => {
        if (!confirm) { confirm = true; del.textContent = '⚠ ' + t('media_confirm'); return }
        const d = await rpc('mediaDelete', item.id)
        if (!d.ok) return toast(d.err)
        forgetMedia(item.id)
        overlay.remove()
        go('gallery')
      } })
      const overlay = h('div', { class: 'viewer' }, holder,
        h('div', { class: 'sub', text: fmtTime(item.created) }),
        h('div', { class: 'actions' }, del, h('button', { class: 'btn', text: '✕ ' + t('media_close'), onclick: () => overlay.remove() })))
      screen.append(overlay)
      gridQueue = gridQueue.then(async () => {
        try {
          const url = await loadMedia(item, pct => { holder.textContent = `${t('media_loading')} ${pct}%` })
          if (!overlay.isConnected) return
          holder.replaceWith(item.kind === 'video' ? h('video', { src: url, controls: true, autoplay: true, loop: true }) : h('img', { src: url, alt: t('media_photo') }))
        } catch { holder.textContent = t('err_media_failed') }
      })
    }
  },

  settings(ui) {
    const s = S.init.settings
    const handle = h('input', { value: S.init.handle, maxLength: 20 })
    const save = async patch => {
      const next = { ...s, ...patch, handle: handle.value }
      const r = await rpc('saveSettings', next)
      if (!r.ok) return toast(r.err)
      Object.assign(s, { background: next.background, dnd: next.dnd, airplane: next.airplane, theme: next.theme })
      S.init.handle = r.handle
      if (patch.airplane) S.call = null
      draw()
      toast('saved')
    }
    const toggle = (key, label) => h('div', { class: 'row toggle' + (s[key] ? ' on' : ''), onclick: () => save({ [key]: !s[key] }) },
      h('div', { text: label }), h('div', { class: 'pill' }))
    ui.body.append(topbar(t('app_settings'), 'home'),
      h('div', { class: 'stack' },
        h('div', { text: t('handle') }), handle,
        h('button', { class: 'btn primary', text: t('save'), onclick: () => save({}) }),
        h('div', { text: t('background'), style: 'margin-top:8px' }),
        h('div', { class: 'swatches' }, S.backgrounds.map((bg, i) =>
          h('div', { class: 'swatch' + (s.background === i + 1 ? ' on' : ''), style: `background:${bg}`, onclick: () => save({ background: i + 1 }) }))),
        toggle('dnd', t('do_not_disturb')), toggle('airplane', t('airplane_mode')),
        h('div', { class: 'row toggle' + (s.theme === 'light' ? ' on' : ''), onclick: () => save({ theme: s.theme === 'light' ? 'dark' : 'light' }) },
          h('div', { text: t('light_mode') }), h('div', { class: 'pill' }))))
  },
}

function addBubble(thread, text, mine) {
  thread.append(h('div', { class: 'bubble' + (mine ? ' mine' : ''), text }))
  const body = thread.closest('.body')
  if (body) body.scrollTop = body.scrollHeight
}

function chirpRow(c) {
  return h('div', { class: 'row chirp', 'data-id': c.id },
    h('div', { class: 'grow' }, h('div', { class: 'handle', text: '@' + c.handle }), h('div', { text: c.body, style: 'white-space:normal;word-break:break-word' }),
      h('div', { class: 'sub', text: fmtTime(c.created) })),
    c.mine ? h('button', { class: 'btn small', text: '🗑', onclick: async e => {
      const row = e.target.closest('.row')
      const r = await rpc('chirpDelete', c.id)
      if (r.ok) row.remove()
    } }) : null)
}

/* ------------------------------------------------------------ calls */
async function startCall(number) {
  const n = String(number).replace(/\D/g, '')
  if (n.length < 3) return toast('err_invalid')
  const r = await rpc('call', n)
  if (!r.ok) return toast(r.err)
  S.call = { state: 'outgoing', number: r.number, name: r.name }
  drawCall()
}

function drawCall() {
  clearInterval(callTimer)
  const screen = root.querySelector('.screen')
  if (!screen) return
  screen.querySelector('.callview')?.remove()
  const c = S.call
  if (!c) return
  const status = h('div', { class: 'sub' })
  const label = () => {
    if (c.state === 'incoming') return t('incoming_call')
    if (c.state === 'outgoing') return t('calling')
    const secs = Math.floor((Date.now() - c.started) / 1000)
    return `${t('in_call')} ${String(Math.floor(secs / 60)).padStart(2, '0')}:${String(secs % 60).padStart(2, '0')}`
  }
  if (c.state === 'active' && !c.started) c.started = Date.now()
  status.textContent = label()
  if (c.state === 'active') callTimer = setInterval(() => { status.textContent = label() }, 1000)
  const hang = h('button', { class: 'btn red', text: '✕ ' + t(c.state === 'incoming' ? 'decline' : 'hang_up'), onclick: () => rpc('hangup') })
  const actions = h('div', { class: 'actions' }, c.state === 'incoming' ? h('button', { class: 'btn green', text: '✓ ' + t('answer'), onclick: () => rpc('answer') }) : null, hang)
  screen.append(h('div', { class: 'callview' }, h('div', { style: 'font-size:48px', text: '📞' }),
    h('div', { class: 'big', text: c.name || fmtNum(c.number) }), c.name ? h('div', { class: 'sub', text: fmtNum(c.number) }) : null, status, actions))
}

/* ------------------------------------------------------------ frame */
function draw() {
  const bg = S.backgrounds[(S.init.settings.background || 1) - 1] || ''
  const clock = h('span', { text: S.clock })
  const ui = { body: h('div', { class: 'body' }), footer: h('div'), clock, thread: null, feed: null, cash: null, bank: null }
  S.ui = ui
  const view = views[S.view] || views.home
  root.replaceChildren(h('div', { class: 'screen', style: `background:${bg}` },
    h('div', { class: 'status' }, clock, h('span', { text: S.init.settings.airplane ? '✈' : fmtNum(S.init.number) })),
    ui.body, ui.footer,
    h('div', { class: 'home-bar', onclick: () => go('home') }, h('div'))))
  view(ui)
  drawCall()
}

/* ------------------------------------------------------------ events from the game */
window.addEventListener('message', ({ data }) => {
  switch (data.action) {
    case 'open':
      Object.assign(S, { labels: data.labels, backgrounds: data.backgrounds, init: data.init, money: data.money || {}, call: data.call || null, services: data.services, taxi: data.taxi === true, media: data.media || false, clock: data.clock, view: 'home', params: {}, unlocked: false })
      root.hidden = false
      draw()
      break
    case 'hide':
      forgetMedia()
      root.hidden = true
      clearInterval(callTimer)
      break
    case 'clock':
      S.clock = data.clock
      if (S.ui && S.ui.clock) S.ui.clock.textContent = data.clock
      break
    case 'money':
      S.money = data.money || {}
      if (S.ui && S.ui.cash) { S.ui.cash.textContent = money(S.money.cash); S.ui.bank.textContent = money(S.money.bank) }
      break
    case 'call':
      S.call = data.call || null
      drawCall()
      break
    case 'message':
      if (S.view === 'thread' && S.params.number === data.message.from) { addBubble(S.ui.thread, data.message.body, false); rpc('thread', data.message.from) }
      else {
        S.init.unreadMessages++
        S.unreadBy[data.message.from] = (S.unreadBy[data.message.from] || 0) + 1
        if (S.view === 'messages' || S.view === 'home') draw()
      }
      break
    case 'mail':
      S.init.unreadMail++
      if (S.view === 'home' || S.view === 'mail') draw()
      break
    case 'media':
      if (S.view === 'gallery') go('gallery')
      break
    case 'chirp':
      if (S.view === 'chirp' && S.ui.feed) {
        S.ui.feed.querySelector('.muted')?.remove()
        S.ui.feed.prepend(chirpRow(data.chirp))
      }
      break
  }
})

window.addEventListener('keydown', e => { if (e.key === 'Escape' && !root.hidden) post('close') })
