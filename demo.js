// A small working copy of PinDrop in the Marina, San Francisco. Every place is a street corner, so rides stay on the streets.
const $ = id => document.getElementById(id), map = $('map'), calm = matchMedia('(prefers-reduced-motion: reduce)')
const spots = {
  358: 'Marina Green', 119: 'Chestnut Street', 9: 'Palace of Fine Arts', 40: 'Moscone Park', 334: 'Yacht Harbor',
  359: 'Union Street', 417: 'Fort Mason', 285: 'Lombard Street',
}
const home = 315, fort = 417, harbor = 334
const corner = n => marina.nodes[n], same = (a, b) => a === b
const nameOf = n => spots[n] || 'Dropped pin'
const next = marina.nodes.map(() => [])
for (const [a, b] of marina.edges) {
  const d = Math.hypot(corner(a)[0] - corner(b)[0], corner(a)[1] - corner(b)[1])
  next[a].push([b, d]); next[b].push([a, d])
}
/// The shortest way along the streets.
function streets(from, to) {
  const far = next.map(() => Infinity), back = [], open = new Set([from])
  far[from] = 0
  while (open.size) {
    let n
    for (const o of open) if (n === undefined || far[o] < far[n]) n = o
    if (n === to) break
    open.delete(n)
    for (const [m, d] of next[n]) if (far[n] + d < far[m]) { far[m] = far[n] + d; back[m] = n; open.add(m) }
  }
  const way = [to]
  while (way[0] !== from) way.unshift(back[way[0]])
  return way.map(corner)
}
// Where each name sits on the map, and how it is turned
const labels = [['Marina Green', 648, 440, 81], ['Fort Mason', 860, 38], ['Moscone Park', 950, 152], ['Palace of Fine Arts', 905, 868],
  ['Chestnut St', 1073, 640, 81], ['Lombard St', 1100, 395, 81], ['Union St', 1290, 510, 81], ['Fillmore St', 1165, 254, -9], ['Divisadero St', 1190, 582, -9]]

const plane = (() => {
  const at = (x, y, t) => [(x - .5) * t * 46, (y - 1) * t * 49]
  return [[0, .19, .4, 0, '#fff', '#f5292e'], [.4, 0, .5, .13, '#c4c9cf', '#ab1d20'], [.5, .13, .6, 0, '#adb2b8', '#8e181b'], [.6, 0, 1, .19, '#e6ebf2', '#d72428']]
    .map(([a, b, c, d, w, r]) => `<path fill="${w}" d="M0 0L${at(a, b, .52)}L${at(c, d, .52)}Z"/><path fill="${r}" d="M${at(a, b, .52)}L${at(a, b, 1)}L${at(c, d, 1)}L${at(c, d, .52)}Z"/>`).join('')
})()
map.innerHTML = `<defs><linearGradient id="pink" x2="0" y2="1"><stop stop-color="#ff6c98"/><stop offset=".5" stop-color="#ff2e78"/><stop offset="1" stop-color="#7c1240"/></linearGradient>
  <linearGradient id="blue" x2="0" y2="1"><stop stop-color="#58a0ff"/><stop offset=".5" stop-color="#1a73ff"/><stop offset="1" stop-color="#0b347e"/></linearGradient></defs>
  <path d="${marina.land}" fill="none" stroke="var(--shore)" stroke-width="26" stroke-linejoin="round"/>
  <path d="${marina.piers}" fill="var(--land)" stroke="var(--casing)" stroke-width="4"/>
  <path d="${marina.land}" fill="var(--land)"/><path d="${marina.parks}" fill="var(--park)"/><path d="${marina.water}" fill="var(--water)"/>
  <g fill="none" stroke-linecap="round" stroke-linejoin="round">
  <g stroke="var(--casing)"><path d="${marina.roads.c}" stroke-width="9"/><path d="${marina.roads.b}" stroke-width="12"/><path d="${marina.roads.a}" stroke-width="16"/></g>
  <g stroke="var(--road)"><path d="${marina.roads.c}" stroke-width="6.5"/><path d="${marina.roads.b}" stroke-width="9"/><path d="${marina.roads.a}" stroke-width="12.5"/></g></g>
  <g class="names">${labels.map(([n, x, y, turn = 0]) => `<text transform="translate(${x} ${y}) rotate(${turn})">${n}</text>`).join('')}</g>
  <path id="route" fill="none" stroke="var(--pretend)" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/>
  <path id="trail" fill="none" stroke="var(--pretend)" stroke-width="8" stroke-linecap="round" stroke-dasharray=".1 17"/>
  <g transform="translate(${corner(home)})"><circle r="13" fill="#fff"/><circle r="9" fill="var(--real)"/></g>
  <g id="pin" visibility="hidden"><ellipse rx="11" ry="3.500" opacity=".3"/><g id="fall">${plane}</g></g>
  <g id="phone"><ellipse id="shadow" rx="22" ry="5" opacity=".28"/><g id="body"><rect x="-23" y="-94" width="46" height="94" rx="11" fill="#10131c"/><rect id="screen" x="-20" y="-91" width="40" height="88" rx="8.500" fill="url(#blue)"/><rect x="-7" y="-87" width="14" height="4" rx="2" fill="#10131c"/><image id="badge" href="img/here-white.svg" x="-16" y="-63" width="32" height="32"/></g></g>`
