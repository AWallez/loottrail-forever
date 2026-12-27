local ADDON, ns = ...
local L = ns.L

-- A zone's best places to farm an item (Camps.lua), on the world map: a circle
-- around each, a dot for each creature, its number at the top, and a small
-- window for the one chosen. From there, one becomes a route (Routes.lua). They
-- stay until the window or the map is closed. Nothing of the game's map is changed: all of
-- it is drawn on the points' canvas (Pins.lua).

local F = ns.Camps
local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
local COLORS = { "ff9a1f", "4db4ff", "52dd4f", "b86bff", "ffd63f", "33e0d0" } -- by rank
local DOT, DOT_WHOLE = 8, 10 -- on the screen, whatever the zoom
local BADGE, BADGE_ON = 22, 26
local MARGIN = 10            -- the circle, past its farthest creature
local PIECES = 48            -- of a circle
local FILL, FILL_ON = 0.14, 0.26
local BLEED = 1.36           -- the disc's texture has a soft edge around it
local WIDTH = 268

local shown -- { item, zone, pick } or, once it is one, { route = key }
local win, refresh
local ring = { lines = {}, n = 0 }
local under, over
local discs, dots, badges = {}, {}, {}

local function hex(i) return COLORS[(i - 1) % #COLORS + 1] end
local function rgb(i) return ns.Layers.RGB(hex(i)) end

local function texture(list, n, parent, layer)
    local t = list[n]
    if not t then
        t = parent:CreateTexture(nil, layer)
        t:SetTexture(MEDIA .. "Dot")
        list[n] = t
    end
    t:ClearAllPoints()
    t:Show()
    return t
end

local function badgeEnter(self)
    local e = shown and shown.zone and shown.zone.list[self.rank]
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.rank .. " · " .. F.Name(e), 1, 0.82, 0)
    F.Tip(e, shown.blind)
    if shown.pick ~= self.rank then GameTooltip:AddLine(L.FARM_PICK, 0.5, 0.8, 0.5) end
    GameTooltip:Show()
end

-- By its number on the map, or in the window's menu.
local function choose(i)
    if not (shown and shown.zone and shown.zone.list[i]) then return end
    shown.pick = i
    refresh()
end

local function newBadge(canvas)
    local b = CreateFrame("Button", nil, canvas)
    b.face = ns.NewBadge(b, BADGE)
    b.face:SetPoint("CENTER", 0, 0)
    b:SetScript("OnEnter", badgeEnter)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        GameTooltip:Hide()
        choose(self.rank)
    end)
    return b
end

ns.OnMapDrawn(function(placed, canvas, base)
    local list = shown and shown.zone and shown.zone.list or {}
    ring.n, ring.k = 0, placed.k
    if #list == 0 and not ring.frame then return end
    if not ring.frame then
        ring.frame, under, over = CreateFrame("Frame", nil, canvas), CreateFrame("Frame", nil, canvas), CreateFrame("Frame", nil, canvas)
        for _, f in ipairs({ ring.frame, under, over }) do f:SetAllPoints(canvas) end
    end
    under:SetFrameLevel(base - 3) -- under the routes' ways
    ring.frame:SetFrameLevel(base - 2)
    over:SetFrameLevel(base + 5)
    local at, w, h, k = placed.at, placed.w, placed.h, placed.k
    local nDisc, nDot, nBadge = 0, 0, 0
    for i, e in ipairs(list) do
        local on, r, g, b = shown.pick == i, rgb(i)
        local cx, cy = at(e.round or e)
        if cx then
            local far = 0
            for _, q in ipairs(e.pts) do
                local x, y = at(q)
                if x then
                    far = math.max(far, ((x - cx) * w) ^ 2 + ((y - cy) * h) ^ 2)
                    if x >= placed.l and x <= placed.r and y >= placed.t and y <= placed.b then
                        nDot = nDot + 1
                        local t = texture(dots, nDot, over, "ARTWORK")
                        local size = (e.whole and DOT_WHOLE or DOT) * BLEED / k
                        t:SetSize(size, size)
                        t:SetPoint("CENTER", canvas, "TOPLEFT", x * w, -y * h)
                        t:SetVertexColor(r, g, b)
                    end
                end
            end
            if not e.whole then
                local rad = math.sqrt(far) + MARGIN / k
                nDisc = nDisc + 1
                local t = texture(discs, nDisc, under, "BACKGROUND")
                t:SetSize(rad * 2 * BLEED, rad * 2 * BLEED)
                t:SetPoint("CENTER", canvas, "TOPLEFT", cx * w, -cy * h)
                t:SetVertexColor(r, g, b, on and FILL_ON or FILL)
                local x1, y1 = cx * w + rad, -cy * h
                for p = 1, PIECES do
                    local a = p / PIECES * 2 * math.pi
                    local x2, y2 = cx * w + math.cos(a) * rad, -cy * h + math.sin(a) * rad
                    ns.MapStroke(ring, "TOPLEFT", x1, y1, x2, y2, on and 3 or 1.5, 0, r, g, b, on and 1 or 0.7)
                    x1, y1 = x2, y2
                end
                nBadge = nBadge + 1
                local v = badges[nBadge]
                if not v then
                    v = newBadge(canvas)
                    badges[nBadge] = v
                end
                v.rank = i
                v.face.Say(i, r, g, b)
                local s = (on and BADGE_ON / BADGE or 1) / k
                v:SetScale(s)
                v:SetSize(BADGE, BADGE)
                v:SetFrameLevel(math.min(base + (on and 14 or 10), 9390))
                v:ClearAllPoints()
                v:SetPoint("CENTER", canvas, "TOPLEFT", cx * w / s, (-cy * h + rad) / s)
                v:Show()
            end
        end
    end
    for i = nDisc + 1, #discs do discs[i]:Hide() end
    for i = nDot + 1, #dots do dots[i]:Hide() end
    for i = nBadge + 1, #badges do badges[i]:Hide() end
    ns.MapStrokesEnd(ring)
end)

