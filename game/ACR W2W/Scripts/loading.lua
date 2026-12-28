-- The picture while a stage loads: one of our own, when the way there leads through our button. The game's loading screen stays as it is, only its picture is another.
local L = {}; local COUNT, LOGO = 14, { [1] = true, [2] = true, [3] = true, [6] = true, [8] = true, [10] = true, [12] = true, [13] = true } -- LOGO: these have the game's name in them already
local U = require("UEHelpers"); local function ok(o) return o ~= nil and o:IsValid() end
local widget, pic, nr, tries, last = nil, nil, nil, 0, nil
local function choose() local n = math.random(1, COUNT - (last and 1 or 0)); if last and n >= last then n = n + 1 end; last = n; return n end -- never the same one twice in a row
local function fit(w) -- the game's own pictures are twice as wide as a screen, and so is their place: ours gets the size of the screen, on a wider one a little is cut off above and below
    local across, down = 3840, 2160; pcall(function() local l, world = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary"), U.GetWorld(); local s, k = l:GetViewportSize(world), l:GetViewportScale(world); if s.X > 100 and s.Y > 100 and k > 0.05 then across = s.X / k; down = s.Y / k end end)
    across = math.max(across, down * 16 / 9); local slot = w.BackgroundImage.Slot; slot:SetSize({ X = across + 2, Y = across * 9 / 16 + 2 })
end
function L.step(frame, ours, dir) -- every picture; looking for the screen costs time, so ten times a second and only on our way
    if not ours then widget = nil; pic = nil; nr = nil; tries = 0; return end
    if not ok(widget) then widget = nil; pic = nil; nr = nil; tries = 0; if frame % 6 ~= 0 then return end; for _, w in ipairs(FindAllOf("WB_LoadingScreen_C") or {}) do if ok(w) and w:GetFullName():find("Transient") and ok(w.BackgroundImage) then widget = w end end; if not widget then return end end
    if not ok(pic) then if tries >= 3 then return end; tries = tries + 1; nr = nr or choose(); pic = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary"):ImportFileAsTexture2D(U.GetWorld(), dir .. nr .. ".jpg"); if not ok(pic) then return end end
    local now = widget.BackgroundImage.Brush.ResourceObject; if ok(now) and now:GetAddress() == pic:GetAddress() then return end -- the game sets its own a moment later
    widget.BackgroundImage:SetBrushFromTexture(pic, true); fit(widget); if LOGO[nr] and ok(widget.GameLogo) then widget.GameLogo:SetVisibility(2) end
end
return L
