using System;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;
using System.Collections.Generic;
using System.Linq;

internal sealed class ModelError:Exception {public ModelError(string text):base(text){}}
internal sealed class ModelProfile {
    public int Kind {get;set;}
    public string Endpoint {get;set;}
    public string Model {get;set;}
    public string Key {get;set;}
    public bool Enabled {get;set;}
    public static readonly string[] Names={"DeepSeek","OpenAI","自定义 · 兼容 OpenAI","本地模型 · 如 Ollama"};
    public static readonly string[] Addresses={"https://api.deepseek.com/chat/completions","https://api.openai.com/v1/chat/completions","","http://127.0.0.1:11434/v1/chat/completions"};
    public static readonly string[] Defaults={"deepseek-flash","gpt-5-mini","",""};
    public Uri Validate(){
        if(Kind<0||Kind>=Names.Length)throw new ModelError("请选择服务商");
        if(String.IsNullOrWhiteSpace(Model)||Model.Length>160||Regex.IsMatch(Model,@"\s"))throw new ModelError("请填写不含空格的模型名称");
        if(String.IsNullOrWhiteSpace(Endpoint)||Endpoint.Length>1024||Endpoint.Contains("\\")||Regex.IsMatch(Endpoint,@"[\s?#@]"))throw new ModelError("请填写不带参数的完整对话地址");
        Uri uri;
        if(!Uri.TryCreate(Endpoint,UriKind.Absolute,out uri)||uri.UserInfo!=""||uri.IsUnc||!uri.AbsolutePath.EndsWith("/chat/completions",StringComparison.Ordinal))
            throw new ModelError("地址应以 /chat/completions 结尾");
        if(Kind<2&&Endpoint!=Addresses[Kind])throw new ModelError("服务商地址不符");
        if(Kind==3){
            if((uri.Scheme!="http"&&uri.Scheme!="https")||!(uri.Host=="127.0.0.1"||uri.Host=="localhost"||uri.Host=="[::1]"))
                throw new ModelError("本地模式仅支持本机地址");
            if(!String.IsNullOrEmpty(Key))throw new ModelError("本地模式不发送密钥");
        }else{
            if(uri.Scheme!="https")throw new ModelError("远程地址须使用 HTTPS 加密连接");
            if(String.IsNullOrWhiteSpace(Key)||!Regex.IsMatch(Key,@"\A[!-~]{1,2048}\z"))throw new ModelError("请填写有效的调用密钥");
        }
        return uri;
    }
    public void Save(string path){
        Validate();
        var raw=Encoding.UTF8.GetBytes(new JavaScriptSerializer().Serialize(this));
        var bytes=ProtectedData.Protect(raw,null,DataProtectionScope.CurrentUser);
        var tmp=path+"."+Guid.NewGuid().ToString("N");
        try{
            File.WriteAllBytes(tmp,bytes);
            if(File.Exists(path))File.Replace(tmp,path,null);else File.Move(tmp,path);
        }finally{if(File.Exists(tmp))File.Delete(tmp);}
    }
    public static ModelProfile Read(string path){
        if(!File.Exists(path))return null;
        var raw=ProtectedData.Unprotect(File.ReadAllBytes(path),null,DataProtectionScope.CurrentUser);
        var p=new JavaScriptSerializer().Deserialize<ModelProfile>(Encoding.UTF8.GetString(raw));
        p.Validate();return p;
    }
}
internal static class ModelApi {
    // The default prompt, request body and reply check live in the MoonBit engine (model.mbt).
    internal static string Guide{get{return Tiny.EngineText(new{role="model-guide"},"guide");}}
    public static string Send(ModelProfile p,string data,HttpMessageHandler mock=null,string preference=null){
        var uri=p.Validate();
        string body=preference==null?Tiny.EngineText(new{role="model-request",kind=p.Kind,model=p.Model,data},"body")
            :Tiny.EngineText(new{role="model-request",kind=p.Kind,model=p.Model,data,guide=preference},"body");
        var handler=mock??new HttpClientHandler{AllowAutoRedirect=false,UseCookies=false,UseProxy=p.Kind!=3};
        using(var client=new HttpClient(handler)){
            client.Timeout=TimeSpan.FromSeconds(17);client.MaxResponseContentBufferSize=512000;
            if(p.Kind!=3)client.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",p.Key);
            using(var req=new StringContent(body,Encoding.UTF8,"application/json"))
            using(var res=client.PostAsync(uri,req).GetAwaiter().GetResult()){
                if(!res.IsSuccessStatusCode){
                    int code=(int)res.StatusCode;
                    throw new ModelError(code==401||code==403?"密钥无效或无权使用该模型":code==429?"请求过多或额度不足":code==404?"找不到模型或地址":"服务返回 "+code);
                }
                var reply=Tiny.Engine(new{role="model-reply",envelope=res.Content.ReadAsStringAsync().GetAwaiter().GetResult()});
                object ok,result;
                if(!reply.TryGetValue("ok",out ok)||!object.Equals(ok,true)||!reply.TryGetValue("result",out result)||!(result is string))
                    throw new ModelError("模型没有返回有效的待办清单");
                return (string)result;
            }
        }
    }
}
