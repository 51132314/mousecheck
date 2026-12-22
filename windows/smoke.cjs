// Invoke the built executable through its real stdin/pipe/stdout route.
// --offline isolates the pipe and state, disables network and exits after 14s.
const {spawn,spawnSync}=require('node:child_process')
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),os=require('node:os')
const binary=path.resolve(process.argv[2]||path.join(__dirname,'TinyTodo.exe'))
const dir=fs.mkdtempSync(path.join(os.tmpdir(),'mousecheck-win-'))
const exe=path.join(dir,'mousecheck.exe'), snapshot=path.join(dir,'offline-example.xml')
fs.copyFileSync(binary,exe)
const wait=ms=>new Promise(r=>setTimeout(r,ms))
let turn=0
function send(kind,text,again=false){
  const user=kind==='UserPromptSubmit'
  const data={session_id:'demo-window',turn_id:'fixture-'+(user?++turn:turn),hook_event_name:kind,stop_hook_active:again,
    [user?'prompt':'last_assistant_message']:text}
  const p=spawnSync(exe,['--offline','--notify'],{input:JSON.stringify(data),encoding:'utf8',windowsHide:true,timeout:9500})
  assert.equal(p.status,0)
  return JSON.parse(p.stdout.trim()||'{}')
}
async function main(){
  const ui=spawn(exe,['--window','--offline'],{cwd:dir,windowsHide:true,stdio:'ignore'})
  const done=new Promise((resolve,reject)=>{ui.on('close',resolve);ui.on('error',reject)})
  await wait(1800)
  try{
    send('UserPromptSubmit','1. 添加搜索按钮 2. 导出 CSV')
    const response=send('Stop','已完成：添加搜索按钮。导出 CSV 尚未完成。')
    assert.equal(response.decision,'block')
    assert.ok(response.reason.includes('导出 CSV')&&!response.reason.includes('搜索按钮'))
    const saved=()=>fs.readFileSync(snapshot,'utf8')
    assert.equal((saved().match(/done="true"/g)||[]).length,1)
    console.log('01 Windows Stop ->',response.decision,'export only')
    assert.deepEqual(send('Stop','已完成：导出 CSV',true),{})
    assert.equal((saved().match(/done="true"/g)||[]).length,2)
    console.log('02 Windows continuation -> both tasks checked, no further request')
    send('UserPromptSubmit','我已经保存了！')
    assert.deepEqual(send('Stop','我建议把工具栏迁移到新版。'),{})
    assert.equal((saved().match(/<task /g)||[]).length,2)
    send('UserPromptSubmit','……')
    send('Stop','抱歉，我错了。')
    send('UserPromptSubmit','你倒是做啊？')
    const next=send('Stop','我现在继续。')
    assert.equal(next.decision,'block')
    assert.ok(next.reason.includes('工具栏')&&!next.reason.includes('搜索按钮'))
    assert.deepEqual(send('Stop','工具栏已经迁移到新版。',true),{})
    assert.equal((saved().match(/done="true"/g)||[]).length,3)
    console.log('03 Windows status ignored, follow-up armed, one new task completed')
    send('UserPromptSubmit','又没记也没催')
    const partial=send('Stop','查明了待办漏记的原因。')
    assert.equal(partial.decision,'block')
    assert.ok(partial.reason.includes('催办')&&!partial.reason.includes('漏记'))
    assert.deepEqual(send('Stop','已查明待办未自动催办的原因。',true),{})
    assert.equal((saved().match(/done="true"/g)||[]).length,5)
    console.log('04 Windows distinct defects and checkmarks verified')
    send('UserPromptSubmit','1. 修改判断规则的界面 2. 修复待办不打勾')
    const pending=send('Stop','自定义判断规则窗口里的说明文字已更新。查明了自动勾选失败的原因。')
    assert.equal(pending.decision,'block')
    assert.ok(pending.reason.includes('不打勾')&&!pending.reason.includes('界面'))
    assert.equal((saved().match(/done="true"/g)||[]).length,6)
    assert.deepEqual(send('Stop','自动打勾的问题已经修好了。',true),{})
    assert.equal((saved().match(/done="true"/g)||[]).length,7)
    console.log('05 Windows paraphrased results verified, diagnosis kept separate from repair')
  }finally{
    await done
    for(const file of [snapshot,exe])if(fs.existsSync(file))fs.unlinkSync(file)
    if(!fs.readdirSync(dir).length)fs.rmdirSync(dir)
  }
}
main().catch(e=>{console.error(e);process.exitCode=1})
