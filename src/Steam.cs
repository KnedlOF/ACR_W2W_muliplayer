// Hosting and joining through Steam: no address, no open port. A lobby says who is there and carries what the list of races shows;
// the race's own packets go through Steam to a small socket on this PC, so server and client don't know the difference.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

namespace W2W
{
    /// <summary>What we need of Steam. The checks have one of their own, without Steam.</summary>
    public interface ISteam
    {
        bool Ready { get; } ulong Me { get; } string Name { get; }
        void Warm(); // the way through Steam's network takes some seconds to find: as soon as the page is open
        ulong Create(int most); bool Join(ulong lobby); void Leave(ulong lobby); // these wait for Steam's answer
        void Set(ulong lobby, string key, string value); string Get(ulong lobby, string key);
        List<ulong> Members(ulong lobby); ulong Owner(ulong lobby); bool Friend(ulong who);
        List<ulong> Find(string key, string value); // null: no answer
        string Here(); int Ping(string there); // where this PC is in Steam's network; how far away another one is, -1 unknown
        void Send(ulong to, byte[] b, int n); int Receive(byte[] b, out ulong from); void Close(ulong who);
        bool Invite(ulong lobby); ulong Invited(); // the lobby of an invitation that was accepted, once
    }

    public class SteamApi : ISteam
    {
        const string D = "steam_api64"; const CallingConvention C = CallingConvention.Cdecl; const int Channel = 27960; // a channel of our own: what the game sends itself is never touched
        [DllImport("kernel32", CharSet = CharSet.Unicode)] static extern IntPtr GetModuleHandle(string name);
        [DllImport("kernel32", CharSet = CharSet.Ansi)] static extern IntPtr GetProcAddress(IntPtr module, string name);
        [UnmanagedFunctionPointer(C)] delegate IntPtr Getter();
        [UnmanagedFunctionPointer(C)] delegate void Called(IntPtr self, IntPtr data);
        [UnmanagedFunctionPointer(C)] delegate int Sized(IntPtr self);
        [DllImport(D, CallingConvention = C)] static extern int SteamAPI_GetHSteamUser();
        [DllImport(D, CallingConvention = C)] static extern void SteamAPI_RegisterCallback(IntPtr callback, int id);
        [DllImport(D, CallingConvention = C)] static extern void SteamAPI_UnregisterCallback(IntPtr callback);
        [DllImport(D, CallingConvention = C)] static extern ulong SteamAPI_ISteamUser_GetSteamID(IntPtr s);
        [DllImport(D, CallingConvention = C)] static extern IntPtr SteamAPI_ISteamFriends_GetPersonaName(IntPtr s);
        [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamFriends_HasFriend(IntPtr s, ulong who, int flags);
        [DllImport(D, CallingConvention = C)] static extern void SteamAPI_ISteamFriends_ActivateGameOverlayInviteDialog(IntPtr s, ulong lobby);
        [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamUtils_IsOverlayEnabled(IntPtr s);
        [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamUtils_IsAPICallCompleted(IntPtr s, ulong call, out byte failed);
        [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamUtils_GetAPICallResult(IntPtr s, ulong call, byte[] b, int n, int id, out byte failed);
        [DllImport(D, CallingConvention = C)] static extern ulong SteamAPI_ISteamMatchmaking_CreateLobby(IntPtr s, int type, int most);
        [DllImport(D, CallingConvention = C)] static extern ulong SteamAPI_ISteamMatchmaking_JoinLobby(IntPtr s, ulong lobby);
        [DllImport(D, CallingConvention = C)] static extern void SteamAPI_ISteamMatchmaking_LeaveLobby(IntPtr s, ulong lobby);
        [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamMatchmaking_SetLobbyData(IntPtr s, ulong lobby, byte[] key, byte[] value);
        [DllImport(D, CallingConvention = C)] static extern IntPtr SteamAPI_ISteamMatchmaking_GetLobbyData(IntPtr s, ulong lobby, byte[] key);
        [DllImport(D, CallingConvention = C)] static extern int SteamAPI_ISteamMatchmaking_GetNumLobbyMembers(IntPtr s, ulong lobby);
        [DllImport(D, CallingConvention = C)] static extern ulong SteamAPI_ISteamMatchmaking_GetLobbyMemberByIndex(IntPtr s, ulong lobby, int i);
        [DllImport(D, CallingConvention = C)] static extern ulong SteamAPI_ISteamMatchmaking_GetLobbyOwner(IntPtr s, ulong lobby);
        [DllImport(D, CallingConvention = C)] static extern void SteamAPI_ISteamMatchmaking_AddRequestLobbyListStringFilter(IntPtr s, byte[] key, byte[] value, int how);
        [DllImport(D, CallingConvention = C)] static extern void SteamAPI_ISteamMatchmaking_AddRequestLobbyListDistanceFilter(IntPtr s, int how);
        [DllImport(D, CallingConvention = C)] static extern ulong SteamAPI_ISteamMatchmaking_RequestLobbyList(IntPtr s);
        [DllImport(D, CallingConvention = C)] static extern ulong SteamAPI_ISteamMatchmaking_GetLobbyByIndex(IntPtr s, int i);
        [DllImport(D, CallingConvention = C)] static extern void SteamAPI_ISteamNetworkingUtils_InitRelayNetworkAccess(IntPtr s);
        [DllImport(D, CallingConvention = C)] static extern float SteamAPI_ISteamNetworkingUtils_GetLocalPingLocation(IntPtr s, byte[] place);
        [DllImport(D, CallingConvention = C)] static extern void SteamAPI_ISteamNetworkingUtils_ConvertPingLocationToString(IntPtr s, byte[] place, byte[] text, int n);
        [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamNetworkingUtils_ParsePingLocationString(IntPtr s, byte[] text, byte[] place);
        [DllImport(D, CallingConvention = C)] static extern int SteamAPI_ISteamNetworkingUtils_EstimatePingTimeFromLocalHost(IntPtr s, byte[] place);
        [DllImport(D, CallingConvention = C)] static extern int SteamAPI_ISteamNetworkingMessages_SendMessageToUser(IntPtr s, byte[] who, byte[] b, uint n, int flags, int channel);
        [DllImport(D, CallingConvention = C)] static extern int SteamAPI_ISteamNetworkingMessages_ReceiveMessagesOnChannel(IntPtr s, int channel, IntPtr[] m, int n);
        [DllImport(D, CallingConvention = C)] [return: MarshalAs(UnmanagedType.I1)] static extern bool SteamAPI_ISteamNetworkingMessages_CloseChannelWithUser(IntPtr s, byte[] who, int channel);
        [DllImport(D, CallingConvention = C)] static extern void SteamAPI_SteamNetworkingMessage_t_Release(IntPtr m);

        static readonly object _lock = new object(); static bool _have, _never; static IntPtr _user, _friends, _utils, _match, _net, _msg; static ulong _me; static string _name = "";
        static long _invited; static Called _called; static Sized _sized; static IntPtr _callback; static readonly object _asking = new object(); readonly IntPtr[] _one = new IntPtr[1];

        /// <summary>The number at the end goes up when the game gets a newer Steam library; the functions behind it stay.</summary>
        static IntPtr Part(IntPtr lib, string name, int from) { for (int i = from + 25; i >= 1; i--) { var p = GetProcAddress(lib, name + "_v" + i.ToString("000")); if (p != IntPtr.Zero) { var r = ((Getter)Marshal.GetDelegateForFunctionPointer(p, typeof(Getter)))(); if (r != IntPtr.Zero) return r; } } throw new EntryPointNotFoundException(name); }
        /// <summary>The game has started Steam itself. We never do: without that there is no Steam for us, and the way with the address stays.</summary>
        public bool Ready
        {
            get
            {
                if (_never) return false; var lib = GetModuleHandle("steam_api64.dll"); if (lib == IntPtr.Zero) return false;
                try
                {
                    if (SteamAPI_GetHSteamUser() == 0) return false; if (_have) return true;
                    lock (_lock)
                    {
                        if (_have) return true; _user = Part(lib, "SteamAPI_SteamUser", 21); _friends = Part(lib, "SteamAPI_SteamFriends", 17); _utils = Part(lib, "SteamAPI_SteamUtils", 10); _match = Part(lib, "SteamAPI_SteamMatchmaking", 9); _net = Part(lib, "SteamAPI_SteamNetworkingUtils_SteamAPI", 4); _msg = Part(lib, "SteamAPI_SteamNetworkingMessages_SteamAPI", 2);
                        _me = SteamAPI_ISteamUser_GetSteamID(_user); _name = Read(SteamAPI_ISteamFriends_GetPersonaName(_friends)); Listen(); _have = true; return true;
                    }
                }
                catch (Exception e) { _never = true; System.Diagnostics.Trace.WriteLine("ACR W2W: no Steam: " + e.Message); return false; }
            }
        }
        /// <summary>An accepted invitation comes as a callback, on the game's thread: only the number is kept. The object is laid out as the C++ one: table, flags, number.</summary>
        static void Listen()
        {
            foreach (var x in Environment.GetCommandLineArgs().SkipWhile(a => a != "+connect_lobby").Skip(1).Take(1)) { ulong l; if (ulong.TryParse(x, out l)) _invited = (long)l; } // Steam started the game for the invitation
            _called = (self, data) => { try { if (data != IntPtr.Zero) Interlocked.Exchange(ref _invited, Marshal.ReadInt64(data)); } catch (Exception) { } }; _sized = self => 16; var table = Marshal.AllocHGlobal(24); var f = Marshal.GetFunctionPointerForDelegate(_called);
            Marshal.WriteIntPtr(table, 0, f); Marshal.WriteIntPtr(table, 8, f); Marshal.WriteIntPtr(table, 16, Marshal.GetFunctionPointerForDelegate(_sized)); _callback = Marshal.AllocHGlobal(32); for (int i = 0; i < 32; i += 8) Marshal.WriteInt64(_callback, i, 0); Marshal.WriteIntPtr(_callback, table); SteamAPI_RegisterCallback(_callback, 333);
            AppDomain.CurrentDomain.ProcessExit += (o, e) => { try { if (SteamAPI_GetHSteamUser() != 0) SteamAPI_UnregisterCallback(_callback); } catch (Exception) { } };
        }
        static byte[] Text8(string s) { return Encoding.UTF8.GetBytes((s ?? "") + "\0"); }
        static string Read(IntPtr p) { if (p == IntPtr.Zero) return ""; int n = 0; while (n < 8192 && Marshal.ReadByte(p, n) != 0) n++; var b = new byte[n]; Marshal.Copy(p, b, 0, n); return Encoding.UTF8.GetString(b); }
        static byte[] Who(ulong id) { var b = new byte[136]; b[0] = 16; b[4] = 8; BitConverter.GetBytes(id).CopyTo(b, 8); return b; } // 16: a Steam account
        byte[] Answer(ulong call, int id, int size, int ms)
        {
            if (call == 0) return null; byte failed; var end = Clock.Ms + ms; while (!SteamAPI_ISteamUtils_IsAPICallCompleted(_utils, call, out failed)) { if (Clock.Ms > end || !Ready) return null; Thread.Sleep(10); }
            var b = new byte[size]; return SteamAPI_ISteamUtils_GetAPICallResult(_utils, call, b, size, id, out failed) && failed == 0 ? b : null;
        }
        public ulong Me { get { return Ready ? _me : 0; } }
        public string Name { get { return Ready ? _name : ""; } }
        public void Warm() { if (Ready) SteamAPI_ISteamNetworkingUtils_InitRelayNetworkAccess(_net); }
        public ulong Create(int most) { if (!Ready) return 0; var b = Answer(SteamAPI_ISteamMatchmaking_CreateLobby(_match, 3, most), 513, 16, 12000); return b != null && BitConverter.ToInt32(b, 0) == 1 ? BitConverter.ToUInt64(b, 8) : 0; } // 3: can be searched for, but isn't the one normal lobby an account may have: that stays the game's
        public bool Join(ulong lobby) { if (!Ready) return false; var b = Answer(SteamAPI_ISteamMatchmaking_JoinLobby(_match, lobby), 504, 24, 12000); return b != null && BitConverter.ToInt32(b, 16) == 1; }
        public void Leave(ulong lobby) { if (Ready && lobby != 0) SteamAPI_ISteamMatchmaking_LeaveLobby(_match, lobby); }
        public void Set(ulong lobby, string key, string value) { if (Ready) SteamAPI_ISteamMatchmaking_SetLobbyData(_match, lobby, Text8(key), Text8(value)); }
        public string Get(ulong lobby, string key) { lock (_lock) return Ready ? Read(SteamAPI_ISteamMatchmaking_GetLobbyData(_match, lobby, Text8(key))) : ""; }
        public List<ulong> Members(ulong lobby) { var r = new List<ulong>(); if (Ready) for (int i = 0, n = SteamAPI_ISteamMatchmaking_GetNumLobbyMembers(_match, lobby); i < n; i++) r.Add(SteamAPI_ISteamMatchmaking_GetLobbyMemberByIndex(_match, lobby, i)); return r; }
        public ulong Owner(ulong lobby) { return Ready ? SteamAPI_ISteamMatchmaking_GetLobbyOwner(_match, lobby) : 0; }
        public bool Friend(ulong who) { return Ready && SteamAPI_ISteamFriends_HasFriend(_friends, who, 4); }
        public List<ulong> Find(string key, string value)
        {
            lock (_asking) // Steam does one search at a time
            {
                if (!Ready) return null; SteamAPI_ISteamMatchmaking_AddRequestLobbyListStringFilter(_match, Text8(key), Text8(value), 0); SteamAPI_ISteamMatchmaking_AddRequestLobbyListDistanceFilter(_match, 3); // 3: the whole world
                var b = Answer(SteamAPI_ISteamMatchmaking_RequestLobbyList(_match), 510, 4, 20000); if (b == null) return null; var r = new List<ulong>(); for (int i = 0, n = Math.Min(200, BitConverter.ToInt32(b, 0)); i < n; i++) { var l = SteamAPI_ISteamMatchmaking_GetLobbyByIndex(_match, i); if (l != 0) r.Add(l); } return r;
            }
        }
        public string Here() { if (!Ready) return ""; var p = new byte[512]; if (SteamAPI_ISteamNetworkingUtils_GetLocalPingLocation(_net, p) < 0) return ""; var t = new byte[1024]; SteamAPI_ISteamNetworkingUtils_ConvertPingLocationToString(_net, p, t, t.Length); return Encoding.ASCII.GetString(t, 0, Math.Max(0, Array.IndexOf(t, (byte)0))); }
        public int Ping(string there) { if (!Ready || string.IsNullOrEmpty(there) || there.Length > 1000) return -1; var p = new byte[512]; return SteamAPI_ISteamNetworkingUtils_ParsePingLocationString(_net, Text8(there), p) ? SteamAPI_ISteamNetworkingUtils_EstimatePingTimeFromLocalHost(_net, p) : -1; }
        public void Send(ulong to, byte[] b, int n) { if (Ready) SteamAPI_ISteamNetworkingMessages_SendMessageToUser(_msg, Who(to), b, (uint)n, Hole.Greets(b, n) ? 1 | 32 : 1 | 4 | 32, Channel); } // not held back, rather lost than late (but the first word may wait for the line), and a broken line is made anew
        public int Receive(byte[] b, out ulong from)
        {
            from = 0; if (!Ready || SteamAPI_ISteamNetworkingMessages_ReceiveMessagesOnChannel(_msg, Channel, _one, 1) < 1) return 0; var m = _one[0];
            try { int n = Marshal.ReadInt32(m, 8); if (Marshal.ReadInt32(m, 16) != 16 || n < 1 || n > b.Length) return -1; from = (ulong)Marshal.ReadInt64(m, 24); Marshal.Copy(Marshal.ReadIntPtr(m), b, 0, n); return n; } finally { SteamAPI_SteamNetworkingMessage_t_Release(m); }
        }
        public void Close(ulong who) { if (Ready) SteamAPI_ISteamNetworkingMessages_CloseChannelWithUser(_msg, Who(who), Channel); }
        public bool Invite(ulong lobby) { if (!Ready || !SteamAPI_ISteamUtils_IsOverlayEnabled(_utils)) return false; SteamAPI_ISteamFriends_ActivateGameOverlayInviteDialog(_friends, lobby); return true; }
        public ulong Invited() { return Ready ? (ulong)Interlocked.Exchange(ref _invited, 0) : 0; }
    }

    /// <summary>A race in the list. All of it was written by a stranger.</summary>
    public class Found
    {
        public ulong Id; public string Name, Stage, Title; public int Players, Most, Laps, Ping; public bool Racing, Same;
        static int Number(string s, int least, int most) { int n; return int.TryParse(s, out n) ? Math.Max(least, Math.Min(most, n)) : least; }
        public static List<Found> All(ISteam s)
        {
            var ids = s.Find("w2w", "public"); if (ids == null) return null; var me = s.Me;
            return ids.Distinct().Select(i => new Found { Id = i, Name = Text.Name(s.Get(i, "name")), Stage = Text.Place(s.Get(i, "stage")), Title = Text.Title(s.Get(i, "title")), Players = Number(s.Get(i, "players"), 0, Wire.Most), Most = Wire.Most, Laps = Number(s.Get(i, "laps"), 1, 20), Racing = s.Get(i, "racing") == "1", Same = s.Get(i, "version") == Wire.Version.ToString(), Ping = s.Ping(s.Get(i, "where")) })
                .Where(x => x.Players > 0).OrderBy(x => x.Same ? 0 : 1).ThenBy(x => x.Players >= x.Most ? 1 : 0).ThenBy(x => x.Ping < 0 ? 9999 : x.Ping).Take(60).ToList();
        }
    }

    /// <summary>The way between Steam and a socket on this PC, for one other player.</summary>
    class Hole : IDisposable
    {
        [DllImport("winmm.dll")] public static extern uint timeBeginPeriod(uint ms); [DllImport("winmm.dll")] public static extern uint timeEndPeriod(uint ms); // without it a sleep of 1 ms takes 15, and a packet waits at every end
        static readonly byte[] Mark = { (byte)'W', (byte)'2', (byte)'!' }; public readonly ulong Who; readonly Socket _s; readonly bool _guest; EndPoint _to; public double Heard = -1, Greeted = -1e9; readonly byte[] _b = new byte[2048];
        public int Port { get { return ((IPEndPoint)_s.LocalEndPoint).Port; } }
        /// <summary>to: the server's port; 0 on a guest's side, where the client speaks first.</summary>
        public Hole(ulong who, int to)
        {
            Who = who; _guest = to == 0; _s = new Socket(AddressFamily.InterNetwork, SocketType.Dgram, ProtocolType.Udp); _s.IOControl(unchecked((int)0x9800000C), new byte[] { 0, 0, 0, 0 }, null);
            _s.Bind(new IPEndPoint(to == 0 ? IPAddress.Loopback : Address(who), 0)); if (to != 0) _to = new IPEndPoint(IPAddress.Loopback, to);
        }
        /// <summary>Every player has an address of their own inside this PC: the server knows somebody who comes back by it.</summary>
        public static IPAddress Address(ulong who) { return new IPAddress(new byte[] { 127, (byte)(1 + (who >> 16 & 255) % 250), (byte)(who >> 8), (byte)(1 + (who & 255) % 253) }); }
        public void In(byte[] b, int n) { if (_to != null) try { _s.SendTo(b, n, SocketFlags.None, _to); } catch (SocketException) { } }
        public void Out(ISteam s)
        {
            for (int i = 0; i < 64; i++) try { if (_s.Available == 0) return; EndPoint from = new IPEndPoint(IPAddress.Any, 0); int n = _s.ReceiveFrom(_b, ref from); if (!IPAddress.IsLoopback(((IPEndPoint)from).Address)) continue; if (_guest) _to = from; else if (((IPEndPoint)from).Port != ((IPEndPoint)_to).Port) continue; if (n > 0) s.Send(Who, _b, n); } catch (SocketException) { }
        }
        /// <summary>The first word to each other. Steam lets somebody in to whom we have written ourselves; the host's also carries the code, for those who may have it.</summary>
        public void Greet(ISteam s, string code) { Greeted = Clock.Ms; var b = Mark.Concat(Encoding.ASCII.GetBytes(code)).ToArray(); s.Send(Who, b, b.Length); }
        public static bool Greets(byte[] b, int n) { return n >= 3 && n <= 8 && b[0] == Mark[0] && b[1] == Mark[1] && b[2] == Mark[2]; }
        public static bool Greeting(byte[] b, int n, out string code) { code = ""; if (!Greets(b, n)) return false; code = new string(Encoding.ASCII.GetString(b, 3, n - 3).Where(char.IsLetterOrDigit).ToArray()); return true; }
        public void Dispose() { _s.Close(); }
    }

    /// <summary>The host's side: keeps the lobby, tells the list of races what is on, and lets in who is in the lobby.</summary>
    public class SteamHost : IDisposable
    {
        readonly ISteam _s; readonly Server _v; readonly Func<Lobby> _now; readonly string _name; readonly Thread _t; volatile bool _stop; readonly Dictionary<ulong, Hole> _holes = new Dictionary<ulong, Hole>(); readonly Dictionary<string, string> _told = new Dictionary<string, string>();
        ulong _lobby; public volatile bool Open; public volatile string State = "wait"; /* wait, yes, no */ public ulong Lobby { get { return _lobby; } }
        public SteamHost(ISteam s, Server v, Func<Lobby> now, string name, bool open) { _s = s; _v = v; _now = now; _name = Text.Name(name); Open = open; _t = Safe.Thread(Run); }
        /// <summary>A race is found by its code, but what stands in the lobby doesn't give the code away: turning it back takes days.</summary>
        public static string Lock(string code) { using (var h = new Rfc2898DeriveBytes(Encoding.ASCII.GetBytes(code.Trim().ToUpperInvariant()), Encoding.ASCII.GetBytes("ACR W2W race code"), 20000)) return BitConverter.ToString(h.GetBytes(12)).Replace("-", ""); }
        void Tell(string k, string v) { string was; if (_told.TryGetValue(k, out was) ? was == v : v == "") return; _told[k] = v; _s.Set(_lobby, k, v); }
        void Publish(string key)
        {
            var l = _now(); bool on = Open; Tell("version", Wire.Version.ToString()); Tell("code", key); // the locked one
            Tell("name", on ? _name : ""); Tell("stage", on ? l.Stage : ""); Tell("title", on ? l.Title : ""); Tell("players", on ? Math.Max(1, l.Players.Count).ToString() : ""); Tell("laps", on ? l.Laps.ToString() : ""); Tell("racing", on && (l.Phase == Phase.Countdown || l.Phase == Phase.Racing) ? "1" : ""); if (!on) Tell("where", ""); else if (!_told.ContainsKey("where") || _told["where"] == "") Tell("where", _s.Here());
            Tell("w2w", on ? "public" : "private"); // last: who finds it finds all of it
        }
        void Run()
        {
            var b = new byte[2048]; double again = 0, look = 0, tell = 0, there = 0; string key = Lock(_v.Code); Hole.timeBeginPeriod(1);
            while (!_stop)
            {
                try
                {
                    var now = Clock.Ms; if (_lobby == 0) { if (now < again) { Thread.Sleep(20); continue; } _told.Clear(); _lobby = _s.Create(8); again = Clock.Ms + 10000; State = _lobby != 0 ? "yes" : "no"; there = Clock.Ms; tell = look = 0; if (_lobby == 0) continue; }
                    if (now >= look)
                    {
                        look = now + 200; var m = _s.Members(_lobby); var me = _s.Me; if (m.Contains(me)) there = now; else if (now - there > 8000) { _s.Leave(_lobby); _lobby = 0; continue; } // Steam was gone for a while: a new lobby. Who is in the race stays in it
                        foreach (var w in m) if (w != me && !_holes.ContainsKey(w)) _holes[w] = new Hole(w, _v.Port);
                        foreach (var h in _holes.Values.ToList()) { if (m.Contains(h.Who)) { if (now - h.Greeted > (h.Heard < 0 ? 400 : 3000)) h.Greet(_s, Open || _s.Friend(h.Who) ? _v.Code : ""); } else if (now - Math.Max(h.Heard, h.Greeted) > Server.Kept) { _holes.Remove(h.Who); h.Dispose(); _s.Close(h.Who); } }
                    }
                    if (now >= tell) { tell = now + 1000; Publish(key); }
                    Pump(b);
                }
                catch (Exception e) { System.Diagnostics.Trace.WriteLine("ACR W2W: " + e); Thread.Sleep(50); }
                Thread.Sleep(1);
            }
            try { for (int i = 0; i < 10; i++) { Pump(b); Thread.Sleep(10); } } catch (Exception) { } // the last word to the others
            Hole.timeEndPeriod(1); foreach (var h in _holes.Values) { h.Dispose(); } try { foreach (var w in _holes.Keys) _s.Close(w); _s.Leave(_lobby); } catch (Exception) { }
        }
        void Pump(byte[] b)
        {
            ulong from; int n; string c; for (int i = 0; i < 256 && (n = _s.Receive(b, out from)) != 0; i++) { Hole h; if (n < 0 || !_holes.TryGetValue(from, out h)) continue; h.Heard = Clock.Ms; if (!Hole.Greeting(b, n, out c)) h.In(b, n); }
            foreach (var h in _holes.Values) h.Out(_s);
        }
        public bool Invite() { return _lobby != 0 && _s.Invite(_lobby); }
        public void Dispose() { _stop = true; _t.Join(1500); }
    }

    /// <summary>A guest's side: into the lobby, and from there a line to the host. The client then speaks to Port on this PC.</summary>
    public class SteamGuest : IDisposable
    {
        readonly ISteam _s; readonly ulong _lobby; Hole _h; Thread _t; volatile bool _stop, _met; public volatile string Code = "", Error = "";
        public IPEndPoint At { get { return new IPEndPoint(IPAddress.Loopback, _h.Port); } }
        /// <summary>Waits until the host answers; Error says what went wrong. code: what the player typed, or "" when the host is to give it.</summary>
        public SteamGuest(ISteam s, ulong lobby, string code, int patience = 20000)
        {
            _s = s; _lobby = lobby; s.Warm(); if (!s.Join(lobby)) { Error = "That race isn't open any more, or Steam doesn't answer"; return; }
            ulong host = s.Owner(lobby); if (s.Get(lobby, "version") != Wire.Version.ToString()) Error = "Not the same version of ACR W2W. Everybody needs the same one."; else if (host == 0 || host == s.Me) Error = "The host has closed the race.";
            if (Error != "") { s.Leave(lobby); return; } _h = new Hole(host, 0); _t = Safe.Thread(Run); var end = Clock.Ms + patience; while (!_met && Clock.Ms < end) Thread.Sleep(10);
            if (!_met) Error = "Steam found the race, but no way to the host. Try again"; else { if (code != "") Code = code; if (Code == "") Error = "This race is private. Ask the host for the code"; }
        }
        void Run()
        {
            var b = new byte[2048]; Hole.timeBeginPeriod(1); while (!_stop)
            {
                try { if (!_met && Clock.Ms - _h.Greeted > 400) _h.Greet(_s, ""); Pump(b); } catch (Exception e) { System.Diagnostics.Trace.WriteLine("ACR W2W: " + e); Thread.Sleep(50); }
                Thread.Sleep(1);
            }
            try { for (int i = 0; i < 10; i++) { Pump(b); Thread.Sleep(10); } } catch (Exception) { } Hole.timeEndPeriod(1); _h.Dispose(); try { _s.Close(_h.Who); _s.Leave(_lobby); } catch (Exception) { }
        }
        void Pump(byte[] b)
        {
            ulong from; int n; string c; for (int i = 0; i < 256 && (n = _s.Receive(b, out from)) != 0; i++) { if (n < 0 || from != _h.Who) continue; if (Hole.Greeting(b, n, out c)) { if (!_met) { Code = c.ToUpperInvariant(); _met = true; } } else _h.In(b, n); }
            _h.Out(_s);
        }
        public void Dispose() { _stop = true; if (_t != null) _t.Join(1500); }
    }
}
