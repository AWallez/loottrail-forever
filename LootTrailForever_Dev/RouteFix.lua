local _, ns = ...
local L = ns.L

-- Two more small windows for a farm route (Routes.lua), beside the map. One
-- puts it right: back in the recording under way (he forgot to pause), or a
-- part of one of its laps taken off, or followed rather than the others; that
-- part is in red on the maps, or in the color he chose for it.
-- The other makes one route of two, both on the map in their colors. Nothing
-- changes before its button is pressed.

local R, Y = ns.Routes, ns.Layers
local panel, words, button, stepButton = ns.RoutePanel.frame, ns.RoutePanel.words, ns.RoutePanel.button, ns.RoutePanel.step
local DOT = "Interface\\AddOns\\" .. (...) .. "\\Media\\Dot"

-- Escape and the cross close them.
local function small(name, w, h, x, y)
    local f = panel(name, w, h)
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, y)
    f:Hide()
    if UISpecialFrames then tinsert(UISpecialFrames, name) end
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetSize(22, 22)
    f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -5, -5)
    f.close:SetScript("OnClick", function() f:Hide() end)
    f.title = words(f, "GameFontNormal", -12)
    f.title:SetPoint("RIGHT", f, "RIGHT", -32, 0)
    return f
end

-- The map, where the route is. The game keeps it closed in a fight: after it.
local waiting -- the route's key
local function showMap(r)
    waiting = nil
    if not r then return end
    if InCombatLockdown() and not (WorldMapFrame and WorldMapFrame:IsShown()) then
        waiting = r.key
        ns.Print(L.ROUTE_MAP_LATER)
        return
    end
    ns.OpenWorldMapOn((R.Zone(r)))
end

-- ---------------------------------------------------------------------------
-- Putting it right
-- ---------------------------------------------------------------------------

local WIDTH = 320
local STEPS = 200 -- of the slider
local fix
local key, run     -- the lap a part is taken off; nil: the recording under way
local back = 0     -- seconds
local from, to = 0, 0 -- shares of the lap's length
local strayed      -- seconds since he left the loop
local done         -- what the button took: { n, len }
local said         -- the correction gone back on, or made again
local turning      -- meanwhile

local function amount(red) return R.PointsText(red.n), R.DistText(red.len) end

-- The recent past has most of the slider: a second a step there, more and more
-- further back.
local function backAt(v) return math.floor(R.BackMax() * ((STEPS - v) / STEPS) ^ 2 + 0.5) end
local function stepOf(secs)
    local all = R.BackMax()
    return all > 0 and math.floor(STEPS * (1 - math.sqrt(math.min(1, secs / all))) + 0.5) or STEPS
end

local refreshFix
local function look()
    if key then R.LookPart(key, run, from, to) else R.Back(back) end
    refreshFix()
end

local function put(t, y, x)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", fix, "TOPLEFT", x or 14, y)
    if t.SetWordWrap then t:SetPoint("RIGHT", fix, "RIGHT", -14, 0) end
end

