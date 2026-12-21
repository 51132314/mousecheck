using System;
using System.IO;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Collections.Generic;
partial class Tiny {
    [STAThread] public static void MakeIcon(){
        var sizes=new int[]{16,20,24,32,40,48,64,96,128,256};
        var frames=new List<byte[]>();
        foreach(int n in sizes){
            var face=MouseFace();face.Width=face.Height=n;
            var size=new Size(n,n);face.Measure(size);face.Arrange(new Rect(size));face.UpdateLayout();
            var bmp=new RenderTargetBitmap(n,n,96,96,PixelFormats.Pbgra32);
            bmp.Render(face);
            var png=new PngBitmapEncoder();png.Frames.Add(BitmapFrame.Create(bmp));
            using(var stream=new MemoryStream()){png.Save(stream);frames.Add(stream.ToArray());}
            if(n==32||n==128)File.WriteAllBytes("mouse"+n+".png",frames[frames.Count-1]);
        }
        using(var w=new BinaryWriter(File.Create("mouse.ico"))){
            w.Write((ushort)0);w.Write((ushort)1);w.Write((ushort)sizes.Length);
            int offset=6+16*sizes.Length;
            for(int i=0;i<sizes.Length;i++){
                w.Write((byte)sizes[i]);w.Write((byte)sizes[i]);w.Write((ushort)0);w.Write((ushort)1);w.Write((ushort)32);
                w.Write(frames[i].Length);w.Write(offset);offset+=frames[i].Length;
            }
            foreach(var v in frames)w.Write(v);
        }
    }
}
class MakeMouse { [STAThread] static void Main(){Tiny.MakeIcon();} }