-- ---------------------------------------------------------------------------
-- The small window
-- ---------------------------------------------------------------------------

local function close()
    shown = nil
    if win then win:Hide() end
    ns.RedrawMap()
end

ns.OnMapClosed(function() if shown then close() end end)

local function toRoute()
    local key = F.Route(shown.zone.list[shown.pick], shown.item)
    if not key then return end
    shown = { route = key }
    refresh()
end

local function button(fn, tip, about)
    local b = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    b:SetHeight(22)
    b:SetScript("OnClick", function()
        GameTooltip:Hide()
        fn()
    end)
    b:SetScript("OnEnter", function(self)
        local title, text = tip(), about()
        if not text then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title, 1, 1, 1)
        GameTooltip:AddLine(text, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function joined(...)
    local out = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if v and v ~= "" then out[#out + 1] = v end
    end
    return table.concat(out, " · ")
end

local function build()
    win = ns.MapFrame.new("LootTrailForeverCamps", WIDTH, 152)
    ns.MapFrame.movable(win, "fx", "fy")
    ns.MapFrame.put(win, "fx", "fy", "TOPLEFT", 14, -14)
    win.close = ns.CreateClose(win, 20, -6, -7, close)
    local function text(font, y, grey, right)
        local t = win:CreateFontString(nil, "ARTWORK", font)
        t:SetPoint("TOPLEFT", win, "TOPLEFT", 14, y)
        t:SetPoint("RIGHT", win, "RIGHT", right or -12, 0)
        t:SetJustifyH("LEFT")
        t:SetWordWrap(false)
        if grey then t:SetTextColor(grey, grey, grey) end
        return t
    end
    win.title = text("GameFontNormal", -12, nil, -32)
    win.sub = text("GameFontHighlightSmall", -30, 0.65)
    win.badge = ns.NewBadge(win, 20)
    win.badge:SetPoint("TOPLEFT", win, "TOPLEFT", 14, -49)
    win.name = text("GameFontHighlight", -52)
    -- all the zone's places, by rank
    win.places = ns.CreateDropdown(win, WIDTH - 52)
    if win.places then
        win.places:SetPoint("LEFT", win.badge, "RIGHT", 6, 0)
        win.places:SetFrameLevel(win:GetFrameLevel() + 2)
        win.places:SetupMenu(function(_, root)
            for i, e in ipairs(shown and shown.zone and shown.zone.list or {}) do
                -- in its circle's color
                local about = e.name and "  |cff999999(" .. F.CountText(e) .. ")|r" or F.LevelText(e) and " · " .. F.LevelText(e) or ""
                root:CreateRadio("|cff" .. hex(i) .. i .. " · " .. (e.name or F.CountText(e)) .. "|r" .. about,
                    function(n) return shown ~= nil and shown.pick == n end, choose, i)
            end
        end)
    end
    win.line1 = text("GameFontHighlightSmall", -76, 0.85)
    win.line2 = text("GameFontHighlightSmall", -92, 0.85)
    win.left = button(function()
        if shown.route then
            local key = shown.route
            close()
            ns.Routes.Resume(key)
        else
            F.Go(shown.zone.list[shown.pick])
        end
    end, function() return shown.route and L.FARM_ROUTE_LAP or L.GO end,
        function() return shown.route and L.FARM_ROUTE_LAP_TIP or L.FARM_GO_TIP end)
    win.left:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 12, 12)
    win.right = button(function()
        if shown.route then ns.OpenMapPane("r:" .. shown.route) else toRoute() end
    end, function() return L.FARM_MAKE end, function() return not shown.route and L.FARM_MAKE_TIP or nil end)
    win.right:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, 12)
