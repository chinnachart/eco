// End-to-end smoke test for a local SagaECO server, acting like a game client:
// login server: version -> login -> (create character) -> select -> map handoff
// map server:   version -> login -> enter world -> GM chat command
// Built against the server's own SagaLib.dll, so key exchange / AES / framing are
// exactly what the servers use. Packet layouts come from SagaLogin/SagaMap sources.
//
// Usage: mono SmokeTest.exe [user] [password] [md5|plain] [gm-commands] [equip-item-ids] [emil|dem]
//   gm-commands    : one or more chat commands separated by ';'   (default "!level 50")
//   equip-item-ids : item IDs separated by ',' ; each is given with !item, then equipped
//   emil|dem       : race of the test character (emil uses slot 0, dem uses slot 1)
//   md5   : client sends SHA1(front + md5hex(password) + back)   (default)
//   plain : client sends SHA1(front + password + back)
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using SagaLib;

class Rec : Packet
{
    public override Packet New() { return new Rec(); }
    public override void Parse(Client c) { ((Conn)c).Inbox.Add(this); }
}

class Conn : Client
{
    public volatile BlockingCollection<Packet> Inbox = new BlockingCollection<Packet>();
    readonly ManualResetEvent ready = new ManualResetEvent(false);
    public bool Closed;
    public override void OnConnect() { ready.Set(); }
    public override void OnDisconnect() { Closed = true; ready.Set(); }

    public static Conn Open(string host, int port, ushort firstLevelLength = 4)
    {
        var table = new Dictionary<ushort, Packet> { { ushort.MaxValue, new Rec() } };
        var sock = new Socket(AddressFamily.InterNetwork, SocketType.Stream, ProtocolType.Tcp);
        sock.Connect(new IPEndPoint(IPAddress.Parse(host), port));
        var c = new Conn();
        c.netIO = new NetIO(sock, table, c);
        c.netIO.SetMode(NetIO.Mode.Client);
        c.netIO.FirstLevelLength = firstLevelLength; // map server uses 2 (see MapClient ctor)
        var hello = new Packet(8U);
        hello.data[7] = 16;
        c.netIO.SendPacket(hello, true, true);
        if (!c.ready.WaitOne(10000) || c.Closed) throw new Exception("key exchange failed with " + host + ":" + port);
        return c;
    }

    public void Send(ushort id, byte[] body)
    {
        var p = new Packet { data = new byte[2 + body.Length] };
        p.ID = id;
        Array.Copy(body, 0, p.data, 2, body.Length);
        netIO.SendPacket(p);
    }

    public Packet Expect(ushort id, int ms = 15000)
    {
        var end = DateTime.Now.AddMilliseconds(ms);
        Packet p;
        while (Inbox.TryTake(out p, Math.Max(0, (int)(end - DateTime.Now).TotalMilliseconds)))
        {
            if (p.ID == id) return p;
            Seen.Add(p.ID);
        }
        throw new Exception(string.Format("timed out waiting for packet 0x{0:X4} (saw: {1})", id,
            string.Join(",", Seen.Distinct().Select(x => "0x" + x.ToString("X4")))));
    }
    public List<ushort> Seen = new List<ushort>();
}

static class Program
{
    static byte[] Str(Encoding e, string s) // [len incl. NUL][bytes][NUL]
    {
        var b = e.GetBytes(s);
        var r = new byte[b.Length + 2];
        r[0] = (byte)(b.Length + 1);
        b.CopyTo(r, 1);
        return r;
    }
    static byte[] Cat(params byte[][] parts) { return parts.SelectMany(x => x).ToArray(); }
    static string Hex(byte[] b) { return BitConverter.ToString(b).Replace("-", "").ToLower(); }
    static string Md5(string s) { return Hex(MD5.Create().ComputeHash(Encoding.ASCII.GetBytes(s))); }
    static string Sha1(string s) { return Hex(SHA1.Create().ComputeHash(Encoding.ASCII.GetBytes(s))); }

    static void Step(string msg) { Console.WriteLine("[ OK ] " + msg); }

    static string Login(Conn c, ushort verId, ushort verAck, ushort allowedId, ushort loginId, ushort ackId,
                        string user, string pass, string mode)
    {
        c.Send(verId, new byte[] { 0, 0, 0, 0, 0, 0, 0, 0 });
        c.Expect(verAck);
        var allowed = c.Expect(allowedId);
        uint front = allowed.GetUInt(2), back = allowed.GetUInt(6);
        string secret = mode == "plain" ? pass : Md5(pass);
        string hash = Sha1(front.ToString() + secret + back.ToString());
        c.Send(loginId, Cat(Str(Encoding.ASCII, user), Str(Encoding.ASCII, hash)));
        int result = c.Expect(ackId).GetInt(2);
        return result == 0 ? null : "login result " + result +
            (result == -3 ? " (BADPASS)" : result == -2 ? " (UNKNOWN_ACC)" : result == -4 ? " (BANNED)" :
             result == -6 ? " (IPBLOCK: no map server registered yet)" : "");
    }

