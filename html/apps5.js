/* Camera and Gallery. Photos are taken by rsg-screenshot (through the server) and kept in the database. Loaded after apps4.js. */
APPS.splice(APPS.findIndex(a => a.id === 'settings'), 0,
  { id: 'camera', color: '#334155', needs: 'camera' },
  { id: 'gallery', color: '#a21caf', needs: 'camera' })

const sleep = ms => new Promise(r => setTimeout(r, ms))
let shotTimer = null

function finishShot(res) {
  clearTimeout(shotTimer)
  root.style.visibility = ''
  const btn = document.getElementById('shutter')
  if (btn) btn.disabled = false
  if (S.view !== 'camera') return
  const note = document.getElementById('camnote')
  if (res && res.ok) {
    if (note) note.textContent = t('cam_saved')
    toast('cam_saved')
  } else {
    if (note) note.textContent = t((res && res.err) || 'err_photo_failed')
    toast((res && res.err) || 'err_photo_failed')
  }
}

window.addEventListener('message', ({ data }) => {
  if (data.action === 'photo') finishShot(data)
  else if (data.action === 'open' || data.action === 'hide') { looking = false; if (data.action === 'hide' && stopView) { stopView(); stopView = null } root.style.visibility = ''; clearTimeout(shotTimer) }
})

// Dragging with the right mouse button turns the lens, the mouse wheel zooms. Moves are gathered and sent about 30 times a second.
let looking = false, moveTimer = null
let move = { x: 0, y: 0, zoom: 0 }
function lensMove(x, y, zoom) {
  move.x += x
  move.y += y
  move.zoom += zoom
  moveTimer ??= setTimeout(() => {
    moveTimer = null
    post('camMove', move)
    move = { x: 0, y: 0, zoom: 0 }
  }, 33)
}
const inCamera = () => S.view === 'camera' && !root.hidden
window.addEventListener('mousedown', e => { if (e.button === 2 && inCamera()) looking = true })
window.addEventListener('mouseup', e => { if (e.button === 2) looking = false })
window.addEventListener('blur', () => { looking = false })
window.addEventListener('mousemove', e => {
  // Both by the width, so a drag turns equally fast in every direction.
  if (looking && inCamera()) lensMove(e.movementX / window.innerWidth, e.movementY / window.innerWidth, 0)
})
window.addEventListener('wheel', e => { if (inCamera()) lensMove(0, 0, Math.sign(e.deltaY)) }, { passive: true })
window.addEventListener('contextmenu', e => e.preventDefault())

let stopView = null, lensTimer = null
views.camera = ui => {
  if (stopView) stopView()
  // The box has the shape of the game screen, so it shows exactly what will be in the photo.
  const canvas = h('canvas', { width: 560, height: Math.max(120, Math.round(560 * window.innerHeight / window.innerWidth)) })
  const reason = h('div', { class: 'finder-note' })
  reason.hidden = true
  const finder = h('div', { class: 'finder' }, canvas, reason)
  const note = h('div', { class: 'muted', id: 'camnote', text: '' })
  const shutter = h('button', {
    id: 'shutter', class: 'shutter', title: t('cam_shutter'), 'aria-label': t('cam_shutter'),
    onclick: async () => {
      shutter.disabled = true
      note.textContent = t('cam_taking')
      // The phone hides for a moment so it never stands in front of the picture.
      root.style.visibility = 'hidden'
      await sleep(350)
      post('shoot')
      shotTimer = setTimeout(() => finishShot({ ok: false, err: 'err_photo_failed' }), 30000)
      // The picture is taken by now, or never will be: bring the phone back while the answer is on its way.
      setTimeout(() => { root.style.visibility = '' }, 2500)
    },
  })
  // The game answers which lens is on, so the button never shows the wrong one.
  const flip = h('button', {
    class: 'btn cam-flip', icon: 'flip', iconSize: 22, title: t('cam_flip'), 'aria-label': t('cam_flip'), 'aria-pressed': 'false',
    onclick: async () => {
      try {
        const res = await (await fetch(`https://${GetParentResourceName()}/camFlip`, { method: 'POST', body: '{}' })).json()
        const on = !!res && res.selfie === true
        flip.setAttribute('aria-pressed', String(on))
        flip.classList.toggle('on', on)
      } catch { /* the lens stays as it is */ }
    },
  })
  ui.body.append(topbar(t('app_camera'), 'home', h('button', { class: 'btn small', icon: 'gallery', text: t('app_gallery'), onclick: () => go('gallery') })),
    finder, h('div', { class: 'cam-row' }, h('span'), shutter, flip), note, h('div', { class: 'muted', text: t('cam_hint') }))
  let stop = null
  // Without a picture of the game the box says why, and the shutter still works.
  const failed = state => { reason.textContent = t(state === 'black' ? 'err_photo_black' : 'err_photo_no_view'); reason.hidden = false }
  try {
    stop = startGameView(canvas, state => { if (state === 'game') reason.hidden = true; else failed(state) })
  } catch (e) {
    console.warn('[rsg-phone] no live view: ' + e.message)
    failed('no_view')
  }
  stopView = stop
  // The game looks through the phone for as long as this page is open.
  if (!lensTimer) {
    post('camLens', { on: true })
    lensTimer = setInterval(() => {
      if (inCamera()) return
      clearInterval(lensTimer)
      lensTimer = null
      post('camLens', { on: false })
    }, 100)
  }
}

