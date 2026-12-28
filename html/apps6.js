/* Find Friends: a map with the friends who agreed to it, requests and the sharing switches. Loaded after apps5.js. */
APPS.splice(APPS.findIndex(a => a.id === 'settings'), 0, { id: 'findfriends', color: '#0f766e' })

// html/map.webp and where the middle of the world (0, 0) is on it, in pixels. Both axes use the same scale.
const MAP = { w: 2880, h: 3980, x0: 1317.75, y0: 2702.5, scale: 0.33 }
const FF = { cx: null, cy: null, zoom: 0.12, picked: null, data: null, timer: null }
const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v))
// Cayo Perico and the open sea are outside the picture: those pins stand at its edge.
const toMap = p => ({ x: clamp(MAP.x0 + p.x * MAP.scale, 14, MAP.w - 14), y: clamp(MAP.y0 - p.y * MAP.scale, 14, MAP.h - 14) })

const ffAge = secs => (secs < 60 ? t('ff_now') : secs < 3600 ? t('ff_min', Math.floor(secs / 60)) : t('ff_hours', Math.floor(secs / 3600)))
const ffDistance = m => (m < 1000 ? `${Math.round(m / 10) * 10} m` : `${(m / 1000).toFixed(1)} km`)

function ffInfo(f, me) {
  if (f.x == null) return t('ff_none')
  const parts = []
  if (f.place) parts.push(f.place)
  if (me) parts.push(ffDistance(Math.hypot(f.x - me.x, f.y - me.y)))
  if (!f.signal) parts.push(t('ff_last', ffAge(f.age)))
  return parts.join(' · ')
}

/* ------------------------------------------------------------ the map */
function ffMap() {
  const img = h('img', { src: 'map.webp', alt: '', draggable: false })
  const pins = h('div')
  const box = h('div', { class: 'ffmap' }, img, pins)
  let spots = []

  const place = () => {
    const w = box.clientWidth, ht = box.clientHeight
    if (!w) return
    FF.zoom = clamp(FF.zoom, Math.max(w / MAP.w, ht / MAP.h), 1.6)
    FF.cx = clamp(FF.cx, w / 2 / FF.zoom, MAP.w - w / 2 / FF.zoom)
    FF.cy = clamp(FF.cy, ht / 2 / FF.zoom, MAP.h - ht / 2 / FF.zoom)
    const left = w / 2 - FF.cx * FF.zoom, top = ht / 2 - FF.cy * FF.zoom
    img.style.transform = `translate(${left}px,${top}px) scale(${FF.zoom})`
    for (const s of spots) s.el.style.transform = `translate(${left + s.x * FF.zoom}px,${top + s.y * FF.zoom}px)`
  }
  // Keeps the point under the mouse where it is.
  const zoomBy = (factor, mx = box.clientWidth / 2, my = box.clientHeight / 2) => {
    const dx = mx - box.clientWidth / 2, dy = my - box.clientHeight / 2
    const old = FF.zoom
    FF.zoom = clamp(old * factor, Math.max(box.clientWidth / MAP.w, box.clientHeight / MAP.h), 1.6)
    FF.cx += dx / old - dx / FF.zoom
    FF.cy += dy / old - dy / FF.zoom
    place()
  }

  box.addEventListener('wheel', e => {
    e.preventDefault()
    const r = box.getBoundingClientRect()
    zoomBy(e.deltaY < 0 ? 1.25 : 0.8, e.clientX - r.left, e.clientY - r.top)
  }, { passive: false })
  let drag = null
  box.addEventListener('pointerdown', e => {
    if (e.target.closest('button')) return
    drag = { x: e.clientX, y: e.clientY }
    box.setPointerCapture(e.pointerId)
  })
  box.addEventListener('pointermove', e => {
    if (!drag) return
    FF.cx -= (e.clientX - drag.x) / FF.zoom
    FF.cy -= (e.clientY - drag.y) / FF.zoom
    drag = { x: e.clientX, y: e.clientY }
    place()
  })
  for (const name of ['pointerup', 'pointercancel']) box.addEventListener(name, () => { drag = null })

  const button = (props, label, onclick) => h('button', { class: 'btn small', title: t(label), 'aria-label': t(label), onclick, ...props })
  const api = {
    box,
    centre(p, zoom) {
      const m = toMap(p)
      FF.cx = m.x
      FF.cy = m.y
      if (zoom) FF.zoom = Math.max(FF.zoom, zoom)
      place()
    },
    // Everybody in view, not closer than a few streets.
    fit(points) {
      const list = points.map(toMap)
      if (!list.length) list.push({ x: 0, y: 0 }, { x: MAP.w, y: MAP.h })
      const xs = list.map(p => p.x), ys = list.map(p => p.y)
      const x1 = Math.min(...xs), x2 = Math.max(...xs), y1 = Math.min(...ys), y2 = Math.max(...ys)
      FF.cx = (x1 + x2) / 2
      FF.cy = (y1 + y2) / 2
      FF.zoom = Math.min(0.8, (box.clientWidth - 120) / Math.max(1, x2 - x1), (box.clientHeight - 90) / Math.max(1, y2 - y1))
      place()
    },
    show(friends, me, pick) {
      spots = []
      if (me) spots.push({ ...toMap(me), el: h('div', { class: 'ffpin me' }, h('div', { class: 'dot' }), h('span', { text: t('ff_you') })) })
      for (const f of friends) {
        const name = nameFor(f.number)
        const el = h('div', { class: 'ffpin' + (f.signal ? '' : ' old') + (FF.picked === f.number ? ' on' : '') },
          h('button', { class: 'face', text: ([...name][0] || '?').toUpperCase(), title: name, 'aria-label': name, onclick: () => pick(f.number) }),
          h('span', { text: name }))
        spots.push({ ...toMap(f), el })
      }
      pins.replaceChildren(...spots.map(s => s.el))
      place()
    },
  }
  box.append(h('div', { class: 'ffzoom' },
    button({ text: '+' }, 'ff_zoom_in', () => zoomBy(1.5)),
    button({ text: '−' }, 'ff_zoom_out', () => zoomBy(1 / 1.5)),
    button({ icon: 'target', iconSize: 14 }, 'ff_everyone', () => api.fit(ffPoints()))))
  return api
}

