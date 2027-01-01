// The network part: small UDP packets. One player hosts; everybody, the host too, is a client of that host.
// Everything important is sent again and again, so a lost packet never matters.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

namespace W2W
{
    /// <summary>Threads that can't take the game down with them: this runs in the game's own process.</summary>
    public static class Safe
    {
        public static Thread Thread(Action f) { var t = new Thread(() => { try { f(); } catch (Exception e) { Trace.WriteLine("ACR W2W: " + e); } }) { IsBackground = true, Priority = ThreadPriority.AboveNormal }; t.Start(); return t; }
    }
    public static class Clock { static readonly Stopwatch W = Stopwatch.StartNew(); public static double Ms { get { return W.Elapsed.TotalMilliseconds; } } }

    /// <summary>Where a car is and how it moves. Centimetres and degrees, as the game counts. T is in the host's clock, in ms.</summary>
    public struct State
    {
        public uint Seq; public double T; public float X, Y, Z, Pitch, Yaw, Roll, Vx, Vy, Vz, Ax, Ay, YawRate, Steer, S, Rpm, Gas, Brake, Lamps /* 1 low beam, 2 high beam, 4 reversing */; public byte Flags; /* 1: only knows the middle of the road (test cars) */ public byte[] Live; // how the wheels stand and turn, the gear, flames. Only the game knows what it means; null or all zero: nothing known
        public void Write(BinaryWriter w) { w.Write(Seq); w.Write(T); foreach (var f in Floats()) w.Write(f); w.Write(Flags); w.Write(Live ?? NoLive); }
        public const int LiveSize = 20; public static readonly byte[] NoLive = new byte[LiveSize];
        public float[] Floats() { return new[] { X, Y, Z, Pitch, Yaw, Roll, Vx, Vy, Vz, Ax, Ay, YawRate, Steer, S, Rpm, Gas, Brake, Lamps }; }
        public const int Count = 18;
        public static State Read(BinaryReader r)
        {
            var s = new State(); s.Seq = r.ReadUInt32(); s.T = r.ReadDouble(); var f = new float[Count]; for (int i = 0; i < Count; i++) f[i] = r.ReadSingle(); s.Flags = r.ReadByte(); s.Live = r.ReadBytes(LiveSize); if (s.Live.Length < LiveSize) throw new EndOfStreamException(); s.Set(f); return s;
        }
        public void Set(float[] f) { X = f[0]; Y = f[1]; Z = f[2]; Pitch = f[3]; Yaw = f[4]; Roll = f[5]; Vx = f[6]; Vy = f[7]; Vz = f[8]; Ax = f[9]; Ay = f[10]; YawRate = f[11]; Steer = f[12]; S = f[13]; Rpm = f[14]; Gas = f[15]; Brake = f[16]; Lamps = f[17]; }
        static bool Bad(float f) { return float.IsNaN(f) || Math.Abs(f) > 1e7f; } static float Fit(float f, float a, float b) { return Bad(f) ? 0 : Math.Max(a, Math.Min(b, f)); }
        /// <summary>Numbers from another PC go straight into the game, so nonsense is dropped here.</summary>
        public bool Sane() { Ax = Fit(Ax, -5000, 5000); Ay = Fit(Ay, -5000, 5000); YawRate = Fit(YawRate, -720, 720); Steer = Fit(Steer, -90, 90); if (Bad(S)) S = 0; Rpm = Fit(Rpm, 0, 25000); Gas = Fit(Gas, 0, 1); Brake = Fit(Brake, 0, 1); Lamps = Fit(Lamps, 0, 7); /* a car isn't hidden because of its rev counter */ if (double.IsNaN(T) || double.IsInfinity(T)) return false; foreach (var f in Floats()) if (float.IsNaN(f) || Math.Abs(f) > 1e7f) return false; return Math.Abs(Vx) < 15000 && Math.Abs(Vy) < 15000 && Math.Abs(Vz) < 15000; }
    }

    public enum Phase : byte { Lobby = 0, Countdown = 1, Racing = 2, Results = 3 }