views.gallery = ui => {
  ui.body.append(topbar(t('app_gallery'), 'home', h('button', { class: 'btn small', icon: 'camera', text: t('app_camera'), onclick: () => go('camera') })))
  return photoPages(ui, 'gallery', (p, page) => go('photo', { id: p.id, page }))
}

// One page of the own photos with buttons to the other pages, for the view with this name. onPick gets the photo, the page and,
// once it has loaded, the picture. Also used by html/chirp.js.
async function photoPages(ui, view, onPick) {
  const mine = S.params
  const page = mine.page || 1
  const grid = h('div', { class: 'photos' })
  const pager = h('div', { class: 'pager' })
  ui.body.append(grid, pager)
  const r = await rpc('gallery', page)
  if (S.view !== view || S.params !== mine) return
  if (!r.ok) return grid.replaceWith(emptyText(r.err || 'err_generic'))
  if (!r.list.length) return grid.replaceWith(emptyText('gal_empty'))
  pager.append(
    h('button', { class: 'btn small', text: '‹ ' + t('gal_newer'), disabled: r.page <= 1, onclick: () => go(view, { page: r.page - 1 }) }),
    h('span', { text: `${t('gal_count', r.total)} · ${r.page}/${r.pages}` }),
    h('button', { class: 'btn small', text: t('gal_older') + ' ›', disabled: r.page >= r.pages, onclick: () => go(view, { page: r.page + 1 }) }))
  const tiles = r.list.map(p => {
    const item = { p, data: null }
    item.tile = h('button', { class: 'shot', title: fmtTime(p.created), 'aria-label': fmtTime(p.created), text: '…', onclick: () => onPick(p, r.page, item.data) })
    grid.append(item.tile)
    return item
  })
  // The server answers one photo at a time (it limits how fast a callback can be called), so they load in turn.
  for (const item of tiles) {
    const { p, tile } = item
    for (let attempt = 0; attempt < 4; attempt++) {
      if (S.view !== view || S.params !== mine) return
      const res = await rpc('photo', p.id)
      if (S.view !== view || S.params !== mine) return
      if (res.ok) { item.data = res.data; tile.textContent = ''; tile.append(h('img', { src: res.data, alt: fmtTime(p.created) })); break }
      await sleep(160)
    }
  }
}

views.photo = async ui => {
  const { id, page } = S.params
  const box = h('div', { class: 'stack' })
  let sure = false
  const del = h('button', {
    class: 'btn red', icon: 'trash', text: t('gal_delete'),
    onclick: async () => {
      if (!sure) { sure = true; del.lastChild.textContent = t('gal_confirm'); return }
      await rpc('photoDelete', id)
      if (S.view === 'photo') go('gallery', { page })
    },
  })
  ui.body.append(h('div', { class: 'topbar' }, h('button', { class: 'btn small', text: '‹', title: t('app_gallery'), 'aria-label': t('app_gallery'), onclick: () => go('gallery', { page }) }), h('h2', { text: t('app_gallery') })), box)
  let r = null
  for (let attempt = 0; attempt < 4 && !(r && r.ok); attempt++) {
    r = await rpc('photo', id)
    if (S.view !== 'photo') return
    if (!r.ok) await sleep(160)
  }
  if (!r || !r.ok) return box.append(emptyText((r && r.err) || 'err_generic'))
  box.append(h('img', { class: 'bigshot', src: r.data, alt: '' }), h('div', { class: 'chirpsend' },
    canChirpPhoto() ? h('button', { class: 'btn primary', icon: 'chirp', text: t('chirp_share'), onclick: () => { chirpDraft.photo = { id, data: r.data }; go('chirp') } }) : null, del))
}
