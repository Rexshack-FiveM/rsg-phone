/* Social apps: Feather (posts, likes, replies) and Groups (chats for several numbers). Loaded after apps2.js. */
APPS.splice(APPS.findIndex(a => a.id === 'settings'), 0,
  { id: 'feather', icon: '🪶', color: '#7c3aed' },
  { id: 'groups', icon: '👥', color: '#0891b2' })

/* ------------------------------------------------------------ Feather */
function featherRow(p, refresh, open) {
  const like = h('button', { class: 'btn small', text: `${p.liked ? '♥' : '♡'} ${p.likes}`, 'aria-pressed': p.liked ? 'true' : 'false', title: t('feather_like'), 'aria-label': t('feather_like'),
    onclick: async e => { e.stopPropagation(); await rpc('featherLike', p.id); refresh() } })
  return h('div', { class: 'row', style: 'flex-direction:column;align-items:stretch', onclick: open },
    h('div', { class: 'handle', text: '@' + p.handle }),
    h('div', { text: p.body, style: 'white-space:normal;word-break:break-word' }),
    h('div', { class: 'sub', text: `${fmtTime(p.created)}${open ? ' · 💬 ' + p.replies : ''}` }),
    h('div', { class: 'actions' }, like,
      p.mine ? h('button', { class: 'btn small red', text: '🗑', title: t('delete'), 'aria-label': t('delete'), onclick: async e => { e.stopPropagation(); await rpc('featherDelete', p.id); refresh(true) } }) : null))
}

views.feather = async ui => {
  const feed = h('div')
  const text = h('textarea', { placeholder: t('feather_hint'), maxLength: 200 })
  const load = async () => {
    const r = await rpc('feather')
    if (S.view !== 'feather') return
    feed.replaceChildren()
    if (!r.ok || !r.list.length) return feed.append(emptyText('feather_empty'))
    for (const p of r.list) feed.append(featherRow(p, load, () => go('featherpost', { id: p.id })))
  }
  ui.body.append(topbar(t('app_feather'), 'home'), h('div', { class: 'stack' }, text, h('button', { class: 'btn primary', text: t('post'), onclick: async () => {
    const r = await rpc('featherPost', text.value, 0)
    if (!r.ok) return toast(r.err)
    text.value = ''
    load()
  } })), h('div', { style: 'height:10px' }), feed)
  load()
}

views.featherpost = async ui => {
  const box = h('div')
  const text = h('input', { placeholder: t('feather_reply'), maxLength: 200 })
  const load = async back => {
    if (back) return go('feather')
    const r = await rpc('featherThread', S.params.id)
    if (S.view !== 'featherpost') return
    box.replaceChildren()
    if (!r.ok) return box.append(emptyText(r.err || 'err_generic'))
    box.append(featherRow(r.post, load, null), h('div', { class: 'sub', text: t('feather_replies') }))
    if (!r.list.length) box.append(emptyText('no_replies'))
    for (const p of r.list) box.append(featherRow(p, load, null))
  }
  ui.body.append(topbar(t('app_feather'), 'feather'), box, h('div', { class: 'stack' }, text, h('button', { class: 'btn primary', text: t('feather_reply'), onclick: async () => {
    const r = await rpc('featherPost', text.value, S.params.id)
    if (!r.ok) return toast(r.err)
    text.value = ''
    load()
  } })))
  load()
}

/* ------------------------------------------------------------ Groups */
views.groups = async ui => {
  const list = h('div')
  ui.body.append(topbar(t('app_groups'), 'home', h('button', { class: 'btn small', text: '+', title: t('group_new'), 'aria-label': t('group_new'), onclick: () => go('groupnew') })), list)
  const r = await rpc('groups')
  if (S.view !== 'groups') return
  if (!r.ok || !r.list.length) return list.append(emptyText('no_groups'))
  for (const g of r.list) {
    list.append(h('div', { class: 'row', onclick: () => go('group', { id: g.id }) }, h('div', { class: 'grow' },
      h('div', { class: 'title', text: `${g.name} · ${g.members} ${t('group_members')}` }), h('div', { class: 'sub', text: g.last || '' }))))
  }
}

views.groupnew = ui => {
  const name = h('input', { placeholder: t('group_name'), maxLength: 30 })
  const numbers = h('input', { placeholder: t('group_numbers') })
  ui.body.append(topbar(t('group_new'), 'groups'), h('div', { class: 'stack' }, name, numbers, h('button', { class: 'btn primary', text: t('group_create'), onclick: async () => {
    const r = await rpc('groupCreate', name.value, numbers.value)
    if (!r.ok) return toast(r.err)
    go('group', { id: r.id })
  } })))
}

function groupBubble(thread, m, me, names) {
  const mine = m.sender === me
  thread.append(h('div', { class: 'bubble' + (mine ? ' mine' : '') },
    mine ? null : h('div', { class: 'sub', text: names(m.sender) }), h('div', { text: m.body, style: 'white-space:normal;word-break:break-word' })))
  thread.scrollTop = thread.scrollHeight
}

views.group = async ui => {
  const thread = h('div', { class: 'thread' })
  const text = h('input', { placeholder: t('group_msg'), maxLength: 300 })
  const head = h('div', { class: 'sub' })
  const names = n => nameFor(n)
  const id = S.params.id
  S.group = { id, thread, me: null, names }
  const send = async () => {
    const v = text.value
    if (!v.trim()) return
    const r = await rpc('groupSend', id, v)
    if (!r.ok) return toast(r.err)
    text.value = ''
    groupBubble(thread, { sender: S.group.me, body: v }, S.group.me, names)
  }
  text.addEventListener('keydown', e => { if (e.key === 'Enter') send() })
  const add = h('input', { placeholder: t('group_add'), maxLength: 15 })
  const menu = h('div', { class: 'stack', hidden: true }, add,
    h('button', { class: 'btn', text: '+ ' + t('group_add'), onclick: async () => {
      const r = await rpc('groupAdd', id, add.value)
      if (!r.ok) return toast(r.err)
      add.value = ''
      go('group', { id })
    } }),
    h('button', { class: 'btn red', text: t('group_leave'), onclick: async () => { await rpc('groupLeave', id); go('groups') } }))
  ui.body.append(topbar('…', 'groups', h('button', { class: 'btn small', text: '⋯', title: t('group_members'), 'aria-label': t('group_members'), onclick: () => { menu.hidden = !menu.hidden } })), head, menu, thread)
  ui.footer.append(h('div', { class: 'compose' }, text, h('button', { class: 'btn primary', text: t('send'), onclick: send })))
  const r = await rpc('groupThread', id)
  if (S.view !== 'group') return
  if (!r.ok) return toast(r.err)
  S.group.me = r.me
  ui.body.querySelector('.topbar h2')?.replaceChildren(r.name)
  head.textContent = r.members.map(n => n === r.me ? t('group_you') : names(n)).join(', ')
  for (const m of r.list.slice().reverse()) groupBubble(thread, m, r.me, names)
}

window.addEventListener('message', ({ data }) => {
  if (data.action !== 'group' || S.view !== 'group' || !S.group || S.group.id !== data.msg.id) return
  groupBubble(S.group.thread, { sender: data.msg.from, body: data.msg.body }, S.group.me, S.group.names)
})
