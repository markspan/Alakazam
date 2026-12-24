// jsdom test of the guided tour's page (src/Demo/AlakazamTour.html), which
// AlakazamTour.m fills with one step at a time. Not part of the tree's
// bundle: the page is hand-written and loaded as it is, and tested here
// because this is where the repository's jsdom lives, as test_ribbon.mjs.
//
// Run with: npm test (or node test_tour.mjs), from src/webtree.
import { JSDOM } from 'jsdom'
import fs from 'fs'
import assert from 'assert'
import { fileURLToPath } from 'url'
import path from 'path'

const here = path.dirname(fileURLToPath(import.meta.url))
const html = fs.readFileSync(path.join(here, '..', 'Demo', 'AlakazamTour.html'), 'utf8')
const { window } = new JSDOM(html, { runScripts: 'dangerously' })
const doc = window.document
const $ = (id) => doc.getElementById(id)

// A step as AlakazamTour.render sends it.
const step = (changes) => Object.assign({
    tour: 'Luck ch. 2: one participant',
    index: 5,
    count: 13,
    title: 'High-pass filter',
    text: 'Press **Filter** on the **Tools** tab.\n\nRead *Applied ERP Data Analysis*, and `BDF_N400.txt`.',
    status: '',
    statusKind: '',
    busy: false,
    pointing: true,
    guide: true
}, changes)
const listeners = {}
const sent = []
const component = {
    Data: step({}),
    addEventListener: (name, fn) => { listeners[name] = fn },
    sendEventToMATLAB: (name, payload) => sent.push({ name, payload })
}
window.setup(component)
const show = (changes) => {
    component.Data = step(changes)
    listeners.DataChanged()
}
const texts = (selector) => [...doc.querySelectorAll(selector)].map((e) => e.textContent)
const mood = () => $('tourGuide').getAttribute('data-mood')
const act = () => $('tourGuide').getAttribute('data-act')
const settle = () => $('tourGuide').removeAttribute('data-act')   // as if the act had ended
const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

// The guide jumps up into the window as the tour opens.
assert.strictEqual(act(), 'enter')

// The step is headed as a section of the manual: its number, then its title.
assert.strictEqual($('tourEyebrow').textContent, 'Luck ch. 2: one participant')
assert.strictEqual($('tourNum').textContent, '5')
assert.strictEqual($('tourTitle').textContent, 'High-pass filter')
assert.strictEqual($('tourCounter').textContent, 'Step 5 of 13')
assert.ok(Math.abs(parseFloat($('tourProgressBar').style.width) - 100 * 5 / 13) < 0.01)

// The text: a paragraph for each, with the manual's three marks.
assert.strictEqual(doc.querySelectorAll('#tourText p').length, 2)
assert.deepStrictEqual(texts('#tourText strong'), ['Filter', 'Tools'])
assert.deepStrictEqual(texts('#tourText em'), ['Applied ERP Data Analysis'])
assert.deepStrictEqual(texts('#tourText code'), ['BDF_N400.txt'])

// Nothing inside code is emphasis, and a text is never HTML.
show({ text: 'Type `a*b*c` and **press** it; a <b>tag</b> & all.' })
assert.deepStrictEqual(texts('#tourText code'), ['a*b*c'])
assert.deepStrictEqual(texts('#tourText em'), [])
assert.deepStrictEqual(texts('#tourText strong'), ['press'])
assert.strictEqual(doc.querySelectorAll('#tourText b').length, 0)
assert.ok($('tourText').textContent.includes('a <b>tag</b> & all.'))

// A link: https only, its address with ( and ) written %28 and %29; a click
// asks MATLAB to open it in the browser, and the page itself goes nowhere.
const chapter = 'https://socialsci.libretexts.org/Bookshelves/Applied_%28Luck%29/02%3A_One_Participant'
show({ text: 'Keep [the chapter](' + chapter + ') open, *not* [this](http://example.com) or [that](javascript:alert(1)).' })
const links = [...doc.querySelectorAll('#tourText a.tourLink')]
assert.deepStrictEqual(links.map((a) => a.textContent), ['the chapter'])
assert.strictEqual(links[0].getAttribute('data-url'), chapter)
assert.deepStrictEqual(texts('#tourText em'), ['not'], 'Emphasis still works beside a link.')
assert.ok($('tourText').textContent.includes('[this](http://example.com)'), 'Not https: left as text.')
sent.length = 0
links[0].click()
assert.deepStrictEqual(JSON.parse(JSON.stringify(sent)), [{ name: 'link', payload: { url: chapter } }])

