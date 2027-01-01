/* Icon set: simple outline SVG icons drawn on a 24 grid, coloured with currentColor. Loaded first. */
const ICONS = {
  phone: ['M6.6 3.5h3l1.5 4-2 1.3a11 11 0 0 0 5.1 5.1l1.3-2 4 1.5v3a2 2 0 0 1-2.2 2A15.5 15.5 0 0 1 4.6 5.7a2 2 0 0 1 2-2.2z'],
  contacts: ['M12 4.5a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7z', 'M5 20c0-3.9 3.1-6.5 7-6.5s7 2.6 7 6.5'],
  messages: ['M4 5h16v11H9.5L5 20v-4H4z'],
  mail: ['M5 5h14a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2z', 'M3.5 7.5l8.5 6 8.5-6'],
  bank: ['M3 9l9-5 9 5', 'M5 20h14', 'M6.5 10.5v6.5', 'M10.2 10.5v6.5', 'M13.8 10.5v6.5', 'M17.5 10.5v6.5'],
  chirp: ['M12 4a8 8 0 1 0 4 14.9L20 20l-1.2-4A8 8 0 0 0 12 4z', 'M8.5 12h.01', 'M12 12h.01', 'M15.5 12h.01'],
  services: ['M12 3l7 3v5c0 4.5-3 8-7 10-4-2-7-5.5-7-10V6z', 'M12 8v4', 'M12 15.2h.01'],
  taxi: ['M4 15l1.6-5.2A2 2 0 0 1 7.5 8.4h9a2 2 0 0 1 1.9 1.4L20 15', 'M3 15h18v3.5H3z', 'M9.5 5h5', 'M7.5 18.5h.01', 'M16.5 18.5h.01'],
  mechanic: ['M20.5 7.2a4.8 4.8 0 0 1-6.6 5.1l-6.6 6.6a2.1 2.1 0 0 1-3-3l6.6-6.6A4.8 4.8 0 0 1 16.8 3.5L14 6.3l.7 3 3 .7z'],
  goods: ['M3 8l9-5 9 5v9l-9 5-9-5z', 'M3 8l9 5 9-5', 'M12 13v9'],
  cctv: ['M4 5l14 4-2 6L2 11z', 'M16 15l3 1 2-5-3-2', 'M9 13v5H3', 'M3 15v6'],
  races: ['M5 21V4h14l-3 4.5 3 4.5H5'],
  homes: ['M3 11l9-7 9 7', 'M5.5 9.5V20h13V9.5', 'M10 20v-6h4v6'],
  doorbell: ['M8.5 3h7a1.5 1.5 0 0 1 1.5 1.5v15a1.5 1.5 0 0 1-1.5 1.5h-7A1.5 1.5 0 0 1 7 19.5v-15A1.5 1.5 0 0 1 8.5 3z', 'M12 6a2 2 0 1 0 0 4 2 2 0 0 0 0-4z', 'M12 13.5a2 2 0 1 0 0 4 2 2 0 0 0 0-4z'],
  settings: ['M4 7h10', 'M18 7h2', 'M16 5a2 2 0 1 0 0 4 2 2 0 0 0 0-4z', 'M4 17h2', 'M10 17h10', 'M8 15a2 2 0 1 0 0 4 2 2 0 0 0 0-4z'],
  notes: ['M6 3h9l4 4v14H6z', 'M14.5 3v4.5H19', 'M9 12h7', 'M9 16h7'],
  calendar: ['M6 5h12a2 2 0 0 1 2 2v11a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2z', 'M4 10h16', 'M8 3v4', 'M16 3v4'],
  calculator: ['M7 3h10a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2z', 'M8 7.5h8', 'M8.5 12h.01', 'M12 12h.01', 'M15.5 12h.01', 'M8.5 16h.01', 'M12 16h.01', 'M15.5 16h.01'],
  clock: ['M12 3.5a8.5 8.5 0 1 0 0 17 8.5 8.5 0 0 0 0-17z', 'M12 7.5V12l3 2'],
  weather: ['M7 18.5a4 4 0 0 1-.5-8A5.5 5.5 0 0 1 17 9.5a4.5 4.5 0 0 1 .5 9z'],
  bills: ['M6 3h12v18l-3-2-3 2-3-2-3 2z', 'M9 8h6', 'M9 12h6'],
  news: ['M4 5h13v14H6a2 2 0 0 1-2-2z', 'M17 9h3v8a2 2 0 0 1-2 2', 'M7 9h7', 'M7 12.5h7', 'M7 16h4'],
  darkchat: ['M3 12s3.5-6 9-6 9 6 9 6-3.5 6-9 6-9-6-9-6z', 'M12 9.5a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5z', 'M4.5 4.5l15 15'],
  maps: ['M9 4L3 6.5V20l6-2.5 6 2.5 6-2.5V4l-6 2.5z', 'M9 4v13.5', 'M15 6.5V20'],
  feather: ['M20 4c-7 0-12 4-13 11l-2 5', 'M20 4c1 7-3 12-10 12', 'M9 15h6'],
  groups: ['M9 6a3 3 0 1 0 0 6 3 3 0 0 0 0-6z', 'M3 19c0-3 2.7-5 6-5s6 2 6 5', 'M17 6a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5z', 'M17 13.5c2.5 0 4.5 1.6 4.5 4'],
  vehicles: ['M4 15l1.6-5.2A2 2 0 0 1 7.5 8.4h9a2 2 0 0 1 1.9 1.4L20 15', 'M3 15h18v3.5H3z', 'M7.5 18.5h.01', 'M16.5 18.5h.01'],
  dealership: ['M3 12V4h8l10 10-8 8z', 'M7.5 8.5h.01'],
  reputation: ['M12 3.5l2.6 5.4 5.9.8-4.3 4.1 1 5.9L12 17l-5.2 2.7 1-5.9L3.5 9.7l5.9-.8z'],
  economy: ['M5 20v-7', 'M10 20V6', 'M15 20v-9', 'M20 20V3.5', 'M3 21h18'],
  casino: ['M7 4h10a3 3 0 0 1 3 3v10a3 3 0 0 1-3 3H7a3 3 0 0 1-3-3V7a3 3 0 0 1 3-3z', 'M8.5 8.5h.01', 'M15.5 8.5h.01', 'M12 12h.01', 'M8.5 15.5h.01', 'M15.5 15.5h.01'],
  flip: ['M4 11a8 8 0 0 1 14-4.5L20 8.5', 'M20 4v4.5h-4.5', 'M20 13a8 8 0 0 1-14 4.5L4 15.5', 'M4 20v-4.5h4.5'],
  camera: ['M4 8h3.5l1.5-2.5h6L16.5 8H20a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V9a1 1 0 0 1 1-1z', 'M12 10a3.4 3.4 0 1 0 0 6.8 3.4 3.4 0 0 0 0-6.8z'],
  gallery: ['M5 4h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z', 'M3 16l5-5 4 4 3-3 6 6', 'M15.5 8.5h.01'],
  findfriends: ['M12 21.5s-7.5-6.5-7.5-11.9a7.5 7.5 0 0 1 15 0c0 5.4-7.5 11.9-7.5 11.9z', 'M12 5.6a2 2 0 1 0 0 4 2 2 0 0 0 0-4z', 'M8.5 13.6c.4-1.5 1.7-2.4 3.5-2.4s3.1.9 3.5 2.4'],
  target: ['M12 6a6 6 0 1 0 0 12 6 6 0 0 0 0-12z', 'M12 2.5V6', 'M12 18v3.5', 'M2.5 12H6', 'M18 12h3.5'],
  trash: ['M4 7h16', 'M9 7V4h6v3', 'M6 7l1 13h10l1-13', 'M10 11v6', 'M14 11v6'],
  pin: ['M12 21s-6.5-6-6.5-11a6.5 6.5 0 0 1 13 0c0 5-6.5 11-6.5 11z', 'M12 7.7a2.3 2.3 0 1 0 0 4.6 2.3 2.3 0 0 0 0-4.6z'],
  lock: ['M7 11h10a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2v-6a2 2 0 0 1 2-2z', 'M8 11V8a4 4 0 0 1 8 0v3'],
  heart: ['M12 20s-8-5-8-10.5A4.5 4.5 0 0 1 12 7a4.5 4.5 0 0 1 8 2.5C20 15 12 20 12 20z'],
  reply: ['M10 8L4 13l6 5', 'M4 13h9a7 7 0 0 1 7 7'],
  sun: ['M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8z', 'M12 2.5v2.2', 'M12 19.3v2.2', 'M2.5 12h2.2', 'M19.3 12h2.2', 'M5.3 5.3l1.6 1.6', 'M17.1 17.1l1.6 1.6', 'M5.3 18.7l1.6-1.6', 'M17.1 6.9l1.6-1.6'],
  cloud: ['M7 18.5a4 4 0 0 1-.5-8A5.5 5.5 0 0 1 17 9.5a4.5 4.5 0 0 1 .5 9z'],
  rain: ['M7 15a4 4 0 0 1-.5-7.5A5.5 5.5 0 0 1 17 6.5a4.5 4.5 0 0 1 .5 8.5z', 'M8 18.5l-1 2.5', 'M12.5 18.5l-1 2.5', 'M17 18.5l-1 2.5'],
  snow: ['M12 3v18', 'M4.2 7.5l15.6 9', 'M4.2 16.5l15.6-9'],
  storm: ['M7 15a4 4 0 0 1-.5-7.5A5.5 5.5 0 0 1 17 6.5a4.5 4.5 0 0 1 .5 8.5', 'M12.5 12l-2.5 4.5h4L11.5 21'],
  fog: ['M7 13a4 4 0 0 1-.5-7.5A5.5 5.5 0 0 1 17 4.5a4.5 4.5 0 0 1 .5 8.5', 'M4 17h16', 'M6 21h12'],
  temp: ['M10 4a2 2 0 0 1 4 0v9.5a4 4 0 1 1-4 0z'],
}
// Solid tile colours (white icon on each, readable on the dark and the light phone).
const TILE = {
  phone: '#15803d', contacts: '#c2410c', messages: '#0369a1', mail: '#1d4ed8', bank: '#0e7490', chirp: '#0284c7', services: '#b91c1c', taxi: '#a16207', mechanic: '#b45309', homes: '#1d4ed8', doorbell: '#0e7490', goods: '#0f766e', cctv: '#4338ca', races: '#be123c',
  settings: '#475569', notes: '#a16207', calendar: '#b91c1c', calculator: '#3f3f46', clock: '#0f766e', weather: '#0369a1', bills: '#115e59', news: '#9a3412',
  darkchat: '#1f2937', maps: '#1d4ed8', feather: '#6d28d9', groups: '#0e7490', vehicles: '#334155', dealership: '#b45309', reputation: '#7e22ce', economy: '#047857', casino: '#9f1239', camera: '#334155', gallery: '#a21caf', findfriends: '#0f766e',
}

function svgIcon(name, size = 24, fill = false) {
  const ns = 'http://www.w3.org/2000/svg'
  const svg = document.createElementNS(ns, 'svg')
  for (const [k, v] of Object.entries({ viewBox: '0 0 24 24', width: size, height: size, fill: fill ? 'currentColor' : 'none', stroke: 'currentColor', 'stroke-width': 1.8, 'stroke-linecap': 'round', 'stroke-linejoin': 'round', 'aria-hidden': 'true', focusable: 'false' })) svg.setAttribute(k, v)
  for (const d of ICONS[name] || []) {
    const p = document.createElementNS(ns, 'path')
    p.setAttribute('d', d)
    svg.append(p)
  }
  return svg
}
