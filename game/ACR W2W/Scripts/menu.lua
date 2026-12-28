-- The Wheel to Wheel tile on the game's Multiplayer page, and the page behind it: host, join, rules and who is there.
-- What you press goes to cmd.txt, how things stand comes back in ui.txt; the library in the net folder does the work.
local U = require("UEHelpers"); local FONT = "/Game/Data/UI/Fonts/Rajdhani-Medium_Font.Rajdhani-Medium_Font"
local WHITE, GREY, DIM, DARK, RED, GREEN, AMBER = { 1, 1, 1 }, { 0.6, 0.6, 0.6 }, { 0.3, 0.3, 0.3 }, { 0.01, 0.01, 0.015 }, { 0.72, 0.01, 0.01 }, { 0.1, 0.62, 0.22 }, { 1, 0.6, 0.1 }
local TILE, ROWS = "Wheel to Wheel", 12; local PITCH, HIGH, TOP = 66, 60, 226; local MEN, STEP, TALL = 486, 88, 80 -- the players on the right: the first one, from one to the next, how high
local COLOUR = { { 1, 0.3, 0.02 }, { 0.05, 0.45, 1 }, { 0.1, 0.75, 0.15 }, { 0.9, 0.75, 0.02 } } -- by starting place, the same as on the stage
local LEFT, WIDE, FROM, LONG = 536, 270, 548, 190 -- where the switches and choices of a row begin and how wide they are; the slider
local HIDDEN = "***.***.***.***"; local SITE = "github.com/KnedlOF/ACR_W2W_muliplayer"; local WAIT = "Wait for the host"; local TAGS = { "smart", "names", "off" }
-- The game's weather settings, in the order they travel in; the library checks them by the same list (Weather in Net.cs). f: how a number with a fraction is written
local W = { { "Preset", "WeatherType" }, { "Preset", "RandomUniform", f = "%.4f" }, { "Preset", "bRandom" }, { "TargetPreset", "WeatherType" }, { "TargetPreset", "RandomUniform", f = "%.4f" }, { "TargetPreset", "bRandom" }, { "TargetWeatherProbability" }, { "WeatherPersistency" }, { "bDynamicWeather" },
    { "StartingTime", "TimeSeconds", f = "%.1f" }, { "TimeSpeed" }, { "Seed" }, { "StartingWetness", f = "%.4f" }, { "StartingAccumulatedSnow", f = "%.4f" }, { "StartingGripLevel" } }
