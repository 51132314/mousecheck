const fs = require('node:fs')
const {audit} = require('./_build/js/debug/build/mousecheck.js')
const report = audit(fs.readFileSync(process.argv[2] || 0,'utf8'))
console.log(report)
if (process.argv.includes('--strict') && /^待办\t/m.test(report)) process.exitCode = 1