// Next pulses when a step has been read for a while with nothing running;
// new data starts the wait again, and a running step has no pulse.
window.TOUR_NUDGE_MS = 40
show({ index: 4 })
assert.ok(!$('tourNext').classList.contains('nudge'))
await wait(80)
assert.ok($('tourNext').classList.contains('nudge'), 'Where to click, after a while.')
show({ index: 4, busy: true })
assert.ok(!$('tourNext').classList.contains('nudge'))
await wait(80)
assert.ok(!$('tourNext').classList.contains('nudge'), 'Not while a step runs.')
window.TOUR_NUDGE_MS = 12000
show({ index: 5 })
sent.length = 0

// The buttons: Back is off on the first step, Next is Finish on the last,
// and nothing can be pressed while a step runs.
show({ index: 1 })
assert.strictEqual($('tourBack').disabled, true)
assert.strictEqual($('tourNext').disabled, false)
show({ index: 13 })
assert.strictEqual($('tourNext').textContent, 'Finish')
show({ index: 6 })
assert.strictEqual($('tourNext').textContent, 'Next')
$('tourNext').click()
$('tourBack').click()
assert.deepStrictEqual(sent.map((e) => e.name), ['next', 'back'])
sent.length = 0
show({ busy: true })
assert.ok(['tourNext', 'tourBack', 'tourEnd'].every((id) => $(id).disabled))
$('tourNext').click()
$('tourEnd').click()
assert.deepStrictEqual(sent, [], 'Nothing is sent while a step runs.')

// A note on the step is a callout, coloured by its kind; none, no callout.
show({})
assert.ok(!$('tourStatus').classList.contains('shown'))
show({ status: 'This step made nothing.', statusKind: 'problem' })
assert.ok($('tourStatus').classList.contains('shown'))
assert.ok($('tourStatus').classList.contains('problem'))
assert.strictEqual($('tourStatus').textContent, 'This step made nothing.')
show({ status: 'You have done this step already.', statusKind: 'done' })
assert.ok($('tourStatus').classList.contains('done'))
show({})
assert.ok(!$('tourStatus').classList.contains('shown'), 'The next step starts without the note.')

// The guide follows what the tour is doing; the first that applies.
show({ busy: true, status: 'x', statusKind: 'problem' })
assert.strictEqual(mood(), 'wait', 'A dialog is open: it waits.')
show({ status: 'x', statusKind: 'problem' })
assert.strictEqual(mood(), 'puzzled')
show({ status: 'x', statusKind: 'done' })
assert.strictEqual(mood(), 'cheer')
show({ index: 13, pointing: false })
assert.strictEqual(mood(), 'wave', 'The last step: goodbye.')
show({ pointing: true })
assert.strictEqual(mood(), 'point', 'A step that outlines a button: it points at the ribbon.')
show({ pointing: false })
assert.strictEqual(mood(), 'idle')

// A new step: one hop, for a moment. The same step drawn again: none.
show({ index: 7, pointing: false })
assert.strictEqual(act(), 'hop')
await wait(600)
assert.strictEqual(act(), null, 'An act ends by itself.')
show({ index: 7, pointing: false, status: '' })
assert.strictEqual(act(), null)

// Fidgets, when nothing else is going on: one of its own when idle, a zap
// of the wand when pointing, none while a dialog is open or an act plays.
assert.strictEqual(window.tourGuideFidget(0), 'look')
assert.strictEqual(act(), 'look')
assert.strictEqual(window.tourGuideFidget(1), null, 'One act at a time.')
settle()
assert.strictEqual(window.tourGuideFidget(3), 'twirl')
settle()
show({ index: 7, pointing: true })
assert.strictEqual(window.tourGuideFidget(), 'zap')
settle()
show({ index: 7, busy: true })
assert.strictEqual(window.tourGuideFidget(), null)

