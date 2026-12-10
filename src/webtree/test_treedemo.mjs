// jsdom test of the guided tour's click in the Data & Analyses tree
// (AlakazamTree.demoClick, which bridge.js's 'demoClick' event calls): an
// arrow taps a node; with an item, the node's own menu opens, the arrow taps
// the item, and the menu closes. Nothing is done: no event reaches MATLAB,
// because the tour does the action itself once the click has been shown.
//
// Run with: npm test (or node test_treedemo.mjs), from src/webtree, after
// npm run build.
import { JSDOM } from 'jsdom'
import fs from 'fs'
import assert from 'assert'

const bundleSrc = fs.readFileSync('dist/alakazam-tree.bundle.js', 'utf8')
const dom = new JSDOM('<!doctype html><html><body><div id="tree"></div></body></html>', {
    url: 'http://localhost/',
    pretendToBeVisual: true,
    runScripts: 'dangerously'
})
const { window } = dom
const scriptEl = window.document.createElement('script')
scriptEl.textContent = bundleSrc
window.document.head.appendChild(scriptEl)

const events = []
const tree = window.AlakazamTree.create(window.document.getElementById('tree'), {
    onEvent: (e) => events.push(e)
})
tree.setNodes([
    { id: 'a', label: '6_N400_preprocessed', icon: 'raw', parentId: null, canListEvents: true },
    { id: 'b', label: 'Filter', icon: 'time', parentId: 'a', canApplyToAll: true, canApplyTemplate: true }
], null)
events.length = 0

const $$ = (selector) => [...window.document.querySelectorAll(selector)]
const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

// A node only: the arrow taps it, for a moment, and goes.
assert.strictEqual(tree.demoClick('b', ''), 700)
assert.strictEqual($$('.alz-demo-pointer').length, 1)
assert.ok($$('.alz-demo-pointer')[0].classList.contains('alz-demo-tap'))
assert.ok($$('.alz-demo-pointer svg .alz-pt-arrow').length === 1, 'It draws the arrow.')
await wait(1000)
assert.strictEqual($$('.alz-demo-pointer').length, 0, 'It goes by itself.')

// A node and an item of its menu: the menu opens, the arrow goes to the
// item and taps it, then everything goes.
assert.strictEqual(tree.demoClick('a', 'List events'), 700 + 450 + 700)
assert.strictEqual($$('.alz-menu').length, 0, 'First the node is tapped.')
await wait(800)
const menu = $$('.alz-menu')
assert.strictEqual(menu.length, 1, 'Then its menu opens.')
assert.ok(menu[0].classList.contains('alz-menu-demo'), 'A menu shown, that takes no clicks.')
await wait(550)
const tapped = $$('.alz-menu-item-demo').map((r) => r.textContent)
assert.deepStrictEqual(tapped, ['List events'], 'The arrow taps the item.')
await wait(1000)
assert.strictEqual($$('.alz-menu').length, 0, 'The menu closes.')
assert.strictEqual($$('.alz-demo-pointer').length, 0)

// A click on the demo's menu does nothing, and nothing reached MATLAB.
tree.demoClick('b', 'Apply to All Raw Files...')
await wait(800)
const row = $$('.alz-menu-item').find((r) => r.textContent === 'Apply to All Raw Files...')
assert.ok(row)
assert.deepStrictEqual(events, [], 'Shown, not done: no event for MATLAB.')
await wait(1500)

// A node that is not there: nothing to show.
assert.strictEqual(tree.demoClick('zz', 'List events'), 0)
assert.strictEqual($$('.alz-demo-pointer').length, 0)

window.close()
console.log('test_treedemo: all tree click checks passed')