    public class Player
    {
        public byte Id, Slot; public string Name = "", Car = "", Stage = ""; public bool OnStage, Bot; public float Ping; public double Finish = -1; /* ms */ public float[] Splits = NoSplits(); // seconds from this car's GO to the end of each sector, -1: not there yet
        public byte[] Damage = new byte[Hurt]; /* only the game knows what it means; all zero: whole */ public bool Home; // drove on to the marshal after the finish and stopped there
        public byte Has; /* the stage the host has picked: 0 not known, 1 has it, 2 doesn't have it, 3 has another version of it, 4 may not have it: only its name is there, or it could not be loaded */ public const byte HasIt = 1, Lacks = 2, Other = 3, Doubt = 4; public bool Out { get { return (Has == Lacks || Has == Doubt) && !OnStage; } } // can't take part
        public const int Hurt = 32; public static byte[] ReadDamage(BinaryReader r) { var b = r.ReadBytes(Hurt); if (b.Length < Hurt) throw new EndOfStreamException(); return b; }
        public const int Sectors = 6; public static float[] NoSplits() { return Enumerable.Repeat(-1f, Sectors).ToArray(); }
        public static float[] ReadSplits(BinaryReader r) { var s = new float[Sectors]; for (int i = 0; i < Sectors; i++) { var f = r.ReadSingle(); s[i] = f > 0 && f < 1e5f ? f : -1; } return s; }
        public void Write(BinaryWriter w) { w.Write(Id); w.Write(Slot); w.Write(Name); w.Write(Car); w.Write(Stage); w.Write(OnStage); w.Write(Bot); w.Write(Ping); w.Write(Finish); foreach (var f in Splits) w.Write(f); w.Write(Damage); w.Write(Home); w.Write(Has); }
        public static Player Read(BinaryReader r)
        {
            var p = new Player(); p.Id = r.ReadByte(); p.Slot = r.ReadByte(); p.Name = Text.Name(r.ReadString()); p.Car = Text.Id(r.ReadString()); p.Stage = Text.Id(r.ReadString()); p.OnStage = r.ReadBoolean(); p.Bot = r.ReadBoolean(); p.Ping = r.ReadSingle(); p.Finish = r.ReadDouble(); p.Splits = ReadSplits(r); p.Damage = ReadDamage(r); p.Home = r.ReadBoolean(); p.Has = r.ReadByte(); if (p.Has > Doubt) p.Has = 0; if (p.Slot >= Wire.Most) p.Slot = Wire.Most - 1; if (!(p.Ping >= 0 && p.Ping < 10000)) p.Ping = 0; if (!(p.Finish > 0 && p.Finish < 1e8)) p.Finish = -1; return p;
        }
    }

    public class Lobby
    {
        public uint Seq; /* a late packet must not bring back how things were */ public Phase Phase; public uint Race; public double Go; public float Gap; public string Stage = ""; /* what the host has picked in the menu: place/stage */ public string Title = ""; /* and what it is called there, for who doesn't have it */ public ushort Metres; /* its length in the game's list, 0: not known */ public string Weather = ""; /* and its weather and time, see W2W.Weather */ public bool Ready; /* the host has gone there: only now may the others */ public bool Thin; /* less cloud behind the cars, for all */ public byte Laps = 1; /* only where the stage is a circuit */ public List<Player> Players = new List<Player>();
        public void Write(BinaryWriter w) { w.Write(Seq); w.Write((byte)Phase); w.Write(Race); w.Write(Go); w.Write(Gap); w.Write(Stage); w.Write(Title); w.Write(Metres); w.Write(Weather); w.Write(Ready); w.Write(Thin); w.Write(Laps); w.Write((byte)Players.Count); foreach (var p in Players) p.Write(w); }
        public static Lobby Read(BinaryReader r)
        {
            var l = new Lobby(); l.Seq = r.ReadUInt32(); l.Phase = (Phase)r.ReadByte(); l.Race = r.ReadUInt32(); l.Go = r.ReadDouble(); l.Gap = r.ReadSingle(); l.Stage = Text.Place(r.ReadString()); l.Title = Text.Title(r.ReadString()); l.Metres = r.ReadUInt16(); l.Weather = W2W.Weather.Clean(r.ReadString()); l.Ready = r.ReadBoolean(); l.Thin = r.ReadBoolean(); l.Laps = Lap(r.ReadByte()); int n = Math.Min((int)r.ReadByte(), Wire.Most); for (int i = 0; i < n; i++) l.Players.Add(Player.Read(r)); if (l.Phase > Phase.Results) l.Phase = Phase.Lobby; if (!(l.Gap >= 0 && l.Gap <= 120)) l.Gap = 0; if (!(Math.Abs(l.Go) < 1e12)) throw new InvalidDataException(); return l;
        }
        public const int MostLaps = 20; public static byte Lap(int n) { return (byte)Math.Max(1, Math.Min(MostLaps, n)); }
        public Player Of(int id) { return Players.FirstOrDefault(p => p.Id == id); }
    }

    public static class Text
    {
        public static string Name(string s) { s = new string((s ?? "").Where(c => char.IsLetterOrDigit(c) || c == ' ' || c == '-' || c == '_' || c == '.').ToArray()).Trim(); while (Encoding.UTF8.GetByteCount(s) > 23) s = s.Substring(0, s.Length - 1); return s == "" ? "Player" : s; }
        /// <summary>A car or stage name of the game or of a mod: letters, digits, spaces, a few signs, and / between two names. It is never changed: it fits, or it is nothing. It goes into the game, the log and the files' text, but never into a path; .. is refused all the same.</summary>
        public static string Id(string s) { return Good(s, 63) ? s : ""; }
        static bool Good(string s, int most) { return !string.IsNullOrEmpty(s) && Encoding.UTF8.GetByteCount(s) <= most && s.Trim() == s && !s.Contains("..") && s.All(c => char.IsLetterOrDigit(c) || " _-.+()&'/".IndexOf(c) >= 0); }
        /// <summary>A stage in the menu: its place and its variant, each with a name as long as Id allows, and exactly one / between them. Or the variant alone.</summary>
        public static string Place(string s) { var p = (s ?? "").Split('/'); return p.Length <= 2 && p.All(x => Good(x, 63)) ? s : ""; }
        /// <summary>What the stage is called on the page: anything readable, on one line.</summary>
        public static string Title(string s) { s = new string((s ?? "").Where(c => !char.IsControl(c) && c != '|' && !char.IsSurrogate(c)).ToArray()).Trim(); while (Encoding.UTF8.GetByteCount(s) > 60) s = s.Substring(0, s.Length - 1).TrimEnd(); return s; }
        /// <summary>A short number for a stage's name, to know what an answer is about.</summary>
        public static ushort Sum(string s) { uint h = 2166136261; foreach (var b in Encoding.UTF8.GetBytes(s ?? "")) h = unchecked((h ^ b) * 16777619); return (ushort)(h ^ h >> 16); }
    }

