// Runs every example in examples/ through check.cjs and compares the output
// with the .out file next to it.
const {spawnSync}=require('node:child_process')
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict')
const dir=path.join(__dirname,'examples')
const names=fs.readdirSync(dir).filter(f=>/\.(txt|jsonl)$/.test(f))
assert.ok(names.length>=5)
for(const f of names){
  const args=['check.cjs',path.join('examples',f)].concat(f.endsWith('.jsonl')?['--jsonl']:[])
  const r=spawnSync(process.execPath,args,{encoding:'utf8',cwd:__dirname})
  assert.equal(r.status,0,f+': '+r.stderr)
  const want=fs.readFileSync(path.join(dir,f.replace(/\.(txt|jsonl)$/,'.out')),'utf8')
  assert.equal(r.stdout,want,f)
}
console.log('examples: '+names.length+' conversations give the expected checklists')
