using System;
using System.IO;
using System.Text;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;

public static class TaeRosterAdaptive
{
    static readonly UTF8Encoding Utf8 = new UTF8Encoding(false, true);
    const string MenuOld = "UI_Menu_Version";
    sealed class Table {
        public long Start, End, PointerTable, FileLength;
        public uint[] Pointers;
        public string[] Names;
    }
    static string Tag(BinaryReader r) {
        return Encoding.ASCII.GetString(r.ReadBytes(4));
    }
    static Table ReadTable(FileStream s)
    {
        s.Position=0;
        using (var r=new BinaryReader(s, Encoding.UTF8, true)) {
            if (Tag(r)!="FORM" || (long)r.ReadUInt32()+8!=s.Length) throw new Exception("Unsupported FORM file.");
            long strg=-1,end=-1;
            bool code=false;
            while (s.Position < s.Length) {
                if (s.Length-s.Position < 8) throw new Exception("Incomplete chunk header.");
                long start=s.Position;
                string tag=Tag(r);
                long next=s.Position+4+(long)r.ReadUInt32();
                if (next < s.Position || next > s.Length) throw new Exception("Invalid chunk size.");
                if(tag=="STRG") { if(strg>=0) throw new Exception("Multiple STRG chunks."); strg=start; end=next; }
                if(tag=="CODE") code=true;
                s.Position=next;
            }
            if(strg<0 || !code) throw new Exception("Supported GameMaker STRG/CODE not found.");
            s.Position=strg+8;
            uint rawCount=r.ReadUInt32();
            if(rawCount==0 || rawCount>1000000 || strg+12+(long)rawCount*4>end) throw new Exception("Invalid string count.");
            int count=(int)rawCount;
            var t=new Table {Start=strg,End=end,PointerTable=strg+12,FileLength=s.Length,Pointers=new uint[count],Names=new string[count]};
            for(int i=0;i<count;i++) {
                uint p=r.ReadUInt32();
                if(p%4!=0 || p<strg+12+(long)count*4 || p>=end || (i>0 && p<=t.Pointers[i-1])) throw new Exception("Unrecognized string pointer layout.");
                t.Pointers[i]=p;
            }
            for(int i=0;i<count;i++) {
                long p=t.Pointers[i], max=i+1<count ? t.Pointers[i+1] : end;
                s.Position=p;
                uint len=r.ReadUInt32();
                if(len>10000000 || p+5+(long)len>max) throw new Exception("Invalid string length.");
                byte[] bytes=r.ReadBytes((int)len);
                if(bytes.Length!=(int)len || r.ReadByte()!=0) throw new Exception("Invalid string terminator.");
                t.Names[i]=Utf8.GetString(bytes);
            }
            return t;
        }
    }
    static int Size(string name) {return (Utf8.GetByteCount(name)+8)/4*4;}
    static byte[] Record(string name) {
        byte[] b=Utf8.GetBytes(name), result=new byte[Size(name)];
        byte[] len=BitConverter.GetBytes(b.Length);
        Buffer.BlockCopy(len,0,result,0,4);
        Buffer.BlockCopy(b,0,result,4,b.Length);
        return result;
    }
    static string ASCII(string s) {
        var b=new StringBuilder();
        foreach(char c in s.Normalize(NormalizationForm.FormD))
            if(CharUnicodeInfo.GetUnicodeCategory(c)!=UnicodeCategory.NonSpacingMark && c<=127) b.Append(c);
        return b.ToString();
    }
    static List<string> Options(string compact,string full) {
        var list=new List<string>();
        Action<string> add=s=>{if(!String.IsNullOrWhiteSpace(s) && !list.Contains(s)) list.Add(s);};
        add(compact); add(ASCII(full)); add(full);
        return list;
    }
    static bool Choose(List<List<string>> opts,int at,int remaining,HashSet<string> bad,List<string> result,HashSet<long> seen) {
        // The old compact-name layout is preferred. If a later game moves the
        // name block boundaries, also consider the supplied full-name variant.
        if(at==opts.Count) return remaining==0;
        if(remaining<0) return false;
        long key=((long)at<<32)|(uint)remaining;
        if(!seen.Add(key)) return false;
        foreach(string candidate in opts[at]) {
            if(bad.Contains(candidate) || Size(candidate)>remaining) continue;
            result.Add(candidate);
            if(Choose(opts,at+1,remaining-Size(candidate),bad,result,seen)) return true;
            result.RemoveAt(result.Count-1);
        }
        return false;
    }
    public static string Patch(string path,string[] aliases,string[] compact,string[] full) {
        if(aliases.Length!=compact.Length || aliases.Length!=full.Length || aliases.Length<100) throw new Exception("Invalid roster map.");
        var map=new Dictionary<string,int>(StringComparer.Ordinal);
        for(int i=0;i<aliases.Length;i++) map.Add(aliases[i],i);
        using(var s=new FileStream(path,FileMode.Open,FileAccess.ReadWrite,FileShare.None)) {
            var t=ReadTable(s);
            var set=new HashSet<string>(t.Names,StringComparer.Ordinal);
            foreach(string anchor in new[]{"Bruisers 2D Boxing","gml_Object_oGame_Create_0","nameID","UI_NewCareer_Roster",MenuOld})
                if(!set.Contains(anchor)) throw new Exception("Game signature changed: "+anchor);
            var indices=new SortedDictionary<int,int>();
            var found=new HashSet<string>(StringComparer.Ordinal);
            for(int i=0;i<t.Names.Length;i++) {
                int m;
                if(map.TryGetValue(t.Names[i],out m)) {
                    if(!found.Add(t.Names[i])) throw new Exception("Ambiguous boxer string: "+t.Names[i]);
                    indices.Add(i,m);
                }
            }
            // Missing names may belong to a different roster revision. Do not
            // silently alter a partial/unknown roster.
            if(found.Count!=aliases.Length) throw new Exception("Roster signature changed: found "+found.Count+" of "+aliases.Length+" known name labels. Send the new unmodified data.win for support.");
            var changedPointers=new HashSet<uint>();
            foreach(var p in indices){changedPointers.Add(t.Pointers[p.Key]);changedPointers.Add(t.Pointers[p.Key]+4);}
            // Verify none of the strings to be repacked is referenced by a
            // raw address in the preceding chunks. Bytecode string IDs stay unchanged.
            s.Position=0;
            using(var r=new BinaryReader(s,Encoding.UTF8,true)) {
                while(s.Position+4<=t.Start)
                    if(changedPointers.Contains(r.ReadUInt32())) throw new Exception("Raw name pointer reference detected; patch stopped.");
            }
            var ordered=indices.Keys.ToList();
            var expected=(string[])t.Names.Clone();
            var pointers=(uint[])t.Pointers.Clone();
            var planned=new List<KeyValuePair<long,byte[]>>();
            int at=0;
            while(at<ordered.Count) {
                int first=ordered[at],last=first,endAt=at+1;
                while(endAt<ordered.Count && ordered[endAt]==last+1){last=ordered[endAt];endAt++;}
                if(last+1>=t.Names.Length) throw new Exception("Unexpected terminal roster block.");
                int available=checked((int)(t.Pointers[last+1]-t.Pointers[first]));
                var opts=new List<List<string>>();
                for(int k=at;k<endAt;k++){
                    int mi=indices[ordered[k]];
                    opts.Add(Options(compact[mi],full[mi]));
                }
                var chosen=new List<string>();
                if(!Choose(opts,0,available,new HashSet<string>(StringComparer.Ordinal),chosen,new HashSet<long>()))
                    throw new Exception("Name block sizes changed near "+t.Names[first]+". No compatible exact-size replacement exists.");
                using(var region=new MemoryStream()) {
                    for(int k=0;k<chosen.Count;k++){
                        int i=first+k;
                        pointers[i]=checked(t.Pointers[first]+(uint)region.Length);
                        expected[i]=chosen[k];
                        byte[] rec=Record(chosen[k]); region.Write(rec,0,rec.Length);
                    }
                    if(region.Length!=available) throw new Exception("Name block verification failed.");
                    planned.Add(new KeyValuePair<long,byte[]>(t.Pointers[first],region.ToArray()));
                }
                at=endAt;
            }
            // Identical names in an alternate record-holder field are allowed,
            // but never create a new duplicate between playable roster identities.
            var playable=new HashSet<string>(StringComparer.Ordinal);
            foreach(var i in ordered) {
                int mi=indices[i];
                if(mi>=0 && mi<114 && !playable.Add(expected[i])) throw new Exception("Duplicate fighter identity in proposed roster.");
            }
            using(var w=new BinaryWriter(s,Encoding.UTF8,true)){
                foreach(var item in planned){s.Position=item.Key;w.Write(item.Value);}
                foreach(int i in ordered){s.Position=t.PointerTable+(long)i*4;w.Write(pointers[i]);}
                w.Flush();
            }
            var check=ReadTable(s);
            if(check.FileLength!=t.FileLength || check.Start!=t.Start || check.End!=t.End || check.Names.Length!=t.Names.Length)
                throw new Exception("Rebuilt string table structure changed.");
            for(int i=0;i<expected.Length;i++) if(check.Names[i]!=expected[i] || check.Pointers[i]!=pointers[i])
                throw new Exception("String table validation failed at index "+i);
            return "Validated "+found.Count+" name labels and "+check.Names.Length+" string records. Developer version key preserved.";
        }
    }
}
