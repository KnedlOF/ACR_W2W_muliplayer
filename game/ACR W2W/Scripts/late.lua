-- The moment between your car's move and the picture.
--
-- The mod is called before the game moves anything. Cars placed there stood beside the place where your car was in the picture before, and as your car's
-- steps are never even (12 to 24 ms of way), a car close to yours seemed to jump to and fro by up to 20 cm at 100 km/h. The game's own timers run
-- after the cars have moved and before the camera and the picture: what is given to `after` is done there, in the same picture.
local L = { lost = 0 }
local K = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
local NAME = "FlushNetDormancy" -- a function of every actor that does nothing in a game without a server
local due, asked
local hooked = pcall(RegisterHook, "/Script/Engine.Actor:" .. NAME, function() asked = nil; local f = due; due = nil; if f then f() end end)

function L.after(pc, now, f) -- f runs once your car has moved, or at once while the game's timers stand still (pause)
    if not hooked then f(); return end
    if asked and now - asked < 0.5 and now >= asked then L.lost = L.lost + 1; due = nil; f(); return end -- the last call has not come: it is still on its way, so none is added
    due = f; asked = now; if not pcall(function() K:K2_SetTimerForNextTick(pc, NAME) end) then hooked = false; due = nil; f() end
end

-- how long the step was that your car has just made (s), from where it was and how fast. Slow cars: the time between two pictures
function L.step(n, x, y, dt)
    local v2 = n.rx * n.rx + n.ry * n.ry; if v2 < 90000 then return dt end
    local d = ((x - n.x) * n.rx + (y - n.y) * n.ry) / v2; if math.abs(d - dt) > 0.03 then return dt end; return d
end
return L
