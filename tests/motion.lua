-- Drives a winding road at rally speed, sends it over a bad line and measures how far the shown car is from the real one, and how smooth it is.
package.path = arg[1] .. "/?.lua;" .. package.path; local M = require("motion"); math.randomseed(7); local bad = 0
local function truth(t) -- speed 60..130 km/h, bends of all kinds
    local n = math.floor(t * 1000); local a, b, k = truth_t[n], truth_t[n + 1], t * 1000 - n; local r = {}; for q, v in pairs(a) do r[q] = v + (b[q] - v) * k end; r.t = t; r.seq = n; return r end
truth_t = {}; do local x, y, yaw, v = 0, 0, 0, 2500; for n = 0, 62000 do local t = n / 1000; local a = 700 * math.sin(t * 0.9); v = v + a / 1000; local yr = 45 * math.sin(t * 1.3) * math.sin(t * 0.37); yaw = yaw + yr / 1000; local r = math.rad(yaw); local vx, vy = v * math.cos(r), v * math.sin(r); x = x + vx / 1000; y = y + vy / 1000
    truth_t[n] = { t = t, x = x, y = y, z = 200 * math.sin(t), pitch = 0, yaw = yaw, roll = 0, vx = vx, vy = vy, vz = 200 * math.cos(t), ax = a * math.cos(r) - v * math.rad(yr) * math.sin(r), ay = a * math.sin(r) + v * math.rad(yr) * math.cos(r), yr = yr, steer = 0, seq = n } end end
local function run(name, delay, jitter, loss, most, jerk, gaps) -- gaps: every 4 s nothing arrives for this long
    local q, o, sum, worst, n, step = {}, M.new(), 0, 0, 0, 0; local prev, seen = nil, 0
    for i = 0, 3600 do local s = truth(i / 60); if math.random() >= loss and not (gaps and s.t % 4 < gaps) then q[#q + 1] = { at = s.t + delay + math.random() * jitter, s = s } end end
    local newest = -1
    for f = 60, 3500 do local now = f / 60 + 0.004; for _, p in ipairs(q) do if not p.done and p.at <= now then p.done = true; if p.s.seq > newest then newest = p.s.seq; M.push(o, p.s, now) end end end
        local c = M.at(o, now); local r = truth(now); if c then local e = math.sqrt((c.x - r.x) ^ 2 + (c.y - r.y) ^ 2); sum = sum + e; n = n + 1; worst = math.max(worst, e)
            if prev then local dx, dy = (c.x - prev.x) - (r.x - prev.rx), (c.y - prev.y) - (r.y - prev.ry); step = math.max(step, math.sqrt(dx * dx + dy * dy)) end; prev = { x = c.x, y = c.y, rx = r.x, ry = r.y } else prev = nil end end
    local good = sum / n <= most and step <= jerk; if not good then bad = bad + 1 end
    print(string.format("%s %-26s off by %.1f cm on average, %.1f at worst; biggest jump in one picture %.1f cm", good and "ok  " or "FAIL", name, sum / n, worst, step))
end
run("same house (5 ms)", 0.005, 0.003, 0, 2, 2); run("good internet (30 ms)", 0.03, 0.01, 0.005, 10, 8); run("usual internet (60 ms)", 0.06, 0.02, 0.02, 25, 15); run("bad internet (110 ms)", 0.11, 0.05, 0.05, 80, 40); run("dropouts of 0.4 s", 0.06, 0.02, 0.02, 60, 60, 0.4)
do local o = M.new(); local a = truth(1); M.push(o, a, 1); M.at(o, 1); assert(M.at(o, 4.5) == nil, "a silent car goes away"); M.push(o, setmetatable({ seq = 9e6, t = 5, yaw = a.yaw + 359 }, { __index = a }), 5); assert(M.at(o, 5), "and comes back") end
do local o = M.new(); local a = setmetatable({ yaw = 179, yr = 0, vx = 0, vy = 0, vz = 0, ax = 0, ay = 0, t = 1 }, { __index = truth(1) }); M.push(o, a, 1); M.at(o, 1); M.push(o, setmetatable({ seq = 9e6, yaw = -179, t = 1.01 }, { __index = a }), 1.01); local y = M.at(o, 1.03).yaw; assert(y < -178 and y > -182, "turns the short way round: " .. y) end
os.exit(bad == 0 and 0 or 1)
