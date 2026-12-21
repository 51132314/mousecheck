using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Windows;
using System.Linq;
using System.Collections.Generic;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;
partial class Tiny {
    void LaunchDemo(){
        Process.Start(new ProcessStartInfo(Process.GetCurrentProcess().MainModule.FileName,"--demo"){UseShellExecute=true});
    }
    static string ProjectConfig(bool google,string exe){
        if(Regex.IsMatch(exe,@"[&|<>%!\x22\x27$\x60\r\n^]"))throw new ArgumentException("请把小窗放在名称不含特殊符号的目录。");
        var command="powershell.exe -NoProfile -NonInteractive -Command \"& '"+exe+"' --watch"+(google?" --antigravity":"")+"\"";
        var events=new Dictionary<string,object>();
        foreach(var kind in google?new[]{"SessionStart","PreInvocation","Stop"}:new[]{"SessionStart","UserPromptSubmit","Stop"}){
            var action=new Dictionary<string,object>{{"type","command"},{"command",command},{"timeout",kind=="Stop"?48:12}};
            if(google)events.Add(kind,new[]{action});
            else{
                action["commandWindows"]=command;
                var group=new Dictionary<string,object>{{"hooks",new[]{action}}};
                if(kind=="SessionStart")group["matcher"]="startup";
                events.Add(kind,new[]{group});
            }
        }
        return new JavaScriptSerializer().Serialize(new Dictionary<string,object>{{google?"TinyTodo":"hooks",events}});
    }
    void FreeGoogle(){
        try{
            var dir=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),".gemini","config");
            var file=Path.Combine(dir,"hooks.json");
            string config=ProjectConfig(true,Process.GetCurrentProcess().MainModule.FileName).Replace("--antigravity","--antigravity --ag-auto --ag-free");
            if(File.Exists(file)){
                if(File.ReadAllText(file)!=config){MessageBox.Show(this,"已有全局设置，已保留。请先确认是否已接入另一个版本。","别漏了");return;}
                if(Ask("要断开无项目对话吗？保留所有待办。")&&File.ReadAllText(file)==config){File.Delete(file);Note("已断开无项目对话");}
                return;
            }
            if(!Ask("自动接收 Antigravity 无项目 Gemini 对话的新消息和最终答复？\n会创建全局通知设置，按对话编号归组，不导入旧聊天。智能模式会发给你选的模型。漏项可能多用一轮。"))return;
            Directory.CreateDirectory(dir);
            using(var f=new FileStream(file,FileMode.CreateNew,FileAccess.Write))
            using(var w=new StreamWriter(f,new UTF8Encoding(false)))w.Write(config);
            MessageBox.Show(this,"已设置。请在新对话里使用。若应用未重新加载设置，下次启动后再用。","别漏了");
        }catch{Note("未能更改接入设置");}
    }
    void ConnectProject(bool google){
        if(busy||writing||configuring){Note("请先结束当前操作");return;}
        using(var dialog=new System.Windows.Forms.FolderBrowserDialog{Description="选择你要接入的项目文件夹",ShowNewFolderButton=false}){
            if(dialog.ShowDialog()!=System.Windows.Forms.DialogResult.OK)return;
            try{
                var project=dialog.SelectedPath;
                var dir=Path.Combine(project,google?".agents":".codex");
                var path=Path.Combine(dir,"hooks.json");
                var config=ProjectConfig(google,Process.GetCurrentProcess().MainModule.FileName);
                if(!google&&String.Equals(project.TrimEnd('\\'),Environment.GetFolderPath(Environment.SpecialFolder.UserProfile).TrimEnd('\\'),StringComparison.OrdinalIgnoreCase)){
                    MessageBox.Show(this,"请选择具体项目。此处会影响整个账户。","别漏了");return;
                }
                if(Directory.Exists(dir)&&(File.GetAttributes(dir)&FileAttributes.ReparsePoint)!=0)throw new IOException();
                if(File.Exists(path)){
                    if(File.ReadAllText(path)==config){
                        if(Ask("断开这个项目与小窗的连接？\n"+project+"\n只移除本工具创建、内容完全一致的接入文件，保留待办。")){
                            if(File.ReadAllText(path)==config)File.Delete(path);
                            Note("已断开 · 重开项目后生效");
                        }
                    }else{
                        if(Ask("项目已有接入设置，原文件会保留。复制本工具的配置供你手动合并吗？"))Clipboard.SetText(config);
                    }
                    return;
                }
                if(!Ask("接入 "+(google?"Antigravity":"Codex")+" 项目？\n"+project+"\n新消息与最终回复将用于整理，清单和相关原话保存在本机。智能模式会发给所选服务。遗漏时可能多用一轮对话。\n\n将新建 "+path))return;
                Directory.CreateDirectory(dir);
                using(var f=new FileStream(path,FileMode.CreateNew,FileAccess.Write))
                using(var writer=new StreamWriter(f,new UTF8Encoding(false)))writer.Write(config);
                MessageBox.Show(this,"接入文件已创建。重新打开该项目，按宿主提示核对并信任小窗命令。再次选择同一目录可以断开。","别漏了");
            }catch(ArgumentException ex){MessageBox.Show(this,ex.Message,"别漏了");}
            catch{MessageBox.Show(this,"无法更改接入设置，请检查目录权限。","别漏了");}
        }
    }
}
