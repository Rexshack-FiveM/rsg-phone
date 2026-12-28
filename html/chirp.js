/* Chirp: the public feed, with a photo from the own gallery next to the text. Loaded after apps5.js (it shares the photo pages). */
let chirpDraft = { text: '', photo: null } // kept while the player looks for a photo or takes one
const chirpPhotos = new Map() // chirp id -> picture, so a photo is asked for once
let chirpQueue = Promise.resolve()

const canChirpPhoto = () => S.init.chirpPhotos === true && !!(S.init.linked || {}).camera

window.addEventListener('message', ({ data }) => {
  if (data.action === 'open') chirpDraft = { text: '', photo: null } // it may be another character
  if (data.action === 'hide') closeBigPhoto()
})
// Escape closes the large photo first, and the phone the next time.
window.addEventListener('keydown', e => {
  if (e.key === 'Escape' && closeBigPhoto()) e.stopImmediatePropagation()
}, true)

function closeBigPhoto() {
  const big = root.querySelector('.chirpbig')
  if (big) big.remove()
  return !!big
}

function openBigPhoto(c, src) {
  closeBigPhoto()
  root.append(h('div', { class: 'chirpbig' },
    h('img', { src, alt: t('chirp_photo_by', c.handle) }),
    h('div', { class: 'chirpbig-foot' },
      h('div', { class: 'grow' }, h('b', { text: '@' + c.handle }), c.body ? h('div', { text: c.body }) : null),
      h('button', { class: 'btn small', text: '✕', title: t('close'), 'aria-label': t('close'), onclick: closeBigPhoto }))))
}

// The server answers one photo at a time, so they load in turn. null: the photo is gone or did not arrive.
function loadChirpPhoto(id, wanted) {
  const job = chirpQueue.then(async () => {
    for (let attempt = 0; attempt < 5; attempt++) {
      if (chirpPhotos.has(id)) return chirpPhotos.get(id)
      if (!wanted()) return null
      const r = await rpc('chirpPhoto', id)
      if (r.ok) {
        chirpPhotos.set(id, r.data)
        if (chirpPhotos.size > 60) chirpPhotos.delete(chirpPhotos.keys().next().value)
        await sleep(110)
        return r.data
      }
      if (r.err === 'err_photo_gone') return null
      await sleep(160)
    }
    return null
  })
  chirpQueue = job.catch(() => null)
  return job
}

function chirpPicture(c) {
  const box = h('button', { class: 'chirpshot', text: '…', title: t('chirp_photo_by', c.handle), 'aria-label': t('chirp_photo_by', c.handle) })
  // Only photos that come into view are asked for.
  const seen = new IntersectionObserver(async entries => {
    if (!entries.some(e => e.isIntersecting)) return
    seen.disconnect()
    const src = await loadChirpPhoto(c.id, () => box.isConnected)
    if (!box.isConnected) return
    if (!src) { box.textContent = t('err_photo_gone'); box.disabled = true; return }
    box.replaceChildren(h('img', { src, alt: '' }))
    box.addEventListener('click', () => openBigPhoto(c, src))
  }, { rootMargin: '150px' })
  seen.observe(box)
  return box
}

function chirpRow(c) {
  return h('div', { class: 'row chirp', 'data-id': c.id },
    h('div', { class: 'grow' }, h('div', { class: 'handle', text: '@' + c.handle }),
      c.body ? h('div', { text: c.body, style: 'white-space:normal;word-break:break-word' }) : null,
      c.photo ? chirpPicture(c) : null,
      h('div', { class: 'sub', text: fmtTime(c.created) })),
    c.mine ? h('button', { class: 'btn small', icon: 'trash', title: t('delete'), 'aria-label': t('delete'), onclick: async e => {
      const row = e.target.closest('.row')
      const r = await rpc('chirpDelete', c.id)
      if (r.ok) { row.remove(); chirpPhotos.delete(c.id) }
    } }) : null)
}

views.chirp = async ui => {
  const feed = h('div')
  S.ui.feed = feed
  const text = h('textarea', { placeholder: t('whats_happening'), maxLength: 200, value: chirpDraft.text, oninput: () => { chirpDraft.text = text.value } })
  const attached = h('div')
  const showAttached = () => {
    attached.replaceChildren()
    if (!chirpDraft.photo) return
    attached.append(h('div', { class: 'chirpattached' }, h('img', { src: chirpDraft.photo.data, alt: '' }),
      h('button', { class: 'btn small', icon: 'trash', text: t('chirp_remove_photo'), onclick: () => { chirpDraft.photo = null; showAttached() } })))
  }
  showAttached()
  const send = h('button', { class: 'btn primary', text: t('post'), onclick: async () => {
    send.disabled = true
    const photo = chirpDraft.photo
    const r = await rpc('chirpPost', text.value, photo ? photo.id : null)
    send.disabled = false
    if (!r.ok) {
      if (r.err === 'err_photo_gone') { chirpDraft.photo = null; showAttached() }
      return toast(r.err)
    }
    chirpDraft = { text: '', photo: null }
    text.value = ''
    showAttached()
  } })
  ui.body.append(topbar(t('app_chirp'), 'home'), h('div', { class: 'stack' }, text, attached,
    h('div', { class: 'chirpsend' },
      canChirpPhoto() ? h('button', { class: 'btn', icon: 'gallery', text: t('chirp_add_photo'), onclick: () => go('chirppick') }) : null, send)),
  h('div', { style: 'height:10px' }), feed)
  const r = await rpc('chirps')
  if (S.ui.feed !== feed) return
  if (!r.ok || !r.list.length) return feed.childElementCount ? null : feed.append(emptyText('no_chirps'))
  // One that arrived while the list was on its way is already there.
  for (const c of r.list) if (!feed.querySelector(`[data-id="${Number(c.id)}"]`)) feed.append(chirpRow(c))
}

// Choosing a photo from the own gallery.
views.chirppick = ui => {
  ui.body.append(topbar(t('chirp_pick'), 'chirp', h('button', { class: 'btn small', icon: 'camera', title: t('app_camera'), 'aria-label': t('app_camera'), onclick: () => go('camera') })))
  return photoPages(ui, 'chirppick', (p, page, data) => {
    if (!data) return
    chirpDraft.photo = { id: p.id, data }
    go('chirp')
  })
}