    /// <summary>The weather and the time of day the host has set, as the game's menu part writes them down: 15 numbers with commas between them, in the order of the list W in menu.lua. They go
    /// straight into the game's settings on every other PC, so each has to be a number the game itself could have. The text is never changed: both ends compare it letter by letter.</summary>
    public static class Weather
    {
        static readonly double[][] Fit = { new[] { 0.0, 11, 0 }, new[] { -1000.0, 1000, 1 }, new[] { 0.0, 1, 0 }, new[] { 0.0, 11, 0 }, new[] { -1000.0, 1000, 1 }, new[] { 0.0, 1, 0 }, new[] { 0.0, 1000, 0 }, new[] { 0.0, 1000, 0 }, new[] { 0.0, 1, 0 }, new[] { 0.0, 86400, 1 }, new[] { 0.0, 1000, 0 }, new[] { -2147483648.0, 2147483647, 0 }, new[] { 0.0, 1000, 1 }, new[] { 0.0, 1000, 1 }, new[] { 0.0, 20, 0 } }; // least, most, 1: may have a fraction
        public static string Clean(string s)
        {
            if (string.IsNullOrEmpty(s) || s.Length > 120) return ""; var p = s.Split(','); if (p.Length != Fit.Length) return "";
            for (int i = 0; i < p.Length; i++)
            {
                double v; var x = p[i]; if (x.Length == 0 || x.Length > 13 || x.Any(c => !(c >= '0' && c <= '9' || c == '.' && Fit[i][2] == 1 || c == '-' && Fit[i][0] < 0))) return "";
                if (!double.TryParse(x, System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out v) || v < Fit[i][0] || v > Fit[i][1]) return "";
            }
            return s;
        }
    }

    public static class Wire
    {
        public const int Most = 4, Port = 27960; public const byte Version = 8;
        public enum Kind : byte { Join = 1, Welcome, Refuse, Ping, Pong, State, Lobby, Info, Leave, Begin }
        public static byte[] Pack(Kind k, Action<BinaryWriter> body) { var m = new MemoryStream(); var w = new BinaryWriter(m, Encoding.UTF8); w.Write((byte)'W'); w.Write((byte)'2'); w.Write(Version); w.Write((byte)k); if (body != null) body(w); w.Flush(); return m.ToArray(); }
        /// <summary>null when it isn't ours. A different version is still opened, so the host can say so.</summary>
        public static BinaryReader Open(byte[] b, int n, out Kind k, out byte version)
        {
            k = 0; version = 0; if (n < 4 || n > 1400 || b[0] != 'W' || b[1] != '2') return null; version = b[2]; k = (Kind)b[3]; return new BinaryReader(new MemoryStream(b, 4, n - 4), Encoding.UTF8);
        }
        public static Socket Socket(int port, bool any)
        {
            var s = new Socket(AddressFamily.InterNetwork, SocketType.Dgram, ProtocolType.Udp); s.IOControl(unchecked((int)0x9800000C), new byte[] { 0, 0, 0, 0 }, null); // someone leaving must not break the socket
            s.Bind(new IPEndPoint(any ? IPAddress.Any : IPAddress.Any, port)); return s;
        }
        /// <summary>The next packet, or 0 when there was none for so long. It asks first: a receive that times out makes an exception every time, twenty a second, and now and then .NET itself broke while
        /// it made one. That ended the thread, and the player was there for the others no more, or saw nobody, for the rest of the evening.</summary>
        public static int Next(Socket s, byte[] b, ref EndPoint from, int ms) { return s.Poll(ms * 1000, SelectMode.SelectRead) ? s.ReceiveFrom(b, ref from) : 0; }
        public static uint Random() { var b = new byte[4]; using (var r = RandomNumberGenerator.Create()) r.GetBytes(b); return BitConverter.ToUInt32(b, 0) | 1; }
        public static string Code() { const string a = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"; var b = new byte[5]; using (var r = RandomNumberGenerator.Create()) r.GetBytes(b); return new string(b.Select(x => a[x % a.Length]).ToArray()); }
    }

