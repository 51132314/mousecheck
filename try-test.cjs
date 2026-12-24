// Plays the browser demo's own example through its own script, with a small
// stand-in for the page, and checks what the visitor would see.
const fs = require("node:fs"), assert = require("node:assert/strict"), vm = require("node:vm")
const html = fs.readFileSync("docs/index.html", "utf8")
assert.ok(!/<script[^>]+src=|<(?:link|img)[^>]+(?:href|src)="https?:|fetch\(|XMLHttpRequest|localStorage/.test(html), "self-contained, no storage")
assert.ok(fs.existsSync("docs/mouse.png"), "mouse icon next to the page")
const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m => m[1])
assert.equal(scripts.length, 2)
class Node { constructor(id) { this.id = id; this.children = []; this.textContent = ''; this.className = ''; this.value = ''; this.disabled = false; this.hidden = false; this.handlers = {}; this.attrs = {} }
  append(...k) { this.children.push(...k) } replaceChildren(...k) { this.children = k } remove() { this.removed = true }
  setAttribute(k, v) { this.attrs[k] = v } addEventListener(t, f) { this.handlers[t] = f } set scrollTop(v) {} get scrollHeight() { return 0 } }
const nodes = {}
const document = { getElementById: id => nodes[id] ??= new Node(id), createElement: t => new Node(t), createElementNS: (ns, t) => new Node(t), createTextNode: t => ({ text: t }) }
const timers = []
const ctx = vm.createContext({ document, matchMedia: () => ({ matches: false }), setTimeout: f => timers.push(f), JSON, Promise, console, String, Set })
vm.runInContext(scripts.join("\n"), ctx)
const text = n => n.text ?? [n.textContent, ...(n.children || []).map(text)].join('')
const play = nodes.play.handlers.click
play()
const step = async () => { await Promise.resolve(); const f = timers.shift(); if (f) f(); await Promise.resolve() }
;(async () => {
  const status = []
  for (let i = 0; i < 6; i++) { await step(); status.push(nodes.verdict.textContent) }
  const lines = nodes.log.children.map(l => l.className + ':' + text(l).slice(0, 18))
  assert.equal(status[0], '已处理 0 / 2', 'two tasks recorded')
  assert.ok(lines.some(l => l.startsWith('line step')), 'work steps shown in the terminal')
  assert.equal(status[3], '已提醒 AI 核对', 'stopped early, reminded once')
  const nudge = nodes.log.children.find(l => l.className === 'line nudge')
  assert.ok(nudge && text(nudge).includes('把导出改成 CSV') && !text(nudge).includes('搜索框」'), 'reminder names only the missing task')
  assert.equal(status[5], '都处理好啦', 'all done after the follow-up')
  const closed = nodes.closed.children.map(li => li.className.split(' ')[0] + ':' + li.children[1].textContent)
  assert.deepEqual(closed, ['done:给首页加一个搜索框', 'done:把导出改成 CSV'])
  assert.equal(text(nodes.fold), '已完成 2 项')
  assert.equal(nodes.tasks.children.length, 0)
  console.log('browser demo: example recorded, nudged once, both tasks checked')
})().catch(e => { console.error(e); process.exit(1) })