const ffPoints = () => (FF.data ? [...FF.data.list.filter(f => f.x != null), ...(FF.data.me ? [FF.data.me] : [])] : [])

/* ------------------------------------------------------------ the app */
function ffToggle(label, on, set) {
  return h('button', { class: 'row toggle' + (on ? ' on' : ''), role: 'switch', 'aria-checked': on ? 'true' : 'false', onclick: set }, h('span', { text: label }), h('span', { class: 'pill' }))
}

views.findfriends = async ui => {
  clearInterval(FF.timer)
  FF.data = null
  const map = ffMap()
  const list = h('div')
  const here = () => S.ui === ui && !root.hidden
  let drawn = ''

  const act = async (name, ...args) => {
    const r = await rpc(name, ...args)
    if (!here()) return r
    if (!r.ok) toast(r.err)
    await load()
    return r
  }
  const pick = number => {
    FF.picked = FF.picked === number ? null : number
    const f = FF.data.list.find(x => x.number === FF.picked)
    if (f && f.x != null) map.centre(f, 0.35)
    render()
  }

  const friendRow = f => {
    const open = FF.picked === f.number
    const name = nameFor(f.number)
    const row = h('div', { class: 'ffrow' + (open ? ' on' : '') },
      h('button', { class: 'row', 'aria-expanded': open ? 'true' : 'false', onclick: () => pick(f.number) },
        h('span', { class: 'face' + (f.x == null || !f.signal ? ' none' : ''), text: ([...name][0] || '?').toUpperCase() }),
        h('span', { class: 'grow' }, h('div', { class: 'title', text: name }), h('div', { class: 'sub', 'data-info': f.number, text: ffInfo(f, FF.data.me) }))))
    if (!open) return row
    let sure = false
    const remove = h('button', { class: 'btn red', text: t('ff_remove'), onclick: () => {
      if (!sure) { sure = true; remove.textContent = t('ff_confirm'); return }
      FF.picked = null
      act('friendRemove', f.number)
    } })
    row.append(h('div', { class: 'actions2' },
      h('button', { class: 'btn', icon: 'pin', title: t('ff_route'), 'aria-label': t('ff_route'), disabled: f.x == null, onclick: () => {
        const now = FF.data.list.find(x => x.number === f.number)
        if (!now || now.x == null) return
        post('friendWaypoint', { x: now.x, y: now.y })
        toast('waypoint_ok')
      } }),
      h('button', { class: 'btn', icon: 'phone', title: t('app_phone'), 'aria-label': t('app_phone'), onclick: () => startCall(f.number) }),
      h('button', { class: 'btn', icon: 'messages', title: t('app_messages'), 'aria-label': t('app_messages'), onclick: () => go('thread', { number: f.number }) })),
    ffToggle(t('ff_share_one'), f.sharing, () => act('friendShare', f.number, !f.sharing)), remove)
    return row
  }

  const render = () => {
    const d = FF.data
    const byName = (a, b) => nameFor(a.number).localeCompare(nameFor(b.number))
    const asks = d.list.filter(f => f.state === 'asks').sort(byName)
    const friends = d.list.filter(f => f.state === 'friend').sort((a, b) => (a.x == null) - (b.x == null) || byName(a, b))
    const asked = d.list.filter(f => f.state === 'asked').sort(byName)
    map.show(friends.filter(f => f.x != null), d.me, pick)

    // Only texts change most of the time. Then the rows stay, so a click is never lost to a redraw.
    const shape = JSON.stringify([d.hidden, d.map, FF.picked, [...asks, ...friends, ...asked].map(f => [f.number, f.state, f.sharing, f.x == null, !!f.signal])])
    if (shape === drawn) {
      for (const f of friends) {
        const el = list.querySelector(`[data-info="${f.number}"]`)
        if (el) el.textContent = ffInfo(f, d.me)
      }
      return
    }
    drawn = shape
    const airplane = S.init.settings.airplane
    list.replaceChildren()
    if (d.hidden || airplane) list.append(h('div', { class: 'ffnote', text: t(airplane ? 'err_airplane' : 'ff_hidden_note') }))
    for (const f of asks) {
      list.append(h('div', { class: 'ffrow on' },
        h('div', { class: 'title', text: nameFor(f.number) }), h('div', { class: 'sub', text: t('ff_asks') }),
        h('div', { class: 'actions2' },
          h('button', { class: 'btn green', text: '✓ ' + t('ff_accept'), onclick: () => act('friendAnswer', f.number, true) }),
          h('button', { class: 'btn red', text: '✕ ' + t('decline'), onclick: () => act('friendAnswer', f.number, false) }))))
    }
    for (const f of friends) list.append(friendRow(f))
    for (const f of asked) {
      list.append(h('div', { class: 'row' }, h('div', { class: 'grow' }, h('div', { class: 'title', text: nameFor(f.number) }), h('div', { class: 'sub', text: t('ff_asked') })),
        h('button', { class: 'btn small', text: '✕', title: t('ff_take_back'), 'aria-label': t('ff_take_back'), onclick: () => act('friendRemove', f.number) })))
    }
    if (!d.list.length) list.append(emptyText('ff_empty'))
    list.append(ffToggle(t('ff_share_all'), !d.hidden, () => act('friendSet', 'hide', !d.hidden)),
      ffToggle(t('ff_game_map'), d.map, () => act('friendSet', 'map', !d.map)))
  }

  const load = async () => {
    let r = null
    try {
      const res = await fetch(`https://${GetParentResourceName()}/friends`, { method: 'POST', body: '{}' })
      r = await res.json()
    } catch { /* shown below */ }
    if (!here()) return
    if (!r || !r.ok) {
      // The first answer is needed. After that the old one stays until the next try.
      if (!FF.data) list.replaceChildren(emptyText((r && r.err) || 'err_generic'))
      return
    }
    const first = !FF.data
    FF.data = r
    if (first) {
      const f = r.list.find(x => x.number === FF.picked && x.x != null)
      if (f) map.centre(f, 0.35)
      else map.fit(ffPoints())
    }
    render()
  }

  ui.body.append(topbar(t('app_findfriends'), 'home', h('button', { class: 'btn small', text: '+', title: t('ff_add'), 'aria-label': t('ff_add'), onclick: () => go('friendadd') })), map.box, list)
  map.fit([])
  ui.reload = load
  FF.timer = setInterval(() => { if (here()) load(); else clearInterval(FF.timer) }, 5000)
  await load()
}

