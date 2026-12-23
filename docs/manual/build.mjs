// Builds docs/Inspector-Manual.pdf from manual.html, manual.css and img/.
//
//   node docs/manual/build.mjs
//
// Needs Playwright with Chromium, and pdftotext (poppler). Fonts: Inter 4.1 (fonts/, SIL Open Font License).
// The fab limits table comes from KiCadKit's profile files, so it always matches the app.
import { createRequire } from 'node:module'
import { execFileSync } from 'node:child_process'
import { readFileSync, writeFileSync, rmSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const { chromium } = createRequire(import.meta.url)('playwright')
const here = dirname(fileURLToPath(import.meta.url))
const out = join(here, '..', 'Inspector-Manual.pdf')
const profile = id => JSON.parse(readFileSync(join(here, `../../KiCadKit/Sources/KiCadKit/Profiles/${id}.json`), 'utf8'))
const jlc = profile('jlcpcb'), pcbway = profile('pcbway')

const names = {
  min_track_width: 'Track width', min_clearance: 'Copper clearance', min_pad_to_track: 'Pad to track',
  min_smd_pad_to_pad: 'SMD pad to pad', min_via_drill: 'Via drill', min_via_diameter: 'Via diameter',
  min_via_annular_ring: 'Via annular ring', min_pth_drill: 'Plated hole, smallest', max_pth_drill: 'Plated hole, largest',
  min_npth_drill: 'Unplated hole', min_pth_annular_ring: 'Pad annular ring', min_via_hole_to_hole: 'Via hole to via hole',
  min_pad_hole_to_hole: 'Other holes, hole to hole', min_via_hole_to_track: 'Via hole to copper',
  min_pth_hole_to_track: 'Plated hole to copper', min_npth_hole_to_track: 'Unplated hole to copper',
  min_copper_to_edge: 'Copper to board edge', min_plated_slot: 'Plated slot width', min_npth_slot: 'Unplated slot width',
  min_silk_line_width: 'Silkscreen line width', min_silk_text_height: 'Silkscreen text height',
  min_silk_to_pad: 'Silkscreen to pad', min_board_thickness: 'Board thickness, thinnest', max_board_thickness: 'Board thickness, thickest',
}
const unnamed = [...jlc.rules, ...pcbway.rules].map(r => r.id).filter(id => !names[id])
if (unnamed.length) throw new Error('No name in build.mjs for: ' + unnamed.join(', '))
const cell = (p, id) => {
  const r = p.rules.find(r => r.id === id)
  if (!r) return '–'
  return r.value + (r.recommended ? ` (${r.recommended})` : '') + (r.verified ? '' : ' *')
}
const fabTable = '<table class="num"><thead><tr><th>Limit</th><th>JLCPCB</th><th>PCBWay</th></tr></thead><tbody>' +
  Object.entries(names).map(([id, n]) => `<tr><td>${n}</td><td>${cell(jlc, id)}</td><td>${cell(pcbway, id)}</td></tr>`).join('') + '</tbody></table>'

const day = s => new Date(s + 'T12:00:00Z').toLocaleDateString('en-US', { dateStyle: 'long', timeZone: 'UTC' })
const checked = jlc.checked === pcbway.checked ? day(jlc.checked) : `${day(jlc.checked)} (JLCPCB) and ${day(pcbway.checked)} (PCBWay)`

const dot = (n, x, y) => `<span class="dot" style="left:${x}mm;top:${y}mm">${n}</span>`
const windowFigure = `<div class="win"><div class="bar"><i style="background:#ff5f57"></i><i style="background:#febc2e"></i><i style="background:#28c840"></i><span>THRH_Node.kicad_pcb</span></div>
<div class="cols3"><div class="left"><img src="img/info.png"><img src="img/menus.png"><div class="clip"><img src="img/layers.png"></div>
<div class="fake field">Find, e.g. U302</div><div class="fake">Measure</div><img src="img/buttons.png"><img src="img/viewfinder.png"></div>
<div class="mid2"><img src="img/board2d.jpg"></div><div class="right"><img src="img/findings-panel.png"></div></div>
${dot(1, 29, 10)}${dot(2, 29, 23)}${dot(3, 29, 38.5)}${dot(4, 29, 47.1)}${dot(5, 29, 55.5)}${dot(6, 29, 68.5)}${dot(7, 29, 78.5)}${dot(8, 119, 6.6)}${dot(9, 78.5, 65)}${dot(10, 162.5, 63)}</div>`

let html = readFileSync(join(here, 'manual.html'), 'utf8')
  .replace('{{WINDOW}}', windowFigure).replace('{{FABTABLE}}', fabTable).replace('{{CHECKED}}', checked)
  .replace('{{SCOPE_JLC}}', jlc.scope).replace('{{SCOPE_PCBWAY}}', pcbway.scope.replace(/"(.*?)"/g, '“$1”'))
  .replace(/\[\[(.+?)\]\]/g, '<kbd>$1</kbd>')

// Number the chapters (1, 2, …; appendices A, B, …), give headings ids and collect the contents.
const toc = []
let chapter = 0, appendix = 0
html = html.replace(/<h([12])( class="app")?>(.*?)<\/h\1>/g, (_, level, app, title) => {
  const id = 't' + toc.length
  if (level === '1') {
    const n = app ? 'ABCDEF'[appendix++] : String(++chapter)
    toc.push({ id, n, title })
    return `<h1 id="${id}" data-n="${n}">${title}</h1>`
  }
  toc.push({ id, title })
  return `<h2 id="${id}">${title}</h2>`
})
const tocHTML = pages => {
  const line = (t, i) => `<a class="${t.n ? 'c' : 's'}" href="#${t.id}">${t.n ? `<span class="n">${t.n}</span>` : ''}<span>${t.title}</span><span class="p">${pages[i] ?? '00'}</span></a>`
  const groups = []
  toc.forEach((t, i) => t.n ? groups.push(line(t, i)) : groups[groups.length - 1] += line(t, i))
  return '<div class="toc-list">' + groups.map(g => `<div class="toc-group">${g}</div>`).join('') + '</div>'
}

const browser = await chromium.launch()
const page = await browser.newPage()
const temp = join(here, '.build.html')
async function render(pages) {
  writeFileSync(temp, html.replace('{{TOC}}', tocHTML(pages)))
  await page.goto(pathToFileURL(temp).href, { waitUntil: 'networkidle' })
  await page.pdf({ path: out, preferCSSPageSize: true, printBackground: true, outline: true, tagged: true })
}
/** The page each heading is on: the headings in order, each searched from where the last one was. */
function findPages() {
  const text = execFileSync('pdftotext', ['-layout', out, '-'], { encoding: 'utf8', maxBuffer: 1 << 26 }).split('\f')
  const start = text.findIndex(t => t.includes('Welcome to Inspector') && t.includes('What you need') && !t.includes('Contents'))
  let p = start
  return toc.map(t => {
    const plain = t.title.replace(/&amp;/g, '&')
    // The heading stands alone on its line; text in a column next to it is two or more spaces away.
    const want = (t.n ? t.n + ' ' : '') + plain
    const isHeading = line => line.trim().split(/ {2,}/)[0] === want || line.trim().replace(/\s+/g, ' ') === want
    while (p < text.length && !text[p].split('\n').some(isHeading)) p++
    if (p >= text.length) throw new Error('Heading not found in the PDF: ' + plain)
    return p + 1
  })
}
try {
  await render([])
  const pages = findPages()
  await render(pages)
  // Chromium writes a chapter's bookmark title twice ("The WindowThe Window"). Halve it, and pad
  // with spaces so that every byte offset in the file stays the same.
  const pdf = readFileSync(out, 'latin1').replace(/\/Title \(([^()\n]+)\1\)/g, (all, title) => `/Title (${title})`.padEnd(all.length))
  writeFileSync(out, pdf, 'latin1')
  if (findPages().join() !== pages.join()) throw new Error('Page numbers moved between the two passes')
  console.log(`${out}: ${toc.filter(t => t.n).length} chapters`)
} finally {
  await browser.close()
  rmSync(temp, { force: true })
}
