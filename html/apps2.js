/* City apps: Bills, Weazel News, DarkChat and Maps. Loaded after apps.js. */
APPS.splice(APPS.findIndex(a => a.id === 'settings'), 0,
  { id: 'bills', icon: '🧾', color: '#0d9488' },
  { id: 'news', icon: '📰', color: '#b84800' },
  { id: 'darkchat', icon: '🕶', color: '#1f2937' },
  { id: 'maps', icon: '🗺', color: '#2563eb' })

const statusMark = { open: '○', paid: '✓', closed: '✕', void: '–' }

/* ------------------------------------------------------------ bills */
views.bills = async ui => {
  const list = h('div')
  ui.body.append(topbar(t('app_bills'), 'home'), list)
  const r = await rpc('bills')
  if (S.view !== 'bills') return
  if (!r.ok) return list.append(emptyText(r.err || 'err_generic'))
  if (r.canBill) list.append(h('button', { class: 'btn primary', text: '+ ' + t('bill_send'), onclick: () => go('billnew') }), h('div', { style: 'height:10px' }))
  const section = (key, rows, incoming) => {
    list.append(h('div', { class: 'sub', text: t(key) }))
    if (!rows.length) return list.append(emptyText('no_bills'))
    for (const b of rows) {
      const open = b.status === 'open'
      list.append(h('div', { class: 'row' }, h('div', { class: 'grow' },
        h('div', { class: 'title', text: `${money(b.amount)} · ${b.name}` }),
        h('div', { class: 'sub', text: `${statusMark[b.status] || ''} ${t('status_' + b.status)} · ${b.reason}` })),
        open && incoming ? h('button', { class: 'btn small primary', text: t('bill_pay'), onclick: async () => { const x = await rpc('billPay', b.id); if (!x.ok) toast(x.err); go('bills') } }) : null,
        open ? h('button', { class: 'btn small red', text: incoming ? t('bill_close') : t('delete'), onclick: async () => { await rpc('billClose', b.id); go('bills') } }) : null))
    }
  }
  section('bills_in', r.incoming, true)
  if (r.canBill) section('bills_out', r.outgoing, false)
}

views.billnew = ui => {
  const number = h('input', { placeholder: t('bill_number'), maxLength: 12 })
  const amount = h('input', { placeholder: t('bill_amount'), type: 'number', min: 1 })
  const reason = h('input', { placeholder: t('bill_reason'), maxLength: 80 })
  ui.body.append(topbar(t('bill_send'), 'bills'), h('div', { class: 'stack' }, number, amount, reason,
    h('button', { class: 'btn primary', text: t('bill_send'), onclick: async () => {
      const r = await rpc('billSend', number.value, amount.value, reason.value)
      if (!r.ok) return toast(r.err)
      go('bills')
    } })))
}

/* ------------------------------------------------------------ Weazel News */
views.news = async ui => {
  const list = h('div')
  ui.body.append(topbar(t('app_news'), 'home'), list)
  const r = await rpc('news')
  if (S.view !== 'news') return
  if (!r.ok) return list.append(emptyText(r.err || 'err_generic'))
  if (r.canPost) list.append(h('button', { class: 'btn primary', text: '+ ' + t('news_publish'), onclick: () => go('newsnew') }), h('div', { style: 'height:10px' }))
  if (!r.list.length) return list.append(emptyText('no_news'))
  for (const n of r.list) {
    const body = h('div', { class: 'sub', style: 'display:none;white-space:pre-wrap', text: n.body })
    list.append(h('div', { class: 'row', style: 'flex-direction:column;align-items:stretch', onclick: () => { body.style.display = body.style.display === 'none' ? 'block' : 'none' } },
      h('div', { class: 'title', text: n.title }),
      h('div', { class: 'sub', text: `${n.author} · ${fmtTime(n.created)}` }), body,
      r.canPost ? h('button', { class: 'btn small red', text: t('delete'), onclick: async e => { e.stopPropagation(); await rpc('newsDelete', n.id); go('news') } }) : null))
  }
}

views.newsnew = ui => {
  const title = h('input', { placeholder: t('news_title'), maxLength: 80 })
  const body = h('textarea', { placeholder: t('news_text'), maxLength: 1500, style: 'height:220px' })
  ui.body.append(topbar(t('app_news'), 'news'), h('div', { class: 'stack' }, title, body,
    h('button', { class: 'btn primary', text: t('news_publish'), onclick: async () => {
      const r = await rpc('newsPost', title.value, body.value)
      if (!r.ok) return toast(r.err)
      go('news')
    } })))
}

/* ------------------------------------------------------------ DarkChat */
function darkLine(m) {
  return h('div', { class: 'row' }, h('div', { class: 'grow' }, h('div', { class: 'sub', text: `${m.alias} · ${fmtTime(m.time)}` }), h('div', { class: 'title', text: m.text })))
}

views.darkchat = ui => {
  const room = h('input', { placeholder: t('room_name'), maxLength: 20 })
  ui.body.append(topbar(t('app_darkchat'), 'home'), h('div', { class: 'stack' }, h('div', { class: 'sub', text: t('dark_hint') }), room,
    h('button', { class: 'btn primary', text: t('join'), onclick: () => room.value.trim() && go('darkroom', { room: room.value.trim() }) })))
}

views.darkroom = async ui => {
  const feed = h('div')
  const text = h('input', { placeholder: t('dark_message'), maxLength: 200 })
  const send = async () => {
    const v = text.value
    if (!v.trim()) return
    const r = await rpc('darkSend', S.dark.room, v)
    if (!r.ok) return toast(r.err)
    text.value = ''
  }
  text.addEventListener('keydown', e => { if (e.key === 'Enter') send() })
  ui.body.append(topbar('#' + S.params.room, 'darkchat'), feed, h('div', { class: 'stack' }, text, h('button', { class: 'btn primary', text: t('send'), onclick: send })))
  S.dark = { room: null, feed }
  const r = await rpc('darkJoin', S.params.room)
  if (S.view !== 'darkroom') return
  if (!r.ok) return toast(r.err)
  S.dark.room = r.room
  for (const m of r.list) feed.append(darkLine(m))
}

window.addEventListener('message', ({ data }) => {
  if (data.action !== 'dark' || S.view !== 'darkroom' || !S.dark || S.dark.room !== data.room) return
  S.dark.feed.append(darkLine(data.msg))
})

/* ------------------------------------------------------------ Maps */
views.maps = async ui => {
  const list = h('div')
  ui.body.append(topbar(t('app_maps'), 'home'), list)
  const places = await ask('places')
  if (S.view !== 'maps') return
  if (!Array.isArray(places) || !places.length) return list.append(emptyText('no_places'))
  places.forEach((p, i) => list.append(h('div', { class: 'row', onclick: () => {
    fetch(`https://${GetParentResourceName()}/waypoint`, { method: 'POST', body: JSON.stringify({ index: i + 1 }) })
    toast('waypoint_ok')
  } }, h('div', { class: 'grow' }, h('div', { class: 'title', text: '📍 ' + p.name })))))
}
