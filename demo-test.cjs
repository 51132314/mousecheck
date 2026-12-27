const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict')
const src=fs.readFileSync('_build/mousecheck.html','utf8')
const box=()=>({children:[],setAttribute(){},append(...xs){this.children.push(...xs)},replaceChildren(){this.children=[]}})
const nodes={chat:{value:src.split('spellcheck="false">')[1].split('</textarea>')[0]}}
const document={getElementById(id){return nodes[id]??=box()},createTextNode:t=>t,createElement:box}
vm.runInNewContext(src.split('<script>')[1].split('</script>')[0],{document})
assert.equal(nodes.tasks.children.length,4)
assert.equal(nodes.tasks.children[0].children[1],'导出 CSV')
nodes.finish.onclick()
assert.equal(nodes.progress.value,4)
nodes.reset.onclick()
assert.equal(nodes.progress.value,3)
nodes.chat.value='用户：保存文件\n助手：暂未保存文件'
nodes.chat.oninput()
assert.equal(nodes.progress.value,0)
console.log('demo: initial, finish, reset, edit passed')
nodes.reset.onclick()
nodes.step.value=1
nodes.step.oninput()
assert.equal(nodes.progress.value,0)
assert.equal(nodes.tasks.children.length,3)
nodes.step.value=2
nodes.step.oninput()
assert.equal(nodes.progress.value,2)
nodes.filter.onclick()
assert.equal(nodes.tasks.children.length,1)
nodes.filter.onclick()
assert.equal(nodes.tasks.children.length,3)
console.log("timeline and filter passed")
nodes.chat.value='用户：1. 标题居中 2. 加一个搜索框\n用户：搜索框不要了\n助手：标题已经居中。'
nodes.chat.oninput()
assert.deepEqual(nodes.tasks.children.map(li=>li.children[0].textContent+' '+li.children[1]),['完成 标题居中','取消 加一个搜索框'])
console.log('cancelled items show as 取消')
