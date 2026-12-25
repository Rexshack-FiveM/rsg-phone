/* Linked apps: Vehicles, Dealership, Reputation, Economy, Casino. Read-only views of other resources. Loaded after apps3.js. */
APPS.splice(APPS.findIndex(a => a.id === 'settings'), 0,
  { id: 'vehicles', color: '#334155', needs: 'vehicles' },
  { id: 'dealership', color: '#b45309', needs: 'dealership' },
  { id: 'reputation', color: '#6d28d9', needs: 'reputation' },
  { id: 'economy', color: '#047857', needs: 'economy' },
  { id: 'casino', color: '#9f1239', needs: 'casino' })

function span(secs) {
  if (secs == null) return ''
  if (secs <= 0) return t('veh_due')
  const d = Math.floor(secs / 86400), hrs = Math.floor((secs % 86400) / 3600)
  return d > 0 ? `${d}d ${hrs}h` : `${hrs}h ${Math.floor((secs % 3600) / 60)}m`
}

function meter(label, value) {
  return h('div', { class: 'sub', text: `${label}: ${value}%  ${'█'.repeat(Math.round(value / 10))}${'░'.repeat(10 - Math.round(value / 10))}` })
}

// Where a car is: outside, or the place that keeps it. rsg-dealership 1.12.0 sends where; older ones only out.
function carPlace(c) {
  if (c.out) return `${t('veh_out')} · ${t(c.locked ? 'veh_locked' : 'veh_unlocked')}`
  const w = c.where
  return w ? t('veh_at_' + w.kind, w.label || '') : t('veh_parked')
}

views.vehicles = async ui => {
  const list = h('div')
  ui.body.append(topbar(t('app_vehicles'), 'home'), list)
  const r = await rpc('vehicles')
  if (S.view !== 'vehicles') return
  if (!r.ok) return list.append(emptyText(r.err || 'err_generic'))
  if (!r.list.length) return list.append(emptyText('no_vehicles'))
  for (const c of r.list) {
    list.append(h('div', { class: 'row', style: 'flex-direction:column;align-items:stretch' },
      h('div', { class: 'title', text: `${c.label} · ${c.plate}` }),
      h('div', { class: 'title', style: 'font-weight:500;font-size:14px;margin:2px 0', icon: 'pin', iconSize: 14, text: carPlace(c) }),
      h('div', { class: 'sub', text: t('status_' + c.status) }),
      meter(t('veh_fuel'), c.fuel), meter(t('veh_health'), c.health),
      c.status === 'financed' ? h('div', { class: 'sub', text: `${t('veh_balance')}: ${money(c.balance)} · ${t('veh_next')}: ${span(c.nextIn)}${c.missed > 0 ? ' · ' + t('veh_missed') + ': ' + c.missed : ''}` }) : null,
      c.x != null ? h('button', { class: 'btn small', icon: 'pin', text: t('veh_locate'), onclick: () => fetch(`https://${GetParentResourceName()}/waypointXY`, { method: 'POST', body: JSON.stringify({ x: c.x, y: c.y }) }) }) : null))
  }
}

views.dealership = async ui => {
  const list = h('div')
  ui.body.append(topbar(t('app_dealership'), 'home'), list)
  const r = await rpc('dealership')
  if (S.view !== 'dealership') return
  if (!r.ok) return list.append(emptyText(r.err || 'err_generic'))
  for (const c of r.list) {
    list.append(h('div', { class: 'row' }, h('div', { class: 'grow' }, h('div', { class: 'title', text: c.label }),
      h('div', { class: 'sub', text: `${money(c.price)} · ${c.stock > 0 ? t('dealer_stock') + ': ' + c.stock : '✕ ' + t('dealer_sold')}` }))))
  }
}

views.reputation = async ui => {
  const box = h('div')
  ui.body.append(topbar(t('app_reputation'), 'home'), box)
  const r = await rpc('reputation')
  if (S.view !== 'reputation') return
  if (!r.ok) return box.append(emptyText(r.err || 'err_generic'))
  for (const x of r.tracks) {
    box.append(h('div', { class: 'row' }, h('div', { class: 'grow' }, h('div', { class: 'title', text: t('rep_' + x.id) }),
      h('div', { class: 'sub', text: `${t('rep_level')} ${x.level > 0 ? '+' + x.level : x.level} · ${x.points} ${t('rep_points')}` }))))
  }
  box.append(h('h2', { text: t('rep_perks') }))
  if (!r.perks.length) return box.append(emptyText('no_perks'))
  for (const name of r.perks) box.append(h('div', { class: 'row' }, h('div', { class: 'title', text: '✓ ' + t('perk_' + name) })))
}

views.economy = async ui => {
  const box = h('div')
  ui.body.append(topbar(t('app_economy'), 'home'), box)
  const r = await rpc('economy')
  if (S.view !== 'economy') return
  if (!r.ok) return box.append(emptyText(r.err || 'err_generic'))
  const line = (key, value) => box.append(h('div', { class: 'row' }, h('div', { class: 'grow title', text: t(key) }), h('div', { text: value })))
  line('eco_sales', `${r.sales}%`)
  line('eco_income', `${r.income}%`)
  line('eco_transfer', `${r.transfer}%`)
  line('eco_withdraw', `${r.withdraw}%`)
  line('eco_mult', `×${r.multiplier}`)
  line('eco_treasury', money(r.treasury))
}

views.casino = async ui => {
  const box = h('div')
  ui.body.append(topbar(t('app_casino'), 'home'), box)
  const r = await rpc('casino')
  if (S.view !== 'casino') return
  if (!r.ok) return box.append(emptyText(r.err || 'err_generic'))
  box.append(h('div', { class: 'row' }, h('div', { class: 'grow' }, h('div', { class: 'title', text: `${t('casino_chips')}: ${r.chips}` }),
    h('div', { class: 'sub', text: `${t('casino_value')}: ${money(r.value)} · ${money(r.worth)}` }))), h('h2', { text: t('casino_tables') }))
  for (const x of r.tables) {
    box.append(h('div', { class: 'row' }, h('div', { class: 'grow' }, h('div', { class: 'title', text: x.label }),
      h('div', { class: 'sub', text: `${t('game_' + x.game)} · ${t('casino_bet')} ${x.min}–${x.max} · ${x.seats} ${t('casino_seats')}` }))))
  }
}
