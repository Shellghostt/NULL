// Minimal local MJPEG/PCM AVI writer for the documentation walkthrough.
// No network, screen capture, music or external media dependencies.
using System;
using System.IO;
using System.Text;
using System.Collections.Generic;
public static class NullWalkthroughAvi {
    static void Four(BinaryWriter w, string s) { w.Write(Encoding.ASCII.GetBytes(s)); }
    static long Begin(BinaryWriter w, string id) { Four(w,id); long p=w.BaseStream.Position; w.Write(0); return p; }
    static void End(BinaryWriter w,long p) { long end=w.BaseStream.Position; w.BaseStream.Position=p; w.Write((uint)(end-p-4)); w.BaseStream.Position=end; if((end&1)!=0)w.Write((byte)0); }
    static void StreamHeader(BinaryWriter w,string type,string handler,int scale,int rate,int length,int size,int width,int height) {
        long p=Begin(w,"strh"); Four(w,type); Four(w,handler); w.Write(0); w.Write((short)0); w.Write((short)0); w.Write(0);
        w.Write(scale); w.Write(rate); w.Write(0); w.Write(length); w.Write(0); w.Write(uint.MaxValue); w.Write(size);
        w.Write((short)0); w.Write((short)0); w.Write((short)width); w.Write((short)height); End(w,p);
    }
    public static byte[] WaveData(string file) {
        using(var r=new BinaryReader(File.OpenRead(file))) {
            if(Encoding.ASCII.GetString(r.ReadBytes(4))!="RIFF")throw new Exception("Invalid wave file");
            r.ReadInt32(); if(Encoding.ASCII.GetString(r.ReadBytes(4))!="WAVE")throw new Exception("Invalid wave format");
            bool valid=false;
            while(r.BaseStream.Position+8<=r.BaseStream.Length) {
                string id=Encoding.ASCII.GetString(r.ReadBytes(4)); int len=r.ReadInt32(); long next=r.BaseStream.Position+len+(len&1);
                if(id=="fmt ") { valid=r.ReadInt16()==1 && r.ReadInt16()==1 && r.ReadInt32()==22050; }
                if(id=="data") { if(!valid)throw new Exception("Expected 22050 Hz mono PCM"); return r.ReadBytes(len); }
                r.BaseStream.Position=next;
            }
            throw new Exception("No wave samples");
        }
    }
    public static void Write(string output,string[] posters,string[] waves,int[] seconds) {
        int frames=0; foreach(int n in seconds)frames+=n*2;
        using(var w=new BinaryWriter(File.Create(output))) {
            long riff=Begin(w,"RIFF"); Four(w,"AVI "); long hdrl=Begin(w,"LIST"); Four(w,"hdrl");
            long avih=Begin(w,"avih"); w.Write(500000);w.Write(0);w.Write(0);w.Write(0x10);w.Write(frames);w.Write(0);w.Write(2);w.Write(0);w.Write(1280);w.Write(720);for(int i=0;i<4;i++)w.Write(0);End(w,avih);
            long vids=Begin(w,"LIST");Four(w,"strl"); StreamHeader(w,"vids","MJPG",1,2,frames,0,1280,720);
            long vf=Begin(w,"strf");w.Write(40);w.Write(1280);w.Write(720);w.Write((short)1);w.Write((short)24);Four(w,"MJPG");w.Write(1280*720*3);for(int i=0;i<4;i++)w.Write(0);End(w,vf);End(w,vids);
            long auds=Begin(w,"LIST");Four(w,"strl");StreamHeader(w,"auds","\0\0\0\0",2,44100,frames*11025,2,0,0);
            long af=Begin(w,"strf");w.Write((short)1);w.Write((short)1);w.Write(22050);w.Write(44100);w.Write((short)2);w.Write((short)16);End(w,af);End(w,auds);End(w,hdrl);
            long movi=Begin(w,"LIST");Four(w,"movi"); var index=new List<Tuple<string,uint,uint,uint>>();
            for(int s=0;s<posters.Length;s++) {
                byte[] jpeg=File.ReadAllBytes(posters[s]); byte[] pcm=WaveData(waves[s]);
                for(int f=0;f<seconds[s]*2;f++) {
                    long chunk=w.BaseStream.Position; long p=Begin(w,"00dc");w.Write(jpeg);End(w,p);index.Add(Tuple.Create("00dc",16u,(uint)(chunk-movi-4),(uint)jpeg.Length));
                    byte[] audio=new byte[22050];int start=f*audio.Length;if(start<pcm.Length)Buffer.BlockCopy(pcm,start,audio,0,Math.Min(audio.Length,pcm.Length-start));
                    chunk=w.BaseStream.Position;p=Begin(w,"01wb");w.Write(audio);End(w,p);index.Add(Tuple.Create("01wb",0u,(uint)(chunk-movi-4),(uint)audio.Length));
                }
            }
            End(w,movi);long idx=Begin(w,"idx1");foreach(var e in index){Four(w,e.Item1);w.Write(e.Item2);w.Write(e.Item3);w.Write(e.Item4);}End(w,idx);End(w,riff);
        }
    }
}
