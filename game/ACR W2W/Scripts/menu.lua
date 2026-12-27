-- The Wheel to Wheel tile on the game's Multiplayer page, and the page behind it: host, join, rules and who is there.
-- What you press goes to cmd.txt, how things stand comes back in ui.txt; the library in the net folder does the work.
local U = require("UEHelpers"); local FONT = "/Game/Data/UI/Fonts/Rajdhani-Medium_Font.Rajdhani-Medium_Font"
local WHITE, GREY, DIM, DARK, RED, GREEN, AMBER = { 1, 1, 1 }, { 0.6, 0.6, 0.6 }, { 0.3, 0.3, 0.3 }, { 0.01, 0.01, 0.015 }, { 0.72, 0.01, 0.01 }, { 0.1, 0.62, 0.22 }, { 1, 0.6, 0.1 }
local TILE, ROWS, GAPS = "Wheel to Wheel", 9, { 0, 5, 10, 30, 60 }; local PITCH, HIGH = 86, 78; local HIDDEN = "***.***.***.***"; local ORDERS = { [0] = "BY RESULT", "RANDOM", "CHOSEN" }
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
    local function read()
        local f = io.open(link .. "ui.txt", "r"); if not f then return end; local s = f:read("a"); f:close(); if s == ui.raw or not s:find("\nend\n$") then return end
        local n = { raw = s, players = {} }; for k, v in s:gmatch("(%w+)|([^\n]*)\n") do if k == "p" then local name, ping, stage, me, id = v:match("^(.-)|(%d+)|(.-)|(%d)|(%d+)$"); if name then n.players[#n.players + 1] = { name = name, ping = tonumber(ping), stage = stage, me = me == "1", id = id } end else n[k] = v end end; ui = n
        if page then page.dirty = true end
    end
    local function player() local n; pcall(function() n = U.GetPlayerController().PlayerState:GetPlayerName():ToString() end); return ((n or "Player"):gsub("[|\r\n]", "")) end
    -- The game builds its page anew now and then and the old one lives on for a while, so there can be several tiles: { b = the button, second = the game's tile above it, fresh = rounds left to recolour }
    local function chosen(t) pressed = t.b; open = true end
    local function focused() for _, t in ipairs(tiles) do local good, on = pcall(function() return ok(t.b) and t.b:HasFocusedDescendants() end); if good and on then return t end end end
    RegisterHook("/Script/CommonUI.CommonButtonBase:HandleButtonClicked", function(self) if there then pcall(function() local n = self:get():GetFullName(); for _, t in ipairs(tiles) do if ok(t.b) and t.b:GetFullName() == n then chosen(t); return end end end) end end)
    RegisterKeyBind(Key.RETURN, function() enter = true end); RegisterKeyBind(Key.ESCAPE, function() escape = true end)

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
        text(100, 70, 1200, 34, WHITE):SetText(FText("WHEEL TO WHEEL")); q.head = text(100, 130, 1720, 19, { 0.75, 0.75, 0.75 }); q.said = text(100, 176, 1720, 19, AMBER); q.who = text(880, 446, 900, 17, WHITE)
        for i = 1, ROWS do
            local y = 226 + (i - 1) * PITCH; local r = { back = make("Border", tree), edge = make("Border", tree), b = make("Button", tree) }; put(100, y, 720, HIGH, r.back); put(100, y, 6, HIGH, r.edge); r.title = text(126, y + 7, 500, 22, WHITE); r.about = text(126, y + 45, 680, 14, GREY); r.mark = text(520, y + 18, 280, 22, WHITE, 2)
            r.b:SetBackgroundColor({ R = 0, G = 0, B = 0, A = 0 }); put(100, y, 720, HIGH, r.b); q.rows[i] = r
        end
        for i = 1, 2 do local y = 226 + (i - 1) * PITCH; local b = make("EditableTextBox", tree); if ok(font) then pcall(function() b.WidgetStyle.TextStyle.Font.FontObject = font; b.WidgetStyle.TextStyle.Font.Size = 24 end) end; pcall(function() b.WidgetStyle.FocusedForegroundColor = { SpecifiedColor = { R = 0.01, G = 0.01, B = 0.015, A = 1 }, ColorUseRule = 0 } end); b:SetForegroundColor({ R = 0.01, G = 0.01, B = 0.015, A = 1 }); pcall(function() b.ClearKeyboardFocusOnCommit = false; b.SelectAllTextWhenFocused = true end); b:SetHintText(FText(i == 1 and "192.168.1.20" or "K3F7P")); put(330, y + 12, 474, 56, b); b:SetVisibility(1); q.box[i] = b end
        q.card = make("Border", tree); q.card:SetBrushColor(rgb(DARK, 0.85)); put(880, 226, 940, 200, q.card); q.t1 = text(906, 236, 420, 15, GREY); q.ip = text(906, 262, 560, 34, WHITE); q.t2 = text(1480, 236, 320, 15, GREY); q.code = text(1480, 262, 330, 34, { 1, 0.75, 0.2 }); q.more = text(906, 334, 900, 15, GREY); q.more2 = text(906, 370, 900, 15, GREY)
        q.hint = text(1160, 237, 296, 14, GREY, 2); q.cover = make("Button", tree); q.cover:SetBackgroundColor({ R = 0, G = 0, B = 0, A = 0 }); put(880, 226, 940, 200, q.cover); q.cover:SetVisibility(1) -- a click shows or hides the addresses
        for i = 1, 4 do local y = 486 + (i - 1) * 88; local r = { back = make("Border", tree), b = make("Button", tree) }; r.back:SetBrushColor(rgb(DARK, 0.7)); put(880, y, 940, 80, r.back); r.name = text(906, y + 7, 600, 22, WHITE); r.about = text(906, y + 45, 880, 14, GREY); r.ping = text(1500, y + 18, 296, 19, GREY, 2); r.b:SetBackgroundColor({ R = 0, G = 0, B = 0, A = 0 }); put(880, y, 940, 80, r.b); r.b:SetVisibility(1); q.people[i] = r end
        q.menu:SetVisibility(1); return q
    end
    local function stage(id) return (id:gsub("(%l)(%u)", "%1 %2"):gsub("(%a)(%d)", "%1 %2"):gsub("(%d)(%u%l)", "%1 %2")) end
    -- The stage: the host picks it, everybody else gets it.
    local function picked() local d = live("RaceEventDataComponent"); local id = d and d.TrackId:ToString() or "None"; return id ~= "None" and id or nil end
    local function redraw() -- the card with the stage only looks once: taken out and put back it looks again
        for _, b in ipairs(FindAllOf("WB_HubTrackButton_C") or {}) do if b:GetFullName():find("Transient") then local p = b:GetParent(); if ok(p) and p:GetChildrenCount() == 1 then local t = b.VariantsInfo; if ok(t) then pcall(function() t:Reset(true) end) end; b:RemoveFromParent(); local n = p:AddChild(b); n:SetHorizontalAlignment(0); n:SetVerticalAlignment(0); n:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end end end
    end
    local locked, tried, sent = nil, 0, ""
    local function unlock() if locked then pcall(function() if ok(locked) then locked:SetIsEnabled(true) end end); locked = nil end end
    local function same_stage()
        if ui.state == "host" then local now = picked(); if now then local g = live("GarageComponent"); if g and g:GetSelectedTrackVariantId():ToString() == now then now = g:GetSelectedTrackLocationId():ToString() .. "/" .. now end end; if now and now ~= sent then sent = now; order("stage|" .. now) end; return end; sent = ""; if ui.state ~= "guest" or not ui.stage then menu.missing = nil; return end
        local now = picked(); if not now then return end; local place, id = ui.stage:match("^(.-)/(.+)$"); id = id or ui.stage; if now == id then menu.missing = nil; if tried ~= 0 then tried = 0; redraw(); log("the host's stage: " .. now) end; return end
        if tried ~= 0 and os.time() - tried < 3 then return end; tried = os.time(); if page then page.dirty = true end
        if place then local g = live("GarageComponent"); if not g then return end; g:SelectTrackLocation(FName(place)); g:SelectTrackVariant(FName(id)); if g:GetSelectedTrackVariantId():ToString() ~= id then if menu.missing ~= id then menu.missing = id; log("this game doesn't have the host's stage " .. id) end; return end end -- the game would take any name and then load nothing
        menu.missing = nil; local c = live("PlayerRaceConfigurationComponent"); if c then c:ServerSetTrack(FName(id)) end
    end
    local function to_stage() close(); order("note"); if os.time() - opened < 2 then return end; opened = os.time(); ours = true; local fsm = live("FSM_MainPCClient_C"); local t = { Type = 1, Value = FName("SetupFreePractice") }; if fsm and fsm:IsValidTransition(t) then fsm:Trigger(t) else log("the menu isn't ready for it") end end
    local form, last = false, { ip = "", code = "" }; do local f = io.open(link .. "last.txt", "r"); if f then last.ip = (f:read("l") or ""):gsub("[^%w%.:%-]", ""); f:close() end end
    local function show_form(on) form = on; ui.said = ""; if page then page.dirty = true; page.state = nil; if on then page.box[1]:SetText(FText(last.ip)); page.box[2]:SetText(FText(last.code)); page.filled = false; ui.found = nil; order("look") end end end
    local function typed(i) local s = ""; pcall(function() s = page.box[i]:GetText():ToString() end); return (s:gsub("[^%w%.:,%-]", "")) end
    local function join() last.ip = typed(1); last.code = typed(2):upper(); local f = io.open(link .. "last.txt", "w"); if f then f:write(last.ip .. "\n"); f:close() end; order("join|" .. player() .. "|" .. last.ip .. " " .. last.code) end
    local function wanted() -- the rows for how things stand
        local st = ui.state; if form and st == "off" then return { { "IP address", "", box = 1 }, { "Code", "", box = 2 }, { "Join", "The host sees the IP address and the code on this page", go = join },
            { "Paste an invitation", "If the host sent you the whole line: copy it there, then press this", go = function() page.filled = false; ui.found = nil; order("look") end }, { "Back", "", go = function() show_form(false) end } } end local back = { "Back", "", go = close }
        if st == "off" then return { { "Host a race", "The race runs in your game. You get an IP address and a code for the others", go = function() order("host|" .. player()) end }, { "Join a race", "With the IP address and the code from the host", go = function() show_form(true) end }, back } end
        if st == "connecting" or st == "none" then return { back } end; local leave = { "Leave the race", st == "host" and "The race ends for everybody" or "", go = function() order("leave") end }
        local go = { "To the stage", st == "host" and "You pick the stage for everybody. Any car" or menu.missing and "You don't have the host's stage: " .. stage(menu.missing) or ui.stage and "The host picked " .. stage(ui.stage:match("([^/]*)$")) .. ". Any car" or "The host picks the stage. Any car", go = to_stage }; if st ~= "host" then return { go, leave, back } end
        local gap, bots, auto = tonumber(ui.gap) or 0, tonumber(ui.bots) or 0, ui.auto == "1"
        return { { "Copy the invitation", "One line with your IP address and the code, to paste into a message", go = function() order("copy") end }, go,
            { "Start by itself", "As soon as everybody is on the stage. Otherwise F9 starts it", mark = auto and "ON" or "OFF", go = function() order("auto|" .. (auto and 0 or 1)) end },
            { "Seconds between cars", "0: all together from the grid", mark = tostring(gap), go = function() local n = GAPS[1]; for i, g in ipairs(GAPS) do if g == gap then n = GAPS[i % #GAPS + 1] end end; order("gap|" .. n) end },
            { "Starting order", ui.order == "2" and "Click a player on the right to move them up" or ui.order == "1" and "Drawn anew for each race" or "The winner of the last race starts first", mark = ORDERS[tonumber(ui.order) or 0], go = function() order("order|" .. ((tonumber(ui.order) or 0) + 1) % 3) end },
            { "Use public IP", "For players who join over the internet without Tailscale", mark = (ui.pub or "") == "" and "OFF" or "ON", go = function() page.show = false; page.dirty = true; order("public|" .. ((ui.pub or "") == "" and 1 or 0)) end },
            { "Test drivers", "To try it alone", mark = tostring(bots), go = function() order("bots|" .. (bots + 1) % 4) end }, leave, back }
    end
    local function address() -- which of the host's addresses is for whom
        local lan, net; local port = (ui.at or ""):match(":(%d+)$"); for a in (ui.at or ""):gsub(":%d+$", ""):gmatch("[^,]+") do local x, y = a:match("^(%d+)%.(%d+)%."); x, y = tonumber(x), tonumber(y); if x == 100 and y and y >= 64 and y < 128 then net = net or a else lan = lan or a end end
        port = port and ":" .. port or ""; return lan and lan .. port, net and net .. port
    end
    local function fill()
        if not page.dirty then return end; page.dirty = false; local st = ui.state; if page.state ~= st then page.show = false end; local function veil(a) return page.show and a or HIDDEN end; page.head:SetText(FText(st == "off" and "Race up to three others on one stage. One of you hosts, no server needed" or st == "connecting" and "Connecting..." or st == "none" and "The mod's network part didn't start. Unpack the whole zip into the game folder again and restart the game" or (ui.note or ""))); page.said:SetText(FText(ui.said or ""))
        local w = wanted(); page.want = w; for i, r in ipairs(page.rows) do local x = w[i]; r.look = nil; for _, k in ipairs({ "back", "title", "about", "mark" }) do r[k]:SetVisibility(x and 3 or 1) end; r.b:SetVisibility(x and 0 or 1); if x then r.title:SetText(FText(x[1])); r.about:SetText(FText(x[2])); r.mark:SetText(FText(x.mark or "")) else r.edge:SetVisibility(1) end end
        for i, b in ipairs(page.box) do b:SetVisibility(form and st == "off" and 0 or 1) end
        if form and st == "off" and ui.found and not page.filled then page.filled = true; local a, c = ui.found:match("^([^|]*)|(.*)$"); if a then page.box[1]:SetText(FText(a)); page.box[2]:SetText(FText(c)); page.said:SetText(FText("Filled in from the invitation you copied. Press Join")) end end
        local host = st == "host"; for _, k in ipairs({ "card", "t1", "ip", "t2", "code", "more", "more2" }) do page[k]:SetVisibility(host and 3 or 1) end; page.cover:SetVisibility(host and 0 or 1); page.hint:SetVisibility(host and 3 or 1); page.hint:SetText(FText(page.show and "Click to hide" or "Click to show"))
        if host and (ui.pub or "") ~= "" then local lan = address(); local port = ui.port or "27960"; local good = ui.pub:find("%d"); page.t1:SetText(FText("PUBLIC IP ADDRESS")); page.ip:SetText(FText(good and veil(ui.pub .. (port ~= "27960" and ":" .. port or "")) or ui.pub == "?" and "Not found" or "Looking...")); page.t2:SetText(FText("CODE")); page.code:SetText(FText(ui.code or ""))
            page.more:SetText(FText("Your router must pass UDP port " .. port .. " on to " .. (page.show and lan or "this PC"):gsub(":%d+$", "") .. " (port forwarding).")); page.more2:SetText(FText("Only give it to people you know. In the same house they use " .. (lan and veil(lan) or "?") .. "."))
        elseif host then local lan, net = address(); page.t1:SetText(FText(net and "IP ADDRESS (Tailscale)" or "IP ADDRESS")); page.ip:SetText(FText((net or lan) and veil(net or lan) or "?")); page.t2:SetText(FText("CODE")); page.code:SetText(FText(ui.code or "")); page.more:SetText(FText(net and lan and "In the same house they can also use " .. veil(lan) or "This address works in the same house."))
            page.more2:SetText(FText(net and "Everybody who joins from elsewhere needs Tailscale too, in the same network." or "Over the internet: all install Tailscale, or use your public IP and open the port.")) end
        page.who:SetText(FText(#ui.players > 0 and (ui.order == "1" and "PLAYERS" or "PLAYERS, IN STARTING ORDER") or "")); for i, r in ipairs(page.people) do local p = ui.players[i]; for _, k in ipairs({ "back", "name", "about", "ping" }) do r[k]:SetVisibility(p and 3 or 1) end; r.b:SetVisibility(p and host and ui.order == "2" and 0 or 1); if p then r.name:SetText(FText((ui.order == "1" and "" or i .. "   ") .. p.name .. (p.me and "  (you)" or ""))); r.about:SetText(FText(p.stage ~= "" and "On " .. stage(p.stage) or "In the menu")); r.ping:SetText(FText(p.me and "" or p.ping .. " ms")) end end
        if page.state ~= st then if st == "host" or st == "guest" then form = false end; local again = form and page.state == "connecting" and st == "off"; page.state = st; if again then page.box[2]:SetKeyboardFocus() else page.rows[1].b:SetKeyboardFocus() end end -- a wrong code: back to the form, not to the start
    end
    local function watch() -- every picture: a click is short, and the colour must follow the mouse at once
        if not (ok(page.all) and ok(page.m)) then page = nil; return end; local over, keys, hit
        for i, r in ipairs(page.rows) do if page.want and page.want[i] then if r.b:IsHovered() then over = i end; if r.b:HasKeyboardFocus() then keys = i end; if r.b:IsPressed() then hit = i end end end
        local writing; for i, b in ipairs(page.box) do if form and b:HasFocusedDescendants() or b:HasKeyboardFocus() then writing = i end end; if writing then page.writing = writing; page.wrote = os.clock() elseif page.writing and os.clock() - page.wrote > 0.4 then page.writing = nil end; hush(page.writing ~= nil or form and ui.state == "connecting", page.box[page.writing or 1]) -- Enter takes the focus out of a field before it gets here
        local dots = writing ~= 1; if page.dots ~= dots then page.dots = dots; pcall(function() page.box[1]:SetIsPassword(dots) end) end -- the host's address can only be read while you type it
        if ui.state == "host" then local on = page.cover:IsHovered(); if page.lit ~= on then page.lit = on; page.hint:SetColorAndOpacity({ SpecifiedColor = rgb(on and WHITE or GREY), ColorUseRule = 0 }) end; local press = page.cover:IsPressed(); if press and not page.held then page.show = not page.show; page.dirty = true end; page.held = press end
        if over and over ~= page.over and not writing then page.rows[over].b:SetKeyboardFocus(); keys = over end; if writing then keys = writing end; page.over = over; page.keys = keys or page.keys
        for i, r in ipairs(page.rows) do if page.want and page.want[i] then local lit = i == page.keys; if r.look ~= lit then r.look = lit; r.back:SetBrushColor(rgb(lit and { 0.2, 0.012, 0.012 } or DARK, lit and 0.95 or 0.7)); r.edge:SetBrushColor(rgb(RED)); r.edge:SetVisibility(lit and 3 or 1) end end end
        for i, r in ipairs(page.people) do local p = ui.players[i]; local on = p and ui.state == "host" and ui.order == "2"; local lit = on and r.b:IsHovered() or false; if r.lit ~= lit then r.lit = lit; r.back:SetBrushColor(rgb(lit and { 0.2, 0.012, 0.012 } or DARK, lit and 0.95 or 0.7)) end; local press = on and r.b:IsPressed() or false; if press and not r.down then order("up|" .. p.id) end; r.down = press end
        if hit and not page.down and page.ready then page.down = true; local x = page.want[hit]; if x.box then page.box[x.box]:SetKeyboardFocus() else x.go() end; return end; page.down = hit ~= nil; if not hit then page.ready = true end
    end
    local function turned_back() -- back on the main page after "To the stage": what is chosen there now is the game's own
        if not ours or os.time() - opened < 3 then return end; for _, m in ipairs(FindAllOf("WB_MainMenu_C") or {}) do local good, on = pcall(function() return ok(m) and m:GetFullName():find("Transient") and m:IsActivated() end); if good and on then ours = false end end
    end
    local function hold_stage() if ui.state ~= "guest" then return end; for _, b in ipairs(FindAllOf("WB_HubTrackButton_C") or {}) do pcall(function() if b:GetFullName():find("Transient") and b:GetIsEnabled() then b:SetIsEnabled(false); locked = b end end) end end
    local function rename() -- the Free Practice pages, while a race of ours is open
        for _, h in ipairs(FindAllOf("WB_HubTextImage_C") or {}) do pcall(function() if h:GetFullName():find("Transient") and true then local is = h.TextBlock:GetText():ToString(); local want = menu.missing and ui.state == "guest" and "You don't have the host's stage" or ui.state == "guest" and ui.stage and TILE .. ": the host's stage" or TILE; if is ~= want and (is == "Free Practice" or is:find("^" .. TILE) or is:find("^You don't have")) then h.TextBlock:SetText(FText(want)) end end end) end
        for _, c in ipairs({ "WB_ConfirmationButtonHub_C", "WB_CommonServiceParkButton_C" }) do for _, b in ipairs(FindAllOf(c) or {}) do pcall(function() if b:GetFullName():find("Transient") and b.ButtonText:ToString() == "Start Session" then b:SetButtonText(FText("Join the race")) end end) end end
    end
    -- every picture, but only in the menu
    function menu.step(frame) if page then try("menu page", watch) end; if frame % 6 ~= 0 then return end; beat = beat + 1
        if enter then enter = false; local t = not page and focused(); if t then chosen(t) elseif page and page.writing == 1 then page.box[2]:SetKeyboardFocus() elseif page and page.writing == 2 then join() end end
        if open then open = false; escape = false; if not page then page = build() end end; if escape then escape = false; if page then if form then show_form(false) else close() end end end
        if page and page.menu:GetVisibility() ~= 1 then close() end; if beat % 10 == 1 then look() end; if beat % 5 == 2 then try("back", turned_back) end; rest(); send(); if page or beat % 10 == 5 then read() end; if page then fill() end; if beat % 10 == 8 and ours and (ui.state == "host" or ui.state == "guest") then rename(); try("stage", same_stage); hold_stage() elseif beat % 10 == 8 then sent = ""; menu.missing = nil; unlock() end
    end
    function menu.ours() return ours end
    function menu.world(name) there = name:find("^MainMenu") ~= nil; if there then ours = false end; page = nil; tiles = {}; pressed = nil; added = 0; trouble = nil; locked = nil; sent = ""; enter = false; escape = false; return there end
    function menu.session() return ui.state == "host" or ui.state == "guest" end
    return menu
end