local function buildFix()
    fix = small("LootTrailForeverRouteFix", WIDTH, 200, 24, -290)
    fix.how = words(fix, "GameFontHighlightSmall", -32, 0.75)
    fix.what = words(fix, "GameFontHighlight", -52)
    fix.red = words(fix, "GameFontHighlightSmall", -96)
    fix.color = CreateFrame("Button", nil, fix) -- of that part on the maps
    fix.color:SetSize(24, 24)
    fix.color:SetPoint("RIGHT", fix.red, "LEFT", -4, 0)
    fix.color.dot = fix.color:CreateTexture(nil, "ARTWORK")
    fix.color.dot:SetSize(17, 17)
    fix.color.dot:SetPoint("CENTER")
    fix.color.dot:SetTexture(DOT)
    fix.color:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L.MAP_COLOR, 1, 1, 1)
        GameTooltip:AddLine(L.ROUTE_FIX_COLOR_TIP, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    fix.color:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ns.SetHover(fix.color, 0.15, 0, 1, 1, 1)
    fix.color:SetScript("OnClick", function(self)
        GameTooltip:Hide()
        ns.PickColor(self, R.RedColor(), function(c)
            R.SetRedColor(c)
            if fix:IsShown() and not done then look() end
        end)
    end)
    local function none() return "" end
    fix.back = ns.CreateSlider(fix, WIDTH - 28, 0, STEPS, function() return stepOf(back) end, function(v)
        local secs = backAt(v)
        if stepOf(secs) == stepOf(back) then return end
        back, said = secs, nil
        look()
    end, none)
    local function share(v) return math.floor(v * STEPS + 0.5) end
    fix.from = ns.CreateSlider(fix, WIDTH - 28, 0, STEPS, function() return share(from) end, function(v)
        from, said = math.min(v / STEPS, 1 - 1 / STEPS), nil
        to = math.max(to, from + 1 / STEPS)
        look()
    end, none)
    fix.to = ns.CreateSlider(fix, WIDTH - 28, 0, STEPS, function() return share(to) end, function(v)
        to, said = math.max(v / STEPS, 1 / STEPS), nil
        from = math.min(from, to - 1 / STEPS)
        look()
    end, none)
    fix.extra = button(fix, 200, function()
        if key then -- followed, rather than taken off
            local k, lap, r = key, run, R.Get(key)
            local name = R.RunName(r, lap)
            R.Follow(k, lap, true, from, to)
            ns.Print(L.ROUTE_PART_FOLLOWED:format(name or r.name))
            fix:Hide()
        elseif strayed then
            back, said = strayed, nil
            look()
        end
    end)
    -- any of the route's corrections, the last one first
    local function route()
        local r = not key and R.Recording()
        return key or r and r.key or nil
    end
    local function turned(redo)
        return function(step)
            turning = nil
            if not step then return end
            done, back = nil, 0
            said = (redo and L.ROUTE_REDONE or L.ROUTE_UNDONE):format(step.what)
            if key then -- its lap whole again, or without that part
                if step.part then run = step.part[redo and 2 or 1] end
                local there = false
                for _, v in ipairs(R.Runs(R.Get(key))) do there = there or v == run end
                if not there or run.from then
                    ns.Print(said)
                    return fix:Hide()
                end
            else
                strayed = R.Strayed()
            end
            look()
        end
    end
    local function turn() turning = true end
    fix.undo = stepButton(fix, (WIDTH - 30) / 2, false, route, turn, turned(false))
    fix.redo = stepButton(fix, (WIDTH - 30) / 2, true, route, turn, turned(true))
    fix.undo:SetPoint("BOTTOMLEFT", fix, "BOTTOMLEFT", 12, 39)
    fix.redo:SetPoint("BOTTOMRIGHT", fix, "BOTTOMRIGHT", -12, 39)
    fix.yes = button(fix, 130, function()
        if done then -- the recording goes on
            fix:Hide()
            return R.Pause(false)
        end
        local red, left
        turning = true -- its lap goes, the window stays
        if key then red, left = R.CutPart(key, run, from, to) else red = R.Erase(back) end
        turning = nil
        if not red then return end
        done, back, said = red, 0, nil
        run = left or run
        refreshFix()
    end)
    fix.yes:SetPoint("BOTTOMLEFT", fix, "BOTTOMLEFT", 12, 11)
    fix.no = button(fix, 110, function() fix:Hide() end)
    fix.no:SetPoint("BOTTOMRIGHT", fix, "BOTTOMRIGHT", -12, 11)
    fix:SetScript("OnHide", function()
        key, run, done, said = nil, nil, nil, nil
        R.ClearRed()
    end)
end

refreshFix = function()
    if not fix then return end
    local red = R.red
    fix.back:SetShown(not key and not done)
    fix.from:SetShown(key ~= nil and not done)
    fix.to:SetShown(key ~= nil and not done)
    local y = -52
    if done then
        fix.how:SetText("")
        fix.what:SetText(L.ROUTE_FIX_DONE:format(amount(done)))
        fix.red:SetText("")
        put(fix.what, -36)
        y = -62
    elseif key then
        local all = R.RunLength(run)
        fix.how:SetText(said or L.ROUTE_PART_HOW)
        fix.what:SetText(L.ROUTE_PART_SIZE:format(R.DistText(from * all), R.DistText(to * all)))
        put(fix.what, y)
        put(fix.from, y - 20)
        put(fix.to, y - 42)
        fix.from.Refresh()
        fix.to.Refresh()
        put(fix.red, y - 70, 40)
        y = y - 94
    else
        fix.how:SetText(said or L.ROUTE_FIX_HOW)
        fix.what:SetText(back > 0 and L.ROUTE_FIX_LAST:format(R.TimeText(back)) or L.ROUTE_FIX_NOTHING)
        put(fix.what, y)
        put(fix.back, y - 20)
        fix.back.Refresh()
        put(fix.red, y - 48, 40)
        y = y - 72
    end
    if not done then
        fix.red:SetText(red and (key or back > 0) and L.ROUTE_FIX_RED:format(amount(red)) or L.ROUTE_FIX_COLOR)
        fix.color.dot:SetVertexColor(Y.RGB(R.RedColor()))
    end
    fix.color:SetShown(not done)
    local extra = not done and not key and strayed and L.ROUTE_FIX_STRAY
        or not done and key and run.first ~= true and R.CanFollow(R.Get(key)) and L.ROUTE_PART_FOLLOW or nil
    fix.extra:SetShown(extra ~= nil)
    if extra then
        fix.extra:SetText(extra)
        fix.extra:SetWidth((fix.extra:GetFontString():GetStringWidth() or 0) + 34)
        fix.extra:ClearAllPoints()
        fix.extra:SetPoint("TOPLEFT", fix, "TOPLEFT", 12, y)
        y = y - 30
    end
    fix.undo.Refresh()
    fix.redo.Refresh()
    fix:SetHeight(-y + 72)
    fix.yes:SetText(done and L.ROUTE_GO_ON or key and L.ROUTE_RUN_CUT or L.ROUTE_FIX_ERASE)
    fix.yes:SetShown(not (done and key))
    fix.yes:SetEnabled(done ~= nil or key ~= nil or back > 0)
    fix.no:SetText(done and L.ROUTE_CLOSE or CANCEL or L.ROUTE_CLOSE)
end

-- Without a route: the recording under way, which waits meanwhile. With one:
-- a part of one of its laps or stretches.
function ns.ShowRouteFix(k, lap)
    local r = k and R.Get(k) or R.Recording()
    if not r then return end
    if not fix then buildFix() end
    fix:Hide() -- what it was about is over
    Y.Hide(false)
    if not k then
        R.Pause(true)
        back, strayed = 0, R.Strayed()
        fix.title:SetText(L.ROUTE_FIX_TITLE)
    else
        key, run, from, to = k, lap, 0.4, 0.6
        fix.title:SetText(L.ROUTE_PART_TITLE:format(R.RunName(r, lap) or r.name))
    end
    fix:Show()
    fix:Raise()
    showMap(r)
    look()
end

-- The recording went on, or ended; the lap is gone.
R.OnRecord(function()
    if not (fix and fix:IsShown()) then return end
    if key then
        if turning then return end
        local r, there = R.Get(key), false
        for _, v in ipairs(r and R.Runs(r) or {}) do there = there or v == run end
        if not there and not done then fix:Hide() end
    else
        local r, paused = R.Recording()
        if not (r and paused) then fix:Hide() end
    end
end)

-- ---------------------------------------------------------------------------
-- Two made one
-- ---------------------------------------------------------------------------

local MIX_W = 400
local mix
local a, b -- the routes' keys
local keepA, keepB = true, true
local refreshMix

local function lapsText(r)
    local n = r.laps and r.laps.n
    return n and (n == 1 and L.ROUTE_LAPS1 or L.ROUTE_LAPSN:format(n)) or nil
end

-- A list of the routes, without the other one's nor the one being recorded.
local function picker(get, other, set)
    local function menu(_, root)
        for _, r in ipairs(R.List()) do
            if r.key ~= other() and R.Recording() ~= r then
                root:CreateRadio(r.name, function(k) return get() == k end, set, r.key)
            end
        end
    end
    local dd = ns.CreateDropdown(mix, 190)
    if dd then
        dd:SetupMenu(menu)
        dd.Say = function(text) dd:OverrideText(text) end
    else
        dd = button(mix, 190, function(self) MenuUtil.CreateContextMenu(self, menu) end)
        dd.Say = function(text) dd:SetText(text) end
    end
    return dd
end

local function legend(y, color, set)
    local dot = mix:CreateTexture(nil, "ARTWORK")
    dot:SetSize(12, 12)
    dot:SetPoint("LEFT", mix, "TOPLEFT", 42, y)
    dot:SetTexture(DOT)
    dot:SetVertexColor(Y.RGB(color))
    local cb
    if set then
        cb = ns.CreateCheck(mix, "")
        cb:SetPoint("LEFT", mix, "TOPLEFT", 12, y)
        cb:SetHitRectInsets(0, -(MIX_W - 60), 0, 0)
        cb:SetScript("OnClick", function(self)
            set(self:GetChecked() and true or false)
            refreshMix()
        end)
        cb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.words:GetText(), 1, 1, 1, true)
            GameTooltip:AddLine(L.ROUTE_MIX_KEEP_TIP, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local t = mix:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    t:SetPoint("LEFT", mix, "TOPLEFT", 62, y)
    t:SetPoint("RIGHT", mix, "RIGHT", -14, 0)
    t:SetJustifyH("LEFT")
    t:SetWordWrap(false)
    if cb then cb.words = t end
    return t, cb
end

local function buildMix()
    mix = small("LootTrailForeverRouteMix", MIX_W, 294, 24, -140)
    mix.title:SetText(L.ROUTE_MIX_TITLE)
    local function facts(y)
        local t = mix:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        t:SetPoint("RIGHT", mix, "TOPRIGHT", -14, y)
        t:SetTextColor(0.65, 0.65, 0.65)
        return t
    end
    local function label(text, y)
        local t = mix:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        t:SetPoint("LEFT", mix, "TOPLEFT", 14, y)
        t:SetText(text)
        return t:GetStringWidth() or 0
    end
    local left = 14 + math.max(label(L.ROUTE_MIX_THIS, -48), label(L.ROUTE_MIX_WITH, -76)) + 10
    mix.a = picker(function() return a end, function() return b end, function(k) a = k refreshMix(true) end)
    mix.a:SetPoint("LEFT", mix, "TOPLEFT", left, -48)
    mix.b = picker(function() return b end, function() return a end, function(k) b = k refreshMix(true) end)
    mix.b:SetPoint("LEFT", mix, "TOPLEFT", left, -76)
    mix.factsA, mix.factsB = facts(-48), facts(-76)
    mix.both = legend(-108, ns.MIX_COLORS.both)
    mix.onlyA, mix.keepA = legend(-132, ns.MIX_COLORS.a, function(on) keepA = on end)
    mix.onlyB, mix.keepB = legend(-156, ns.MIX_COLORS.b, function(on) keepB = on end)
    mix.result = words(mix, "GameFontNormalSmall", -176)
    mix.note = words(mix, "GameFontHighlightSmall", -192, 0.62)
    label(L.ROUTE_MIX_LABEL, -224)
    mix.name = ns.CreateWithTemplate("EditBox", mix, { "InputBoxTemplate" })
    mix.name:SetPoint("LEFT", mix, "TOPLEFT", left + 6, -224)
    mix.name:SetPoint("RIGHT", mix, "TOPRIGHT", -16, -224)
    mix.name:SetHeight(20)
    mix.name:SetAutoFocus(false)
    mix.name:SetMaxLetters(40)
    mix.name:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    mix.name:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    mix.yes = button(mix, 150, function()
        local A, B = R.Get(a), R.Get(b)
        local made = R.KeepMix(mix.name:GetText())
        if not made then return end
        mix:Hide()
        local r = R.Get(made)
        ns.Print(L.ROUTE_MIX_DONE:format(r.name, R.PointsText(#r.pts), A.name, B.name))
        ns.OpenMapPane("r:" .. made)
    end)
    mix.yes:SetText(L.ROUTE_MIX_MAKE)
    mix.yes:SetPoint("BOTTOMLEFT", mix, "BOTTOMLEFT", 12, 11)
    mix.no = button(mix, 110, function() mix:Hide() end)
    mix.no:SetText(CANCEL or L.ROUTE_CLOSE)
    mix.no:SetPoint("BOTTOMRIGHT", mix, "BOTTOMRIGHT", -12, 11)
    mix:SetScript("OnHide", R.EndMix)
end

refreshMix = function(other) -- other: one of the two is another route
    local A, B = R.Get(a), R.Get(b)
    if not (A and B) then
        mix:Hide()
        return
    end
    local got = R.Mix(a, b, keepA, keepB)
    mix.a.Say(A.name)
    mix.b.Say(B.name)
    local function facts(r) return table.concat({ R.PointsText(#r.pts), lapsText(r) }, " · ") end
    mix.factsA:SetText(facts(A))
    mix.factsB:SetText(facts(B))
    mix.both:SetText(L.ROUTE_MIX_N_BOTH:format(R.PointsText(#got.groups.both)))
    mix.onlyA:SetText(L.ROUTE_MIX_N_ONLY:format(R.PointsText(#got.groups.a), A.name))
    mix.onlyB:SetText(L.ROUTE_MIX_N_ONLY:format(R.PointsText(#got.groups.b), B.name))
    ns.SetCheckState(mix.keepA, keepA)
    ns.SetCheckState(mix.keepB, keepB)
    local r = got.route
    mix.result:SetText(L.ROUTE_MIX_RESULT:format(table.concat({ R.PointsText(#r.pts), R.WayText(r), R.LapsText(r) }, " · ")))
    mix.note:SetText(L.ROUTE_MIX_SAME)
    mix.note:SetWordWrap(true)
    if other then
        mix.name:SetText(R.MixName(a, b))
        mix.name:SetCursorPosition(0)
        showMap(A)
    end
end

-- Two routes, both to choose; the second one is guessed.
function ns.ShowRouteMix(first, second)
    second = second or first and R.Partner(first)
    if not (first and second) then
        ns.Print(L.ROUTE_MIX_NEED)
        return
    end
    if not mix then buildMix() end
    Y.Hide(false)
    a, b, keepA, keepB = first, second, true, true
    mix:Show()
    mix:Raise()
    refreshMix(true)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function()
    local r = waiting and R.Get(waiting)
    waiting = nil
    if r and (fix and fix:IsShown() or mix and mix:IsShown()) then showMap(r) end
end)
