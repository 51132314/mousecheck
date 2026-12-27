const fs = require('node:fs')
// The same reading as the Windows window (checklist.mbt).
const {checklist:audit,checklist_report:report} = require('./_build/js/debug/build/mousecheck.js')
const flags = new Set(process.argv.slice(2).filter(s=>s.startsWith('--')))
const files = process.argv.slice(2).filter(s=>!s.startsWith('--'))
function run(){
  if(files.length>1 || [...flags].some(x=>!['--strict','--json','--jsonl'].includes(x)))
    throw Error('usage: node check.cjs [file] [--jsonl] [--json] [--strict]')
  const input=fs.readFileSync(files[0]||0,'utf8').replace(/^\uFEFF/,'')
  const groups=new Map()
  if (!flags.has('--jsonl')) groups.set('default',input)
  else for(const [i,line] of input.split(/\r?\n/).entries()){
    if (!line.trim()) continue
    let event
    try{event=JSON.parse(line)}catch{throw Error('Invalid JSON at row '+(i+1))}
    if(!event || typeof event.session!=='string'||!event.session.trim()||typeof event.text!=='string'||!['user','assistant'].includes(event.role))
      throw Error('Expected session, role and text at row '+(i+1))
    // A string inside a user event cannot become a separate assistant event.
    const safe=event.text.replace(/[\r\n]+/g,'；')
    groups.set(event.session,(groups.get(event.session)||'')+event.role+':'+safe+'\n')
  }
  const reports=[]
  let incomplete=false
  for(const [session,chat] of groups){
    const result=JSON.parse(report(chat))
    reports.push({session,...result})
    incomplete ||= result.open>0
    if(!flags.has('--json')){
      if(flags.has('--jsonl'))console.log('['+JSON.stringify(session)+']')
      console.log(audit(chat))
    }
  }
  if(flags.has('--json'))console.log(JSON.stringify(reports,null,2))
  if(flags.has('--strict')&&incomplete)process.exitCode=1
}
try{run()}catch(e){console.error(e.message);process.exitCode=2}
