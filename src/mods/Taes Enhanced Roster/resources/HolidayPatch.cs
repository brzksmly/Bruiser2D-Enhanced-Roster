using System;
using System.IO;
using System.IO.Compression;
using System.Security.Cryptography;

// Builds the Holiday Pack version of data.win from the Enhanced Roster version.
// The pack file holds only the changes. The source file is only read.
public static class TaeHolidayPatch
{
    public static string Sha(string path)
    {
        using (SHA256 sha = SHA256.Create())
        using (FileStream f = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 20))
            return BitConverter.ToString(sha.ComputeHash(f)).Replace("-", "");
    }

    static void Copy(Stream from, Stream to, int count, byte[] buffer)
    {
        while (count > 0)
        {
            int got = from.Read(buffer, 0, Math.Min(buffer.Length, count));
            if (got <= 0) throw new InvalidDataException("The Holiday Pack file is incomplete. Extract the full mod ZIP again.");
            to.Write(buffer, 0, got);
            count -= got;
        }
    }

    public static void Apply(string sourcePath, string packPath, string outputPath, string sourceHash, string targetHash)
    {
        byte[] pack = Convert.FromBase64String(File.ReadAllText(packPath));
        using (BinaryReader r = new BinaryReader(new GZipStream(new MemoryStream(pack), CompressionMode.Decompress)))
        {
            if (r.ReadString() != "TAEPATCH1") throw new InvalidDataException("The Holiday Pack file is damaged. Extract the full mod ZIP again.");
            if (r.ReadString() != sourceHash || r.ReadString() != targetHash) throw new InvalidDataException("The Holiday Pack file does not match this mod version. Extract the full mod ZIP again.");
            int length = r.ReadInt32();
            if (Sha(sourcePath) != sourceHash) throw new InvalidDataException("data.win is not the Enhanced Roster version this pack was made for.");
            byte[] buffer = new byte[1 << 20];
            using (FileStream src = new FileStream(sourcePath, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 16))
            using (FileStream dst = new FileStream(outputPath, FileMode.CreateNew, FileAccess.Write, FileShare.None, 1 << 20))
            {
                while (true)
                {
                    byte op = r.ReadByte();
                    if (op == 2) break;
                    if (op == 0) Copy(r.BaseStream, dst, r.ReadInt32(), buffer);
                    else if (op == 1) { src.Position = r.ReadInt32(); Copy(src, dst, r.ReadInt32(), buffer); }
                    else throw new InvalidDataException("The Holiday Pack file is damaged. Extract the full mod ZIP again.");
                    if (dst.Position > length) throw new InvalidDataException("The Holiday Pack file is damaged. Extract the full mod ZIP again.");
                }
                if (dst.Position != length) throw new InvalidDataException("The Holiday Pack file is damaged. Extract the full mod ZIP again.");
            }
        }
        if (Sha(outputPath) != targetHash) throw new InvalidDataException("The finished file did not pass its check. Your game was not changed.");
    }
}