    /// <summary>The host. Passes every car on to the others at once and runs the race.</summary>
    public class Server : IDisposable
    {
        class Seat { public Player P; public EndPoint At; public string Asked; public uint Token, Nonce, Seq, InfoSeq; public double Seen, Pinged = -1, In = -1, Off, OffSince = -1, Moved; public float Far; /* how far along the road it was when it last got on, and when that was */ public bool Spoke; public byte Has; public ushort Of; /* what it said about having which stage */ }
        public const double Silent = 8000, Kept = 30000; // ms without a word: from then on nobody waits for this player; and from then on the seat is free. A game that loads or a line that breaks comes back to its own seat
        public double Patience = 120000; /* so long after the last car is in the results come, wherever the cars are */ public double Still = 60000; /* and a car that has not got 50 m further for so long isn't waited for, once somebody is in. Its time still counts when it comes */ uint _states;
        readonly Socket _s; readonly Thread _t; volatile bool _stop; readonly object _lock = new object(); readonly List<Seat> _seats = new List<Seat>(); readonly Lobby _l = new Lobby(); double _next, _together = -1;
        public readonly string Code; bool _there; public float Gap; public bool Thin; public int Laps = 3; public int Order; /* the grid: 0 last race's result, 1 by lot, 2 as the host puts them */ readonly Random _lot = new Random(); public bool Auto = true; public double Lead = 12000; public readonly int Port;
        public Server(int port, string code)
        {
            Code = code; _s = Wire.Socket(port, true); Port = ((IPEndPoint)_s.LocalEndPoint).Port; _t = Safe.Thread(Run);
        }
        void Send(byte[] b, EndPoint to) { try { _s.SendTo(b, to); } catch (Exception) { } } // whatever is wrong with one address, the others go on
        void Run()
        {
            var b = new byte[2048];
            while (!_stop)
            {
                EndPoint from = new IPEndPoint(IPAddress.Any, 0); int n = 0;
                try { n = Wire.Next(_s, b, ref from, 50); } catch (Exception) { if (_stop) return; n = 0; Thread.Sleep(1); }
                try { lock (_lock)
                {
                    if (n > 0 && !Mirror(b, n)) try { Take(b, n, from); } catch (Exception) { } // a broken packet: forget it
                    if (Clock.Ms >= _next) { _next = Clock.Ms + 100; Step(); }
                } } catch (Exception e) { Trace.WriteLine("ACR W2W: " + e); } // this thread must live as long as the race
            }
        }
        // ---- the address the internet sees: a public STUN server says it. Only asked when the host wants it.
        volatile byte[] _ask; public volatile string Public = "";
        public void AskPublic()
        {
            if (_ask != null) return; var q = new byte[20]; using (var r = RandomNumberGenerator.Create()) r.GetBytes(q); q[0] = 0; q[1] = 1; q[2] = q[3] = 0; q[4] = 0x21; q[5] = 0x12; q[6] = 0xA4; q[7] = 0x42; _ask = q; Public = "...";
            Safe.Thread(() =>
            {
                for (int i = 0; i < 6 && !_stop && Public == "..."; i++)
                {
                    var h = i % 2 == 0 ? "stun.l.google.com:19302" : "stun.cloudflare.com:3478"; var p = h.Split(':');
                    try { var ip = Dns.GetHostAddresses(p[0]).FirstOrDefault(x => x.AddressFamily == AddressFamily.InterNetwork); if (ip != null) Send(q, new IPEndPoint(ip, int.Parse(p[1]))); } catch (SocketException) { } catch (ObjectDisposedException) { }
                    for (int k = 0; k < 20 && Public == "..." && !_stop; k++) Thread.Sleep(50);
                }
                if (Public == "...") Public = "?"; _ask = null;
            });
        }
        public static string Mirrored(byte[] b, int n, byte[] ask)
        {
            if (n < 20 || b[0] != 1 || b[1] != 1) return null; for (int i = 4; i < 20; i++) if (b[i] != ask[i]) return null;
            for (int at = 20; at + 4 <= n; ) { int kind = b[at] << 8 | b[at + 1], size = b[at + 2] << 8 | b[at + 3]; if (at + 4 + size > n) return null; if (kind == 0x20 && size >= 8 && b[at + 5] == 1) return (b[at + 8] ^ 0x21) + "." + (b[at + 9] ^ 0x12) + "." + (b[at + 10] ^ 0xA4) + "." + (b[at + 11] ^ 0x42); at += 4 + (size + 3) / 4 * 4; }
            return null;
        }
        bool Mirror(byte[] b, int n) { var q = _ask; if (q == null) return false; var s = Mirrored(b, n, q); if (s != null) Public = s; return s != null; }
        void Refuse(EndPoint to, string why) { Send(Wire.Pack(Wire.Kind.Refuse, w => w.Write(why)), to); }
        void Take(byte[] b, int n, EndPoint from)
        {
            Wire.Kind k; byte v; var r = Wire.Open(b, n, out k, out v); if (r == null) return;
            if (k == Wire.Kind.Join)
            {
                if (v != Wire.Version) { Refuse(from, "Not the same version of ACR W2W. Everybody needs the same one."); return; }
                var nonce = r.ReadUInt32(); var code = r.ReadString(); var name = Text.Name(r.ReadString()); var bot = r.ReadBoolean();
                if (!string.Equals(code.Trim(), Code, StringComparison.OrdinalIgnoreCase)) { Refuse(from, "Wrong code. Ask the host for the code on their screen."); return; }
                var seat = _seats.FirstOrDefault(x => x.Nonce == nonce); if (seat != null) seat.At = from; // the same player, perhaps through another door of their router
                if (seat == null) // the same player again after a crash: the old seat, with its number, grid place and times
                {
                    seat = _seats.FirstOrDefault(x => x.Asked == name && x.P.Bot == bot && Clock.Ms - x.Seen > 1500 && ((IPEndPoint)x.At).Address.Equals(((IPEndPoint)from).Address));
                    if (seat != null) { seat.At = from; seat.Nonce = nonce; seat.Token = Wire.Random(); seat.Seq = seat.InfoSeq = 0; seat.Pinged = -1; seat.Off = 0; seat.OffSince = -1; }
                }
                if (seat == null)
                {
                    if (_seats.Count >= Wire.Most) { var gone = _seats.Where(x => Clock.Ms - x.Seen > Silent).OrderBy(x => x.Seen).FirstOrDefault(); if (gone != null) _seats.Remove(gone); }
                    if (_seats.Count >= Wire.Most) { Refuse(from, "The race is full: " + Wire.Most + " cars at most."); return; }
                    byte id = 0; while (_seats.Any(x => x.P.Id == id)) id++; var free = name; for (int i = 2; _seats.Any(x => x.P.Name == free); i++) free = Text.Name(name.Length > 18 ? name.Substring(0, 18) : name) + " " + i;
                    seat = new Seat { Moved = Clock.Ms, At = from, Asked = name, Nonce = nonce, Token = Wire.Random(), P = new Player { Id = id, Name = free, Bot = bot, Slot = Free() } }; _seats.Add(seat);
                }
                seat.Seen = Clock.Ms; Send(Wire.Pack(Wire.Kind.Welcome, w => { w.Write(nonce); w.Write(seat.P.Id); w.Write(seat.Token); }), from); return;
            }
            if (v != Wire.Version) return; var token = r.ReadUInt32(); var me = _seats.FirstOrDefault(x => x.Token == token); if (me == null) return; me.Seen = Clock.Ms; me.Spoke = true;
            switch (k)
            {
                case Wire.Kind.Ping: { var t = r.ReadDouble(); var ping = r.ReadSingle(); if (t > me.Pinged) { me.Pinged = t; me.At = from; } /* a router may give a player a new port in the middle of a race */ me.P.Ping = ping >= 0 && ping < 10000 ? ping : 0; Send(Wire.Pack(Wire.Kind.Pong, w => { w.Write(t); w.Write(Clock.Ms); }), from); break; }
                case Wire.Kind.State:
                    {
                        var s = State.Read(r); if (!s.Sane() || (me.Seq != 0 && (int)(s.Seq - me.Seq) <= 0)) return; me.Seq = s.Seq; if (Math.Abs(s.S - me.Far) > 5000) { me.Far = s.S; me.Moved = Clock.Ms; } s.T = Timed(me, s.T); s.Seq = ++_states; // counted here: whoever gets this player's number next goes on from there
                        var o = Wire.Pack(Wire.Kind.State, w => { w.Write(me.P.Id); s.Write(w); }); foreach (var x in _seats) if (x != me) Send(o, x.At); break;
                    }
                case Wire.Kind.Info:
                    {
                        var seq = r.ReadUInt32(); var car = Text.Id(r.ReadString()); var stage = Text.Id(r.ReadString()); var on = r.ReadBoolean(); var race = r.ReadUInt32(); var fin = r.ReadDouble(); var splits = Player.ReadSplits(r); var hurt = Player.ReadDamage(r); var home = r.ReadBoolean(); var has = r.ReadByte(); var of = r.ReadUInt16();
                        if (me.InfoSeq != 0 && (int)(seq - me.InfoSeq) <= 0) return; me.InfoSeq = seq; me.P.Car = car; me.P.Stage = stage; me.P.OnStage = on; me.P.Damage = hurt; me.Has = has <= Player.Doubt ? has : (byte)0; me.Of = of; Judge();
                        if (race == _l.Race && _l.Phase != Phase.Lobby && me.P.Finish < 0 && fin > 0 && fin < 1e8 && Clock.Ms > _l.Go) { me.P.Finish = fin; me.In = Clock.Ms; } if (race == _l.Race && (_l.Phase == Phase.Racing || _l.Phase == Phase.Results)) { me.P.Splits = splits; if (home && me.P.Finish > 0) me.P.Home = true; } break;
                    }
                case Wire.Kind.Begin: if (me.P.Id == 0) { var x = r.ReadUInt32(); if (x == _l.Race) Begin(); } break;
                case Wire.Kind.Leave: _seats.Remove(me); break;
            }
        }
        /// <summary>A car whose time is seconds off is never drawn by the others. If one stays off, its clock is wrong and not the line: then it is put right by a fixed amount, so that it still moves evenly.</summary>
        static double Timed(Seat x, double t)
        {
            var now = Clock.Ms; var late = now - t - x.Off; if (late > -500 && late < 1500) x.OffSince = -1;
            else if (x.OffSince < 0) x.OffSince = now; else if (now - x.OffSince > 1000) { x.Off = now - t - x.P.Ping / 2; if (Math.Abs(x.Off) < 1000) x.Off = 0; x.OffSince = -1; }
            return t + x.Off;
        }
        byte Free() { byte s = 0; while (_seats.Any(x => x.P.Slot == s)) s++; return s; }
        bool Settled { get { return _l.Phase == Phase.Lobby || _l.Phase == Phase.Results; } }
        /// <summary>One place further to the front; the first one goes to the back.</summary>
        /// <summary>The host drags a player to another place in the starting order. From then on the order is as chosen.</summary>
        public void Place(int id, int slot)
        {
            lock (_lock) { if (!Settled) return; Order = 2; var q = _seats.OrderBy(x => x.P.Slot).ToList(); var i = q.FindIndex(x => x.P.Id == id); if (i < 0) return; var s = q[i]; q.RemoveAt(i); q.Insert(Math.Max(0, Math.Min(q.Count, slot)), s); for (byte k = 0; k < q.Count; k++) q[k].P.Slot = k; Tell(); }
        }
        public void Up(int id)
        {
            lock (_lock) { if (!Settled) return; var q = _seats.OrderBy(x => x.P.Slot).ToList(); var i = q.FindIndex(x => x.P.Id == id); if (i < 0) return; var s = q[i]; q.RemoveAt(i); q.Insert(i == 0 ? q.Count : i - 1, s); for (byte k = 0; k < q.Count; k++) q[k].P.Slot = k; Tell(); }
        }
        /// <summary>What stands on the host's page now. Something else than before: the others wait again until the host has gone there.</summary>
        public void Pick(string stage, string weather = "", string title = "", int metres = 0) { lock (_lock) { stage = Text.Place(stage); _l.Title = stage == "" ? "" : Text.Title(title); _l.Metres = (ushort)Math.Max(0, Math.Min(65535, metres)); weather = Weather.Clean(weather); if (stage != _l.Stage || weather != _l.Weather) _l.Ready = false; _l.Stage = stage; _l.Weather = weather; Judge(); } }
        /// <summary>What a player said about having the stage only counts for the stage that is picked now.</summary>
        void Judge() { var sum = Text.Sum(_l.Stage); foreach (var x in _seats) x.P.Has = _l.Stage != "" && x.Of == sum && x.P.Id != 0 ? x.Has : (byte)0; }
        /// <summary>Who can't take part because the stage isn't in their game. The race neither waits for them nor for their finish.</summary>
        public string Without() { lock (_lock) return string.Join(", ", _seats.Where(x => x.P.Out).Select(x => x.P.Name)); }
        public void Go(bool there = true) { lock (_lock) if (_l.Stage != "") { _l.Ready = there; Tell(); } } // false: the host's game could not load it
        static void Fresh(Player p) { p.Finish = -1; p.Splits = Player.NoSplits(); p.Home = false; }
        /// <summary>Everybody to the grid. The order: last race's finishers first, in their order; at first by who joined. Or by lot, or as the host wants it.</summary>
        void Begin()
        {
            byte i = 0; var order = Order; foreach (var x in _seats.OrderBy(x => x.P.Out).ThenBy(x => order == 1 ? _lot.NextDouble() : order == 2 || x.P.Finish < 0 ? (order == 2 ? 0 : double.MaxValue) : x.P.Finish).ThenBy(x => x.P.Slot).ToList()) { x.P.Slot = i++; Fresh(x.P); x.Moved = Clock.Ms + Lead + x.P.Slot * Gap * 1000; /* nobody stands still before their own start */ }
            _l.Race++; _l.Gap = Gap; _l.Go = Clock.Ms + Lead; _l.Phase = Phase.Countdown; Tell();
        }
        public void Start() { lock (_lock) if (_seats.Count > 0) Begin(); }
        public void BackToLobby() { lock (_lock) { _l.Phase = Phase.Lobby; _together = -1; } }
        /// <summary>Why the race can't start yet, or "".</summary>
        public string Waiting() { lock (_lock) return WaitingFor(); }
        string WaitingFor()
        {
            if (_seats.Count == 0) return "Nobody is here yet."; var off = _seats.Where(x => !x.P.OnStage && !x.P.Out).Select(x => x.P.Name).ToList(); if (off.Count > 0) return "Not on a stage yet: " + string.Join(", ", off);
            var host = _seats.FirstOrDefault(x => x.P.Id == 0); var stage = (host ?? _seats[0]).P.Stage; var other = _seats.Where(x => !x.P.Out && !string.Equals(x.P.Stage, stage, StringComparison.OrdinalIgnoreCase)).Select(x => x.P.Name).ToList(); return other.Count > 0 ? "On another stage than the host: " + string.Join(", ", other) : "";
        }
        void Step()
        {
            var now = Clock.Ms; _seats.RemoveAll(x => now - x.Seen > (x.Spoke ? Kept : 3000)); foreach (var x in _seats) if (now - x.Seen > Silent) x.P.OnStage = false; var here = _seats.Where(x => now - x.Seen <= Silent && !x.P.Out).ToList();
            var there = here.Any(x => x.P.Id == 0 && x.P.OnStage); if (there && _l.Stage != "") _l.Ready = true; else if (_there && !there) _l.Ready = false; _there = there; /* back in the menu the host may pick another one */ if (_l.Phase == Phase.Countdown && now >= _l.Go) _l.Phase = Phase.Racing;
            var done = here.Where(x => x.P.Finish > 0).ToList(); if (_l.Phase == Phase.Racing && done.Count > 0 && here.All(x => x.P.Finish > 0 || now - x.Moved > Still) && (done.All(x => x.P.Home || !x.P.OnStage) || now - done.Max(x => x.In) > Patience)) _l.Phase = Phase.Results; // all who still drive are in, and at the marshal or back in the menu
            if (_l.Phase != Phase.Lobby && _seats.All(x => !x.P.OnStage)) { _l.Phase = Phase.Lobby; _together = -1; foreach (var x in _seats) Fresh(x.P); } // all went back to the menu
            if (_l.Phase == Phase.Lobby && Auto && _seats.Count(x => !x.P.Out) > 1 && WaitingFor() == "") { if (_together < 0) _together = now; else if (now - _together > 3000) Begin(); } else if (_l.Phase == Phase.Lobby) _together = -1;
            Tell();
        }
        void Tell() { _l.Seq++; _l.Thin = Thin; if (Settled || _l.Phase == Phase.Countdown) _l.Laps = Lobby.Lap(Laps); /* never in the middle of a race */ _l.Players = _seats.Select(x => x.P).ToList(); var o = Wire.Pack(Wire.Kind.Lobby, _l.Write); foreach (var x in _seats) Send(o, x.At); }
        /// <summary>The host closes the race: the others needn't wait for it to come back.</summary>
        public void Goodbye() { if (_stop) return; lock (_lock) for (int i = 0; i < 2; i++) foreach (var x in _seats) Send(Wire.Pack(Wire.Kind.Leave, w => w.Write(x.Nonce)), x.At); }
        public void Dispose() { Goodbye(); _stop = true; _s.Close(); _t.Join(500); }
    }

