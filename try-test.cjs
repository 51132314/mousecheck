// Plays the browser demo's own example through its own script, with a small
// stand-in for the page, and checks what the visitor would see.
const fs = require("node:fs"), assert = require("node:assert/strict"), vm = require("node:vm")
const html = fs.readFileSync("docs/index.html", "utf8")
assert.ok(!/<script[^>]+src=|<(?:link|img)[^>]+(?:href|src)="https?:|fetch\(|XMLHttpRequest|localStorage/.test(html), "self-contained, no storage")
assert.ok(fs.existsSync("docs/mouse.png"), "mouse icon next to the page")
const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m => m[1])
assert.equal(scripts.length, 2)
class Node { constructor(id) { this.id = id; this.children = []; this.textContent = ''; this.className = ''; this.value = ''; this.disabled = false; this.handlers = {} }
  append(...k) { this.children.push(...k) } replaceChildren(...k) { this.children = k } remove() { this.removed = true }
  addEventListener(t, f) { this.handlers[t] = f } set scrollTop(v) {} get scrollHeight() { return 0 } }
const nodes = {}
const document = { getElementById: id => nodes[id] ??= new Node(id), createElement: t => new Node(t), createTextNode: t => ({ text: t }) }
const timers = []
const ctx = vm.createContext({ document, matchMedia: () => ({ matches: false }), setTimeout: f => timers.push(f), JSON, Promise, console })
vm.runInContext(scripts.join("\n"), ctx)
const text = n => n.text ?? [n.textContent, ...(n.children || []).map(text)].join('')
const play = nodes.play.handlers.click
play()
const step = async () => { await Promise.resolve(); const f = timers.shift(); if (f) f(); await Promise.resolve() }
;(async () => {
  const seen = []
  for (let i = 0; i < 4; i++) { await step(); seen.push(text(nodes.verdict)) }
  const tasks = nodes.tasks.children.map(li => li.className + ':' + li.children[1].textContent)
  assert.match(seen[0], /记下了 2 条/)
  assert.match(seen[2], /别漏了拦下了 AI/)
  assert.ok(nodes.log.children.some(m => m.className === 'msg nudge' && text(m).includes('导出 PDF')), 'nudge names the missing task')
  assert.deepEqual(tasks, ['done:给首页加一个搜索框', 'done:导出 PDF'])
  assert.match(seen[3], /补做完了/)
  console.log('browser demo: example recorded, nudged once, both tasks checked')
})().catch(e => { console.error(e); process.exit(1) })
