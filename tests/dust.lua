-- How strong the snow and dust of a wheel is: the numbers were read from the game's own car (speed, wheels that spin, stand still or slide).
StaticFindObject = function() return nil end; FName = function(n) return n end; package.path = arg[1] .. "/?.lua;" .. package.path; local D = require("dust")
local function near(v, want, by, what) assert(math.abs(v - want) <= by, what .. ": " .. v .. ", the game has " .. want) end
local function start(kmh, rim, main, over) local m, o, b, s = D.rules(rim, kmh / 0.036, 0); near(m, main, 0.04, kmh .. " km/h, speed"); near(o, over, 0.1, kmh .. " km/h, wheelspin"); near(b, 0, 0, "no brake"); near(s, 0, 0, "no slide") end
start(12, 1502, 0.16, 1); start(25, 1794, 0.44, 0.52); start(39, 1783, 0.76, 0.19); start(53, 1712, 1, 0.02); start(82, 2298, 1, 0)
local _, over, brake = D.rules(0, 2000, 0); near(brake, 1, 0, "a locked wheel"); near(over, 0, 0, "a locked wheel doesn't spin"); local _, _, _, s = D.rules(1000, 1000, -1000); near(s, -0.5, 0.01, "sideways"); for _, v in ipairs({ D.rules(0, 0, 0) }) do near(v, 0, 0, "standing") end
print("ok   dust: as strong as the game's own")
