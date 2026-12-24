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

    internal static Dictionary<string,object> Engine(object request){return RunCore(request);}
    internal static string EngineText(object request,string field){return Field(RunCore(request),field);}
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
            if(item==null){
                AddAuto(sid,title,title,"本机规则",text.Length<=240&&!text.Contains("\n")?text:title);continue;
            }
            if(item.manual||item.hold)continue;
            if(Field(r,"status")=="cancelled")item.cancelled=true;
            else if(item.title!=title){item.title=title;item.original=text;item.sign=Flat(text);}
        }
        return true;
    }
    // Only MoonBit can accept a receipt. Never write a provisional checkmark.
    // The snapshot only lives until the next turn, including a delayed Stop.
    readonly Dictionary<string,Tuple<string,object,bool>> inspections=new Dictionary<string,Tuple<string,object,bool>>();
    readonly Dictionary<string,string> turnTask=new Dictionary<string,string>();
    void Aim(string sid,IEnumerable<Item> items){
        turnTask.Remove(sid);
        var ids=items.Where(t=>!t.hold&&!t.done&&!t.cancelled&&!t.removed).Select(t=>t.key).Distinct().Take(2).ToArray();
        if(ids.Length==1&&turnTask.Count<128)turnTask[sid]=ids[0];
    }
    readonly HashSet<string> stoppedChats=new HashSet<string>();
    bool NeedCorrection(string sid,string text){
        Tuple<string,object,bool> cached;
        return inspections.TryGetValue(sid,out cached)&&cached.Item1==text&&cached.Item3;
    }
    void ApplyResults(string sid,string text,System.Collections.IEnumerable advice,object mistakes=null){
        inspections.Remove(sid);
        string subject;turnObject.TryGetValue(sid,out subject);
        if(!stoppedChats.Contains(sid)&&!(smart?CustomGuide:Edited(0))){
            var plans=RunCore(new{role="commitments",text,subject,rows=items.Where(i=>i.session==sid).Select(i=>new{
                id=i.key,i.title,held=i.hold,status=i.removed||i.cancelled?"cancelled":i.done?"done":"open"}).ToArray()});
            foreach(var plan in NodeList(plans,"plans")){
                if(Field(plan,"id")!="")continue;
                string title=Field(plan,"title");
                AddAuto(sid,title,title,"助手承诺",Field(plan,"quote"));
            }
        }
        var open=ForSession(sid).Where(i=>!i.cancelled&&!i.hold&&!i.done).ToDictionary(i=>i.key);
        if(open.Count==0)return;
        var changes=advice??new object[0];
        var hints=changes.Cast<object>().OfType<Dictionary<string,object>>().Take(50)
            .Where(x=>Field(x,"action")=="done")
            .Select(x=>new{id=Field(x,"id"),proof=Field(x,"quote")}).ToArray();
        bool usingModel=advice!=null;
        bool custom=usingModel?CustomGuide:Edited(2);
        var keywords=custom&&!usingModel?Phrases(ruleWords[2]).ToArray():new string[0];
        string recentId;turnTask.TryGetValue(sid,out recentId);
        var state=RunCore(new{role="assistant",text,subject,rows=open.Values.Select(CoreRow).ToArray(),
            desktop=true,hints,custom,completionWords=keywords,notify=false,mistakes,recentId,stopped=stoppedChats.Contains(sid),customReview=smart?CustomGuide:Edited(0)});
        if(On(state,"armed")&&!stoppedChats.Contains(sid))watching.Add(sid);
        if(inspections.Count<128&&(On(state,"needsCorrection")||On((Dictionary<string,object>)state["assessment"],"seen")))
            inspections[sid]=Tuple.Create(text,state["assessment"],On(state,"needsCorrection"));
        foreach(var r in CoreRows(state)){
            Item hit;
            if(!open.TryGetValue(Field(r,"id"),out hit)||Field(r,"status")!="done"||Field(r,"proof")=="")continue;
            hit.done=true;hit.proof=Field(r,"proof");
        }
    }
    string Review(string sid,string text,bool repeated){
        Tuple<string,object,bool> cached;
        var assessment=inspections.TryGetValue(sid,out cached)&&cached.Item1==text?cached.Item2:null;
        string recentId;turnTask.TryGetValue(sid,out recentId);
        string subject;turnObject.TryGetValue(sid,out subject);
        var state=RunCore(new{role="review",text,subject,assessment,recentId,stopped=stoppedChats.Contains(sid),customReview=smart?CustomGuide:Edited(0),armed=watching.Contains(sid),sent=returned.Contains(sid),
            continued=repeated,paused=paused.Contains(sid)||hiddenGroups.Contains(sid)||sid=="",
            rows=ForSession(sid).Where(i=>!i.done&&!i.cancelled).Select(CoreRow).ToArray()});
        switch(Field(state,"decision")){
            case "block":
                returned.Add(sid);ReviewNotice(sid,On(state,"needsCorrection")?"已提醒 AI 继续跟进":"已提醒 AI 核对");
                return json.Serialize(new{decision="block",reason=Field(state,"reason")});
            case "wait":ReviewNotice(sid,"待确认 · 保留待办");break;
            case "once":ReviewNotice(sid,"已提醒一次 · 仍有待办");break;
            default:reviewNotes.Remove(sid);break;
        }
        return "{}";
    }
    static bool On(Dictionary<string,object> data,string key){
        object value;return data.TryGetValue(key,out value)&&object.Equals(value,true);
    }
    static IEnumerable<Dictionary<string,object>> NodeList(Dictionary<string,object> data,string key){
        return ((System.Collections.IEnumerable)data[key]).Cast<Dictionary<string,object>>();
    }
    static string[] StringList(Dictionary<string,object> data,string key){
        return ((System.Collections.IEnumerable)data[key]).Cast<string>().ToArray();
    }
    static void PanelToggle(ICollection<string> list,string key){
        var state=RunCore(new{role="panel-action",action="toggle",key,values=list.ToArray()});
        var values=StringList(state,"values");
        list.Clear();foreach(var s in values)list.Add(s);
    }
    static void EditCard(Item a,string action,string value=""){
        var next=RunCore(new{role="edit",action,value,a.title,a.done,a.cancelled,a.removed,a.proof,a.manual,held=a.hold,a.follow});
        a.title=Field(next,"title");a.proof=Field(next,"proof");a.done=On(next,"done");a.cancelled=On(next,"cancelled");
        a.removed=On(next,"removed");a.manual=On(next,"manual");a.hold=On(next,"held");a.follow=On(next,"follow");
    }
    Dictionary<string,object> PanelPlan(){
        return RunCore(new{role="panel",current=recentSession,smart,writing,editing=editing==null?"":editing.key,
            headings=!test||showSources,connect=!test&&!isolated&&!trial&&!demo,undo=undo!=null,
            paused=paused.ToArray(),hidden=hiddenGroups.ToArray(),waiting=awaitNew.ToArray(),
            pins=pins.ToArray(),folded=foldedGroups.ToArray(),doneOpen=openDone.ToArray(),
            items=items.Where(a=>!a.removed).Select(a=>new{id=a.key,sid=a.session,a.done,a.cancelled,a.title,a.follow,held=a.hold,
                writer=a.writer,recorded=expanded.Contains(a)?a.LocalTime():"",origin=expanded.Contains(a)?Origin(a.session):"",
                expanded=expanded.Contains(a),original=expanded.Contains(a)?a.original:"",
                proof=expanded.Contains(a)?a.proof:""}).ToArray()});
    }
}