// Hidden by the setting, or by its own button, which tells MATLAB; hidden,
// it plays nothing.
show({ guide: false })
assert.ok($('tourGuide').classList.contains('hidden'))
assert.strictEqual(window.tourGuideFidget(0), null)
show({ guide: true })
assert.ok(!$('tourGuide').classList.contains('hidden'))
sent.length = 0
$('tourGuideHide').click()
assert.ok($('tourGuide').classList.contains('hidden'))
// (Through JSON: the payload is the page's object, from jsdom's realm.)
assert.deepStrictEqual(JSON.parse(JSON.stringify(sent)), [{ name: 'guide', payload: { show: false } }])

// End tour, and Finish on the last step: the guide jumps out of sight
// first, and MATLAB is told when it has gone.
show({ index: 6, guide: true, pointing: false })
sent.length = 0
$('tourEnd').click()
assert.strictEqual(act(), 'exit')
assert.deepStrictEqual(sent, [], 'Not yet: it is jumping out.')
assert.ok(['tourNext', 'tourBack', 'tourEnd'].every((id) => $(id).disabled))
await wait(600)
assert.deepStrictEqual(sent.map((e) => e.name), ['end'])
show({ index: 13, pointing: false })
sent.length = 0
$('tourNext').click()
assert.deepStrictEqual(sent, [])
await wait(600)
assert.deepStrictEqual(sent.map((e) => e.name), ['next'], 'Finish is the last Next.')

// A step that offers a choice: its options as radio buttons below the text,
// the one picked marked; a click on another marks it and tells MATLAB. No
// choice, or an empty one as MATLAB sends [], shows none.
const options = () => [...doc.querySelectorAll('#tourChoice button.tourOption')]
const filters = {
    name: 'filter',
    picked: 'fir',
    options: [{ value: 'fir', label: 'Filter: Alakazam\'s own' },
              { value: 'butterworth', label: 'Butterworth: a plugin' }]
}
show({ index: 6, choice: filters })
assert.ok($('tourChoice').classList.contains('shown'))
assert.deepStrictEqual(options().map((b) => b.textContent), ['Filter: Alakazam\'s own', 'Butterworth: a plugin'])
assert.deepStrictEqual(options().map((b) => b.getAttribute('aria-checked')), ['true', 'false'])
sent.length = 0
options()[0].click()
assert.deepStrictEqual(sent, [], 'The option picked already: nothing to tell.')
options()[1].click()
assert.deepStrictEqual(options().map((b) => b.classList.contains('picked')), [false, true])
assert.deepStrictEqual(JSON.parse(JSON.stringify(sent)),
    [{ name: 'choose', payload: { name: 'filter', value: 'butterworth' } }])
show({ index: 6, choice: Object.assign({}, filters, { picked: 'butterworth' }), busy: true })
assert.deepStrictEqual(options().map((b) => b.getAttribute('aria-checked')), ['false', 'true'])
assert.ok(options().every((b) => b.disabled), 'Not while a step runs.')
show({ index: 6, choice: [] })
assert.ok(!$('tourChoice').classList.contains('shown'))
assert.strictEqual(options().length, 0)
show({ index: 6 })
assert.strictEqual(options().length, 0, 'A step without a choice.')

// With no guide to see go, or the system asking for less motion, at once.
show({ index: 6, guide: false })
sent.length = 0
$('tourEnd').click()
assert.deepStrictEqual(sent.map((e) => e.name), ['end'])
window.matchMedia = () => ({ matches: true })
show({ index: 6, guide: true })
sent.length = 0
$('tourEnd').click()
assert.deepStrictEqual(sent.map((e) => e.name), ['end'])
assert.strictEqual(window.tourGuideFidget(0), null, 'Reduced motion: no fidgets either.')

window.close()   // its fidget timer would keep Node running
console.log('test_tour: all tour page checks passed')
