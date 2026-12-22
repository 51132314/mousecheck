// Invoke the built executable through its real stdin/pipe/stdout route.
// --offline isolates the pipe and state, disables network and exits after 14s.
const {spawn,spawnSync}=require('node:child_process')
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),os=require('node:os')
const binary=path.resolve(process.argv[2]||path.join(__dirname,'TinyTodo.exe'))
const dir=fs.mkdtempSync(path.join(os.tmpdir(),'mousecheck-win-'))
const exe=path.join(dir,'mousecheck.exe'), snapshot=path.join(dir,'offline-example.xml')
fs.copyFileSync(binary,exe)
const wait=ms=>new Promise(r=>setTimeout(r,ms))
function send(kind,text,again=false){
  const user=kind==='UserPromptSubmit'
  const data={session_id:'demo-window',turn_id:'fixture-1',hook_event_name:kind,stop_hook_active:again,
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
  }finally{
    await done
    for(const file of [snapshot,exe])if(fs.existsSync(file))fs.unlinkSync(file)
    if(!fs.readdirSync(dir).length)fs.rmdirSync(dir)
  }
}
main().catch(e=>{console.error(e);process.exitCode=1})
