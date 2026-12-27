-- When a mark and a name are to be seen over a car, and that names never lie over each other.
StaticFindObject = function() return nil end; package.path = arg[1] .. "/?.lua;" .. package.path; local T = require("tags")
local function is(far, since, mode, mark, name, what) local m, n = T.much(far, since, mode); assert(math.abs(m - mark) < 0.01 and math.abs(n - name) < 0.01, what .. ": " .. m .. " " .. n) end
is(800, 0, "smart", 0, 0, "nothing over a car close by"); is(800, 0, "names", 0, 0, "not even if names are always on"); is(5000, 0, "smart", 1, 1, "the name when it comes into view"); is(5000, 5, "smart", 1, 0, "then only the mark")
is(5000, 500, "names", 1, 1, "always"); is(5000, 0, "off", 0, 0, "off"); is(90000, 0, "names", 0, 0, "too far"); is(2250, 9, "smart", 0.5, 0, "fades when it comes closer")
math.randomseed(3); for _ = 1, 2000 do local l = {}; for i = 1, 3 do l[i] = { x = math.random(0, 400), y = math.random(0, 60), wide = math.random(12, 180) } end; T.apart(l)
    for i = 1, 3 do for j = 1, i - 1 do local a, b = l[i], l[j]; assert(math.abs(a.x - b.x) >= (a.wide + b.wide) / 2 or math.abs(a.y - b.y) >= 21.9, "two names over each other") end end end
print("ok   tags: marks and names")