const parts = Object.fromEntries(['route', 'trail', 'pin', 'fall', 'phone', 'shadow', 'body', 'screen', 'badge'].map(id => [id, $(id)]))

// State
let at = home, picked = null, busy = false, run = 0, point = corner(home)
const stale = r => r !== run
const show = (title, detail, icon) => { $('title').textContent = title; $('detail').textContent = detail; if (icon) $('icon').src = `img/${icon}` }
const buttons = () => { $('set').disabled = $('ride').disabled = busy || picked === null; $('reset').disabled = busy || same(at, home) }
function place([x, y], lift = 0, squash = 1, tilt = 0) {
  point = [x, y]
  parts.phone.setAttribute('transform', `translate(${x} ${y})`)
  parts.body.setAttribute('transform', `translate(0 ${-lift}) rotate(${tilt}) scale(${2 - squash} ${squash})`)
  parts.shadow.setAttribute('transform', `scale(${1 / (1 + lift / 160)})`)
}
const animate = (ms, draw) => calm.matches ? (draw(1), Promise.resolve()) : new Promise(done => {
  let start
  const step = now => { start ??= now; const t = Math.min(1, (now - start) / ms); draw(t); t < 1 ? requestAnimationFrame(step) : done() }
  requestAnimationFrame(step)
})
const wait = ms => new Promise(done => setTimeout(done, ms))
const ease = t => t < .5 ? 4 * t ** 3 : 1 - (2 - 2 * t) ** 3 / 2

async function drop(c) {
  picked = c
  parts.route.setAttribute('d', '')
  parts.pin.setAttribute('visibility', 'visible')
  parts.pin.setAttribute('transform', `translate(${corner(c)})`)
  show(nameOf(c), 'Set it here, or bike there', 'logo.png')
  buttons()
  await animate(420, t => parts.fall.setAttribute('transform', `translate(0 ${-130 * (1 - t * t)}) rotate(${t < 1 ? 14 * (1 - t) : 0})`))
}
function look(isHome, icon) {
  parts.screen.setAttribute('fill', `url(#${isHome ? 'blue' : 'pink'})`)
  parts.badge.setAttribute('href', `img/${icon}`)
}
async function fly(to) {
  busy = true; buttons()
  const goingHome = same(to, home), a = point, b = corner(to), far = Math.hypot(b[0] - a[0], b[1] - a[1]), high = 60 + far * .28
  show(goingHome ? 'Going back to your real location' : `Going to ${nameOf(to)}`, 'Watch it fly')
  look(goingHome, goingHome ? 'here-white.svg' : 'logo.png')
  parts.trail.style.stroke = goingHome ? 'var(--real)' : ''
  let dots = `M${a}`
  await animate(900 + far * 1.5, t => {
    const e = ease(t), spot = [a[0] + (b[0] - a[0]) * e, a[1] + (b[1] - a[1]) * e], lift = high * 4 * e * (1 - e)
    dots += `L${spot[0].toFixed(1)} ${(spot[1] - lift).toFixed(1)}`
    parts.trail.setAttribute('d', dots)
    place(spot, lift, 1, Math.sin(e * Math.PI * 2) * 12 * Math.sign(b[0] - a[0] || 1))
  })
  parts.pin.setAttribute('visibility', 'hidden')
  arrive(to)
  await animate(420, t => { place(b, 0, 1 - .16 * Math.sin(t * Math.PI * 2) * (1 - t)); parts.trail.style.opacity = 1 - t })
  parts.trail.setAttribute('d', ''); parts.trail.style.opacity = 1
}
async function bike(to) {
  busy = true; buttons()
  const corners = streets(at, to), lengths = corners.slice(1).map((c, i) => Math.hypot(c[0] - corners[i][0], c[1] - corners[i][1])), total = lengths.reduce((a, b) => a + b, 0)
  parts.route.setAttribute('d', 'M' + corners.join('L'))
  look(false, 'bike.png')
  await animate(total * 9, t => {
    let gone = t * total, i = 0
    while (i < lengths.length - 1 && gone > lengths[i]) gone -= lengths[i++]
    const k = lengths[i] ? gone / lengths[i] : 0, a = corners[i], b = corners[i + 1]
    place([a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k])
    show(`Biking to ${nameOf(to)}`, t < 1 ? `${Math.round(t * 100)}% of the way` : 'Arrived', 'bike.png')
  })
  parts.route.setAttribute('d', ''); parts.pin.setAttribute('visibility', 'hidden')
  arrive(to)
}
function arrive(to) {
  at = to; picked = null; busy = false
  const isHome = same(to, home)
  look(isHome, isHome ? 'here-white.svg' : 'logo.png')
  show(isHome ? 'At its real location' : `Set to ${nameOf(to)}`, 'Click the map to pick a place', isHome ? 'here.svg' : 'logo.png')
  buttons()
}

