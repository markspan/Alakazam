// jsdom test of the ribbon page's 'highlight' event (src/AlakazamRibbon.html),
// which the guided tour (AlakazamTour) sends to point at the button a step
// is about. Not part of the tree's bundle: the ribbon page is hand-written
// and loaded as it is, but it is tested here, beside the tree's own test,
// because this is where the repository's jsdom lives.
//
// Run with: npm test (or node test_ribbon.mjs), from src/webtree.
import { JSDOM } from 'jsdom'
import fs from 'fs'
import assert from 'assert'
import { fileURLToPath } from 'url'
import path from 'path'

const here = path.dirname(fileURLToPath(import.meta.url))
const html = fs.readFileSync(path.join(here, '..', 'AlakazamRibbon.html'), 'utf8')
const { window } = new JSDOM(html, { runScripts: 'dangerously' })

// Two tabs as AlakazamRibbon.m sends them: the Alakazam tab, and a Tools
// group with more buttons than fit one row, so two are in its overflow.
const item = (id) => ({ id, label: id, tooltip: '', icon: '' })
const tools = []
for (let i = 1; i <= 8; i++) { tools.push(item('transform:T' + i + '.m')) }
const listeners = {}
const sent = []
const component = {
    Data: {
        activeTab: 'home',
        tabs: [
            { id: 'home', title: 'Alakazam', groups: [{ title: 'Help', items: [item('help'), item('tour')] }] },
            { id: 'tools', title: 'Tools', groups: [{ title: '1. Preprocessing', items: tools }] }
        ]
    },
    addEventListener: (name, fn) => { listeners[name] = fn },
    sendEventToMATLAB: (name, payload) => sent.push({ name, payload })
}
window.setup(component)

const highlight = (tabId, itemId) => listeners.highlight({ Data: { tabId, itemId } })
const outlined = () => [...window.document.querySelectorAll('.alz-highlight')]
const activeTab = () => window.document.querySelector('.alz-tab.alz-active').textContent

// A button on the shown tab is outlined, and nothing else.
highlight('home', 'tour')
assert.strictEqual(outlined().length, 1)
assert.ok(outlined()[0].classList.contains('alz-item'))
assert.strictEqual(outlined()[0].textContent, 'tour')

// A button on another tab: its tab is shown, and MATLAB is told, as a click
// on the tab would tell it, so its ActiveTab agrees with the page.
highlight('tools', 'transform:T2.m')
assert.strictEqual(activeTab(), 'Tools')
assert.ok(sent.some((e) => e.name === 'tabChanged' && e.payload.id === 'tools'))
assert.deepStrictEqual(outlined().map((e) => e.textContent), ['transform:T2.m'])

// A button in the group's overflow cannot be seen, so the group's title,
// which shows it, is outlined too.
highlight('tools', 'transform:T8.m')
assert.strictEqual(outlined().length, 2)
assert.ok(outlined().some((e) => e.classList.contains('alz-group-title')))

// The outline survives the page drawing itself again (new Data).
listeners.DataChanged()
assert.ok(outlined().some((e) => e.textContent === 'transform:T8.m'))

// The tour's click: an arrow on the outlined button, for a moment, then
// gone. On the item when it can be seen, else on the group title.
highlight('tools', 'transform:T2.m')
assert.strictEqual(window.alzDemoClick(), true)
const pointers = () => window.document.querySelectorAll('.alz-demo-pointer')
assert.strictEqual(pointers().length, 1)
assert.ok(pointers()[0].querySelector('svg .alz-pt-arrow'), 'It draws the arrow.')
await new Promise((resolve) => setTimeout(resolve, window.ALZ_DEMO_CLICK_MS + 300))
assert.strictEqual(pointers().length, 0, 'It goes by itself.')

// An empty id takes it away and leaves the tab as it is; with nothing
// outlined there is no click to show.
highlight('tools', '')
assert.strictEqual(outlined().length, 0)
assert.strictEqual(activeTab(), 'Tools')
assert.strictEqual(window.alzDemoClick(), false)
assert.strictEqual(pointers().length, 0)

console.log('test_ribbon: all highlight checks passed')
