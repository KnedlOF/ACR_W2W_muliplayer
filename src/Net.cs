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
        public uint Seq; public double T; public float X, Y, Z, Pitch, Yaw, Roll, Vx, Vy, Vz, Ax, Ay, YawRate, Steer, S, Rpm, Gas, Brake, Lamps /* 1 low beam, 2 high beam, 4 reversing */; public byte Flags; // 1: only knows the middle of the road (test cars)
        public void Write(BinaryWriter w) { w.Write(Seq); w.Write(T); foreach (var f in Floats()) w.Write(f); w.Write(Flags); }
        public float[] Floats() { return new[] { X, Y, Z, Pitch, Yaw, Roll, Vx, Vy, Vz, Ax, Ay, YawRate, Steer, S, Rpm, Gas, Brake, Lamps }; }
        public const int Count = 18;
        public static State Read(BinaryReader r)
        {
            var s = new State(); s.Seq = r.ReadUInt32(); s.T = r.ReadDouble(); var f = new float[Count]; for (int i = 0; i < Count; i++) f[i] = r.ReadSingle(); s.Flags = r.ReadByte(); s.Set(f); return s;
        }
        public void Set(float[] f) { X = f[0]; Y = f[1]; Z = f[2]; Pitch = f[3]; Yaw = f[4]; Roll = f[5]; Vx = f[6]; Vy = f[7]; Vz = f[8]; Ax = f[9]; Ay = f[10]; YawRate = f[11]; Steer = f[12]; S = f[13]; Rpm = f[14]; Gas = f[15]; Brake = f[16]; Lamps = f[17]; }
        /// <summary>Numbers from another PC go straight into the game, so nonsense is dropped here.</summary>
        public bool Sane() { if (double.IsNaN(T) || double.IsInfinity(T)) return false; foreach (var f in Floats()) if (float.IsNaN(f) || Math.Abs(f) > 1e7f) return false; return Math.Abs(Vx) < 15000 && Math.Abs(Vy) < 15000 && Math.Abs(Vz) < 15000; }
    }

    public enum Phase : byte { Lobby = 0, Countdown = 1, Racing = 2, Results = 3 }

    public class Player
    {
        public byte Id, Slot; public string Name = "", Car = "", Stage = ""; public bool OnStage, Bot; public float Ping; public double Finish = -1; /* ms */ public float[] Splits = NoSplits(); // seconds from this car's GO to the end of each sector, -1: not there yet
        public const int Sectors = 6; public static float[] NoSplits() { return Enumerable.Repeat(-1f, Sectors).ToArray(); }
        public static float[] ReadSplits(BinaryReader r) { var s = new float[Sectors]; for (int i = 0; i < Sectors; i++) { var f = r.ReadSingle(); s[i] = f > 0 && f < 1e5f ? f : -1; } return s; }
        public void Write(BinaryWriter w) { w.Write(Id); w.Write(Slot); w.Write(Name); w.Write(Car); w.Write(Stage); w.Write(OnStage); w.Write(Bot); w.Write(Ping); w.Write(Finish); foreach (var f in Splits) w.Write(f); }
        public static Player Read(BinaryReader r)
        {
            var p = new Player(); p.Id = r.ReadByte(); p.Slot = r.ReadByte(); p.Name = Text.Name(r.ReadString()); p.Car = Text.Id(r.ReadString()); p.Stage = Text.Id(r.ReadString()); p.OnStage = r.ReadBoolean(); p.Bot = r.ReadBoolean(); p.Ping = r.ReadSingle(); p.Finish = r.ReadDouble(); p.Splits = ReadSplits(r); return p;
        }
    }

    public class Lobby
    {
        public Phase Phase; public uint Race; public double Go; public float Gap; public string Stage = ""; /* what the host has picked in the menu: place/stage */ public List<Player> Players = new List<Player>();
        public void Write(BinaryWriter w) { w.Write((byte)Phase); w.Write(Race); w.Write(Go); w.Write(Gap); w.Write(Stage); w.Write((byte)Players.Count); foreach (var p in Players) p.Write(w); }
        public static Lobby Read(BinaryReader r)
        {
            var l = new Lobby(); l.Phase = (Phase)r.ReadByte(); l.Race = r.ReadUInt32(); l.Go = r.ReadDouble(); l.Gap = r.ReadSingle(); l.Stage = Text.Id(r.ReadString()); int n = Math.Min((int)r.ReadByte(), Wire.Most); for (int i = 0; i < n; i++) l.Players.Add(Player.Read(r)); return l;
        }
        public Player Of(int id) { return Players.FirstOrDefault(p => p.Id == id); }
    }

    public static class Text
    {
        public static string Name(string s) { s = new string((s ?? "").Where(c => char.IsLetterOrDigit(c) || c == ' ' || c == '-' || c == '_' || c == '.').ToArray()).Trim(); while (Encoding.UTF8.GetByteCount(s) > 23) s = s.Substring(0, s.Length - 1); return s == "" ? "Player" : s; }
        /// <summary>A car or stage name of the game: letters, digits, _ and one /. Anything else can't come from the game.</summary>
        public static string Id(string s) { s = s ?? ""; return s.Length <= 63 && s.All(c => c < 128 && (char.IsLetterOrDigit(c) || c == '_' || c == '/')) ? s : ""; }
    }

    public static class Wire
    {
        public const int Most = 4, Port = 27960; public const byte Version = 4;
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
            s.Bind(new IPEndPoint(any ? IPAddress.Any : IPAddress.Any, port)); s.ReceiveTimeout = 50; return s;
        }
        public static uint Random() { var b = new byte[4]; using (var r = RandomNumberGenerator.Create()) r.GetBytes(b); return BitConverter.ToUInt32(b, 0) | 1; }
        public static string Code() { const string a = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"; var b = new byte[5]; using (var r = RandomNumberGenerator.Create()) r.GetBytes(b); return new string(b.Select(x => a[x % a.Length]).ToArray()); }
    }

    /// <summary>The host. Passes every car on to the others at once and runs the race.</summary>
    public class Server : IDisposable
    {
        class Seat { public Player P; public EndPoint At; public uint Token, Nonce, Seq; public double Seen; }
        readonly Socket _s; readonly Thread _t; volatile bool _stop; readonly object _lock = new object(); readonly List<Seat> _seats = new List<Seat>(); readonly Lobby _l = new Lobby(); double _next, _together = -1, _ended = -1;
        public readonly string Code; public float Gap; public int Order; /* the grid: 0 last race's result, 1 by lot, 2 as the host puts them */ readonly Random _lot = new Random(); public bool Auto = true; public double Lead = 12000; public readonly int Port;
        public Server(int port, string code)
        {
            Code = code; _s = Wire.Socket(port, true); Port = ((IPEndPoint)_s.LocalEndPoint).Port; _t = Safe.Thread(Run);
        }
        void Send(byte[] b, EndPoint to) { try { _s.SendTo(b, to); } catch (SocketException) { } }
        void Run()
        {
            var b = new byte[2048];
            while (!_stop)
            {
                EndPoint from = new IPEndPoint(IPAddress.Any, 0); int n = 0;
                try { n = _s.ReceiveFrom(b, ref from); } catch (SocketException) { n = 0; } catch (ObjectDisposedException) { return; }
                lock (_lock)
                {
                    if (n > 0 && !Mirror(b, n)) try { Take(b, n, from); } catch (EndOfStreamException) { } catch (IOException) { } catch (FormatException) { } catch (ArgumentException) { } // a broken packet: forget it
                    if (Clock.Ms >= _next) { _next = Clock.Ms + 100; Step(); }
                }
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
                var seat = _seats.FirstOrDefault(x => x.At.Equals(from) && x.Nonce == nonce);
                if (seat == null)
                {
                    if (_seats.Count >= Wire.Most) { Refuse(from, "The race is full: " + Wire.Most + " cars at most."); return; }
                    byte id = 0; while (_seats.Any(x => x.P.Id == id)) id++; var free = name; for (int i = 2; _seats.Any(x => x.P.Name == free); i++) free = Text.Name(name.Length > 18 ? name.Substring(0, 18) : name) + " " + i;
                    seat = new Seat { At = from, Nonce = nonce, Token = Wire.Random(), P = new Player { Id = id, Name = free, Bot = bot, Slot = Free() } }; _seats.Add(seat);
                }
                seat.Seen = Clock.Ms; Send(Wire.Pack(Wire.Kind.Welcome, w => { w.Write(nonce); w.Write(seat.P.Id); w.Write(seat.Token); }), from); return;
            }
            if (v != Wire.Version) return; var token = r.ReadUInt32(); var me = _seats.FirstOrDefault(x => x.Token == token && x.At.Equals(from)); if (me == null) return; me.Seen = Clock.Ms;
            switch (k)
            {
                case Wire.Kind.Ping: { var t = r.ReadDouble(); var ping = r.ReadSingle(); me.P.Ping = ping >= 0 && ping < 10000 ? ping : 0; Send(Wire.Pack(Wire.Kind.Pong, w => { w.Write(t); w.Write(Clock.Ms); }), from); break; }
                case Wire.Kind.State:
                    {
                        var s = State.Read(r); if (!s.Sane() || (me.Seq != 0 && (int)(s.Seq - me.Seq) <= 0)) return; me.Seq = s.Seq;
                        var o = Wire.Pack(Wire.Kind.State, w => { w.Write(me.P.Id); s.Write(w); }); foreach (var x in _seats) if (x != me) Send(o, x.At); break;
                    }
                case Wire.Kind.Info:
                    {
                        me.P.Car = Text.Id(r.ReadString()); me.P.Stage = Text.Id(r.ReadString()); me.P.OnStage = r.ReadBoolean(); var race = r.ReadUInt32(); var fin = r.ReadDouble(); var splits = Player.ReadSplits(r);
                        if (race == _l.Race && _l.Phase != Phase.Lobby && me.P.Finish < 0 && fin > 0 && fin < 1e8 && Clock.Ms > _l.Go) me.P.Finish = fin; if (race == _l.Race && (_l.Phase == Phase.Racing || _l.Phase == Phase.Results)) me.P.Splits = splits; break;
                    }
                case Wire.Kind.Begin: if (me.P.Id == 0) { var x = r.ReadUInt32(); if (x == _l.Race) Begin(); } break;
                case Wire.Kind.Leave: _seats.Remove(me); break;
            }
        }
        byte Free() { byte s = 0; while (_seats.Any(x => x.P.Slot == s)) s++; return s; }
        bool Settled { get { return _l.Phase == Phase.Lobby || _l.Phase == Phase.Results; } }
        /// <summary>One place further to the front; the first one goes to the back.</summary>
        public void Up(int id)
        {
            lock (_lock) { if (!Settled) return; var q = _seats.OrderBy(x => x.P.Slot).ToList(); var i = q.FindIndex(x => x.P.Id == id); if (i < 0) return; var s = q[i]; q.RemoveAt(i); q.Insert(i == 0 ? q.Count : i - 1, s); for (byte k = 0; k < q.Count; k++) q[k].P.Slot = k; Tell(); }
        }
        public void Pick(string stage) { lock (_lock) _l.Stage = Text.Id(stage); }
        /// <summary>Everybody to the grid. The order: last race's finishers first, in their order; at first by who joined. Or by lot, or as the host wants it.</summary>
        void Begin()
        {
            byte i = 0; var order = Order; foreach (var x in _seats.OrderBy(x => order == 1 ? _lot.NextDouble() : order == 2 || x.P.Finish < 0 ? (order == 2 ? 0 : double.MaxValue) : x.P.Finish).ThenBy(x => x.P.Slot).ToList()) { x.P.Slot = i++; x.P.Finish = -1; x.P.Splits = Player.NoSplits(); }
            _l.Race++; _l.Gap = Gap; _l.Go = Clock.Ms + Lead; _l.Phase = Phase.Countdown; _ended = -1; Tell();
        }
        public void Start() { lock (_lock) if (_seats.Count > 0) Begin(); }
        public void BackToLobby() { lock (_lock) { _l.Phase = Phase.Lobby; _together = -1; } }
        /// <summary>Why the race can't start yet, or "".</summary>
        public string Waiting() { lock (_lock) return WaitingFor(); }
        string WaitingFor()
        {
            if (_seats.Count == 0) return "Nobody is here yet."; var off = _seats.Where(x => !x.P.OnStage).Select(x => x.P.Name).ToList(); if (off.Count > 0) return "Not on a stage yet: " + string.Join(", ", off);
            var host = _seats.FirstOrDefault(x => x.P.Id == 0); var stage = (host ?? _seats[0]).P.Stage; var other = _seats.Where(x => x.P.Stage != stage).Select(x => x.P.Name).ToList(); return other.Count > 0 ? "On another stage than the host: " + string.Join(", ", other) : "";
        }
        void Step()
        {
            var now = Clock.Ms; _seats.RemoveAll(x => now - x.Seen > 8000);
            if (_l.Phase == Phase.Countdown && now >= _l.Go) _l.Phase = Phase.Racing;
            if (_l.Phase == Phase.Racing && _seats.Count > 0 && _seats.All(x => x.P.Finish > 0)) { if (_ended < 0) _ended = now; _l.Phase = Phase.Results; }
            if (_l.Phase != Phase.Lobby && _seats.All(x => !x.P.OnStage)) { _l.Phase = Phase.Lobby; _together = -1; foreach (var x in _seats) { x.P.Finish = -1; x.P.Splits = Player.NoSplits(); } } // all went back to the menu
            if (_l.Phase == Phase.Lobby && Auto && _seats.Count > 1 && WaitingFor() == "") { if (_together < 0) _together = now; else if (now - _together > 3000) Begin(); } else if (_l.Phase == Phase.Lobby) _together = -1;
            Tell();
        }
        void Tell() { _l.Players = _seats.Select(x => x.P).ToList(); var o = Wire.Pack(Wire.Kind.Lobby, _l.Write); foreach (var x in _seats) Send(o, x.At); }
        public void Dispose() { _stop = true; _s.Close(); _t.Join(500); }
    }

    /// <summary>A bad line, for trying things out: delay with jitter, and lost packets.</summary>
    public class Line { public double Delay, Jitter, Loss; }

    public class Client : IDisposable
    {
        readonly Socket _s; readonly EndPoint _host; readonly Thread _t; volatile bool _stop; readonly object _lock = new object(); readonly string _code, _name; readonly uint _nonce = Wire.Random(); readonly bool _bot;
        uint _token, _seq; double _nextJoin, _nextPing, _nextInfo, _heard, _began = Clock.Ms; readonly Queue<double[]> _pings = new Queue<double[]>(); double _off; bool _synced;
        readonly Line _line; readonly Random _rnd = new Random(); readonly List<KeyValuePair<double, byte[]>> _out = new List<KeyValuePair<double, byte[]>>(), _in = new List<KeyValuePair<double, byte[]>>();
        public volatile string Error = ""; public int Id = -1; public float Ping; public Lobby Lobby = new Lobby(); readonly Dictionary<int, State> _cars = new Dictionary<int, State>();
        string _car = "", _stage = ""; bool _on; uint _race; double _finish = -1; float[] _splits = Player.NoSplits();
        public bool Connected { get { return _token != 0 && Error == ""; } }
        public Client(IPEndPoint host, string code, string name, bool bot = false, Line line = null)
        {
            _host = host; _code = code; _name = name; _bot = bot; _line = line; _s = Wire.Socket(0, false); if (line != null) _s.ReceiveTimeout = 1; _t = Safe.Thread(Run);
        }
        void Raw(byte[] b) { try { _s.SendTo(b, _host); } catch (SocketException) { } catch (ObjectDisposedException) { } }
        void Send(byte[] b) { if (_line == null) { Raw(b); return; } lock (_out) if (_rnd.NextDouble() >= _line.Loss) _out.Add(new KeyValuePair<double, byte[]>(Clock.Ms + _line.Delay + _rnd.NextDouble() * _line.Jitter, b)); }
        static List<byte[]> Due(List<KeyValuePair<double, byte[]>> q) { lock (q) { var now = Clock.Ms; var d = q.Where(x => x.Key <= now).OrderBy(x => x.Key).Select(x => x.Value).ToList(); q.RemoveAll(x => x.Key <= now); return d; } }
        void Run()
        {
            var b = new byte[2048];
            while (!_stop)
            {
                EndPoint from = new IPEndPoint(IPAddress.Any, 0); int n = 0; try { n = _s.ReceiveFrom(b, ref from); } catch (SocketException) { n = 0; } catch (ObjectDisposedException) { return; }
                if (n > 0 && from.Equals(_host)) { var c = new byte[n]; Array.Copy(b, c, n); if (_line == null) Take(c); else lock (_in) if (_rnd.NextDouble() >= _line.Loss) _in.Add(new KeyValuePair<double, byte[]>(Clock.Ms + _line.Delay + _rnd.NextDouble() * _line.Jitter, c)); }
                if (_line != null) { foreach (var x in Due(_in)) Take(x); foreach (var x in Due(_out)) Raw(x); }
                Step();
            }
        }
        void Step()
        {
            if (Error != "") return; var now = Clock.Ms;
            if (_token == 0) { if (now - _began > 12000) { Error = "No answer from the host. Is the address right, and is the port open?"; return; } if (now >= _nextJoin) { _nextJoin = now + 400; Send(Wire.Pack(Wire.Kind.Join, w => { w.Write(_nonce); w.Write(_code); w.Write(_name); w.Write(_bot); })); } return; }
            if (now - _heard > 8000) { Error = "The connection to the host was lost."; return; }
            if (now >= _nextPing) { _nextPing = now + (_pings.Count < 8 ? 100 : 500); Send(Wire.Pack(Wire.Kind.Ping, w => { w.Write(_token); w.Write(Clock.Ms); w.Write(Ping); })); }
            if (now >= _nextInfo) { _nextInfo = now + 200; lock (_lock) Send(Wire.Pack(Wire.Kind.Info, w => { w.Write(_token); w.Write(_car); w.Write(_stage); w.Write(_on); w.Write(_race); w.Write(_finish); foreach (var f in _splits) w.Write(f); })); }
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
                        case Wire.Kind.Welcome: if (r.ReadUInt32() == _nonce && _token == 0) { Id = r.ReadByte(); _heard = now; _token = r.ReadUInt32(); } break;
                        case Wire.Kind.Pong:
                            {
                                _heard = now; double sent = r.ReadDouble(), host = r.ReadDouble(), trip = now - sent; if (trip < 0 || trip > 5000) return; _pings.Enqueue(new[] { trip, host - (sent + trip / 2) }); while (_pings.Count > 10) _pings.Dequeue();
                                var best = _pings.OrderBy(x => x[0]).First(); _off = best[1]; Ping = (float)_pings.Average(x => x[0]); _synced = _pings.Count >= 3; break; // the quickest round trip tells the time best
                            }
                        case Wire.Kind.Lobby: if (_token != 0) { _heard = now; Lobby = W2W.Lobby.Read(r); foreach (var gone in _cars.Keys.Where(i => Lobby.Of(i) == null).ToList()) _cars.Remove(gone); } break;
                        case Wire.Kind.State: { int id = r.ReadByte(); var s = State.Read(r); State was; if (_token == 0 || id == Id || !s.Sane()) return; if (_cars.TryGetValue(id, out was) && (int)(s.Seq - was.Seq) <= 0 && was.Seq - s.Seq < 600) return; _cars[id] = s; break; }
                    }
            }
            catch (EndOfStreamException) { } catch (IOException) { } catch (FormatException) { } catch (ArgumentException) { }
        }
        public bool Synced { get { return _synced; } }
        public double HostNow { get { lock (_lock) return Clock.Ms + _off; } }
        public double Offset { get { lock (_lock) return _off; } }
        /// <summary>s.T is in this PC's clock; it goes out in the host's.</summary>
        public void Move(State s) { if (!Connected || !_synced) return; lock (_lock) { s.T += _off; s.Seq = ++_seq; } if (s.Sane()) Send(Wire.Pack(Wire.Kind.State, w => { w.Write(_token); s.Write(w); })); }
        public void Tell(string car, string stage, bool on, uint race, double finish, float[] splits = null) { lock (_lock) { _splits = splits != null && splits.Length == Player.Sectors ? splits : Player.NoSplits(); _car = Text.Id(car); _stage = Text.Id(stage); _on = on; _race = race; _finish = finish; } }
        public void Begin() { uint race; lock (_lock) race = Lobby.Race; if (Connected) for (int i = 0; i < 3; i++) Send(Wire.Pack(Wire.Kind.Begin, w => { w.Write(_token); w.Write(race); })); } // three times: the host only takes the first
        public Dictionary<int, State> Cars() { lock (_lock) return new Dictionary<int, State>(_cars); }
        public Lobby Now() { lock (_lock) return Lobby; }
        /// <summary>The game closes: tell the host, without waiting for anything.</summary>
        public void Goodbye() { if (_token != 0) for (int i = 0; i < 2; i++) Raw(Wire.Pack(Wire.Kind.Leave, w => w.Write(_token))); }
        public void Dispose() { if (_token != 0) for (int i = 0; i < 2; i++) Raw(Wire.Pack(Wire.Kind.Leave, w => w.Write(_token))); _stop = true; _s.Close(); _t.Join(500); }
    }
}
