-- Reads the file the app wrote for the game with the same lines main.lua uses: both sides must agree on every byte.
local f = io.open(arg[1], "rb"); local src = f:read("a"); f:close(); f = io.open(arg[2], "rb"); local b = f:read("a"); f:close()
local head, car = src:match('local HEAD, CAR = "([^"]+)", "([^"]+)" %.%. %("f"%):rep%(18%)'); car = car .. ("f"):rep(18); local out = src:match('string%.pack%("([^"]+)" %.%. %("f"%):rep%(18%)') .. ("f"):rep(18)
local h = { string.unpack(head, b) }; local at = h[#h]; local c = { string.unpack(car, b, at) }; local function text(s) return s:match("^[^%z]*") end
assert(h[2] == 1 and h[4] == 1 and h[6] == 2, "head"); assert(text(h[11]) == "Ana", "name"); assert(text(h[12]) == "Živjo", "note"); assert(c[1] == 2 and text(c[5]) == "Bor" and text(c[6]) == "SkodaFabiaRSRally2/SkodaFabiaRSRally2", "car"); assert(c[11] == 77 and c[17] == 700 and c[24] == 14 and c[25] == 5000 and c[27] == 0.25 and c[28] == 3, "place"); assert(string.unpack("<I4", b, 1021) == h[1], "end")
assert(string.packsize(out) == 229, "out is " .. string.packsize(out)); print("ok   files: app and game agree")
