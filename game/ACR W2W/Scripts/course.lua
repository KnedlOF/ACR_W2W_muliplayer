-- Where a car is along the road: cm from the start of the line, on a circuit lap after lap in one long line. Nobody has to stay on the road:
-- who cuts a corner is found again where they come back to it.
local C = { OFF = 1200, SURE = 0.3, STEP = 300 } -- OFF: so far from the road's middle one may be somewhere else on it; SURE: this long it has to look like it, s
local road, lap, i, half, cand, look_at = {}, nil, nil, 0, nil, 0
C.jumped = nil -- the last time the car was found somewhere else: { when, how far on, cm }
function C.lay(points, long) road = points; lap = long; half = long and math.floor(long / C.STEP / 2) or 0; i = nil; cand = nil; C.jumped = nil end -- long: one lap, nil on a stage from A to B
function C.put(s) i = s and math.max(1, math.min(#road, math.floor(s / C.STEP + 1.5))) or nil; cand = nil; C.jumped = nil end -- the car has been put there: on a circuit this also says in which lap
local function near(l, from, to, vx, vy) -- vx, vy: only where the road runs the way the car moves
    local best, at = 1e18, nil
    for k = math.max(1, from), math.min(#road, to) do local q = road[k]; local x, y, z = q[1] - l.X, q[2] - l.Y, q[3] - l.Z; local d = x * x + y * y + z * z; if d < best then
            if vx then local a, b = road[k > 1 and k - 1 or 1], road[k < #road and k + 1 or k]; if (b[1] - a[1]) * vx + (b[2] - a[2]) * vy > 0 then best = d; at = k end else best = d; at = k end end end
    return at, best
end
function C.first(l, line) -- never seen before: on a circuit within half a lap of the line, before it or after it
    if lap then local w = math.floor(line / C.STEP + 1); i = near(l, w - half + 1, w + half) or w else i = near(l, 1, #road) or 1 end; return i
end
function C.at(l, vx, vy, now, line)
    if #road < 3 then return 0 end; if not i then C.first(l, line) end; local at, d = near(l, i - 12, i + 12); at = at or i
    if d <= C.OFF ^ 2 then cand = nil
    elseif now >= look_at or look_at - now > 1 then look_at = now + 0.1; local moving = vx * vx + vy * vy > 300 ^ 2; local g, far = near(l, lap and i - half + 1 or 1, lap and i + half or #road, moving and vx or nil, vy)
        if g and math.sqrt(far) + 400 < math.sqrt(d) and math.abs(g - at) > 12 then
            if not cand or math.abs(g - cand[1]) > 40 or now < cand[2] then cand = { g, now } else cand[1] = g; if now - cand[2] >= C.SURE then C.jumped = { now, (g - at) * C.STEP }; at = g; cand = nil end end
        else cand = nil end end
    i = at; local a, b, q = road[at > 1 and at - 1 or 1], road[at < #road and at + 1 or at], road[at]; local x, y = b[1] - a[1], b[2] - a[2]; local n = math.sqrt(x * x + y * y); local s = (at - 1) * C.STEP
    if n == 0 then return s end; return s + math.max(-C.STEP, math.min(C.STEP, ((l.X - q[1]) * x + (l.Y - q[2]) * y) / n))
end

-- Has the car driven the road, or was it only found near its end? On a circuit the laps are counted by the line itself. On a stage most tenths of it must have been seen: a cut is allowed, a road that passes its own finish early is not one
function C.new_race() return { seen = {}, n = 0, over = {} } end
function C.finished(r, s, line, finish)
    if not lap then local k = math.floor((s - line) / (finish - line) * 10); if k >= 0 and k < 10 and not r.seen[k] then r.seen[k] = true; r.n = r.n + 1 end; if r.n < 6 then return false end end; return s >= finish
end
-- A mark on the road (sector, lap): true once the car is behind it. Found again further on, after a cut, it has to stay there for half a second. Also says when it was passed
function C.passed(r, k, s, mark, now)
    if s < mark then r.over[k] = nil; return false end; r.over[k] = r.over[k] or now; return s < mark + 6000 or now - r.over[k] >= 0.5, r.over[k]
end

-- The sectors of a circuit in the order they are driven: the first is the line. facing: the way the cars stand at the start, for a circuit with fewer than three sectors, where the sectors don't tell it
function C.round(marks, long, facing)
    local m = {}; local top = 0; for k in pairs(marks) do if k > top then top = k end end; for k = 1, top do if marks[k] then m[#m + 1] = marks[k] end end; local first = m[1] or 0; local way = facing or 1
    if #m > 2 then local up, down = 0, 0; for k = 2, #m do local d = (m[k] - m[k - 1]) % long; up = up + d; down = down + (long - d) % long end; way = up <= down and 1 or -1 end
    local out = { 0 }; for k = 2, #m do local d = (m[k] - first) * way % long; if d > out[#out] + 100 and d < long - 100 then out[#out + 1] = d end end; out[#out + 1] = long; return first, way, out
end
return C
