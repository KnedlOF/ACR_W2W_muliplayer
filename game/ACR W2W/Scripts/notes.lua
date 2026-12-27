-- The co-driver reads his calls one after the other and never goes back: whoever has driven the stage before the race hears nothing in it.
-- The game itself starts him afresh while a race is in any phase before "running" (it checks that every picture). Our races are always "running",
-- so after the car is put back the phase is set to the one before for two pictures. He then goes on from where the car is. His table isn't touched: your own notes stay.
local notes = {}
local function ok(o) return o ~= nil and o:IsValid() end
local SEMAPHORE, RUNNING = 5, 6
local due, left, data
function notes.back(now) due = now + 0.4 end -- the game must first have noticed where the car is now
-- each picture. may: the moment to begin, so that main.lua's own look at the phase (every fifth picture) doesn't come in between. Costs nothing while nothing is waiting
function notes.step(pc, now, may)
    if left then left = left - 1; if left <= 0 then left = nil; if ok(data) and data.Phase == SEMAPHORE then data.Phase = RUNNING end; data = nil end; return end
    if not due or not may or now < due and due - now < 5 then return end; due = nil
    local s = pc.PacenoteState; if not ok(s) or not ok(s.PlayerRaceManager) then return end; local d = s.PlayerRaceManager.RaceStateData
    if ok(d) and d.Phase == RUNNING then data = d; left = 2; d.Phase = SEMAPHORE; return true end
end
function notes.stop() due = nil; if left and ok(data) and data.Phase == SEMAPHORE then data.Phase = RUNNING end; left = nil; data = nil end -- leaving
return notes
