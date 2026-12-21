using System;
using System.Collections.Generic;
using System.Text.RegularExpressions;
using System.IO;
using System.Linq;
partial class Tiny {
    static bool trial;
    static void TraceTrial(string message){
        if(trial)File.AppendAllText(Path.Combine(folder,"trial-status.txt"),message+Environment.NewLine);
    }
    const string googleNotice="请再核对本轮和中途追加的要求。仅补做已授权、没有取消或暂停、确有遗漏的工作。如果已经完成，请如实简述各项结果，可按“已完成：任务标题”逐行说明。如需批准或无法继续，请说明并停下。";
    readonly Dictionary<string,string> googleSessions=new Dictionary<string,string>();
    static bool GoogleEvent(Dictionary<string,object> e){
        var name=Field(e,"hookEventName");var id=Field(e,"conversationId");
        if(trial&&Regex.IsMatch(name,@"^(SessionStart|PreInvocation|Stop)$"))TraceTrial(name+" google="+Field(e,"modelName").StartsWith("gemini")+" input="+Field(e,"lastUserInput").Length);
        Guid guid;
        if(!Guid.TryParseExact(id,"D",out guid)||!Regex.IsMatch(Field(e,"modelName"),@"^gemini[-\s_0-9]",RegexOptions.IgnoreCase))return false;
        if(Field(e,"rootConversationId")!=""&&Field(e,"rootConversationId")!=id)return false;
        if(freeOnly){
            object paths;
            if(e.TryGetValue("workspacePaths",out paths)&&paths!=null){
                var list=paths as System.Collections.IEnumerable;
                if(list==null||paths is string)return false;
                var scratch=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),".gemini","antigravity","scratch");
                foreach(var item in list){
                    var entry=item as string;
                    if(String.IsNullOrEmpty(entry))continue;
                    var location=Path.GetFullPath(entry).TrimEnd('\\');
                    if(!location.Equals(scratch,StringComparison.OrdinalIgnoreCase)&&!location.StartsWith(scratch+"\\",StringComparison.OrdinalIgnoreCase))return false;
                }
            }else if(Field(e,"cwd")!=""&&Field(e,"cwd")!=Environment.GetFolderPath(Environment.SpecialFolder.UserProfile))return false;
        }
        e["session_id"]="google/"+id;
        if(name=="SessionStart"){e["hook_event_name"]=name;return true;}
        if(name=="PreInvocation"){e["hook_event_name"]="UserPromptSubmit";var prompt=Field(e,"lastUserInput").Trim();
            var user=Regex.Match(prompt,@"\A<USER_REQUEST>([\s\S]*?)</USER_REQUEST>");
            e["prompt"]=user.Success?user.Groups[1].Value.Trim():prompt;
            return true;}
        if(trial)TraceTrial("end="+Field(e,"terminationReason")+" idle="+(!e.ContainsKey("fullyIdle")||object.Equals(e["fullyIdle"],true))+" log="+File.Exists(Field(e,"transcriptPath")));
        if(name!="Stop"||Field(e,"error")!=""||!(Field(e,"terminationReason")=="NO_TOOL_CALL"||Field(e,"terminationReason")=="TERMINAL_STEP_TYPE"))return false;
        e["hook_event_name"]="Stop";
        e["stop_hook_active"]=(e.ContainsKey("continuationActive")&&object.Equals(e["continuationActive"],true))||
            (e.ContainsKey("executionNum")&&Convert.ToInt32(e["executionNum"])>0)||
            (e.ContainsKey("fullyIdle")&&!object.Equals(e["fullyIdle"],true));
        // Read the current response in the receiver, only for a session started here.
        e["last_assistant_message"]=Field(e,"transcriptPath");
        return true;
    }
    bool AcceptGoogle(Dictionary<string,object> e){
        var sid=Field(e,"session_id");var name=Field(e,"antigravity");
        Guid guid;
        if(!sid.StartsWith("google/")||!Guid.TryParseExact(sid.Substring(7),"D",out guid))return false;
        if(name=="SessionStart"){
            if(!googleSessions.ContainsKey(sid))googleSessions[sid]="";
            return true;
        }
        if(!googleSessions.ContainsKey(sid)){
            if(name!="PreInvocation"||Field(e,"autoGoogle")!="1")return false;
            googleSessions[sid]="";
        }
        if(name=="PreInvocation"){
            string current=Field(e,"prompt");
            if(current==googleSessions[sid]||Forbidden(current))return false;
            googleSessions[sid]=current;return true;
        }
        if(name!="Stop"||googleSessions[sid]=="")return false;
        var filePath=Field(e,"last_assistant_message");
        var path=test||isolated?Path.Combine(folder,"synthetic-google.jsonl"):
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),".gemini",trial?"antigravity-cli":"antigravity","brain",guid.ToString(),".system_generated","logs","transcript.jsonl");
        var cli=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),".gemini","antigravity-cli","brain",guid.ToString(),".system_generated","logs","transcript.jsonl");
        if(!test&&!isolated&&String.Equals(cli,Path.GetFullPath(filePath),StringComparison.OrdinalIgnoreCase))path=cli;
        if(!String.Equals(Path.GetFullPath(path),Path.GetFullPath(filePath),StringComparison.OrdinalIgnoreCase)){
            // Some hosts write a separate log for hook consumption. Do not follow it.
            // Resolve only the official Gemini session location from the verified new session id.
            if(test||isolated)return false;
            TraceTrial("Use canonical new session path");
            if(!File.Exists(path)&&File.Exists(cli))path=cli;
        }
        if(!File.Exists(path)||File.GetAttributes(path).HasFlag(FileAttributes.ReparsePoint))return false;
        // Only the tail of the host-provided current transcript, never a search of old chats.
        using(var stream=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete))
        using(var reader=new StreamReader(stream,System.Text.Encoding.UTF8)){
            if(stream.Length>256000){stream.Seek(-256000,SeekOrigin.End);reader.ReadLine();}
            Dictionary<string,object> record=null;
            foreach(var row in reader.ReadToEnd().Split(new[]{'\r','\n'},StringSplitOptions.RemoveEmptyEntries).Reverse().Take(10)){
                try{record=json.Deserialize<Dictionary<string,object>>(row);}catch{continue;}
                if(trial)TraceTrial("Response row="+Field(record,"type")+" state="+Field(record,"status")+" size="+Field(record,"content").Length);
                if(Field(record,"type")=="USER_INPUT")return false;
                if(Field(record,"type")=="PLANNER_RESPONSE")break;
            }
            if(record==null)return false;
            if(Field(record,"type")!="PLANNER_RESPONSE"||Field(record,"status")!="DONE"||
                !Regex.IsMatch(Field(record,"model"),@"^gemini[-\s_0-9]",RegexOptions.IgnoreCase))return false;
            var content=Field(record,"content");
            if(String.IsNullOrWhiteSpace(content)||content.Length>48000)return false;
            e["last_assistant_message"]=content;return true;
        }
    }
}