end

local function fill()
    local r = shown.route and ns.Routes.Get(shown.route)
    if shown.route and not r then return close() end -- deleted meanwhile
    win.badge:SetShown(r == nil and not shown.zone.list[shown.pick].whole)
    win.name:SetPoint("TOPLEFT", win, "TOPLEFT", win.badge:IsShown() and 42 or 14, r and -32 or -52)
    win.line1:SetPoint("TOPLEFT", win, "TOPLEFT", 14, r and -51 or -76)
    win.line2:SetPoint("TOPLEFT", win, "TOPLEFT", 14, r and -68 or -92)
    win.line2:SetWordWrap(r ~= nil)
    win.sub:SetShown(r == nil)
    local menu = win.places ~= nil and r == nil and #shown.zone.list > 1
    if win.places then win.places:SetShown(menu) end
    win.name:SetShown(not menu)
    if r then
        local R = ns.Routes
        win:SetSize(300, 138)
        win.title:SetText(L.FARM_ROUTE_DONE)
        win.name:SetText(r.name)
        win.line1:SetText(R.PointsText(#r.pts) .. " · " .. L.ROUTE_A_LAP:format(R.DistText(R.Length(r))))
        win.line2:SetText(L.FARM_ROUTE_STRAIGHT)
        win.line2:SetTextColor(0.65, 0.65, 0.65)
        win.left:SetText(L.FARM_ROUTE_LAP)
        win.left:SetWidth(176)
        win.right:SetText(L.FARM_ROUTE_PAGE)
        win.right:SetWidth(92)
        return
    end
    local z, e = shown.zone, shown.zone.list[shown.pick]
    win:SetSize(WIDTH, 152)
    win.title:SetText(L.FARM_WIN:format(ns.SubjectName({ kind = "item", id = shown.item }) or "?"))
    win.sub:SetText(joined(z.name, e.whole and L[ns.FARM_WAY_NAME[z.way]] or ns.CountText("FARM_WIN_PLACES", #z.list)))
    win.badge.Say(shown.pick, rgb(shown.pick))
    win.name:SetText(F.Name(e))
    if menu then win.places:OverrideText("|cff" .. hex(shown.pick) .. (e.name or L.FARM_PLACE:format(shown.pick)) .. "|r") end
    win.line1:SetText(joined(F.CountText(e), F.LevelText(e), not shown.blind and F.OddsText(e.p)))
    local pass = not shown.blind and F.PassText(e)
    win.line2:SetText(joined(pass and pass:gsub("^%l", string.upper), F.BackText(e)))
    win.line2:SetTextColor(0.85, 0.85, 0.85)
    win.left:SetText(L.GO)
    win.left:SetWidth(84)
    win.right:SetText(L.FARM_MAKE)
    win.right:SetWidth(152)
end

refresh = function()
    if not shown then return end
    if not win and ns.MapFrame.box() then build() end
    if win then
        fill()
        win:SetShown(shown ~= nil)
    end
    ns.RedrawMap()
end

-- A zone's best places for an item, on its map (the item's page: Loot.lua).
ns.OnWindowsBack(function()
    local p = ns.db.mapWindow
    if type(p) == "table" then p.fx, p.fy = nil, nil end
    if win then ns.MapFrame.put(win, "fx", "fy", "TOPLEFT", 14, -14) end
end)

function ns.ShowFarm(item, zone, blind)
    if InCombatLockdown() and not (WorldMapFrame and WorldMapFrame:IsShown()) then
        ns.Print(L.COMBAT_BLOCKED)
        return
    end
    shown = { item = item, zone = zone, pick = 1, blind = blind }
    if not ns.OpenWorldMapOn(zone.ui) then ns.Print(L.ON_MAP_OPEN) end
    refresh()
end
function ns.FarmOnMap() return shown end
