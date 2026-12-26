-- Where another player's car is right now. What arrives is a little old, so it is driven on from there: with its speed, its acceleration and
-- its turning. When the next news says it was a bit different, the car glides over instead of jumping.
local M = { GLIDE = 0.10, AHEAD = 0.30, JUMP = 1500 }
local function turn(a) return (a + 180) % 360 - 180 end
local KEYS = { "x", "y", "z", "pitch", "yaw", "roll" }

-- s: seq t x y z pitch yaw roll vx vy vz ax ay yr (cm, degrees, seconds); returns a new table for the moment t
function M.ahead(s, t)
    local d = math.max(-0.1, math.min(M.AHEAD, t - s.t)); local h = 0.5 * d * d
    return { x = s.x + s.vx * d + s.ax * h, y = s.y + s.vy * d + s.ay * h, z = s.z + s.vz * d, pitch = s.pitch, yaw = s.yaw + s.yr * d, roll = s.roll, vx = s.vx + s.ax * d, vy = s.vy + s.ay * d, vz = s.vz }
end

function M.new() return { off = { x = 0, y = 0, z = 0, pitch = 0, yaw = 0, roll = 0 } } end

function M.push(o, s, now)
    if o.last and s.seq == o.last.seq then return end
    if o.shown and M.at(o, now) then -- where it would be shown right now by the old news, against the new
        local p = M.ahead(s, now); local far = math.abs(o.shown.x - p.x) + math.abs(o.shown.y - p.y) + math.abs(o.shown.z - p.z) > M.JUMP
        for _, k in ipairs(KEYS) do local d = o.shown[k] - p[k]; if k == "pitch" or k == "yaw" or k == "roll" then d = turn(d) end; o.off[k] = far and 0 or d end
        o.at = now
    end
    o.last = s
end

-- the car at this moment, or nil when nothing was heard for too long
function M.at(o, now)
    local s = o.last; if not s or now - s.t > 3 then o.shown = nil; return nil end
    local p = M.ahead(s, now); local left = o.at and math.exp(-(now - o.at) / M.GLIDE) or 0
    for _, k in ipairs(KEYS) do p[k] = p[k] + o.off[k] * left end
    p.steer = s.steer; p.v = math.sqrt(s.vx * s.vx + s.vy * s.vy); p.rpm = s.rpm; p.gas = s.gas; p.brake = s.brake; if now - s.t > M.AHEAD then p.v = 0; p.vx = 0; p.vy = 0; p.vz = 0 end
    o.shown = p; return p
end
return M
