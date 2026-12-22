const fs=require('node:fs'),assert=require('node:assert/strict'),path=require('node:path')
const {spawnSync}=require('node:child_process')
const dir=fs.mkdtempSync(path.join(require('node:os').tmpdir(),'mousecheck-'))
function event(session,turn,role,text,repeated=false) {
  const payload={session_id:session,turn_id:turn,hook_event_name:role,stop_hook_active:repeated}
  payload[role==='Stop'?'last_assistant_message':'prompt']=text
  const run=spawnSync(process.execPath,[path.join(__dirname,'hook.cjs')],{
    input:JSON.stringify(payload),encoding:'utf8',env:{...process.env,MOUSECHECK_STATE:dir}})
  assert.equal(run.status,0);assert.equal(run.stderr,'')
  return JSON.parse(run.stdout)
}
function rows(s) {
  return fs.readdirSync(dir).map(f=>JSON.parse(fs.readFileSync(path.join(dir,f),'utf8'))).find(state=>state.session===s).rows
}
try {
  event('alpha','1','UserPromptSubmit','1. 添加搜索按钮 2. 导出 CSV')
  assert.equal(rows('alpha').length,2)
  console.log('01',rows('alpha').map(t=>t.title))
  event('beta','2','UserPromptSubmit','修改标题')
  event('alpha','3','UserPromptSubmit','第二项改成导出 PDF')
  assert.equal(rows('alpha')[1].title,'导出 PDF')
  assert.deepEqual(event('alpha','1','Stop','已完成：导出 PDF'),{})
  console.log('02',rows('alpha').map(t=>t.title))
  const response=event('alpha','3','Stop','已完成：添加搜索按钮\n导出 PDF 还没做好。')
  assert.equal(response.decision,'block')
  assert.ok(response.reason.includes('导出 PDF')&&!response.reason.includes('搜索按钮')&&!response.reason.includes('修改标题'))
  console.log('03',response.decision,rows('alpha').filter(t=>t.status==='open').map(t=>t.title))
  assert.deepEqual(event('alpha','3','Stop','仍在处理。',true),{})
  assert.deepEqual(event('alpha','3','Stop','已完成：导出 PDF',true),{})
  assert.ok(rows('alpha').every(t=>t.status==='done'&&t.proof))
  assert.equal(rows('beta')[0].status,'open')
  console.log('04',rows('alpha').map(t=>[t.status,t.proof]))
  assert.deepEqual(event('beta','2','Stop','需要你授权后才能操作。'),{})
  event('beta','4','UserPromptSubmit','暂停')
  assert.deepEqual(event('beta','4','Stop','尚未修改标题。'),{})
  event('gamma','1','UserPromptSubmit','保存了！')
  assert.deepEqual(rows('gamma'),[])
  event('gamma','1','Stop','我建议把工具栏迁移到新版。')
  event('gamma','2','UserPromptSubmit','……')
  event('gamma','2','Stop','抱歉，我错了。')
  event('gamma','3','UserPromptSubmit','你倒是做啊？')
  assert.equal(rows('gamma')[0].title,'把工具栏迁移到新版')
  assert.equal(event('gamma','3','Stop','我现在继续。').decision,'block')
  assert.deepEqual(event('gamma','3','Stop','工具栏已经迁移到新版。',true),{})
  assert.equal(rows('gamma')[0].status,'done')
  event('gamma','4','UserPromptSubmit','又没记也没催')
  assert.equal(rows('gamma').length,3)
  assert.equal(event('gamma','4','Stop','查明了待办漏记的原因。').decision,'block')
  assert.equal(rows('gamma')[1].status,'done')
  assert.equal(rows('gamma')[2].status,'open')
  assert.deepEqual(event('gamma','4','Stop','已查明待办未自动催办的原因。',true),{})
  assert.ok(rows('gamma').every(t=>t.status==='done'&&t.proof))
  console.log('PASS MoonBit hook: fresh processes, edits, stale turns, evidence, isolation, wait and one retry')
}finally{
  for(const name of fs.readdirSync(dir))if(/^[0-9a-f]{64}\.json$/.test(name))fs.unlinkSync(path.join(dir,name))
  fs.rmdirSync(dir)
}
