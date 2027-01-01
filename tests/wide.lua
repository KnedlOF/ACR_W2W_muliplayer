-- Three screens: where the middle one begins.
package.path = arg[1] .. "/?.lua;" .. package.path; local W = require("wide")
for _, s in ipairs({ { 1920, 1080 }, { 2560, 1080 }, { 3440, 1440 }, { 5120, 1440 }, { 3840, 1080 }, { 800, 1280 }, { 0, 0 } }) do assert(W.side(s[1], s[2]) == 0, "one screen: " .. s[1]) end
for _, s in ipairs({ { 5760, 1080 }, { 7680, 1440 }, { 4800, 1200 }, { 6080, 1080 }, { 3840, 1024 } }) do assert(math.abs(W.side(s[1], s[2]) - s[1] / 3) < 1, "three screens: " .. s[1]) end
print("ok   wide: three screens are told from one")