local UP, DOWN, LEFTWARD, RIGHTWARD, PRESS, RETREAT = 1, 2, 4, 8, 16, 32 -- a controller, as the library writes it into pad.bin
return function(link, log, try, live)
    local menu = {}; local ui, orders = { state = "none", players = {} }, {}; local page, tiles, pressed, added, trouble, pic, open, enter, escape, beat, there, opened = nil, {}, nil, 0, nil, nil, false, false, false, 0, false, 0
    local function ok(o) return o ~= nil and o:IsValid() end
    local function rgb(c, a) return { R = c[1], G = c[2], B = c[3], A = a or 1 } end
    local function make(class, outer) return StaticConstructObject(StaticFindObject("/Script/UMG." .. class), outer) end
    local function order(s) orders[#orders + 1] = s end
    local function send() -- one file at a time: the next goes when the last has been read
        if #orders == 0 then return end; local f = io.open(link .. "cmd.txt", "r"); if f then f:close(); return end
        f = io.open(link .. "cmd.tmp", "w"); if not f then return end; f:write(table.concat(orders, "\n") .. "\n"); f:close(); if os.rename(link .. "cmd.tmp", link .. "cmd.txt") then orders = {} end
    end
    local thin, looked = false, 0 -- the host's choice for the race; it stays for the replay after it
    local function read()
        local f = io.open(link .. "ui.txt", "r"); if not f then return end; local s = f:read("a"); f:close(); if s == ui.raw or not s:find("\nend\n$") then return end
        local n = { raw = s, players = {} }; for k, v in s:gmatch("(%w+)|([^\n]*)\n") do if k == "p" then local name, ping, stage, me, id = v:match("^(.-)|(%d+)|(.-)|(%d)|(%d+)$"); if name then n.players[#n.players + 1] = { name = name, ping = tonumber(ping), stage = stage, me = me == "1", id = id } end else n[k] = v end end; ui = n; if n.thin then thin = n.thin == "1" end
        if page then page.dirty = true end
    end
    local function player() local n; pcall(function() n = U.GetPlayerController().PlayerState:GetPlayerName():ToString() end); return ((n or "Player"):gsub("[|\r\n]", "")) end
    -- The game builds its page anew now and then and the old one lives on for a while, so there can be several tiles: { b = the button, second = the game's tile above it, fresh = rounds left to recolour }
    local deaf = false
    local function chosen(t) if deaf then return end; pressed = t.b; open = true end
    local function focused() for _, t in ipairs(tiles) do local good, on = pcall(function() return ok(t.b) and (t.b:HasFocusedDescendants() or t.b:HasKeyboardFocus()) end); if good and on then return t end end end
    RegisterHook("/Script/CommonUI.CommonButtonBase:HandleButtonClicked", function(self) if there then pcall(function() local n = self:get():GetFullName(); for _, t in ipairs(tiles) do if ok(t.b) and t.b:GetFullName() == n then chosen(t); return end end end) end end)
    RegisterKeyBind(Key.RETURN, function() enter = true end); local nudge = 0; RegisterKeyBind(Key.LEFT_ARROW, function() nudge = -1 end); RegisterKeyBind(Key.RIGHT_ARROW, function() nudge = 1 end); RegisterKeyBind(Key.ESCAPE, function() escape = true end)

    local function link_up(t, second) t.b:SetNavigationRuleExplicit(2, second); second:SetNavigationRuleExplicit(3, t.b); t.second = second:GetAddress() end -- 2 up, 3 down
    local function ours(overlay) -- the tile this page holds already
        for i = overlay:GetChildrenCount() - 1, 0, -1 do local good, b = pcall(function() local box = overlay:GetChildAt(i); local b = box:IsA("/Script/UMG.SizeBox") and box:GetChildAt(0); return b and ok(b) and b:IsA("/Script/dmui.UIBaseButton") and b.ButtonName:ToString() == TILE and b end); if good and b then return b end end
    end
    local function add_tile(l, second, overlay) -- in the free place under the two tiles of the Multiplayer page
        local b = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"):Create(l, second:GetClass(), nil); if not ok(b) then return end; local box = make("SizeBox", l.WidgetTree)
        local good, e = pcall(function()
            box:SetWidthOverride(532); box:SetHeightOverride(175); box:SetContent(b); local s = overlay:AddChildToOverlay(box); s:SetHorizontalAlignment(2); s:SetVerticalAlignment(1); s:SetPadding({ Left = 0, Top = 549, Right = 0, Bottom = 0 })
            b:SetButtonName(FName(TILE)); b:SetButtonText(FText(TILE)); if not ok(pic) then pcall(function() pic = StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary"):ImportFileAsTexture2D(U.GetWorld(), link .. "../tile.png") end) end; if not ok(pic) then pic = StaticFindObject("/Game/Data/UITextures/MenuImages/MainMenu_Home/T_Wiki.T_Wiki") end; if ok(pic) then b.ButtonImage:SetBrushFromTexture(pic, false) end
            local t = { b = b, fresh = 4 }; link_up(t, second); tiles[#tiles + 1] = t
        end)
        if not good then pcall(function() box:RemoveFromParent() end); error(e, 0) end -- no half a tile
        added = added + 1; if added <= 10 then log(added == 1 and "the tile is in the menu" or "the game built its page anew, the tile is in it again (" .. added .. ")") end
    end
    local function look() -- every such page gets its tile, whether or not an older one still has one
        for i = #tiles, 1, -1 do if not ok(tiles[i].b) then table.remove(tiles, i) end end
        for _, l in ipairs(FindAllOf("WB_RaceLayout_EA_C") or {}) do
            local good, second = pcall(function() local b = ok(l) and l:GetFullName():find("Transient") and l.UIMenuLayoutBorder2:GetChildAt(0); return b and ok(b) and b.ButtonName:ToString() == "CreateLobby" and b end)
            if good and second then
                local fine, e = pcall(function()
                    local overlay = l.UIMenuLayoutBorder2:GetParent():GetParent(); if not ok(overlay) then return end; local b = ours(overlay); if not b then add_tile(l, second, overlay); return end
                    local t; for _, x in ipairs(tiles) do if x.b:GetAddress() == b:GetAddress() then t = x end end; if not t then t = { b = b, fresh = 0 }; tiles[#tiles + 1] = t end
                    if t.second ~= second:GetAddress() then link_up(t, second) end -- the tile above was changed
                end)
                if not fine and trouble ~= tostring(e) then trouble = tostring(e); log("tile: " .. trouble) end
            end
        end
    end
    local function rest() -- a new tile starts out drawn as if chosen
        for _, t in ipairs(tiles) do if t.fresh > 0 then t.fresh = t.fresh - 1; pcall(function()
            local b = t.b; if not ok(b) or b:IsHovered() or b:HasKeyboardFocus() then return end
            local x = b.TextBlock:GetParent(); while ok(x) and x:GetFName():ToString() ~= "TextBorder" do x = x:GetParent() end; if ok(x) then x:SetBrushColor({ R = 0.01, G = 0, B = 0.01, A = 0.35 }) end; b.ButtonImage:SetColorAndOpacity({ R = 1, G = 1, B = 1, A = 1 })
        end) end end
    end

    local quiet = false; local ours = false -- on the way to the stage, or on it, through our own button. The game's own Free Practice stays the game's
    local function hush(on, box) -- while you type, the letters must not reach the game's own menu: H hides it, Y leaves the game
        if on == quiet then return end; quiet = on; local lib, who = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary"), live("BC_MainPlayerController_C"); if not who then return end
        if on then lib:SetInputMode_UIOnlyEx(who, box, 0, false) else lib:SetInputMode_GameAndUIEx(who, nil, 0, false, false); who.bShowMouseCursor = true end
    end
    local function close() local p = page; page = nil; try("typing", function() hush(false) end); if not p then return end; if ok(p.all) then p.all:RemoveFromParent() end; if ok(p.menu) then p.menu:SetVisibility(4) end; if ok(pressed) then pressed:SetKeyboardFocus() end end
    local function main_menu() -- the one on screen: an old one can still be around
        for _, m in ipairs(FindAllOf("WB_MainMenu_C") or {}) do local good, on = pcall(function() return ok(m) and m:GetFullName():find("Transient") and m:IsVisible() end); if good and on then return m end end; return live("WB_MainMenu_C")
    end
    local function build()
        local m = main_menu(); if not m then return end; local tree = m.WidgetTree; local font = StaticFindObject(FONT); local all = make("CanvasPanel", tree); local q = { m = m, menu = m.MenuContentCanvas, all = all, rows = {}, people = {}, box = {}, dirty = true }
        if not ok(q.menu) then q.menu = tree.RootWidget:GetChildAt(0) end; local function full(s) s:SetAnchors({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 1, Y = 1 } }); s:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end
        local s = tree.RootWidget:AddChildToCanvas(all); full(s); s:SetZOrder(50); local back = make("Border", tree); back:SetBrushColor(rgb(DARK, 0.86)); full(all:AddChildToCanvas(back))
        local function put(x, y, w, h, c) local z = all:AddChildToCanvas(c); z:SetPosition({ X = x, Y = y }); z:SetSize({ X = w, Y = h }); return c end
        local function text(x, y, w, size, c, just) local t = make("TextBlock", tree); if ok(font) then t.Font.FontObject = font end; t.Font.Size = size; t:SetJustification(just or 0); t:SetColorAndOpacity({ SpecifiedColor = rgb(c), ColorUseRule = 0 }); t:SetVisibility(3); return put(x, y, w, size * 2, t) end
        text(100, 70, 1200, 34, WHITE):SetText(FText("WHEEL TO WHEEL")); q.head = text(100, 130, 1720, 19, { 0.75, 0.75, 0.75 }); q.said = text(100, 176, 1720, 19, AMBER); q.news = text(1000, 84, 820, 15, AMBER, 2); q.who = text(880, 446, 900, 17, WHITE)
        for i = 1, ROWS do
            local y = TOP + (i - 1) * PITCH; local r = { y = y, back = make("Border", tree), edge = make("Border", tree), b = make("Button", tree), seg = {}, was = {} }; put(100, y, 720, HIGH, r.back); put(100, y, 6, HIGH, r.edge); r.title = text(126, y + 5, 420, 20, WHITE); r.about = text(126, y + 40, 680, 13, GREY)
            for k = 1, 4 do r.seg[k] = { back = make("Border", tree) }; r.seg[k].at = all:AddChildToCanvas(r.seg[k].back); r.seg[k].text = text(LEFT, y + 22, 90, 13, WHITE, 1) end -- choices beside each other
            r.track = make("Border", tree); put(746, y + 21, 60, 28, r.track); r.knob = make("Border", tree); r.knob:SetBrushColor(rgb(WHITE)); r.knob_at = all:AddChildToCanvas(r.knob); r.knob_at:SetSize({ X = 22, Y = 22 }) -- a switch
            r.line = make("Border", tree); r.line:SetBrushColor(rgb(DIM, 0.6)); put(FROM, y + 32, LONG, 6, r.line); r.full = make("Border", tree); r.full:SetBrushColor(rgb(RED)); r.full_at = all:AddChildToCanvas(r.full); r.full_at:SetPosition({ X = FROM, Y = y + 32 }); r.grip = make("Border", tree); r.grip:SetBrushColor(rgb(WHITE)); r.grip_at = all:AddChildToCanvas(r.grip); r.grip_at:SetSize({ X = 14, Y = 26 }); r.mark = text(746, y + 18, 60, 17, WHITE, 2) -- a slider
            pcall(function() r.b:SetNavigationRuleBase(0, 3); r.b:SetNavigationRuleBase(1, 3) end) -- left and right change what stands in the row
            r.b:SetBackgroundColor({ R = 0, G = 0, B = 0, A = 0 }); put(100, y, 720, HIGH, r.b); q.rows[i] = r
        end
        for i = 1, 2 do local y = TOP + (i - 1) * PITCH; local b = make("EditableTextBox", tree); if ok(font) then pcall(function() b.WidgetStyle.TextStyle.Font.FontObject = font; b.WidgetStyle.TextStyle.Font.Size = 24 end) end; pcall(function() b.WidgetStyle.FocusedForegroundColor = { SpecifiedColor = { R = 0.01, G = 0.01, B = 0.015, A = 1 }, ColorUseRule = 0 } end); b:SetForegroundColor({ R = 0.01, G = 0.01, B = 0.015, A = 1 }); pcall(function() b.ClearKeyboardFocusOnCommit = false; b.SelectAllTextWhenFocused = true end); b:SetHintText(FText(i == 1 and "192.168.1.20" or "K3F7P")); put(330, y + 4, 474, 52, b); b:SetVisibility(1); q.box[i] = b end
        q.card = make("Border", tree); q.card:SetBrushColor(rgb(DARK, 0.85)); put(880, 226, 940, 200, q.card); q.t1 = text(906, 236, 420, 15, GREY); q.ip = text(906, 262, 560, 34, WHITE); q.t2 = text(1480, 236, 320, 15, GREY); q.code = text(1480, 262, 330, 34, { 1, 0.75, 0.2 }); q.more = text(906, 334, 900, 15, GREY); q.more2 = text(906, 370, 900, 15, GREY)
        q.hint = text(1160, 237, 296, 14, GREY, 2); q.cover = make("Button", tree); q.cover:SetBackgroundColor({ R = 0, G = 0, B = 0, A = 0 }); put(880, 226, 940, 200, q.cover); q.cover:SetVisibility(1) -- a click shows or hides the addresses
        for i = 1, 4 do local y = MEN + (i - 1) * STEP; local r = { parts = {}, y = 0, b = make("Button", tree) }; local function part(name, c, x, dy) r[name] = c; r.parts[#r.parts + 1] = { c.Slot, x, y + dy }; return c end
            part("back", put(880, y, 940, TALL, make("Border", tree)), 880, 0):SetBrushColor(rgb(DARK, 0.7)); part("edge", put(880, y, 8, TALL, make("Border", tree)), 880, 0); part("place", text(904, y + 14, 40, 26, WHITE), 904, 14); part("name", text(950, y + 7, 600, 22, WHITE), 950, 7); part("about", text(950, y + 45, 700, 14, GREY), 950, 45); part("ping", text(1480, y + 24, 270, 17, GREY, 2), 1480, 24)
            for k = 1, 3 do part("grip" .. k, put(1776, y + 21 + k * 9, 24, 3, make("Border", tree)), 1776, 21 + k * 9):SetBrushColor(rgb(GREY)) end -- to take hold of
            r.b:SetBackgroundColor({ R = 0, G = 0, B = 0, A = 0 }); put(880, y, 940, TALL, r.b); r.b:SetVisibility(1); q.people[i] = r end
        q.menu:SetVisibility(1); return q
    end
    local function stage(id) return (id:gsub("(%l)(%u)", "%1 %2"):gsub("(%a)(%d)", "%1 %2"):gsub("(%d)(%u%l)", "%1 %2")) end
    -- The stage: the host picks it, everybody else gets it.
    local function picked() local d = live("RaceEventDataComponent"); local id = d and d.TrackId:ToString() or "None"; return id ~= "None" and id or nil end
    local function redraw() -- the card with the stage only looks once: taken out and put back it looks again
        for _, b in ipairs(FindAllOf("WB_HubTrackButton_C") or {}) do if b:GetFullName():find("Transient") then local p = b:GetParent(); if ok(p) and p:GetChildrenCount() == 1 then local t = b.VariantsInfo; if ok(t) then pcall(function() t:Reset(true) end) end; b:RemoveFromParent(); local n = p:AddChild(b); n:SetHorizontalAlignment(0); n:SetVerticalAlignment(0); n:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end end end
    end
    local circuits -- the stages that are driven in laps
    local function circuit(place)
        local id = place and place:match("([^/]*)$"); if not id or id == "" then return false end
        if not circuits then local t = StaticFindObject("/Game/Data/Database/Main/TrackSelection/DT_TracksVariants.DT_TracksVariants"); if not ok(t) then return false end; circuits = {}; try("circuits", function() for _, n in ipairs(t:GetRowNames()) do if type(n) ~= "string" then n = n:ToString() end; local row = t:FindRow(n); if row and row.bIsCircuit == true then circuits[n] = true end end end) end
        return circuits[id] == true
    end
    local function laps() local n = tonumber(ui.laps) or 1; return n == 1 and "1 lap" or n .. " laps" end
    local locked, tried, sent, sent_at = {}, 0, "", 0
    local function unlock() for n, b in pairs(locked) do pcall(function() if ok(b) then b:SetIsEnabled(true); if b.ButtonText and b.ButtonText:ToString() == WAIT then b:SetButtonText(FText("Start Session")) end end end); locked[n] = nil end end
    local function hold(b) if b:GetIsEnabled() then b:SetIsEnabled(false); locked[b:GetFullName()] = b end end
    -- Weather and time: the host sets them, everybody else gets them.
    local function settings() for _, c in ipairs(FindAllOf("RaceEventRaceSettingsFreePracticeComponent") or {}) do if ok(c) and c:GetFullName():find("PersistentLevel") then return c.WeatherOptions end end end
    local function weather(o)
        local t = {}; for i, w in ipairs(W) do local v = o[w[1]]; if w[2] then v = v[w[2]] end; if type(v) == "boolean" then v = v and 1 or 0 end; if type(v) ~= "number" then error("no number for " .. (w[2] or w[1]), 0) end; t[i] = w.f and w.f:format(v) or ("%d"):format(math.floor(v)) end; return table.concat(t, ",")
    end
    local function set_weather(o, s)
        local v = {}; for x in s:gmatch("[^,]+") do v[#v + 1] = tonumber(x) end; if #v ~= #W then return end
        for i, w in ipairs(W) do local x = v[i]; if not w.f then x = math.floor(x) end; local at, k = o, w[1]; if w[2] then at, k = o[w[1]], w[2] end; if type(at[k]) == "boolean" then x = x ~= 0 end; if at[k] ~= x then at[k] = x end end
    end
    local refused -- a weather the library didn't take
    local same, wrote, told = false, 0, nil -- has this game the host's weather
    local function same_weather()
        if ui.state ~= "guest" or not ui.weather then same = ui.state == "guest"; wrote = 0; return end; local o = settings(); if not o then same = false; return end; if told ~= ui.weather then told = ui.weather; wrote = 0 end
        if weather(o) == ui.weather then if not same then log("the host's weather: " .. ui.weather) end; same = true; return end
        if wrote >= 10 then if wrote == 10 then wrote = 11; log("the game doesn't keep the host's weather: " .. weather(o) .. ", not " .. ui.weather) end; same = true; return end -- better a race in other weather than none
        same = false; wrote = wrote + 1; set_weather(o, ui.weather); if weather(o) == ui.weather then same = true; log("the host's weather: " .. ui.weather) end
    end
    local function same_stage()
        if ui.state == "host" then local now = picked(); if now then local g = live("GarageComponent"); if g and g:GetSelectedTrackVariantId():ToString() == now then now = g:GetSelectedTrackLocationId():ToString() .. "/" .. now end end; local w = ""; try("weather", function() local o = settings(); if o then w = weather(o) end end); if now and now .. "|" .. w ~= sent then sent = now .. "|" .. w; order("stage|" .. sent); sent_at = os.time(); log("picked: " .. sent) elseif w ~= "" and not ui.weather and os.time() - sent_at > 5 and refused ~= w then refused = w; log("the library didn't take the weather " .. w) end; return end; sent = ""; if ui.state ~= "guest" or not ui.stage then menu.missing = nil; return end
        local now = picked(); if not now then return end; local place, id = ui.stage:match("^(.-)/(.+)$"); id = id or ui.stage; if now == id then menu.missing = nil; if tried ~= 0 then tried = 0; redraw(); log("the host's stage: " .. now) end; return end
        if tried ~= 0 and os.time() - tried < 3 then return end; tried = os.time(); if page then page.dirty = true end
        if place then local g = live("GarageComponent"); if not g then return end; g:SelectTrackLocation(FName(place)); g:SelectTrackVariant(FName(id)); if g:GetSelectedTrackVariantId():ToString() ~= id then if menu.missing ~= id then menu.missing = id; log("this game doesn't have the host's stage " .. id) end; return end end -- the game would take any name and then load nothing
        menu.missing = nil; local c = live("PlayerRaceConfigurationComponent"); if c then c:ServerSetTrack(FName(id)) end
    end
    -- ACR Recce keeps its mode when its tile was pressed and then left with Back, and would lay its notebook over our race. It ends when it hears that Free Practice was pressed, so our tile says that once.
    local function end_recce() local b = pressed; if not ok(b) then return end; local name = b.ButtonName; local n = name:ToString(); deaf = true; pcall(function() b.ButtonName = FName("FreePractice"); b:HandleButtonClicked() end); b.ButtonName = FName(n); deaf = false end
    local function to_stage() if ui.state == "guest" and ui.ready ~= "1" then return end; if os.time() - opened >= 2 then try("recce", end_recce) end; close(); order("note"); if os.time() - opened < 2 then return end; opened = os.time(); ours = true; local fsm = live("FSM_MainPCClient_C"); local t = { Type = 1, Value = FName("SetupFreePractice") }; if fsm and fsm:IsValidTransition(t) then fsm:Trigger(t) else log("the menu isn't ready for it") end end
    local form, last = false, { ip = "", code = "" }; do local f = io.open(link .. "last.txt", "r"); if f then last.ip = (f:read("l") or ""):gsub("[^%w%.:%-]", ""); f:close() end end
    local function show_form(on) form = on; ui.said = ""; if page then page.dirty = true; page.state = nil; if on then page.box[1]:SetText(FText(last.ip)); page.box[2]:SetText(FText(last.code)); page.filled = false; ui.found = nil; order("look") end end end
    local function typed(i) local s = ""; pcall(function() s = page.box[i]:GetText():ToString() end); return (s:gsub("[^%w%.:,%-]", "")) end
    local function join() last.ip = typed(1); last.code = typed(2):upper(); local f = io.open(link .. "last.txt", "w"); if f then f:write(last.ip .. "\n"); f:close() end; order("join|" .. player() .. "|" .. last.ip .. " " .. last.code) end
    local prefs = { tags = "smart", thin = false }; local pushed = 0; do local f = io.open(link .. "prefs.txt", "r"); if f then local t = f:read("l"); prefs.thin = f:read("l") == "thin"; f:close(); for _, k in ipairs(TAGS) do if t == k then prefs.tags = k end end end end
    local function keep() local f = io.open(link .. "prefs.txt", "w"); if f then f:write(prefs.tags .. "\n" .. (prefs.thin and "thin" or "full") .. "\n"); f:close() end; page.dirty = true end
    local function set_tags(i) prefs.tags = TAGS[i]; keep() end
    local function dust_row() return { "Less cloud behind cars", prefs.thin and "For all in this race: no cloud, so you see past them" or "For all in this race: all the snow and dust, as in the game", on = prefs.thin, set = function(v) prefs.thin = v; pushed = 0; keep() end } end
    local function tag_row() for i, k in ipairs(TAGS) do if k == prefs.tags then return { "Names over cars", ({ "A small mark, the name only when it helps", "The name all the time", "Nothing over the cars" })[i], pick = { "SMART", "ALWAYS", "OFF", now = i, set = set_tags } } end end end
    local function wanted() -- the rows for how things stand
        local st = ui.state; if form and st == "off" then return { { "IP address", "", box = 1 }, { "Code", "", box = 2 }, { "Join", "The host sees the IP address and the code on this page", go = join },
            { "Paste an invitation", "If the host sent you the whole line: copy it there, then press this", go = function() page.filled = false; ui.found = nil; order("look") end }, { "Back", "", go = function() show_form(false) end } } end local back = { "Back", "", go = close }
        if st == "off" then return { { "Host a race", "The race runs in your game. You get an IP address and a code for the others", go = function() order("host|" .. player()) end }, { "Join a race", "With the IP address and the code from the host", go = function() show_form(true) end }, back } end
        if st == "connecting" or st == "none" then return { back } end; local leave = { "Leave the race", st == "host" and "The race ends for everybody" or "", go = function() order("leave") end }
        local free = st == "host" or ui.ready == "1"; local round = circuit(ui.stage)
        local go = { free and "To the stage" or "Wait for the host to pick the stage", st == "host" and "You pick the stage, the weather and the time for everybody. Any car" or not free and "You can go as soon as the host has started the stage" or menu.missing and "You don't have the host's stage: " .. stage(menu.missing) or ui.stage and "The host picked " .. stage(ui.stage:match("([^/]*)$")) .. (round and ", " .. laps() or "") .. ". Any car" or "The host picks the stage. Any car", go = to_stage, main = free }; if st ~= "host" then return { go, tag_row(), leave, back } end
        local gap, bots, auto = tonumber(ui.gap) or 0, tonumber(ui.bots) or 0, ui.auto == "1"
        local rows = { { "Copy the invitation", "One line with your IP address and the code, to paste into a message", go = function() order("copy") end }, go,
            { "Start by itself", auto and "When everybody is on the stage" or "You start it with F9", on = auto, set = function(v) ui.auto = v and "1" or "0"; order("auto|" .. ui.auto) end },
            { "Seconds between cars", gap == 0 and "All together from the grid" or "One after another", slide = gap, most = 60, step = 5, unit = " s", set = function(v) ui.gap = tostring(v); order("gap|" .. v) end },
            { "Starting order", ({ [0] = "The last winner starts first", "Drawn anew for each race", "Drag the players on the right" })[tonumber(ui.order) or 0], pick = { "RESULT", "RANDOM", "MY OWN", now = (tonumber(ui.order) or 0) + 1, set = function(i) ui.order = tostring(i - 1); order("order|" .. i - 1) end } },
            { "Use public IP", "To join over the internet without Tailscale", on = (ui.pub or "") ~= "", set = function(v) page.show = false; ui.pub = v and "..." or ""; order("public|" .. (v and 1 or 0)) end },
            { "Test drivers", "To try it alone", pick = { "0", "1", "2", "3", now = bots + 1, set = function(i) ui.bots = tostring(i - 1); order("bots|" .. i - 1) end } }, tag_row(), dust_row(), leave, back }
        if round then table.insert(rows, 3, { "Laps", "Around " .. stage(ui.stage:match("([^/]*)$")), slide = tonumber(ui.laps) or 3, least = 1, most = 20, step = 1, unit = "", set = function(v) ui.laps = tostring(v); order("laps|" .. v) end }) end; return rows
    end
    local function address() -- which of the host's addresses is for whom
        local lan, net; local port = (ui.at or ""):match(":(%d+)$"); for a in (ui.at or ""):gsub(":%d+$", ""):gmatch("[^,]+") do local x, y = a:match("^(%d+)%.(%d+)%."); x, y = tonumber(x), tonumber(y); if x == 100 and y and y >= 64 and y < 128 then net = net or a else lan = lan or a end end
        port = port and ":" .. port or ""; return lan and lan .. port, net and net .. port
    end
    local function controls(r, x) -- what a row has at its right end
        local on, pick, slide = x and x.on ~= nil, x and x.pick, x and x.slide; local function see(k, v) v = v and true or false; if r.was[k] ~= v then r.was[k] = v; r[k]:SetVisibility(v and 3 or 1) end end
        see("track", on); see("knob", on); if on then r.track:SetBrushColor(rgb(x.on and GREEN or DIM, x.on and 1 or 0.6)); r.knob_at:SetPosition({ X = x.on and 781 or 749, Y = r.y + 24 }) end
        for _, k in ipairs({ "line", "full", "grip", "mark" }) do see(k, slide ~= nil and slide ~= false) end; if slide then local w = LONG * math.min(1, slide / x.most); r.full_at:SetSize({ X = math.max(1, w), Y = 6 }); r.grip_at:SetPosition({ X = FROM + w - 7, Y = r.y + 22 }); r.mark:SetText(FText(slide .. x.unit)) end
        local n = pick and #pick or 0; for i, g in ipairs(r.seg) do local v = i <= n; if g.seen ~= v then g.seen = v; g.back:SetVisibility(v and 3 or 1); g.text:SetVisibility(v and 3 or 1) end; if v then local w = WIDE / n; g.at:SetPosition({ X = LEFT + (i - 1) * w, Y = r.y + 17 }); g.at:SetSize({ X = w - 4, Y = 36 }); g.text.Slot:SetPosition({ X = LEFT + (i - 1) * w, Y = r.y + 23 }); g.text.Slot:SetSize({ X = w - 4, Y = 26 }); g.text:SetText(FText(pick[i])); g.look = nil end end
    end
    local function fill()
        if not page.dirty then return end; page.dirty = false; local st = ui.state; if page.state ~= st then page.show = false end; local function veil(a) return page.show and a or HIDDEN end; local code = (ui.code or "") ~= "" and (page.show and ui.code or "*****") or ""; page.head:SetText(FText(st == "off" and "Race up to three others on one stage. One of you hosts, no server needed" or st == "connecting" and "Connecting..." or st == "none" and "The mod's network part didn't start. Unpack the whole zip into the game folder again and restart the game" or (ui.note or ""))); page.said:SetText(FText(ui.said or "")); page.news:SetText(FText(ui.new and "Version " .. ui.new .. " is out: " .. SITE or ""))
        local w = wanted(); page.want = w; for i, r in ipairs(page.rows) do local x = w[i]; r.look = nil; for _, k in ipairs({ "back", "title", "about" }) do r[k]:SetVisibility(x and 3 or 1) end; r.b:SetVisibility(x and 0 or 1); if x then r.title:SetText(FText(x[1])); r.about:SetText(FText(x[2])) else r.edge:SetVisibility(1) end; controls(r, x) end
        for i, b in ipairs(page.box) do b:SetVisibility(form and st == "off" and 0 or 1) end
        if form and st == "off" and ui.found and not page.filled then page.filled = true; local a, c = ui.found:match("^([^|]*)|(.*)$"); if a then page.box[1]:SetText(FText(a)); page.box[2]:SetText(FText(c)); page.said:SetText(FText("Filled in from the invitation you copied. Press Join")) end end
        local host = st == "host"; for _, k in ipairs({ "card", "t1", "ip", "t2", "code", "more", "more2" }) do page[k]:SetVisibility(host and 3 or 1) end; page.cover:SetVisibility(host and 0 or 1); page.hint:SetVisibility(host and 3 or 1); page.hint:SetText(FText(page.show and "Click to hide" or "Click to show"))
        if host and (ui.pub or "") ~= "" then local lan = address(); local port = ui.port or "27960"; local good = ui.pub:find("%d"); page.t1:SetText(FText("PUBLIC IP ADDRESS")); page.ip:SetText(FText(good and veil(ui.pub .. (port ~= "27960" and ":" .. port or "")) or ui.pub == "?" and "Not found" or "Looking...")); page.t2:SetText(FText("CODE")); page.code:SetText(FText(code))
            page.more:SetText(FText("Your router must pass UDP port " .. port .. " on to " .. (page.show and lan or "this PC"):gsub(":%d+$", "") .. " (port forwarding).")); page.more2:SetText(FText("Only give it to people you know. In the same house they use " .. (lan and veil(lan) or "?") .. "."))
        elseif host then local lan, net = address(); page.t1:SetText(FText(net and "IP ADDRESS (Tailscale)" or "IP ADDRESS")); page.ip:SetText(FText((net or lan) and veil(net or lan) or "?")); page.t2:SetText(FText("CODE")); page.code:SetText(FText(code)); page.more:SetText(FText(net and lan and "In the same house they can also use " .. veil(lan) or "This address works in the same house."))
            page.more2:SetText(FText(net and "Everybody who joins from elsewhere needs Tailscale too, in the same network." or "Over the internet: all install Tailscale, or use your public IP and open the port.")) end
        page.who:SetText(FText(#ui.players > 0 and (ui.order == "1" and "PLAYERS" or host and "STARTING ORDER: DRAG A PLAYER UP OR DOWN" or "STARTING ORDER") or "")); for i, r in ipairs(page.people) do local p = ui.players[i]; for _, k in ipairs({ "back", "edge", "place", "name", "about", "ping" }) do r[k]:SetVisibility(p and 3 or 1) end; local free = p and host and #ui.players > 1; for k = 1, 3 do r["grip" .. k]:SetVisibility(free and 3 or 1) end; r.b:SetVisibility(free and 0 or 1); if p then r.edge:SetBrushColor(rgb(ui.order == "1" and GREY or COLOUR[i])); r.place:SetText(FText(ui.order == "1" and "?" or tostring(i))); r.name:SetText(FText(p.name .. (p.me and "  (you)" or ""))); r.about:SetText(FText(p.stage ~= "" and "On " .. stage(p.stage) or "In the menu")); r.ping:SetText(FText(p.me and "" or p.ping .. " ms")) end end
        if page.state ~= st then if st == "host" or st == "guest" then form = false end; local again = form and page.state == "connecting" and st == "off"; page.state = st; if again then page.box[2]:SetKeyboardFocus() else page.rows[1].b:SetKeyboardFocus() end end -- a wrong code: back to the form, not to the start
    end
    -- The mouse, in the measures of the page. The three lines about it are all the page knows of the mouse.
    local layout = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
    local function hand() local p = layout:GetMousePositionOnViewport(page.m); return p.X, p.Y end
    local function over_it(b) return b:IsHovered() end
    local function held(b) return b:IsPressed() end
    local function change(x, by) -- one step on, or back
        if x.on ~= nil then if by == 0 then x.set(not x.on) elseif (by > 0) ~= x.on then x.set(by > 0) end elseif x.pick then local n = x.pick.now + (by == 0 and 1 or by); if by == 0 and n > #x.pick then n = 1 end; if x.pick[n] then x.pick.set(n) end elseif x.slide then local v = x.slide + (by == 0 and 1 or by) * x.step; if by == 0 and v > x.most then v = x.least or 0 end; x.set(math.max(x.least or 0, math.min(x.most, v))) end; page.dirty = true
    end
    local function click(i, x, mouse) -- with the mouse: exactly what lies under it
        if mouse then local mx = hand(); if x.pick then local k = math.floor((mx - LEFT) / (WIDE / #x.pick)) + 1; if x.pick[k] then if k ~= x.pick.now then x.pick.set(k); page.dirty = true end; return end elseif x.slide then page.sliding = i; return end end; change(x, 0)
    end
    local function slide() -- as long as the button is down the slider follows
        local i = page.sliding; if not i then return end; local x, r = page.want[i], page.rows[i]; if not x or not x.slide then page.sliding = nil; return end
        if held(r.b) then local mx = hand(); local v = math.max(x.least or 0, math.min(x.most, math.floor((mx - FROM) / LONG * x.most / x.step + 0.5) * x.step)); if v ~= x.slide then x.slide = v; x.moved = true; controls(r, x) end else page.sliding = nil; if x.moved then x.set(x.slide); page.dirty = true end end
    end
    local function move(r, y) if r.y ~= y then r.y = y; for _, p in ipairs(r.parts) do p[1]:SetPosition({ X = p[2], Y = p[3] + y }) end end end
    local function drag(dt) -- a player is taken hold of and put in another place: the others make room
        local d, n = page.drag, #ui.players; local host = ui.state == "host" and n > 1
        if not d and host then for i, r in ipairs(page.people) do if ui.players[i] and held(r.b) then if not r.down then r.down = true; if over_it(r.b) then local _, y = hand(); d = { i = i, from = y, to = i, id = ui.players[i].id }; page.drag = d; for _, p in ipairs(r.parts) do p[1]:SetZOrder(5) end; r.back:SetBrushColor(rgb({ 0.2, 0.012, 0.012 }, 1)) elseif i > 1 then d = { i = i, to = i - 1, id = ui.players[i].id, done = true } end end else r.down = false end end end
        if d and not d.done then local r = page.people[d.i]; if host and ui.players[d.i] and ui.players[d.i].id == d.id and held(r.b) then local _, y = hand(); local by = math.max(-(d.i - 1) * STEP - 20, math.min((n - d.i) * STEP + 20, y - d.from)); d.to = math.max(1, math.min(n, d.i + math.floor(by / STEP + 0.5))); move(r, by) else d.done = true; for _, p in ipairs(r.parts) do p[1]:SetZOrder(0) end; r.lit = nil end end
        for i, r in ipairs(page.people) do if not d or i ~= d.i or d.done then local want = d and not d.done and (i > d.i and i <= d.to and -STEP or i < d.i and i >= d.to and STEP) or 0; if d and d.done then move(r, 0) else move(r, math.abs(want - r.y) < 1 and want or r.y + (want - r.y) * math.min(1, dt * 16)) end end end
        if d and d.done then page.drag = nil; if d.to ~= d.i and ui.players[d.i] then local p = table.remove(ui.players, d.i); table.insert(ui.players, d.to, p); ui.order = "2"; page.wait = os.clock() + 0.8; page.dirty = true; order("place|" .. d.id .. "|" .. d.to - 1) end end -- shown at once; what the host's list says comes a moment later
    end
    -- A controller. The game's menu may move the choice or press a row for the same button, or it may not: a move counts from the row before the button went down, and a row is pressed once.
    local pad, bits, again, asked = nil, 0, 0, 0
    local function buttons() -- what went down since the last picture; up and down, left and right again and again while held
        if not pad then if os.time() == asked then return 0 end; asked = os.time(); pad = io.open(link .. "pad.bin", "rb"); if not pad then return 0 end; pad:setvbuf("no") end
        pad:seek("set", 0); local s = pad:read(1); local now = s and s:byte() or 0; local new = now & ~bits; local t = os.clock(); bits = now; if new ~= 0 then again = t + 0.45 elseif now & 15 ~= 0 and t > again then again = t + 0.12; new = now & 15 end; return new
    end
    local function aim(i) page.aim = i; page.writing = nil; page.till = os.clock() + 0.2; page.keys = i; page.since = 0; page.rows[i].b:SetKeyboardFocus() end
    local function control()
        local new = buttons(); if new == 0 then return end; if not page then if new & PRESS ~= 0 then local t = focused(); if t then chosen(t) end end; return end; if not page.want then return end
        if new & RETREAT ~= 0 then escape = true; return end; local n = #page.want; local at = page.keys or 1; if new & (UP | DOWN) ~= 0 then if page.aim == nil and page.before and os.clock() - (page.since or 0) < 0.15 then at = page.before end; aim(math.max(1, math.min(n, at + (new & UP ~= 0 and -1 or 1)))); return end
        if new & LEFTWARD ~= 0 then nudge = -1 elseif new & RIGHTWARD ~= 0 then nudge = 1 end
        if new & PRESS ~= 0 then if page.writing then enter = true; return end; local x = page.want[at]; if not x or os.clock() - (page.hit or -1) < 0.3 then return end; page.did = os.clock(); if x.box then page.box[x.box]:SetKeyboardFocus() elseif x.go then x.go() else change(x, 0) end end
    end
    local function watch() -- every picture: a click is short, and the colour must follow the mouse at once
        if not (ok(page.all) and ok(page.m)) then page = nil; return end; local over, keys, hit
        for i, r in ipairs(page.rows) do if page.want and page.want[i] then if over_it(r.b) then over = i end; if r.b:HasKeyboardFocus() then keys = i end; if held(r.b) then hit = i end end end
        local writing; for i, b in ipairs(page.box) do if form and b:HasFocusedDescendants() or b:HasKeyboardFocus() then writing = i end end; if writing then page.writing = writing; page.wrote = os.clock() elseif page.writing and os.clock() - page.wrote > 0.4 then page.writing = nil end; hush(page.writing ~= nil or form and ui.state == "connecting", page.box[page.writing or 1]) -- Enter takes the focus out of a field before it gets here
        local dots = writing ~= 1; if page.dots ~= dots then page.dots = dots; pcall(function() page.box[1]:SetIsPassword(dots) end) end -- the host's address can only be read while you type it
        if ui.state == "host" then local on = page.cover:IsHovered(); if page.lit ~= on then page.lit = on; page.hint:SetColorAndOpacity({ SpecifiedColor = rgb(on and WHITE or GREY), ColorUseRule = 0 }) end; local press = page.cover:IsPressed(); if press and not page.held then page.show = not page.show; page.dirty = true end; page.held = press end
        local held_to = page.aim; if held_to and os.clock() > page.till and bits & 3 == 0 then page.aim = nil; held_to = nil end; if held_to and not page.want[held_to] then page.aim = nil; held_to = nil end
        if held_to then if keys ~= held_to and not writing then page.rows[held_to].b:SetKeyboardFocus() end; keys = held_to; writing = nil elseif keys and keys ~= page.keys then page.before = page.keys; page.since = os.clock() end
        if over and over ~= page.over and not writing and not held_to then page.rows[over].b:SetKeyboardFocus(); keys = over end; if writing then keys = writing end; page.over = over; page.keys = keys or page.keys
        for i, r in ipairs(page.rows) do if page.want and page.want[i] then local x = page.want[i]; local lit = i == page.keys; if x.pick then local under; if i == over then local mx = hand(); under = math.floor((mx - LEFT) / (WIDE / #x.pick)) + 1 end; for k, g in ipairs(r.seg) do if x.pick[k] then local look = k == x.pick.now and 2 or k == under and 1 or 0; if g.look ~= look then g.look = look; g.back:SetBrushColor(look == 2 and rgb(RED) or rgb(DIM, look == 1 and 0.9 or 0.35)) end end end end; if r.look ~= lit then r.look = lit; r.back:SetBrushColor(rgb(lit and (x.main and { 0.5, 0.02, 0.02 } or { 0.2, 0.012, 0.012 }) or x.main and { 0.3, 0.012, 0.012 } or DARK, (lit or x.main) and 0.95 or 0.7)); r.edge:SetBrushColor(rgb(RED)); r.edge:SetVisibility(lit and 3 or 1) end end end
        slide(); local t = os.clock(); drag(math.min(0.1, t - (page.t or t))); page.t = t
        for i, r in ipairs(page.people) do local lit = not page.drag and ui.players[i] and ui.state == "host" and #ui.players > 1 and over_it(r.b) or false; if r.lit ~= lit and not (page.drag and page.drag.i == i) then r.lit = lit; r.back:SetBrushColor(rgb(lit and { 0.2, 0.012, 0.012 } or DARK, lit and 0.95 or 0.7)) end end
        if nudge ~= 0 then local by = nudge; nudge = 0; local x = page.want[page.keys or 0]; if x and not writing and (x.on ~= nil or x.pick or x.slide) then change(x, by) end end
        if hit and not page.down and page.ready and os.clock() - (page.did or -1) < 0.3 then page.down = true; return end -- the controller has pressed it already
        if hit and not page.down and page.ready then page.down = true; page.hit = os.clock(); local x = page.want[hit]; if x.box then page.box[x.box]:SetKeyboardFocus() elseif x.go then x.go() else click(hit, x, over == hit) end; return end; page.down = hit ~= nil; if not hit then page.ready = true end
    end
    local function turned_back() -- back on the main page after "To the stage": what is chosen there now is the game's own
        if not ours or os.time() - opened < 3 then return end; for _, m in ipairs(FindAllOf("WB_MainMenu_C") or {}) do local good, on = pcall(function() return ok(m) and m:GetFullName():find("Transient") and m:IsActivated() end); if good and on then ours = false end end
    end
    local function hold_stage() if ui.state ~= "guest" then return end; for _, c in ipairs({ "WB_HubTrackButton_C", "WB_HubWeatherButton_C" }) do for _, b in ipairs(FindAllOf(c) or {}) do pcall(function() if b:GetFullName():find("Transient") then hold(b) end end) end end end
    local function may_go() if ui.state ~= "guest" then return true end; if ui.ready ~= "1" or not same or not ui.stage then return false end; return picked() == ui.stage:match("([^/]*)$") end -- the host is there, and stage and weather are the host's
    local function rename() -- the Free Practice pages, while a race of ours is open
        for _, h in ipairs(FindAllOf("WB_HubTextImage_C") or {}) do pcall(function() if h:GetFullName():find("Transient") and true then local is = h.TextBlock:GetText():ToString(); local want = menu.missing and ui.state == "guest" and "You don't have the host's stage" or ui.state == "guest" and ui.stage and TILE .. ": the host's stage" or ui.state == "host" and circuit(ui.stage) and TILE .. ": " .. laps() or TILE; if is ~= want and (is == "Free Practice" or is:find("^" .. TILE) or is:find("^You don't have")) then h.TextBlock:SetText(FText(want)) end end end) end
        for _, c in ipairs({ "WB_ConfirmationButtonHub_C", "WB_CommonServiceParkButton_C" }) do for _, b in ipairs(FindAllOf(c) or {}) do pcall(function() if not b:GetFullName():find("Transient") then return end; local is = b.ButtonText:ToString(); if is ~= "Start Session" and is ~= "Join the race" and is ~= WAIT then return end
            local go = may_go(); local want = go and "Join the race" or WAIT; if is ~= want then b:SetButtonText(FText(want)) end; if not go then hold(b) else local n = b:GetFullName(); if locked[n] then locked[n] = nil; b:SetIsEnabled(true) end end end) end end
    end
    local calls = 0
    -- every picture, but only in the menu
    function menu.step(frame) if page or #tiles > 0 then try("controller", control) end; if page then try("menu page", watch) end; if frame % 6 ~= 0 then return end; beat = beat + 1
        if enter then enter = false; local t = not page and focused(); if t then chosen(t) elseif page and page.writing == 1 then page.box[2]:SetKeyboardFocus() elseif page and page.writing == 2 then join() end end
        if not page then nudge = 0 end; if open then open = false; escape = false; if not page then page = build() end end; if escape then escape = false; if page then if form then show_form(false) else close() end end end
        if page and page.menu:GetVisibility() ~= 1 then close() end; if beat % 10 == 1 then look() end; if beat % 5 == 2 then try("back", turned_back) end; rest(); send(); if page and page.wait then if os.clock() > page.wait or os.clock() < page.wait - 2 then page.wait = nil; ui.raw = nil end elseif page and (page.drag or page.sliding) then else if page or beat % 10 == 5 then read() end end; if page then fill() end; if (page or #tiles > 0) and os.time() - calls >= 5 then calls = os.time(); order("pad") end
        if ui.state == "host" and ui.thin and (ui.thin == "1") ~= prefs.thin and os.time() - pushed >= 2 then pushed = os.time(); order("thin|" .. (prefs.thin and 1 or 0)) end; local soon = os.time() - opened < 12 and beat % 3 == 0
        if (beat % 10 == 8 or soon) and ours and (ui.state == "host" or ui.state == "guest") then try("stage", same_stage); try("weather", same_weather); rename(); hold_stage() elseif beat % 10 == 8 then sent = ""; menu.missing = nil; unlock() end
    end
    function menu.tags() return prefs.tags end
    function menu.thin() if not there and os.clock() - looked > 5 then looked = os.clock(); pcall(read) end; return thin end -- the host's choice; in the menu the page keeps reading
    function menu.ours() return ours end
    function menu.world(name) local was = there; there = name:find("^MainMenu") ~= nil; if was and not there and ours and ui.state == "host" then order("go"); pcall(send) elseif there then for i = #orders, 1, -1 do if orders[i] == "go" then table.remove(orders, i) end end end; if there then ours = false end; page = nil; tiles = {}; pressed = nil; added = 0; trouble = nil; locked = {}; same = false; sent = ""; enter = false; escape = false; return there end
    function menu.session() return ui.state == "host" or ui.state == "guest" end
    return menu
end
