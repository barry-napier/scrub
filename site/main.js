// The working Smart Scan miniature, and screenshot zoom.
// No tracking, no cookies, no requests: everything here runs on the page.

const $ = (selector) => document.querySelector(selector)

// ---- Smart Scan miniature (made-up numbers) ----

const DISK_TOTAL = 494.38
const DISK_USED = 323.18
const FOUND = 17.11 // what the bars add up to
const TICKED = 7.23 // the safe kinds, ticked for you

const scan = $('#scan')
const clean = $('#clean')
const toast = $('#toast')
const freeable = $('#freeable')
const freeableLabel = $('#freeable-label')
const ticked = $('#ticked')
const used = $('.demo-gauge .used')
const accent = $('.demo-gauge .free-able')
const bars = [...document.querySelectorAll('#bars li')]

let state = 'idle' // idle → scanning → found → cleaned
const demo = $('#demo')
const setState = (next) => { state = next; demo.dataset.state = next }

function setGauge(usedGB, freeableGB) {
  const u = (usedGB - freeableGB) / DISK_TOTAL * 100
  const f = freeableGB / DISK_TOTAL * 100
  used.style.strokeDasharray = `${Math.max(u - 0.6, 0)} 100`
  accent.style.strokeDasharray = `${f} 100`
  accent.style.strokeDashoffset = `${-u}`
}

function setBars(on) {
  const max = Math.max(...bars.map((li) => Number(li.dataset.v)))
  bars.forEach((li, i) => {
    li.style.setProperty('--w', on ? (Number(li.dataset.v) / max).toFixed(3) : 0)
    // A short wave: the lead first, the rest just behind, shrinking gaps.
    li.style.setProperty('--d', on ? `${[0, 50, 90, 120, 145, 165][i] ?? 165}ms` : '0ms')
  })
}

function rollTo(target, ms = 650) {
  const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches
  if (reduce) { freeable.textContent = `${target.toFixed(2)} GB`; return }
  const start = performance.now()
  const step = (now) => {
    const t = Math.min((now - start) / ms, 1)
    const eased = 1 - Math.pow(1 - t, 3)
    freeable.textContent = `${(target * eased).toFixed(2)} GB`
    if (t < 1) requestAnimationFrame(step)
  }
  requestAnimationFrame(step)
}

function found() {
  setState('found')
  setGauge(DISK_USED, FOUND)
  setBars(true)
  rollTo(FOUND)
  freeableLabel.textContent = 'Can be freed'
  ticked.textContent = `13 items · ${TICKED} GB`
  clean.disabled = false
  scan.textContent = 'Scan Again'
  scan.disabled = false
}

scan.addEventListener('click', () => {
  if (state === 'scanning') return
  setState('scanning')
  toast.hidden = true
  scan.disabled = true
  scan.textContent = 'Scanning…'
  freeableLabel.textContent = 'Scanning'
  setBars(false)
  setTimeout(found, 650)
})

clean.addEventListener('click', () => {
  if (state !== 'found') return
  setState('cleaned')
  clean.disabled = true
  setGauge(DISK_USED - TICKED, FOUND - TICKED)
  rollTo(FOUND - TICKED, 450)
  ticked.textContent = 'Nothing ticked'
  // The ticked kinds go: Xcode build files, app caches, unfinished downloads, logs.
  ;[1, 2, 4, 5].forEach((i) => bars[i].style.setProperty('--w', 0))
  toast.hidden = false
})

$('#putback').addEventListener('click', () => {
  toast.hidden = true
  found()
})

setGauge(DISK_USED, 0)

// ---- Screenshot zoom ----

const zoom = $('#zoom')
document.querySelectorAll('[data-zoom]').forEach((button) => {
  button.addEventListener('click', () => {
    const img = button.querySelector('img')
    zoom.querySelector('img').src = img.src
    zoom.querySelector('img').alt = img.alt
    zoom.showModal()
  })
})
zoom.addEventListener('click', (event) => { if (event.target === zoom) zoom.close() })