    /// <summary>A bad line, for trying things out: delay with jitter, and lost packets.</summary>
    public class Line { public double Delay, Jitter, Loss; }

    public class Client : IDisposable
    {
        readonly Socket _s; readonly EndPoint _host; readonly Thread _t; volatile bool _stop; readonly object _lock = new object(); readonly string _code, _name; readonly uint _nonce = Wire.Random(); readonly bool _bot;
        uint _token, _seq; double _nextJoin, _nextPing, _nextInfo, _heard, _began = Clock.Ms; readonly Queue<double[]> _pings = new Queue<double[]>(); double _off, _aim, _slid; bool _synced; uint _infos;
        readonly Line _line; readonly Random _rnd = new Random(), _rnd2 = new Random(Environment.TickCount ^ 0x5A5A); /* one for each direction: two threads on one break it, and then nothing gets through */ readonly List<KeyValuePair<double, byte[]>> _out = new List<KeyValuePair<double, byte[]>>(), _in = new List<KeyValuePair<double, byte[]>>();
        public volatile string Error = ""; public int Id = -1; public float Ping; public Lobby Lobby = new Lobby(); readonly Dictionary<int, State> _cars = new Dictionary<int, State>();
        string _car = "", _stage = ""; bool _on; uint _race; double _finish = -1; float[] _splits = Player.NoSplits(); byte[] _hurt = new byte[Player.Hurt]; bool _home;
        /// <summary>Nothing heard for seconds. It keeps knocking and gets its own seat back.</summary>
        public bool Lost { get { return _token != 0 && Clock.Ms - _heard > 3000; } }
        void Knock() { Send(Wire.Pack(Wire.Kind.Join, w => { w.Write(_nonce); w.Write(_code); w.Write(_name); w.Write(_bot); })); }
        public bool Connected { get { return _token != 0 && Error == ""; } }
        public Client(IPEndPoint host, string code, string name, bool bot = false, Line line = null)
        {
            _host = host; _code = code; _name = name; _bot = bot; _line = line; _s = Wire.Socket(0, false); _t = Safe.Thread(Run);
        }
        void Raw(byte[] b) { try { _s.SendTo(b, _host); } catch (Exception) { } }
        void Send(byte[] b) { if (_line == null) { Raw(b); return; } lock (_out) if (_rnd.NextDouble() >= _line.Loss) _out.Add(new KeyValuePair<double, byte[]>(Clock.Ms + _line.Delay + _rnd.NextDouble() * _line.Jitter, b)); }
        static List<byte[]> Due(List<KeyValuePair<double, byte[]>> q) { lock (q) { var now = Clock.Ms; var d = q.Where(x => x.Key <= now).OrderBy(x => x.Key).Select(x => x.Value).ToList(); q.RemoveAll(x => x.Key <= now); return d; } }
        void Run()
        {
            var b = new byte[2048];
            while (!_stop)
            {
                EndPoint from = new IPEndPoint(IPAddress.Any, 0); int n = 0; try { n = Wire.Next(_s, b, ref from, _line == null ? 50 : 1); } catch (Exception) { if (_stop) return; n = 0; Thread.Sleep(1); }
                try
                {
                    if (n > 0 && from.Equals(_host)) { var c = new byte[n]; Array.Copy(b, c, n); if (_line == null) Take(c); else lock (_in) if (_rnd2.NextDouble() >= _line.Loss) _in.Add(new KeyValuePair<double, byte[]>(Clock.Ms + _line.Delay + _rnd2.NextDouble() * _line.Jitter, c)); }
                    if (_line != null) { foreach (var x in Due(_in)) Take(x); foreach (var x in Due(_out)) Raw(x); }
                    Step();
                }
                catch (Exception e) { Trace.WriteLine("ACR W2W: " + e); }
            }
        }
        void Step()
        {
            if (Error != "") return; var now = Clock.Ms;
            if (_token == 0) { if (now - _began > 12000) { Error = "No answer from the host. Is the address right, and is the port open?"; return; } if (now >= _nextJoin) { _nextJoin = now + 400; Knock(); } return; }
            if (now - _heard > 2000 && now >= _nextJoin) { _nextJoin = now + 1000; Knock(); }
            if (now - _heard > Server.Kept) { Error = "The connection to the host was lost."; return; }
            if (now >= _nextPing) { _nextPing = now + (_pings.Count < 8 ? 100 : 500); Send(Wire.Pack(Wire.Kind.Ping, w => { w.Write(_token); w.Write(Clock.Ms); w.Write(Ping); })); }
            if (now >= _nextInfo) { _nextInfo = now + 200; lock (_lock) Send(Wire.Pack(Wire.Kind.Info, w => { w.Write(_token); w.Write(++_infos); w.Write(_car); w.Write(_stage); w.Write(_on); w.Write(_race); w.Write(_finish); foreach (var f in _splits) w.Write(f); w.Write(_hurt); w.Write(_home); w.Write(_has); w.Write(_of); })); }
        }
        void Take(byte[] b)
        {
            try
            {
                Wire.Kind k; byte v; var r = Wire.Open(b, b.Length, out k, out v); if (r == null) return;
                if (k == Wire.Kind.Refuse) { if (_token == 0) { var s = r.ReadString(); Error = s.Length > 200 ? s.Substring(0, 200) : s; } return; }
                if (v != Wire.Version) return; var now = Clock.Ms;
                lock (_lock) switch (k)
                    {
                        case Wire.Kind.Welcome: if (r.ReadUInt32() == _nonce) { int id = r.ReadByte(); var token = r.ReadUInt32(); _heard = now; if (token != _token) { if (id != Id) _cars.Clear(); Id = id; _token = token; } } break;
                        case Wire.Kind.Leave: if (r.ReadUInt32() == _nonce) Error = "The host has closed the race."; break;
                        case Wire.Kind.Pong:
                            {
                                _heard = now; double sent = r.ReadDouble(), host = r.ReadDouble(), trip = now - sent; if (trip < 0 || trip > 5000) return; _pings.Enqueue(new[] { trip, host - (sent + trip / 2) }); while (_pings.Count > 20) _pings.Dequeue();
                                var best = _pings.OrderBy(x => x[0]).First(); _aim = best[1]; Slide(); Ping = (float)_pings.Average(x => x[0]); _synced = _pings.Count >= 3; break; // the quickest round trip tells the time best
                            }
                        case Wire.Kind.Lobby: if (_token != 0) { _heard = now; var l = W2W.Lobby.Read(r); if (Lobby.Seq != 0 && (int)(l.Seq - Lobby.Seq) <= 0) return; Lobby = l; foreach (var gone in _cars.Keys.Where(i => Lobby.Of(i) == null).ToList()) _cars.Remove(gone); } break;
                        case Wire.Kind.State: { int id = r.ReadByte(); var s = State.Read(r); State was; if (_token == 0 || id == Id || !s.Sane()) return; if (_cars.TryGetValue(id, out was) && (int)(s.Seq - was.Seq) <= 0) return; _cars[id] = s; break; }
                    }
            }
            catch (Exception) { } // a broken packet: forget it
        }
        public bool Synced { get { return _synced; } }
        /// <summary>A better idea of the host's time comes in slowly, 1 ms in 100: at 150 km/h a step of 10 ms is a jump of 40 cm, for every car.</summary>
        double Slide() { var now = Clock.Ms; double d = _aim - _off, most = (now - _slid) * 0.01; _off = Math.Abs(d) > 50 || _pings.Count < 10 ? _aim : _off + Math.Max(-most, Math.Min(most, d)); _slid = now; return _off; }
        public double HostNow { get { lock (_lock) return Clock.Ms + Slide(); } }
        public double Offset { get { lock (_lock) return Slide(); } }
        /// <summary>s.T is in this PC's clock; it goes out in the host's.</summary>
        public void Move(State s) { if (!Connected || !_synced) return; lock (_lock) { s.T += Slide(); s.Seq = ++_seq; } if (s.Sane()) Send(Wire.Pack(Wire.Kind.State, w => { w.Write(_token); s.Write(w); })); }
        /// <summary>Is the stage the host has picked in this game? What: see Player.Has.</summary>
        public void Have(int what, string stage) { lock (_lock) { _has = (byte)(what >= 0 && what <= Player.Doubt ? what : 0); _of = Text.Sum(stage); } } byte _has; ushort _of;
        public void Tell(string car, string stage, bool on, uint race, double finish, float[] splits = null, byte[] damage = null, bool home = false) { lock (_lock) { _hurt = damage != null && damage.Length == Player.Hurt ? damage : new byte[Player.Hurt]; _home = home; _splits = splits != null && splits.Length == Player.Sectors ? splits : Player.NoSplits(); _car = Text.Id(car); _stage = Text.Id(stage); _on = on; _race = race; _finish = finish; } }
        public void Begin() { uint race; lock (_lock) race = Lobby.Race; if (Connected) for (int i = 0; i < 3; i++) Send(Wire.Pack(Wire.Kind.Begin, w => { w.Write(_token); w.Write(race); })); } // three times: the host only takes the first
        public Dictionary<int, State> Cars() { lock (_lock) return new Dictionary<int, State>(_cars); }
        public Lobby Now() { lock (_lock) return Lobby; }
        /// <summary>The game closes: tell the host, without waiting for anything.</summary>
        public void Goodbye() { if (_token != 0) for (int i = 0; i < 2; i++) Raw(Wire.Pack(Wire.Kind.Leave, w => w.Write(_token))); }
        public void Dispose() { if (_token != 0) for (int i = 0; i < 2; i++) Raw(Wire.Pack(Wire.Kind.Leave, w => w.Write(_token))); _stop = true; _s.Close(); _t.Join(500); }
    }
}