// The tour, until somebody takes over
let touring = false, idle
async function press(id) { $(id).classList.add('press'); await wait(350); $(id).classList.remove('press') }
async function tour() {
  const r = ++run, steps = [
    () => wait(1500), () => drop(fort), () => wait(900), () => press('set'), () => fly(fort), () => wait(1300),
    () => drop(harbor), () => wait(900), () => press('ride'), () => bike(harbor), () => wait(1300), () => press('reset'), () => fly(home), () => wait(2000)]
  touring = true; label('Pause demo')
  while (true) for (const step of steps) { if (stale(r)) return; await step() }
}
function label(text) { const b = $('pause'); b.title = text; b.setAttribute('aria-label', text); b.classList.toggle('paused', text === 'Play demo') }
function stopTour() { run++; touring = false; clearTimeout(idle); label('Play demo') }
function takeOver(action) {
  if (busy) return
  stopTour()
  action()
}
map.addEventListener('click', event => {
  const p = new DOMPoint(event.clientX, event.clientY).matrixTransform(map.getScreenCTM().inverse())
  let best, near = 90
  marina.nodes.forEach((c, n) => {
    // Named corners pull a little harder.
    const d = Math.hypot(c[0] - p.x, c[1] - p.y) - (spots[n] ? 22 : 0)
    if (d < near && n !== at) { near = d; best = n }
  })
  if (best !== undefined) takeOver(() => same(best, home) ? fly(home) : drop(best))
})
$('set').onclick = () => takeOver(() => picked !== null && fly(picked))
$('ride').onclick = () => takeOver(() => picked !== null && bike(picked))
$('reset').onclick = () => takeOver(() => { parts.pin.setAttribute('visibility', 'hidden'); fly(home) })
$('pause').onclick = async () => {
  if (touring) return stopTour()
  // Let the iPhone finish its trip first.
  touring = true; label('Pause demo')
  while (busy) await new Promise(done => setTimeout(done, 100))
  if (!touring) return
  parts.pin.setAttribute('visibility', 'hidden')
  if (!same(at, home)) await fly(home)
  tour()
}

// The lamp
const root = document.documentElement, lit = () => $('lamp').setAttribute('aria-pressed', root.dataset.theme === 'dark')
$('lamp').onclick = () => { root.dataset.theme = root.dataset.theme === 'dark' ? 'light' : 'dark'; try { localStorage.theme = root.dataset.theme } catch {} lit() }
lit()

// Phones see the city only; wide screens see the bay as well.
const narrow = matchMedia('(max-width: 1100px), (max-aspect-ratio: 3/2)'), frame = () => {
  // On a narrow page the city always fits from top to bottom, however tall the map is.
  const wide = Math.min(1600, Math.max(620, 760 * map.clientWidth / Math.max(1, map.clientHeight)))
  map.setAttribute('viewBox', narrow.matches ? `${Math.max(0, 950 - wide / 2)} -20 ${wide} 760` : '0 0 1600 900')
  map.setAttribute('preserveAspectRatio', narrow.matches ? 'xMidYMid meet' : 'xMinYMid slice')
}
addEventListener('resize', frame); frame()

place(point); buttons()
if (calm.matches) label('Play demo'); else tour()
