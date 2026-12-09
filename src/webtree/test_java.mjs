// jsdom test of the guide to installing Java (src/JavaSupport.html), which
// JavaSupport.ask shows where MATLAB has none. Tested here, beside the
// tour's and the ribbon's pages, because this is where the repository's
// jsdom lives.
//
// Run with: npm test (or node test_java.mjs), from src/webtree.
import { JSDOM } from 'jsdom'
import fs from 'fs'
import assert from 'assert'
import { fileURLToPath } from 'url'
import path from 'path'

const here = path.dirname(fileURLToPath(import.meta.url))
const html = fs.readFileSync(path.join(here, '..', 'JavaSupport.html'), 'utf8')
const { window } = new JSDOM(html, { runScripts: 'dangerously' })
const $ = (id) => window.document.getElementById(id)

const listeners = {}
const sent = []
const component = {
    Data: { stage: 'ask', detail: '' },
    addEventListener: (name, fn) => { listeners[name] = fn },
    sendEventToMATLAB: (name) => sent.push(name)
}
window.setup(component)
const show = (data) => {
    component.Data = data
    listeners.DataChanged()
}
const arrowOn = () => ['installPointer', 'closePointer'].filter((id) => $(id).classList.contains('shown'))

// At first: step 1 is the one to do, and the arrow taps its button.
assert.strictEqual($('step1').className, 'current')
assert.strictEqual($('step2').className, '')
assert.deepStrictEqual(arrowOn(), ['installPointer'])
assert.ok($('installPointer').querySelector('svg .arrow'))
assert.strictEqual($('install').disabled, false)

// The buttons tell MATLAB.
$('install').click()
$('continue').click()
$('close').click()
assert.deepStrictEqual(sent, ['install', 'continue', 'close'])

// MathWorks' installer is open: step 1 done, step 2 is the one to do, with
// what to press in the installer, and the arrow moves to Close.
show({ stage: 'installer', detail: '' })
assert.strictEqual($('step1').className, 'done')
assert.strictEqual($('step2').className, 'current')
assert.ok($('viaInstaller').classList.contains('shown'))
assert.ok(!$('viaPage').classList.contains('shown'))
assert.strictEqual($('install').disabled, true, 'Installing once is enough.')
assert.deepStrictEqual(arrowOn(), ['closePointer'])
assert.ok(!$('detail').classList.contains('shown'))

// The installer could not be fetched: the page is open in the browser
// instead, step 2 says how to go on from there, and why.
show({ stage: 'page', detail: 'Could not connect.' })
assert.ok($('viaPage').classList.contains('shown'))
assert.ok(!$('viaInstaller').classList.contains('shown'))
assert.ok($('detail').classList.contains('shown'))
assert.strictEqual($('detail').textContent, 'Why: Could not connect.')

console.log('test_java: all Java guide checks passed')
