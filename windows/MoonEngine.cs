using System;
using System.Collections.Generic;
using System.Linq;
using System.IO;
using System.Text;
using System.Diagnostics;
using System.Reflection;
using System.Web.Script.Serialization;

partial class Tiny {
    // The release build embeds the exact same compiled module as the headless hook.
    // The only executable input is the build resource. Message data is base64 JSON.
    static string NodePath(){
        foreach(var root in new[]{Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
            Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86)}){
            var path=Path.Combine(root,"nodejs","node.exe");
            if(File.Exists(path))return path;
        }
        return null;
    }
    static byte[] compiledEngine;
    static int engineCalls;
    // Only the first frame contains executable code, loaded from this assembly.
    // All later frames contain JSON passed as data to the same MoonBit export.
    const string runnerScript =
        "const r=require('node:readline').createInterface({input:process.stdin});"+
        "let live;r.on('line',s=>{if(!live){const ctx={exports:{}};"+
        "require('node:vm').runInNewContext(Buffer.from(s,'base64').toString('utf8'),ctx);"+
        "live=ctx.exports.live;if(typeof live!=='function')process.exit(2);return;}"+
        "const out=live(Buffer.from(s,'base64').toString('utf8'));"+
        "process.stdout.write(Buffer.from(out).toString('base64')+'\\n');});";
    static Process engineWorker;
    static readonly object engineGate=new object();
    static void CloseCore(){
        if(engineWorker==null)return;
        try{engineWorker.StandardInput.Close();}catch{}
        try{if(!engineWorker.WaitForExit(500))engineWorker.Kill();}catch{}
        engineWorker.Dispose();engineWorker=null;
    }
    static void StartCore(){
        var path=NodePath();
        if(path==null)throw new InvalidOperationException("Node.js 20+ required");
        if(compiledEngine==null){
            using(var resource=Assembly.GetExecutingAssembly().GetManifestResourceStream("mousecheck.cjs"))
            using(var ms=new MemoryStream()){resource.CopyTo(ms);compiledEngine=ms.ToArray();}
        }
        var info=new ProcessStartInfo(path,"--input-type=commonjs -e \""+runnerScript+"\""){
            UseShellExecute=false,CreateNoWindow=true,RedirectStandardInput=true,
            RedirectStandardOutput=true,RedirectStandardError=true,StandardOutputEncoding=Encoding.UTF8,
            WorkingDirectory=Path.GetDirectoryName(path)};
        info.EnvironmentVariables.Remove("NODE_OPTIONS");info.EnvironmentVariables.Remove("NODE_PATH");
        info.EnvironmentVariables.Remove("NODE_V8_COVERAGE");
        engineWorker=Process.Start(info);
        engineWorker.BeginErrorReadLine();
        engineWorker.StandardInput.WriteLine(Convert.ToBase64String(compiledEngine));
        engineWorker.StandardInput.Flush();
    }
    static Dictionary<string,object> RunCore(object request){
        lock(engineGate){
            var js=new JavaScriptSerializer{MaxJsonLength=4194304};
            var data=Convert.ToBase64String(Encoding.UTF8.GetBytes(js.Serialize(request)));
            try{
                if(engineWorker==null||engineWorker.HasExited){CloseCore();StartCore();}
                engineWorker.StandardInput.WriteLine(data);engineWorker.StandardInput.Flush();
                var read=engineWorker.StandardOutput.ReadLineAsync();
                if(!read.Wait(4000)||String.IsNullOrEmpty(read.Result))throw new InvalidDataException();
                var result=js.Deserialize<Dictionary<string,object>>(Encoding.UTF8.GetString(Convert.FromBase64String(read.Result)));
                if(Field(result,"engine")!="mousecheck/moonbit")throw new InvalidDataException();
                engineCalls++;return result;
            }catch{CloseCore();throw;}
        }
    }

    static IEnumerable<Dictionary<string,object>> CoreRows(Dictionary<string,object> state){
        return ((System.Collections.IEnumerable)state["rows"]).Cast<Dictionary<string,object>>();
    }
    static object CoreRow(Item item){
        return new{id=item.key,title=item.title,manual=item.manual,held=item.hold,follow=item.follow};
    }
    // The same live operation handles plain user events and task revisions.
    bool CaptureInCore(string sid,string text){
        if((smart&&CustomGuide)||(!smart&&(Edited(0)||Edited(1))))return false;
        var open=ForSession(sid).Where(t=>!t.cancelled&&!t.done).ToArray();
        var output=RunCore(new{role="user",text,rows=open.Select(CoreRow).ToArray(),conservative=true});
        if(!object.Equals(output["changed"],true))return false;
        foreach(var r in CoreRows(output)){
            var item=open.FirstOrDefault(t=>t.key==Field(r,"id"));
            var title=Field(r,"title");
            if(item==null){AddAuto(sid,title,title);continue;}
            if(item.manual||item.hold)continue;
            if(Field(r,"status")=="cancelled")item.cancelled=true;
            else if(item.title!=title){item.title=title;item.original=text;item.sign=Flat(text);}
        }
        return true;
    }
    // Legacy UI rules and model answers are proposals. Revert tentative matches
    // before calling the engine; only accepted evidence can close an unlocked row.
    void CommitReceipts(string sid,string text,Item[] candidates){
        var open=candidates.Where(i=>!i.removed&&!i.cancelled&&!i.hold&&!i.manual&&i.session==sid).ToArray();
        if(open.Length==0)return;
        var hints=open.Where(t=>t.done).Select(t=>new{id=t.key,proof=t.proof}).ToArray();
        foreach(var t in open){if(t.done){t.done=false;t.proof="";}}
        bool custom=smart?CustomGuide:Edited(2);
        var state=RunCore(new{role="assistant",text,rows=open.Select(CoreRow).ToArray(),hints,custom,notify=false});
        foreach(var r in CoreRows(state)){
            var hit=open.FirstOrDefault(t=>t.key==Field(r,"id"));
            if(hit==null||Field(r,"status")!="done"||Field(r,"proof")=="")continue;
            hit.done=true;hit.proof=Field(r,"proof");
        }
    }
    string Review(string sid,string text,bool repeated){
        var state=RunCore(new{role="review",text,armed=watching.Contains(sid),sent=returned.Contains(sid),
            continued=repeated,paused=paused.Contains(sid)||hiddenGroups.Contains(sid)||sid=="",
            rows=ForSession(sid).Where(i=>!i.done&&!i.cancelled).Select(CoreRow).ToArray()});
        switch(Field(state,"decision")){
            case "block":
                returned.Add(sid);ReviewNotice(sid,"已提醒 AI 核对");
                return json.Serialize(new{decision="block",reason=Field(state,"reason")});
            case "wait":ReviewNotice(sid,"待确认 · 保留待办");break;
            case "once":ReviewNotice(sid,"已提醒一次 · 仍有待办");break;
            default:reviewNotes.Remove(sid);break;
        }
        return "{}";
    }
}
