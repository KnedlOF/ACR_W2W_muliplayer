-- Driving on the road, beside it and across it: the car is always found again, laps are counted, and everybody can finish.
package.path = arg[1] .. "/?.lua;" .. package.path; local C = require("course")
local function lay(f, long, laps) local lead = math.max(10000, long / 2); local road = {}; for s = 0, lead * 2 + laps * long, 300 do local x, y, z = f((s - lead) % long); road[#road + 1] = { x, y, z or 0 } end; C.lay(road, long); return lead, lead + laps * long end
-- a circuit with a hairpin: two straights 25 m apart, 400 m long, and two half circles
local R = 1250; local A = 40000; local LONG = 2 * A + 2 * math.pi * R
local function track(d) d = d % LONG; if d < A then return 0, d end; d = d - A; if d < math.pi * R then local a = d / R; return R - R * math.cos(a), A + R * math.sin(a) end; d = d - math.pi * R; if d < A then return 2 * R, A - d end; d = d - A; local a = d / R; return R + R * math.cos(a), -R * math.sin(a) end
local now = 0
local function drive(line, path, v) -- path: list of { x, y }, driven at v cm/s; calls back every picture
    return function(each) for k = 1, #path - 1 do local a, b = path[k], path[k + 1]; local dx, dy = b[1] - a[1], b[2] - a[2]; local n = math.sqrt(dx * dx + dy * dy); local t = 0; while t < n do now = now + 1 / 60; t = t + v / 60; local q = math.min(1, t / n); each(C.at({ X = a[1] + dx * q, Y = a[2] + dy * q, Z = 0 }, dx / n * v, dy / n * v, now, line)) end end end
end
local function along(from, to, side) local p = {}; local step = from < to and 200 or -200; for d = from, to, step do local x, y = track(d); local x2, y2 = track(d + 10); local n = math.sqrt((x2 - x) ^ 2 + (y2 - y) ^ 2); p[#p + 1] = { x - (y2 - y) / n * (side or 0), y + (x2 - x) / n * (side or 0) } end; return p end
local function race(name, laps, paths, want) local line, finish = lay(track, LONG, laps); C.put(line - 3000); local r = C.new_race(); local s, fin, marks = 0, false, 0; for _, p in ipairs(paths) do drive(line, p, 2500)(function(v) s = v; fin = fin or C.finished(r, s, line, finish); for k = 1, laps do if k == marks + 1 and C.passed(r, k, s, line + k * LONG, now) then marks = k end end end) end
    assert(fin == want.fin, name .. ": finished " .. tostring(fin) .. " at " .. (s - line) / LONG); if want.laps then assert(marks == want.laps, name .. ": laps " .. marks) end; if want.s then assert(math.abs(s - line - want.s) < 500, name .. ": at " .. s - line .. ", not " .. want.s) end end
race("clean", 3, { along(-3000, 3 * LONG + 3000) }, { fin = true, laps = 3 }); race("wide, 9 m off", 2, { along(-3000, 2 * LONG + 2000, 900) }, { fin = true, laps = 2 })
local function cut(d1, d2) return { { track(d1) }, { track(d2) } } end
race("across the hairpin, every lap", 3, { along(-3000, 30000), cut(30000, 60000), along(60000, LONG + 30000), cut(30000, 60000), along(LONG + 60000, 2 * LONG + 30000), cut(30000, 60000), along(2 * LONG + 60000, 3 * LONG + 3000) }, { fin = true, laps = 3 })
race("a cut in the last lap", 1, { along(-3000, 15000), cut(15000, 55000), along(55000, LONG + 2000) }, { fin = true, laps = 1 })
race("half the lap thrown away", 1, { along(-3000, 2000), cut(2000, 80000), along(80000, LONG + 5000) }, { fin = false }); race("and once more round", 1, { along(-3000, 2000), cut(2000, 80000), along(80000, 2 * LONG + 3000) }, { fin = true })
race("over the line and back and over it", 2, { along(-3000, 2000), along(2000, -3000), along(-3000, 2000), along(2000, -3000), along(-3000, 2000) }, { fin = false, laps = 0, s = 2000 })
race("far away and back", 1, { along(-3000, 20000), { { track(20000) }, { -30000, 20000 }, { -30000, 35000 }, { track(35000) } }, along(35000, LONG + 2000) }, { fin = true })
do local line = lay(track, LONG, 3); C.put(nil); local x, y = track(-4000); local s = C.at({ X = x + 500, Y = y, Z = 0 }, 0, 0, now, line); assert(math.abs(s - line + 4000) < 400, "in the pits before the line: " .. s - line); C.put(nil); x, y = track(5000); s = C.at({ X = x, Y = y, Z = 0 }, 0, 0, now, line); assert(math.abs(s - line - 5000) < 400, "in the pits after the line")
    C.put(line + 2 * LONG + 7000); x, y = track(7000); s = C.at({ X = x, Y = y, Z = 0 }, 0, 0, now, line); assert(math.abs(s - line - 2 * LONG - 7000) < 400, "back from the replay: the same lap") end
-- a stage from A to B that passes its own finish early on, and one with a long cut
do local road = {}; for k = 0, 3000 do local a = k / 3000 * 2 * math.pi * 1.02; road[#road + 1] = { math.cos(a) * 143000, math.sin(a) * 143000, 0 } end; C.lay(road, nil); C.put(3000); local r = C.new_race(); local line, finish = 3000, 895000
    for k = 1, 100 do now = now + 0.1; local q = road[k]; assert(not C.finished(r, C.at({ X = q[1] + 3000, Y = q[2], Z = 0 }, 0, 2000, now, line), line, finish), "not finished near the start") end
    local fin = false; for k = 100, 3000 do if k < 1200 or k > 2000 then now = now + 0.1; local q, p = road[k], road[k + 1] or road[k]; fin = C.finished(r, C.at({ X = q[1], Y = q[2], Z = 0 }, (p[1] - q[1]) * 10, (p[2] - q[2]) * 10, now, line), line, finish) or fin end end; assert(fin, "a cut stage can be finished") end
-- circuits as mods may make them: both ways, few sectors or none, one missing, some at the line itself
for _, way in ipairs({ 1, -1 }) do for _, n in ipairs({ 3, 4, 6 }) do local m = {}; for k = 1, n do m[k] = (9000 + way * (k - 1) * LONG / n) % LONG end; local first, w, out = C.round(m, LONG, -way); assert(first == m[1] and w == way and #out == n + 1 and out[1] == 0 and out[#out] == LONG); for k = 2, #out do assert(out[k] > out[k - 1]) end end end
local f, w, out = C.round({}, LONG, -1); assert(f == 0 and w == -1 and #out == 2); f, w, out = C.round({ 5000, 70000 }, LONG, 1); assert(w == 1 and #out == 3); f, w, out = C.round({ [1] = 5000, [3] = 30000, [4] = 60000 }, LONG, -1); assert(w == 1 and #out == 4); f, w, out = C.round({ 5000, 5000, 5020 }, LONG, 1); assert(#out == 2)
print("ok   course: cut, lost and found, laps and finishes")
