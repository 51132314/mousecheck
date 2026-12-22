using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;
partial class Tiny {
    // Do not keep the previous message in a global cache.
    static Dictionary<string,object> InspectText(string text){
        return RunCore(new{role="inspect",text});
    }
    static string Brief(string text){return Field(InspectText(text),"brief");}
    static string MissingRequest(string text){return Field(InspectText(text),"miss");}
    static string FeatureTitle(string text){return Field(InspectText(text),"feature");}
    static bool Stopping(string text){return On(InspectText(text),"stop");}
    static List<string> DocumentTasks(string text){
        var plan=InspectText(text);
        return On(plan,"document")?StringList(plan,"doc").ToList():null;
    }
    static string[] Independent(string text){return StringList(InspectText(text),"parts");}
    void CheckParts(){
        string[] sample={"标题居中","按钮变小","背景换成绿色"};
        var inputs=new[]{"1. 标题居中 2. 按钮变小 3. 背景换成绿色","1.标题居中2.按钮变小3.背景换成绿色","1. 标题居中\n2. 按钮变小\n3. 背景换成绿色","要求：一、标题居中 二、按钮变小 三、背景换成绿色","（1）标题居中（2）按钮变小（3）背景换成绿色"};
        int number=0;
        foreach(var raw in inputs){
            string group="list"+(++number);Local(group,true,raw);
            Expect(ForSession(group).Select(x=>x.title).SequenceEqual(sample),"numbered fragment "+number);
            Local(group,false,"已完成：按钮变小");
            Expect(ForSession(group).Single(x=>x.done).title=="按钮变小","individual check");
            items.RemoveAll(x=>x.session==group);
        }
        Expect(Independent("1. 添加搜索框 2. 标题居中 3. 删除按钮").Length==3,"mixed actions");
        Expect(Independent("1. 搜索框 2. 标题 3. 按钮").Length==3,"noun list");
        Expect(Independent("1. 更新到 1.2.3 版本 2. 字号 12.5").Length==2,"decimal values");
        foreach(var raw in new[]{"1. 2. 3. 标出来的会记吗","请原样写入：1. 新建文档 2. 修改内容","选项：1. 蓝色 2. 红色","1. 哪个好？ 2. 会记录吗？","版本 1.2.3 和 2.0.1"}){
            Local("skip-list",true,raw);Expect(!ForSession("skip-list").Any(),"skip example or question");
        }
        Local("mixed-list",true,"1. 标题居中 2. 为什么？");Expect(ForSession("mixed-list").Single().title=="标题居中","one task and one question");
        items.RemoveAll(x=>x.session=="mixed-list");


        string[] examples={"测试功能：1. 在桌面新建一个文件 2. 写上示例值","1、创建文件夹\n2、导出图片","先新建文档再写入内容","创建文件，写入标题","新建文档并写上日期","新建文档 写入标题","打开窗口并检查布局"};
        int i=0;
        foreach(var example in examples){
            string sid="parts"+(++i);Local(sid,true,example);
            Expect(ForSession(sid).Count()==2,"split "+i+" count "+ForSession(sid).Count());
            var first=ForSession(sid).First();
            Local(sid,false,"已完成："+first.title);
            Expect(first.done&&!ForSession(sid).Last().done,"partial check");
            string alt=sid+"-merged";
            Changes(alt,true,example,json.Serialize(new{changes=new[]{new{action="add",quote=example,title="合并项"}}}));
            Expect(ForSession(alt).Count()==2,"reject merge");
        }
        Expect(Independent("请原样写入：1. 新建文件 2. 删除文件").Length==0,"quoted");
        Expect(Independent("更新到 1.2.3 版本").Length==0,"version number");
        Expect(Independent("新建文档并命名为报告").Length==0,"constraint");
    }
}