    static int Main(string[] args)
    {
        string user = args.Length > 0 ? args[0] : "test";
        string pass = args.Length > 1 ? args[1] : "test";
        string mode = args.Length > 2 ? args[2] : "md5";
        string gm = args.Length > 3 ? args[3] : "!level 50";
        string[] equipIds = args.Length > 4 && args[4] != "" ? args[4].Split(',') : new string[0];
        bool dem = args.Length > 5 && args[5] == "dem";
        string host = Environment.GetEnvironmentVariable("SAGA_HOST") ?? "127.0.0.1";
        Logger.CurrentLogger = new Logger("smoketest.log");
        // NetIO's receive path locks via Global.clientMananger, which the servers create at startup.
        Global.clientMananger = new ClientManager { waitressQueue = new AutoResetEvent(true) };
        try
        {
            // ---- login server ----
            var ls = Conn.Open(host, 12200);
            Step("login server key exchange (" + host + ":12200)");
            string err = Login(ls, 1, 2, 30, 31, 32, user, pass, mode);
            if (err != null) { Console.WriteLine("[FAIL] login server: " + err + " (password mode: " + mode + ")"); return 2; }
            Step("login server accepted " + user + "/" + pass + " (password mode: " + mode + ")");
            ls.Expect(40); // SSMG_CHAR_DATA

            byte slot = (byte)(dem ? 1 : 0);
            string name = (user.Length > 6 ? user.Substring(0, 6) : user) + DateTime.Now.ToString("HHmmss");
            // CSMG_CHAR_CREATE: slot, [len][name], race (EMIL=0, DEM=3), gender MALE=0, hairstyle 0, haircolor 50, face 0
            var nameBytes = Encoding.UTF8.GetBytes(name);
            ls.Send(160, Cat(new[] { slot, (byte)nameBytes.Length }, nameBytes, new byte[] { (byte)(dem ? 3 : 0), 0, 0, 50, 0 }));
            int create = ls.Expect(161).GetInt(2);
            if (create != 0) name = null;
            Step(name != null ? "created " + (dem ? "DEM" : "Emil") + " character " + name + " in slot " + slot
                              : "slot " + slot + " already has a character, using it");
            ls.Expect(40);

            ls.Send(167, new[] { slot });
            uint mapId = ls.Expect(168).GetUInt(2);
            Step("selected slot " + slot + ", character is on map " + mapId);
            ls.Send(50, new byte[] { 0, 0, 0, slot });
            var to = ls.Expect(51);
            byte serverId = to.GetByte(2), ipLen = to.GetByte(3);
            string ip = Encoding.UTF8.GetString(to.GetBytes((ushort)(ipLen - 1), 4));
            int port = to.GetInt((ushort)(4 + ipLen));
            if (serverId == 255) { Console.WriteLine("[FAIL] no map server hosts map " + mapId); return 3; }
            Step("login server handed off to map server " + ip + ":" + port);

            // ---- map server ----
            // The map server advertises its <Host> (127.0.0.1); inside Docker reach it via SAGA_MAP_HOST.
            string mapHost = Environment.GetEnvironmentVariable("SAGA_MAP_HOST") ?? ip;
            var ms = Conn.Open(mapHost, port, 2);
            Step("map server key exchange");
            err = Login(ms, 10, 11, 15, 16, 17, user, pass, mode);
            if (err != null) { Console.WriteLine("[FAIL] map server: " + err); return 4; }
            Step("map server accepted login");
            ms.Send(509, new byte[] { 0, 0, 0, 0, slot });      // CSMG_CHAR_SLOT (slot at offset 6)
            Thread.Sleep(3000);
            ms.Send(4606, new byte[0]);                          // CSMG_PLAYER_MAP_LOADED
            Thread.Sleep(2000);
            int got = ms.Inbox.Count;
            if (ms.Closed) { Console.WriteLine("[FAIL] map server closed the connection after entering"); return 5; }
            Step("entered the world (" + got + " packets received from map server)");

            foreach (string cmd in gm.Split(';'))
            {
                if (cmd.Trim() == "") continue;
                ms.Send(1000, Str(Encoding.UTF8, cmd.Trim()));   // CSMG_CHAT_PUBLIC
                Thread.Sleep(1500);
                Step("sent GM command: " + cmd.Trim());
            }
            int failures = 0;
            foreach (string sid in equipIds)
            {
                uint want = uint.Parse(sid);
                ms.Inbox = new BlockingCollection<Packet>();
                ms.Send(1000, Str(Encoding.UTF8, "!item " + want));
                uint invSlot = 0;
                for (;;)                                      // SSMG_ITEM_ADD: slot at 3, item ID at 7
                {
                    var add = ms.Expect(2516, 8000);
                    if (add.GetUInt(7) == want) { invSlot = add.GetUInt(3); break; }
                }
                var eq = new byte[4];                             // CSMG_ITEM_EQUIPT: inventory ID
                eq[0] = (byte)(invSlot >> 24); eq[1] = (byte)(invSlot >> 16); eq[2] = (byte)(invSlot >> 8); eq[3] = (byte)invSlot;
                ms.Send(2535, eq);
                // SSMG_ITEM_EQUIP: success echoes the item's inventory id; errors have id 0xFFFFFFFF
                // and a negative result. (Result 1 with no id is sent while swapping out the old item.)
                Packet res = null; sbyte result = 0;
                try
                {
                    for (;;)
                    {
                        res = ms.Expect(2536, 8000);
                        result = (sbyte)res.GetByte(7);
                        if (res.GetUInt(2) == invSlot || result < 0) break;
                    }
                }
                catch (Exception) { res = null; }
                if (res == null)
                {
                    Console.WriteLine("[FAIL] equip item " + want + ": no answer (server ignored the equip request)");
                    failures++;
                }
                else if (result < 0)
                {
                    Console.WriteLine("[FAIL] equip item " + want + ": result " + result);
                    failures++;
                }
                else
                    Step("equipped item " + want + " (inventory id " + invSlot + ", equip slot " + res.GetByte(6) + ")");
                Thread.Sleep(500);
            }
            ms.Send(31, new byte[] { 0 });                       // CSMG_LOGOUT (result byte)
            Thread.Sleep(3000);
            Step("logged out");
            return failures == 0 ? 0 : 6;
        }
        catch (Exception ex)
        {
            Console.WriteLine("[FAIL] " + ex.Message);
            return 1;
        }
    }
}