views.friendadd = ui => {
  const number = h('input', { placeholder: t('number'), maxLength: 15 })
  const ask = async n => {
    const r = await rpc('friendAdd', n)
    if (S.ui !== ui) return
    if (!r.ok) return toast(r.err)
    go('findfriends')
    toast(r.accepted ? 'ff_accepted' : 'ff_sent')
  }
  number.addEventListener('keydown', e => { if (e.key === 'Enter') ask(number.value) })
  const known = new Set(((FF.data && FF.data.list) || []).map(f => f.number))
  const others = S.init.contacts.filter(c => !known.has(c.number) && c.number !== S.init.number)
  ui.body.append(topbar(t('ff_add'), 'findfriends'),
    h('div', { class: 'stack' }, h('div', { class: 'ffnote', text: t('ff_add_hint') }), number,
      h('button', { class: 'btn primary', text: t('ff_ask'), onclick: () => ask(number.value) })),
    h('h2', { text: t('app_contacts'), style: 'margin-top:18px' }))
  if (!others.length) return ui.body.append(emptyText('no_contacts'))
  for (const c of others) {
    ui.body.append(h('div', { class: 'row' }, h('div', { class: 'grow' }, h('div', { class: 'title', text: c.name }), h('div', { class: 'sub', text: fmtNum(c.number) })),
      h('button', { class: 'btn small', text: t('ff_ask'), 'aria-label': `${t('ff_ask')}: ${c.name}`, onclick: () => ask(c.number) })))
  }
}

window.addEventListener('message', ({ data }) => {
  if (data.action === 'hide') clearInterval(FF.timer)
  else if (data.action === 'open') FF.picked = null
  else if (data.action === 'friend' && S.view === 'findfriends' && S.ui.reload) S.ui.reload()
})
