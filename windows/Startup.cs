using System;
using System.IO;
using System.Windows.Controls;
using System.Diagnostics;
using Microsoft.Win32;
partial class Tiny {
    const string RunKey=@"Software\Microsoft\Windows\CurrentVersion\Run";
    static string RunName{get{return existingInstall?"TinyTodoDaily":"TinyTodoContest";}}
    static string RunCommand{get{return "\""+(primaryExe??Process.GetCurrentProcess().MainModule.FileName)+"\" --show";}}
    static string ReadRun(){
        using(var k=Registry.CurrentUser.OpenSubKey(RunKey))return k==null?null:k.GetValue(RunName) as string;
    }
    static void ChangeRun(bool enable){
        using(var k=Registry.CurrentUser.CreateSubKey(RunKey)){
            var current=k.GetValue(RunName);
            if(current!=null&&!String.Equals(current as string,RunCommand,StringComparison.OrdinalIgnoreCase))throw new IOException();
            if(enable)k.SetValue(RunName,RunCommand,RegistryValueKind.String);
            else k.DeleteValue(RunName,false);
        }
    }
    MenuItem StartupOption(Func<string> read,Action<bool> change){
        var option=new MenuItem{Header="开机自启动",IsCheckable=true,Padding=new System.Windows.Thickness(8,6,12,6),ToolTip="登录当前 Windows 账户时自动打开别漏了"};
        Func<bool> state=()=>String.Equals(read(),RunCommand,StringComparison.OrdinalIgnoreCase);
        try{option.IsChecked=state();}catch{option.IsEnabled=false;}
        option.Click+=(s,e)=>{
            try{change(option.IsChecked);option.IsChecked=state();Note(option.IsChecked?"开机自启动已开启":"开机自启动已关闭");}
            catch{try{option.IsChecked=state();}catch{option.IsChecked=false;}Note("未更改自启动，请检查系统设置");}
        };
        return option;
    }
    void CheckStartup(){
        string simulated=null;
        var opt=StartupOption(()=>simulated,v=>simulated=v?RunCommand:null);
        Expect(!opt.IsChecked&&simulated==null,"startup opt-in");
        opt.IsChecked=true;opt.RaiseEvent(new System.Windows.RoutedEventArgs(MenuItem.ClickEvent));
        Expect(opt.IsChecked&&simulated==RunCommand&&simulated.EndsWith("\" --show"),"startup enable");
        opt.IsChecked=false;opt.RaiseEvent(new System.Windows.RoutedEventArgs(MenuItem.ClickEvent));Expect(simulated==null&&!opt.IsChecked,"startup disable");
    }
}
