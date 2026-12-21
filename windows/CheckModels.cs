using System;
using System.IO;
using System.Linq;
using System.Text;
using System.Net;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Collections.Generic;
partial class Tiny {
    sealed class FakeApi:HttpMessageHandler{ public string wantedGuide=ModelApi.Guide;
        public int status=200;public string result;
        public ModelProfile wanted;
        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage req,CancellationToken ct){
            Expect(req.RequestUri.AbsoluteUri==wanted.Endpoint&&req.Method==HttpMethod.Post,"URL");
            Expect(wanted.Kind==3?req.Headers.Authorization==null:req.Headers.Authorization.ToString()=="Bearer "+wanted.Key,"auth");
            string raw=await req.Content.ReadAsStringAsync();
            var js=new JavaScriptSerializer();
            var data=js.Deserialize<Dictionary<string,object>>(raw);
            Expect((string)((Dictionary<string,object>)((System.Collections.IList)data["messages"])[0])["content"]==wantedGuide,"exact guide");Expect((string)data["model"]==wanted.Model&&((System.Collections.IList)data["messages"]).Count==2&&!raw.Contains("dummy-value"),"body");
            return new HttpResponseMessage((HttpStatusCode)status){Content=new StringContent(js.Serialize(new{choices=new[]{new{message=new{content=result}}}}),Encoding.UTF8,"application/json")};
        }
    }
    static void Invalid(Action a){
        try{a();}catch(ModelError){return;}throw new Exception("invalid accepted");
    }
    void CheckModels(){
        var js=new JavaScriptSerializer();
        smart=true;
        pending.Enqueue(json.Serialize(new{session_id="fallback",hook_event_name="UserPromptSubmit",prompt="添加提醒"}));Drain();
        Expect(ForSession("fallback").Single().title=="添加提醒"&&status.Text.Contains("普通模式"),"offline fallback");
        smart=false;
        string path=Path.Combine(folder,Guid.NewGuid().ToString("N")+".test");
        try{
            for(int k=0;k<4;k++){
                var p=new ModelProfile{Kind=k,Endpoint=k==2?"https://provider.invalid/v1/chat/completions":ModelProfile.Addresses[k],
                    Model="demo-model",Key=k==3?"":"dummy-value",Enabled=true};
                p.Save(path);
                var loaded=ModelProfile.Read(path);
                Expect(!Encoding.UTF8.GetString(File.ReadAllBytes(path)).Contains("dummy-value")&&loaded.Key==p.Key&&loaded.Enabled,"protected");
                if(k==0){var panel=new SettingsPanel(loaded);panel.CheckFields();panel.Close();}
                var id="test-model-"+k;
                string result=js.Serialize(new{changes=new[]{new{action="add",quote="请添加标题",title="添加标题"}},review="allow"});
                foreach(string g in new[]{"","custom only"})ModelApi.Send(loaded,"{}",new FakeApi{wanted=p,result=result,wantedGuide=g},g);var output=ModelApi.Send(loaded,"{}",new FakeApi{wanted=p,result=result});
                Changes(id,true,"请添加标题",output);var task=ForSession(id).Single();
                string closure=js.Serialize(new{changes=new[]{new{action="done",id=task.key,quote="标题已添加"}},review="allow"});
                Changes(id,false,"标题已添加",ModelApi.Send(loaded,"{}",new FakeApi{wanted=p,result=closure}));Expect(task.done,"completion");
                foreach(int code in new[]{301,401,429,500})Invalid(()=>ModelApi.Send(p,"{}",new FakeApi{wanted=p,status=code}));
                Invalid(()=>ModelApi.Send(p,"{}",new FakeApi{wanted=p,result="invalid"}));
                p.Enabled=false;p.Save(path);Expect(!ModelProfile.Read(path).Enabled,"off");
                p.Endpoint="http://remote.invalid/v1/chat/completions";Invalid(()=>p.Validate());
                p.Endpoint="https://remote.invalid/v1/chat/completions?key=private";Invalid(()=>p.Validate());
            }
            var secret=new ModelProfile{Kind=3,Key="dummy-value",Endpoint=ModelProfile.Addresses[3],Model="a"};
            Invalid(()=>secret.Validate());
            var c=ProjectConfig(false,Path.Combine(folder,"TinyTodo.exe"));Expect(c.Contains("UserPromptSubmit")&&!c.Contains("dummy-value"),"config");
            File.WriteAllText(Path.Combine(folder,"model-checks.txt"),"PASS 4 providers / credentials / fallback responses / settings / task changes");
        }finally{if(File.Exists(path))File.Delete(path);}
    }
}
