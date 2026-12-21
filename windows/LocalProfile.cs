using System;
using System.IO;
using System.Text;
using System.Diagnostics;
using System.Linq;
using System.Security.Cryptography;
using System.Web.Script.Serialization;

partial class Tiny {
    // An existing installation can opt into a user-specific local review provider.
    // Nothing is loaded from the project or download directory.
    static readonly string providerDir=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Mousecheck");
    static string runner{get{return Path.Combine(providerDir,"ReviewProvider.exe");}}
    static string registeredHash="";
    static bool existingInstall{get{return registeredHash!="";}}
    static string localFlag{get{return Path.Combine(folder,"ordinary.mode");}}
    static bool IsRegistered(string[] entry,string exe){
        return entry.Length==2&&String.Equals(entry[0],exe,StringComparison.OrdinalIgnoreCase)
            &&System.Text.RegularExpressions.Regex.IsMatch(entry[1],@"\A[A-Fa-f0-9]{64}\z");
    }
    static void LoadRegistration(){
        var path=Path.Combine(providerDir,"registration.txt");
        if(!File.Exists(path))return;
        var entry=File.ReadAllLines(path);
        if(!IsRegistered(entry,Process.GetCurrentProcess().MainModule.FileName))return;
        registeredHash=entry[1];folder=appDir;
    }
    static string ProviderRequest(string input){
        if(!existingInstall||test||isolated||trial||demo)throw new InvalidOperationException();
        using(var f=File.Open(runner,FileMode.Open,FileAccess.Read,FileShare.Read))
        using(var sha=SHA256.Create()){
            string digest=BitConverter.ToString(sha.ComputeHash(f)).Replace("-","");
            if(!digest.Equals(registeredHash,StringComparison.OrdinalIgnoreCase))throw new InvalidOperationException();
            var info=new ProcessStartInfo(runner){UseShellExecute=false,CreateNoWindow=true,WorkingDirectory=providerDir,
                RedirectStandardInput=true,RedirectStandardOutput=true,RedirectStandardError=true,StandardOutputEncoding=Encoding.UTF8};
            using(var p=Process.Start(info)){
                var response=p.StandardOutput.ReadToEndAsync();p.BeginErrorReadLine();
                byte[] raw=Encoding.UTF8.GetBytes(input);
                p.StandardInput.BaseStream.Write(raw,0,raw.Length);p.StandardInput.Close();
                if(!p.WaitForExit(21500)){try{p.Kill();}catch{}throw new TimeoutException();}
                if(p.ExitCode!=0||!response.Wait(500)||response.Result.Length>100000)throw new IOException();
                return response.Result;
            }
        }
    }
    static string WithGuide(string request,string guide){
        var js=new JavaScriptSerializer();
        var data=js.Deserialize<System.Collections.Generic.Dictionary<string,object>>(request);
        data["fullGuide"]=guide;return js.Serialize(data);
    }
    static int ProviderHealth(){
        try{
            var health=new JavaScriptSerializer().Deserialize<System.Collections.Generic.Dictionary<string,object>>(ProviderRequest("{\"healthcheck\":true}"));
            return object.Equals(health["ready"],true)&&object.Equals(health["model_called"],false)?0:2;
        }catch{return 3;}
    }
    void ToggleExisting(){
        try{
            if(smart)File.WriteAllText(localFlag,"local");
            else if(File.Exists(localFlag))File.Delete(localFlag);
            smart=!smart;context.Clear();Refresh();Note(smart?"智能 · 已连接的审核服务":"普通模式 · 仅本机整理");
        }catch{Note("切换未保存");}
    }
}
