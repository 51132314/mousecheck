// Transport only. A per-session lock serializes independent hook invocations.
// The MoonBit module owns input validation, state transitions and the response.
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const {createHash} = require('node:crypto')
const local = path.join(__dirname,'mousecheck.cjs')
const core = require(fs.existsSync(local) ? local : './_build/js/release/build/mousecheck.js')
function deliver(raw) {
  const { session_id: sid } = JSON.parse(raw)
  if (typeof sid !== 'string'||!sid||sid.length>180) return {}
  const dir = process.env.MOUSECHECK_STATE || path.join(os.homedir(),'.mousecheck','sessions')
  fs.mkdirSync(dir,{recursive:true,mode:0o700})
  const file=path.join(dir,createHash('sha256').update(sid).digest('hex')+'.json')
  const lock=file+'.lock'
  for(let n=0;;n++) {
    try {fs.mkdirSync(lock);break}
    catch(e) {
      if(e.code!=='EEXIST'||n>=100)throw e
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)),0,0,20)
    }
  }
  const tmp=path.join(lock,'next.json')
  try{
    const before=fs.existsSync(file)?fs.readFileSync(file,'utf8'):'{}'
    const result=JSON.parse(core.hook(raw,before,Date.now()))
    if(!result.state)return {}
    fs.writeFileSync(tmp,JSON.stringify(result.state),{flag:'wx',mode:0o600})
    fs.renameSync(tmp,file)
    return result.response
  }finally{
    if(fs.existsSync(tmp))fs.unlinkSync(tmp)
    fs.rmdirSync(lock)
  }
}
try{console.log(JSON.stringify(deliver(fs.readFileSync(0,'utf8'))))}
catch{console.error('mousecheck: no action; unable to process event or save state');console.log('{}')}
