$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$f = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
& "$f\csc.exe" /nologo /target:winexe /optimize+ /codepage:65001 /out:MakeMouse.exe /main:MakeMouse /target:exe "/r:$f\WPF\WindowsBase.dll" "/r:$f\WPF\PresentationCore.dll" "/r:$f\WPF\PresentationFramework.dll" "/r:$f\System.Xaml.dll" /r:System.Xml.Linq.dll /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Net.Http.dll /r:System.Web.Extensions.dll "/r:$f\WPF\UIAutomationClient.dll" "/r:$f\WPF\UIAutomationTypes.dll" TinyTodo.cs Antigravity.cs Selection.cs Groups.cs Parts.cs Startup.cs Recovery.cs LocalProfile.cs Models.cs Settings.cs Projects.cs CheckModels.cs /r:System.Security.dll MakeMouse.cs
if ($LASTEXITCODE) {throw 'icon build'}
& .\MakeMouse.exe
if ($LASTEXITCODE) {throw 'icon export'}
& "$f\csc.exe" /nologo /target:winexe /optimize+ /codepage:65001 /out:TinyTodo.exe /win32icon:mouse.ico /resource:mouse.ico,mouse.ico "/r:$f\WPF\WindowsBase.dll" "/r:$f\WPF\PresentationCore.dll" "/r:$f\WPF\PresentationFramework.dll" "/r:$f\System.Xaml.dll" /r:System.Xml.Linq.dll /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Net.Http.dll /r:System.Web.Extensions.dll "/r:$f\WPF\UIAutomationClient.dll" "/r:$f\WPF\UIAutomationTypes.dll" TinyTodo.cs Antigravity.cs Selection.cs Groups.cs Parts.cs Startup.cs Recovery.cs LocalProfile.cs Models.cs Settings.cs Projects.cs CheckModels.cs /r:System.Security.dll
if ($LASTEXITCODE) { throw 'Build failed' }
