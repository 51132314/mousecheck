const fs=require("node:fs")
const read=p=>fs.readFileSync(p,"utf8")
const code=read("_build/js/debug/build/mousecheck.js").split("//# sourceMappingURL")[0]
const html=read("demo.template.html").replace("__EXAMPLE__",()=>read("examples/demo.txt").trim()).replace("__MOON__",()=>code)
if(/C:[\\/]|Users[\\/]|sourceMappingURL/i.test(html)) throw Error("Unexpected build metadata")
fs.writeFileSync("_build/mousecheck.html",html)
