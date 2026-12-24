// Builds docs/index.html, the browser demo: try.template.html plus the compiled
// MoonBit engine (moon build --target js --release). No network, no storage.
const fs = require("node:fs")
const read = p => fs.readFileSync(p, "utf8")
const code = read("_build/js/release/build/mousecheck.js").split("//# sourceMappingURL")[0]
const html = read("try.template.html").replace("__MOON__", () => code)
if (/C:[\\/]|Users[\\/]|sourceMappingURL/i.test(html)) throw Error("Unexpected build metadata")
fs.mkdirSync("docs", { recursive: true })
fs.writeFileSync("docs/index.html", html)
