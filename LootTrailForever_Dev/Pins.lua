local ADDON, ns = ...
local L = ns.L
local issecret = ns.issecret
local Y = ns.Layers

-- The points on the world map and on the minimap: those of the layers that
-- are on (Layers.lua: the kinds, the player's lists), each with its layer's
-- look, as big on the screen whatever the map's zoom. A thing in several
-- layers has one point, a list's look first. And, on the world map, every
-- spawn of one creature or chest, asked from its page (ns.ShowOnMap). A farm
-- route (Routes.lua) has its own points and its way, a line under them; shown
-- alone, it keeps the other layers off. A creature that patrols
-- (Data/Patrols.lua) has its way under its point, in its color.
--
-- The world map is the game's, or OpenMap's when that addon draws its own
-- over it: nothing of either is changed, our frames sit on the same canvas
-- and OpenMap's public functions (OpenMapAPI) say where a point falls.
-- Data/Spawns.lua has the continents only: a dungeon's creature shows as a
-- mark on the dungeon's door.

local MAX_PINS = 1500        -- drawn at once; past that, one a square (thin)
local MAX_TRACE = 800
local STAR = "Interface\\Common\\FavoritesIcon"
local SHAPE = { round = "Dot", square = "Square", diamond = "Diamond" }
local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
local TIP_ITEMS = 6 -- items named in a pin's tooltip
-- one creature's spawns: the game's own marks of a kill, of a chest
local TRACE_ATLAS = { npc = "VignetteKill", object = "VignetteLoot" }
local TRACE_SIZE = 20
local DOOR_SCALE, DOOR_MIN = 1.8, 18 -- a dungeon's mark, beside the points
local MINI_SCALE = 0.85      -- on the minimap
local OPENED_ALPHA = 0.55    -- what the player opened a moment ago: grey, and fainter
local MAX_WAY = 2500         -- the pieces of the routes' ways drawn at once
local WAY_EDGE = 2.5         -- a way's dark edge, both sides together
local MINI_WAY = 0.7         -- its width on the minimap
local WALK, WALK_EDGE, WALK_ALPHA = 1.8, 1.6, 0.85 -- a patrol's way, thinner than a route's
local WALK_HOT = 3.2         -- the one under the mouse
local WALK_MINI = 1.3
local MAX_WALK = 2500        -- the pieces of them drawn at once
local MAX_EDGED = 700        -- past that, without their dark edge
local WALK_SMALL = 14        -- on the screen, smaller than that: the point says as much

-- ---------------------------------------------------------------------------
-- What there is to draw
-- ---------------------------------------------------------------------------

-- A layer's look, read once a change.
local looks = {}
local function lookOf(key)
    local v = looks[key]
    if not v then
        v = { shape = Y.Get(key, "shape"), size = Y.Get(key, "size") * (ns.db.mapSize or 100) / 100,
            alpha = Y.Get(key, "alpha") / 100, mini = not Y.Get(key, "noMini"), grey = not Y.Get(key, "noGrey"), walk = not Y.Get(key, "noWalk") }
        looks[key] = v
    end
    return v
end

-- The things of the layers on: { kind, id, key (its layer), look, color,
-- subject (its page), layers = { key }, lines = { Layers.lua's }, points (a
-- route's own, else all of the thing's) }; the routes first, then the lists,
-- what is followed, the kinds.
local drawn, drawnRev = {}, nil
local function order()
    local out = {}
    for _, r in ipairs(ns.Routes.List()) do out[#out + 1] = "r:" .. r.key end
    for _, l in ipairs(ns.Wish.Lists()) do out[#out + 1] = "l:" .. l.key end
    for i = #Y.KINDS, 1, -1 do out[#out + 1] = Y.KINDS[i] end
    return out
end

-- Two routes looked at together (ns.Routes.mix): their points by what they
-- have in common, in three colors, in place of both.
ns.MIX_COLORS = { both = 8, a = 2, b = 5 }
local function mixThings(mix, out)
    local a, b = Y.Name("r:" .. mix.a) or "?", Y.Name("r:" .. mix.b) or "?"
    local notes = { both = L.ROUTE_MIX_BOTH, a = L.ROUTE_MIX_ONLY:format(a), b = L.ROUTE_MIX_ONLY:format(b) }
    local look = { shape = "round", size = Y.Get("r:" .. mix.a, "size"), alpha = 1 }
    for _, side in ipairs({ "both", "a", "b" }) do
        local by = {}
        for _, p in ipairs(side == "a" and not mix.keepA and {} or side == "b" and not mix.keepB and {} or mix.groups[side]) do
            local kind = p[1] == "n" and "npc" or "object"
            local k = kind .. p[2]
            if not by[k] then
                by[k] = { kind = kind, id = p[2], key = "mix", look = look, color = ns.MIX_COLORS[side], note = notes[side],
                    subject = { kind = kind, id = p[2] }, layers = {}, lines = {}, points = {} }
                out[#out + 1] = by[k]
            end
            table.insert(by[k].points, { map = p[3], x = p[4], y = p[5] })
        end
    end
end

local function things()
    if drawnRev == Y.revision then return drawn end
    wipe(looks)
    drawn, drawnRev = {}, Y.revision
    if not ns.db then return drawn end
    local claimed = {}
    if ns.Routes.mix then mixThings(ns.Routes.mix, drawn) end
    for _, key in ipairs(ns.db.mapHide and {} or order()) do
        for _, e in ipairs(Y.IsOn(key) and not ns.Routes.Hider(key) and not ns.Routes.Masked(key) and Y.Entries(key) or {}) do
            local k = (e.points and key .. ":" or "") .. e.kind .. ":" .. e.id
            local d = claimed[k]
            if not d then
                local from = e.lines and e.lines[1] and e.lines[1].from
                local subject = { kind = e.kind, id = e.id }
                if e.kind == "water" then subject.kind = "zone" end
                if e.kind ~= "place" and e.kind ~= "water" and from then subject = { kind = from.kind, id = from.id } end
                d = { kind = e.kind, id = e.id, key = key, look = lookOf(key), color = e.color, subject = subject,
                    layers = {}, lines = {}, points = e.points }
                claimed[k] = d
                drawn[#drawn + 1] = d
            end
            d.layers[#d.layers + 1] = key
            for _, l in ipairs(e.lines or {}) do d.lines[#d.lines + 1] = l end
        end
    end
    return drawn
end

-- ---------------------------------------------------------------------------
-- A point: its tooltip, its clicks
-- ---------------------------------------------------------------------------

local function layerNames(d)
    local names = {}
    for _, key in ipairs(d.layers) do names[#names + 1] = Y.Name(key) end
    return table.concat(names, " · ")
end

-- The items a point stands for, those of its lines TipGiven did not name.
local function tipLines(d, named)
    local seen, more = {}, 0
    for _, s in ipairs(d.lines) do
        local line = s.line
        if line.kind == "item" and not seen[line.id] then
            seen[line.id] = true
            if not named[line.id] then
                if named.n < TIP_ITEMS then
                    named.n = named.n + 1
                    local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(line.id) or 1
                    local box = s.way == "pickpocket" and Y.BOX_LEVEL[line.id] -- a lockbox: what it asks for
                    box = box and (" " .. ns.StepText(ns.SkillStep("pick", box), L.NEED_PICK:format(box))) or ""
                    GameTooltip:AddDoubleLine(ns.QualityHex(q) .. line.name .. "|r" .. box,
                        s.way == "vendor" and L.WAY_VENDOR or ns.FormatPct(s.p or 0), 1, 1, 1, 1, 1, 1)
                else
                    more = more + 1
                end
            end
        end
    end
    if more > 0 then GameTooltip:AddLine(ns.CountText("MORE_COUNT", more), 0.6, 0.6, 0.6) end
end

-- What a dungeon's mark stands for: its creatures and chests, or its items.
local function tipDoor(d)
    GameTooltip:AddLine(ns.SubjectName({ kind = "place", id = d.id }) or "?", 1, 0.82, 0)
    local seen, n, more = {}, 0, 0
    for _, s in ipairs(d.lines) do
        local line = s.line
        if not seen[line.key] then
            seen[line.key] = true
            if n < TIP_ITEMS then
                n = n + 1
                local who = line.kind == "item" and ns.SubjectName(s.from)
                GameTooltip:AddDoubleLine(line.name, who or "", 1, 1, 1, 0.8, 0.8, 0.8)
            else
                more = more + 1
            end
        end
    end
    if more > 0 then GameTooltip:AddLine(ns.CountText("MORE_COUNT", more), 0.6, 0.6, 0.6) end
    GameTooltip:AddLine(L.PIN_DOOR, 0.8, 0.8, 0.8, true)
end

-- "Opened 3 min ago · back in about 2 min to 12 min".
local function tipOpened(p)
    local o, back = ns.Guide.Opened(p)
    if not o then return end
    local gone = ns.Guide.Now() - o[4]
    if back then
        GameTooltip:AddLine(L.PIN_OPENED_SOON:format(ns.Ago(o[4])), 1, 0.82, 0, true)
        return
    end
    local function minutes(s) return L.TIME_MIN:format(math.max(1, math.ceil(s / 60))) end
    local lo, hi = minutes(o[5] - gone), minutes(o[6] - gone)
    GameTooltip:AddLine(L.PIN_OPENED:format(ns.Ago(o[4]), lo == hi and lo or L.TIME_RANGE:format(lo, hi)), 1, 0.82, 0, true)
end

local trace -- the creature or chest whose spawns the world map shows: { kind, id }
local showWalk -- below: the way of the one under the mouse, thicker

local function pinEnter(self)
    local g, d = self.giver, self.thing
    if not g then return end
    local walk = g.kind == "npc" and not (d and d.kind == "place") and self.spot and ns.Guide.WalkAt(g.id, self.spot) or nil
    showWalk(self, walk)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if d and d.kind == "place" then
        tipDoor(d)
    else
        GameTooltip:AddLine(ns.SubjectName(g) or "?", 1, 0.82, 0)
        local facts = {}
        if g.kind == "npc" then
            local info = ns.NpcInfo(g.id)
            local level = ns.NpcLevelText(g.id)
            facts[#facts + 1] = level and ns.StepText(ns.LevelStep(info.max), level)
            for _, key in ipairs(d and d.layers or {}) do
                if key == "skin" and info then facts[#facts + 1] = ns.SkinText(info.min, info.max) end
            end
            local back = ns.RespawnText(g.id)
            if back then facts[#facts + 1] = L.PIN_RESPAWN:format(back) end
        elseif g.kind == "object" then
            facts[#facts + 1] = ns.ObjectFacts(g.id, nil, true, true)
        end
        if #facts > 0 then GameTooltip:AddLine(table.concat(facts, " · "), 0.8, 0.8, 0.8) end
        if d and d.kind == "water" then GameTooltip:AddLine(L.PIN_WATER, 0.8, 0.8, 0.8, true) end
        local followed = ns.Wish.NpcStar(g)
        if followed ~= "" then GameTooltip:AddLine(followed .. L.WISH_FOLLOWED, 1, 0.82, 0) end
        -- what it gives of the followed items and of its lists', each with its chance
        local named = { n = 0 }
        if g.kind == "npc" or g.kind == "object" then
            for i, e in ipairs(ns.Wish.GivenBy(g.kind, g.id)) do
                named[e.id] = true
                if i <= TIP_ITEMS then named.n = named.n + 1 end
            end
            ns.Wish.TipGiven(g.kind, g.id, TIP_ITEMS)
        end
        if d then tipLines(d, named) end
        -- one or the other, at the same place
        for i, o in ipairs(self.others or {}) do
            if i == 1 then GameTooltip:AddLine(L.PIN_ALSO, 0.8, 0.8, 0.8) end
            if i > TIP_ITEMS then
                GameTooltip:AddLine(ns.CountText("MORE_COUNT", #self.others - TIP_ITEMS), 0.6, 0.6, 0.6)
                break
            end
            local s = o.subject
            GameTooltip:AddDoubleLine(ns.SubjectName(s) or "?", s.kind == "npc" and ns.NpcLevelText(s.id)
                or s.kind == "object" and ns.LockText(s.id) or "", 1, 0.82, 0, 0.8, 0.8, 0.8)
        end
        if g.kind == "object" and self.spot then tipOpened(self.spot) end
        if walk then GameTooltip:AddLine(L.PIN_WALK, 1, 0.82, 0, true) end
        if self.spot and self.spot.learned then GameTooltip:AddLine(L.PIN_LEARNED, 0.8, 0.8, 0.8, true) end
    end
    if d then GameTooltip:AddLine(d.note or layerNames(d), 0.6, 0.6, 0.6, true) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine((g.kind == "npc" and L.SEARCH_CLICK_LOOT) or (g.kind == "object" and L.SEARCH_CLICK_CONTENTS)
        or L.PIN_PAGE, 0.6, 0.6, 0.6)
    if not (d and d.kind == "water") then GameTooltip:AddLine(L.PIN_GO, 0.6, 0.6, 0.6) end
    GameTooltip:AddLine(self.traced and L.PIN_REMOVE or L.PIN_MENU, 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local refreshMap

-- Right-click on a point: hide its layer, its settings, its lists.
local function pinMenu(self, d)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    local function layers(root)
        root:CreateDivider()
        for _, key in ipairs(d.layers) do
            local name = Y.Name(key) or "?"
            root:CreateButton(L.PIN_HIDE:format(name), function() Y.SetOn(key, false) end)
            root:CreateButton(L.PIN_SETTINGS:format(name), function() ns.OpenMapPane(key) end)
            local route = Y.Route(key)
            if route then
                local on = ns.Routes.Guided() == route.key
                root:CreateButton(on and L.ROUTE_GUIDE_OFF or L.ROUTE_GUIDE_ON, function() ns.Routes.SetGuide(not on and route.key or nil) end)
                if self.spot and self.spot.at then
                    root:CreateButton(L.ROUTE_POINT_REMOVE, function() ns.Routes.RemovePoint(route.key, self.spot.at) end)
                end
            end
        end
        local o = d.kind == "object" and self.spot and ns.Guide.Opened(self.spot)
        if o then root:CreateButton(L.PIN_BACK, function() ns.Guide.Forget(o) end) end
    end
    local s = self.giver
    if ns.Wish.SubjectMenu(self, s, "RightButton", layers) then return end
    GameTooltip:Hide()
    MenuUtil.CreateContextMenu(self, function(_, root)
        root:CreateTitle(ns.SubjectName(s) or "?")
        layers(root)
    end)
end

local function pinClick(self, button)
    local g, d = self.giver, self.thing
    if not g then return end
    if button == "RightButton" then
        if d then
            pinMenu(self, d)
        else
            trace = nil
            GameTooltip:Hide()
            refreshMap()
        end
    elseif IsControlKeyDown() then
        if ns.Guide.Has(g.kind, g.id) then ns.Guide.Go(g.kind, g.id, ns.SubjectName(g)) end
    else
        ns.OpenWindow({ kind = g.kind, id = g.id })
    end
end

local function newPin(parent)
    local f = CreateFrame("Button", nil, parent)
    f.back = f:CreateTexture(nil, "ARTWORK") -- a game icon's edge, in its color
    f.back:SetAllPoints()
    f.icon = f:CreateTexture(nil, "OVERLAY")
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:SetScript("OnEnter", pinEnter)
    f:SetScript("OnLeave", function(self)
        GameTooltip:Hide()
        showWalk(self, nil)
    end)
    f:SetScript("OnClick", pinClick)
    f:Hide()
    return f
end

-- The game's icon of a thing: the item asked for, an herb's or a vein's own,
-- a chest's.
local function gameIcon(d)
    local line = d.lines[1] and d.lines[1].line
    local item = line and line.kind == "item" and line.id
    if not item and d.kind == "object" and ns.ObjectKind(d.id) ~= "chest" then
        item = Y.MainLoot(d.id)
    end
    local icon = item and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(item)
    return icon or (d.kind == "object" and ns.ObjectIcon(d.id)) or nil
end

-- A point's picture. size: on the screen; edge: a game icon's border there.
-- Grey when the player opened it and it cannot be back yet (Guide.lua). Red when
-- it is about to leave its route (ns.Routes.red).
local function dress(pin, d)
    local red = ns.Routes.red
    red = red and pin.spot and pin.spot.at and red.points[pin.spot.at] or false
    local shape = red and "round" or d.kind == "place" and "door" or d.look.shape
    local color = red and ns.Routes.RedColor() or d.color
    local mark, back
    if not red and d.kind == "object" and d.look.grey and pin.spot then mark, back = ns.Guide.Opened(pin.spot) end
    local opened = mark ~= nil and not back
    local key = shape .. ":" .. Y.Hex(color) .. ":" .. (((shape == "icon" or shape == "door") and d.kind .. d.id) or "")
        .. (opened and ":opened" or "")
    pin:SetAlpha(d.look.alpha * (opened and OPENED_ALPHA or 1))
    if pin.dressed == key then return end
    pin.dressed = key
    local t = pin.icon
    local r, g, b = Y.RGB(color)
    if opened then r, g, b = 0.55, 0.55, 0.55 end
    t:SetDesaturated(opened)
    pin.back:Hide()
    t:ClearAllPoints()
    t:SetAllPoints()
    t:SetVertexColor(1, 1, 1)
    if shape == "door" and ns.SetAtlas(t, ns.MapArt.PlaceMarker({ kind = "place", id = d.id })) then return end
    if shape == "icon" then
        local icon = gameIcon(d)
        if icon then
            t:SetTexture(icon)
            t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", pin, "TOPLEFT", pin.edge or 1, -(pin.edge or 1))
            t:SetPoint("BOTTOMRIGHT", pin, "BOTTOMRIGHT", -(pin.edge or 1), pin.edge or 1)
            pin.back:SetColorTexture(r, g, b, 1)
            pin.back:Show()
            return
        end
        if ns.SetAtlas(t, TRACE_ATLAS[d.kind] or TRACE_ATLAS.npc) then return end
    end
    if shape == "star" then
        t:SetTexture(STAR)
        -- the star is gold: another color tints it
        if color ~= 6 or opened then t:SetVertexColor(r, g, b) end
    else
        t:SetTexture(MEDIA .. (SHAPE[shape] or SHAPE.round))
        t:SetVertexColor(r, g, b)
    end
    t:SetTexCoord(0, 1, 0, 1)
end

local function sizeOf(d)
    local size = d.look.size
    if d.kind == "place" then return math.max(DOOR_MIN, size * DOOR_SCALE) end
    return d.look.shape == "icon" and size * 1.4 or size
end

-- ---------------------------------------------------------------------------
-- World map: pins on the map's canvas, placed again when the map changes.
-- ---------------------------------------------------------------------------

local mapPins, tracePins = {}, {}

local function hidePins(pins, from)
    for i = from, #pins do pins[i]:Hide() end
end

-- OpenMap's own map, on the canvas instead of the game's: its functions.
local function openMapAPI()
    local api = OpenMapAPI
    return api and api.IsStitched and api.CanvasFromWorldPos and api.WorldFromMap and api.MapFromWorld
        and api.IsStitched() and api or nil
end

-- Where points fall on the canvas: a function (0-1 the map under it; on
-- OpenMap's, past that too). Its world is a plain square, the map under it a
-- rectangle of it: a point's place in that square is asked once (p.u, p.v).
local function projector(uiMap, api)
    if not api then return ns.Guide.Projector(uiMap) end
    local x0, y0 = api.MapFromWorld(uiMap, 0, 0)
    local x1, y1 = api.MapFromWorld(uiMap, 1, 1)
    if not (x0 and y0 and x1 and y1) then return ns.Guide.Projector(uiMap) end
    return function(p)
        if p.u == nil then
            p.u = false
            local map, x, y = ns.Guide.World(p)
            local cx, cy
            if map then cx, cy = api.CanvasFromWorldPos(map, x, y) end
            if cx then
                local u, v = api.WorldFromMap(uiMap, cx, cy)
                if u then p.u, p.v = u, v end
            end
        end
        if p.u then return x0 + (x1 - x0) * p.u, y0 + (y1 - y0) * p.v end
    end
end

-- The part of the canvas in the window: left, right, top, bottom (0-1 the
-- map); nil when the game does not say.
local function viewOf(canvas, box)
    if not (box and box.GetLeft and canvas.GetLeft) then return nil end
    local cl, ct, cs = canvas:GetLeft(), canvas:GetTop(), canvas:GetEffectiveScale()
    local l, r, t, b, s = box:GetLeft(), box:GetRight(), box:GetTop(), box:GetBottom(), box:GetEffectiveScale()
    if not (cl and ct and cs and l and r and t and b and s) then return nil end
    local w, h = canvas:GetWidth() * cs, canvas:GetHeight() * cs
    if w <= 0 or h <= 0 then return nil end
    return (l * s - cl * cs) / w, (r * s - cl * cs) / w, (ct * cs - t * s) / h, (ct * cs - b * s) / h
end

local function scaleOf(canvas)
    local k = canvas.GetScale and canvas:GetScale()
    return k and k > 0 and k or 1
end

-- Too many points for the screen: one a square of the map, squares as small
-- as they can be. PX, PY, PD, PP: their places, things and points.
-- PO: what else may be at that place, { things }.
local PX, PY, PD, PP, PO = {}, {}, {}, {}, {}
local function thin(n, w, h)
    local cell = 4
    while n > MAX_PINS and cell < 200 do
        local seen, m = {}, 0
        local cx, cy = cell / w, cell / h
        for i = 1, n do
            local k = math.floor(PX[i] / cx) * 100000 + math.floor(PY[i] / cy)
            if not seen[k] then
                seen[k] = true
                m = m + 1
                PX[m], PY[m], PD[m], PP[m], PO[m] = PX[i], PY[i], PD[i], PP[i], PO[i]
            end
        end
        n = m
        cell = cell * 1.5
    end
    return math.min(n, MAX_PINS)
end

-- What the pins now on the canvas were placed for: the poll below compares.
local placed = {}

-- ---- the routes' ways: lines on a frame of their own, under the points

-- (the patrols' ways: mapWalk, and mapHot for the one under the mouse)
local mapWay, miniWay = { lines = {}, n = 0 }, { lines = {}, n = 0 }
local mapWalk, mapHot = { lines = {}, n = 0 }, { lines = {}, n = 0 }
local ON_MAP = { mapWay, mapWalk, mapHot }

-- The next line of a frame, from a place to another (from its top left
-- corner, or its middle), with a dark edge or without. over: 1, over the other
-- ways; 2, over everything (the game keeps no order within a layer).
local EDGE_AT = { [0] = { "BACKGROUND", 0 }, { "ARTWORK", 1 }, { "OVERLAY", 1 } }
local WAY_AT = { [0] = { "ARTWORK", 0 }, { "ARTWORK", 2 }, { "OVERLAY", 2 } }
local function stroke(way, point, x1, y1, x2, y2, width, edge, r, g, b, alpha, over)
    for pass = edge > 0 and 1 or 2, 2 do
        way.n = way.n + 1
        local l = way.lines[way.n]
        if not l then
            l = way.frame:CreateLine(nil, "ARTWORK")
            way.lines[way.n] = l
        end
        if pass == 1 then
            l:SetDrawLayer(EDGE_AT[over or 0][1], EDGE_AT[over or 0][2])
            l:SetColorTexture(0, 0, 0, alpha * 0.55)
        else
            l:SetDrawLayer(WAY_AT[over or 0][1], WAY_AT[over or 0][2])
            l:SetColorTexture(r, g, b, alpha)
        end
        l.px = pass == 1 and width + edge or width
        l:SetThickness(l.px / (way.k or 1))
        l:SetStartPoint(point, way.frame, x1, y1)
        l:SetEndPoint(point, way.frame, x2, y2)
        l:Show()
    end
end
local function hideWay(way)
    for i = way.n + 1, #way.lines do way.lines[i]:Hide() end
end

-- What another file draws on the same canvas (CampsMap.lua): fn(placed, canvas,
-- base) places its things each time the points are placed, or the zoom
-- changes. placed: at (a point's place, 0-1), w and h (the canvas), k (the
-- zoom), l, r, t, b (what is in sight); base: the points' level.
local guests = {}
function ns.OnMapDrawn(fn) guests[#guests + 1] = ns.Safe(fn, "Pins.lua") end
local function drawGuests()
    for _, fn in ipairs(guests) do fn(placed, placed.canvas, placed.base) end
end
ns.MapStroke, ns.MapStrokesEnd = stroke, hideWay

local function drawWays()
    local at, w, h = placed.at, placed.w, placed.h
    local way = mapWay
    placed.ways = ns.Routes.revision
    way.n, way.k = 0, placed.k
    for _, v in ipairs(at and ns.Routes.Ways() or {}) do
        local r, g, b = Y.RGB(v.color)
        for _, leg in ipairs(v.legs) do
            local x1, y1 = at(leg[1])
            for i = 2, #leg do
                local x2, y2 = at(leg[i])
                if x1 and x2 and math.max(x1, x2) >= placed.l and math.min(x1, x2) <= placed.r
                    and math.max(y1, y2) >= placed.t and math.min(y1, y2) <= placed.b and way.n < MAX_WAY * 2 then
                    stroke(way, "TOPLEFT", x1 * w, -y1 * h, x2 * w, -y2 * h, v.width, WAY_EDGE, r, g, b, v.alpha, v.over)
                end
                x1, y1 = x2, y2
            end
        end
    end
    hideWay(way)
end

-- The patrols' ways, each once, in the color of the first to walk it.
local function drawWalk(way, w, width, edge, r, g, b, alpha, max)
    local at, cw, ch = placed.at, placed.w, placed.h
    for _, leg in ipairs(ns.Guide.Legs(w)) do
        local x1, y1 = at(leg[1])
        for i = 2, #leg do
            local x2, y2 = at(leg[i])
            if x1 and x2 and way.n < max and math.max(x1, x2) >= placed.l and math.min(x1, x2) <= placed.r
                and math.max(y1, y2) >= placed.t and math.min(y1, y2) <= placed.b then
                stroke(way, "TOPLEFT", x1 * cw, -y1 * ch, x2 * cw, -y2 * ch, width, edge, r, g, b, alpha)
            end
            x1, y1 = x2, y2
        end
    end
end
local CORNER, OTHER = {}, {}
local function drawWalks()
    local at, way = placed.at, mapWalk
    way.n, way.k = 0, placed.k
    local seen, list, pieces = {}, {}, 0
    local function add(id, look, color)
        for _, w in ipairs(ns.Guide.Walks(id)) do
            if not seen[w.key] then
                seen[w.key] = true
                -- the square it stays in: on the map there, and big enough to tell?
                CORNER.map, CORNER.x, CORNER.y, CORNER.u = w.map, w.x + w.reach, w.y + w.reach, nil
                OTHER.map, OTHER.x, OTHER.y, OTHER.u = w.map, w.x - w.reach, w.y - w.reach, nil
                local x1, y1 = at(CORNER)
                local x2, y2 = at(OTHER)
                if x1 and x2 and math.max(x1, x2) >= placed.l and math.min(x1, x2) <= placed.r
                    and math.max(y1, y2) >= placed.t and math.min(y1, y2) <= placed.b
                    and math.abs(x2 - x1) * placed.w * placed.k / 2 >= WALK_SMALL then
                    list[#list + 1] = { w, look, color }
                    for _, leg in ipairs(ns.Guide.Legs(w)) do pieces = pieces + #leg - 1 end
                end
            end
        end
    end
    if trace and trace.kind == "npc" then add(trace.id, nil, 6) end
    for _, d in ipairs(things()) do
        if d.kind == "npc" and not d.points and d.look.walk then add(d.id, d.look, d.color) end
    end
    local edge = pieces <= MAX_EDGED and WALK_EDGE or 0
    for _, v in ipairs(list) do
        local r, g, b = Y.RGB(v[3])
        drawWalk(way, v[1], WALK, edge, r, g, b, WALK_ALPHA * (v[2] and v[2].alpha or 1), MAX_WALK)
    end
    hideWay(way)
end

showWalk = function(pin, w)
    mapHot.n, mapHot.k = 0, placed.k
    if w and mapHot.frame and placed.at and pin.onMap then
        local d = pin.thing
        local r, g, b = Y.RGB(d and d.color or 6)
        drawWalk(mapHot, w, WALK_HOT, WAY_EDGE, r, g, b, 1, MAX_WALK)
    end
    hideWay(mapHot)
end

local function sizePin(pin, k)
    pin:SetSize(pin.px / k, pin.px / k)
end

refreshMap = function()
    local wm = WorldMapFrame
    if not wm or not wm:IsShown() then return end
    local box = wm.ScrollContainer
    local canvas = box and box.Child
    local uiMap = wm.GetMapID and wm:GetMapID()
    if not canvas or not uiMap then
        hidePins(mapPins, 1)
        hidePins(tracePins, 1)
        for _, way in ipairs(ON_MAP) do
            way.n = 0
            hideWay(way)
        end
        return
    end
    local api = openMapAPI()
    local at, k = projector(uiMap, api), scaleOf(canvas)
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    local base = canvas:GetFrameLevel() + 2000
    if api and api.ArtTopLevel then base = math.max(base, (api.ArtTopLevel() or 0) + 5) end
    base = math.min(base, 9360) -- under the small windows (MapWindow.lua)

    -- what is in the window, and half a window more around it
    local l, r, t, b = viewOf(canvas, box)
    if l then
        local mx, my = (r - l) / 2, (b - t) / 2
        l, r, t, b = l - mx, r + mx, t - my, b + my
    elseif api then
        l, r, t, b = -1, 2, -1, 2
    else
        l, r, t, b = 0, 1, 0, 1
    end
    if not api then l, r, t, b = math.max(l, 0), math.min(r, 1), math.max(t, 0), math.min(b, 1) end
    placed.map, placed.api, placed.k = uiMap, api ~= nil, k
    placed.l, placed.r, placed.t, placed.b = l, r, t, b
    placed.at, placed.w, placed.h, placed.red = at, w, h, ns.Routes.red
    placed.canvas, placed.base = canvas, base
    for _, way in ipairs(ON_MAP) do
        if not way.frame then
            way.frame = CreateFrame("Frame", nil, canvas)
            way.frame:SetAllPoints(canvas)
        end
        way.frame:SetFrameLevel(way == mapWalk and base - 2 or base - 1)
    end
    drawWays()
    drawWalks()
    showWalk()

    local n, there = 0, {}
    local fine = api and 8000 or nil
    wipe(PO)
    for _, d in ipairs(things()) do
        -- the one whose spawns are asked for has its own marks
        if not (trace and trace.kind == d.subject.kind and trace.id == d.subject.id) then
            for _, p in ipairs(d.points or ns.Guide.Points(d.kind, d.id) or {}) do
                local x, y = at(p)
                if x and x >= l and x <= r and y >= t and y <= b then
                    local place = Y.PlaceKey(x, y, fine)
                    local i = there[place]
                    if not i then
                        n = n + 1
                        there[place] = n
                        PX[n], PY[n], PD[n], PP[n] = x, y, d, p
                    elseif PD[i] ~= d then
                        local more = PO[i] or {}
                        if more[#more] ~= d then more[#more + 1] = d end
                        PO[i] = more
                    end
                end
            end
        end
    end
    placed.all = n
    n = thin(n, w * k, h * k)
    for i = 1, n do
        local pin, d = mapPins[i], PD[i]
        if not pin then
            pin = newPin(canvas)
            pin.onMap = true
            mapPins[i] = pin
        end
        pin.giver, pin.thing, pin.spot, pin.others = d.subject, d, PP[i], PO[i]
        pin.px = sizeOf(d)
        pin.edge = 1 / k
        if d.look.shape == "icon" then pin.dressed = nil end -- its edge follows the zoom
        dress(pin, d)
        sizePin(pin, k)
        pin:SetFrameLevel(base + ((d.kind == "place" and 2) or ((d.points or Y.List(d.key)) and 1) or 0))
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", canvas, "TOPLEFT", PX[i] * w, -PY[i] * h)
        pin:Show()
    end
    hidePins(mapPins, n + 1)

    n = 0
    for _, p in ipairs(trace and ns.Guide.Points(trace.kind, trace.id) or {}) do
        local x, y = at(p)
        if n < MAX_TRACE and x and ((x >= 0 and x <= 1 and y >= 0 and y <= 1) or api) then
            n = n + 1
            local pin = tracePins[n]
            if not pin then
                pin = newPin(canvas)
                pin.traced, pin.px, pin.onMap = true, TRACE_SIZE, true
                pin.icon:SetAllPoints()
                pin.back:Hide()
                tracePins[n] = pin
            end
            pin.giver, pin.spot = trace, p
            if not ns.SetAtlas(pin.icon, TRACE_ATLAS[trace.kind]) then
                pin.icon:SetTexture(STAR)
                pin.icon:SetTexCoord(0, 1, 0, 1)
            end
            sizePin(pin, k)
            pin:SetFrameLevel(base + 4)
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", canvas, "TOPLEFT", x * w, -y * h)
            pin:Show()
        end
    end
    hidePins(tracePins, n + 1)
    drawGuests()
end

-- The map zooms or moves: the points keep their size on the screen; past
-- what was drawn, or with too many to draw them all, they are placed again.
local function follow()
    local wm = WorldMapFrame
    local box = wm and wm.ScrollContainer
    local canvas = box and box.Child
    if not (canvas and wm:IsShown() and placed.map) then return end
    if wm:GetMapID() ~= placed.map or (openMapAPI() ~= nil) ~= placed.api or placed.red ~= ns.Routes.red then
        refreshMap()
        return
    end
    local k = scaleOf(canvas)
    local l, r, t, b = viewOf(canvas, box)
    if not placed.api and l then l, r, t, b = math.max(l, 0), math.min(r, 1), math.max(t, 0), math.min(b, 1) end
    if l and (l < placed.l - 1e-4 or r > placed.r + 1e-4 or t < placed.t - 1e-4 or b > placed.b + 1e-4) then
        refreshMap()
    elseif math.abs(k - placed.k) > 1e-4 then
        if placed.all > MAX_PINS then
            refreshMap()
            return
        end
        placed.k = k
        for _, pins in ipairs({ mapPins, tracePins }) do
            for _, pin in ipairs(pins) do
                if pin:IsShown() then sizePin(pin, k) end
            end
        end
        for _, way in ipairs(ON_MAP) do
            way.k = k
            for i = 1, way.n do way.lines[i]:SetThickness(way.lines[i].px / k) end
        end
        drawGuests()
    end
    if placed.ways ~= ns.Routes.revision then drawWays() end -- it grew: the player walks
end

-- The world map on a zone, whatever this client calls it by.
local function openMap(uiMap)
    local wm = WorldMapFrame
    if wm and wm:IsShown() then
        if uiMap and wm.SetMapID then pcall(wm.SetMapID, wm, uiMap) end
        return true
    end
    if C_Map and C_Map.OpenWorldMap then
        pcall(C_Map.OpenWorldMap, uiMap)
    elseif OpenWorldMap then
        pcall(OpenWorldMap, uiMap)
    end
    return wm ~= nil and wm:IsShown() and true or false
end

-- The world map, on a zone or on the player's (the Map tab's button); false
-- when the game keeps it from addons (in combat).
function ns.OpenWorldMapOn(uiMap)
    if InCombatLockdown() and not (WorldMapFrame and WorldMapFrame:IsShown()) then
        ns.Print(L.COMBAT_BLOCKED)
        return false
    end
    return openMap(uiMap)
end

-- The same, its view on a point of it (0-1): the waypoint "Go there" has just
-- put. False when the map could not be opened.
function ns.OpenWorldMapAt(uiMap, x, y)
    if InCombatLockdown() and not (WorldMapFrame and WorldMapFrame:IsShown()) then return false end
    if not openMap(uiMap) then return false end
    C_Timer.After(0, function() -- once laid out: OpenMap opens it on the player
        local wm = WorldMapFrame
        if not wm:IsShown() then return end
        local api = openMapAPI()
        if api and api.ShowWorld and api.GetView then
            local u, v = api.WorldFromMap(uiMap, x, y)
            local l, t = api.WorldFromMap(uiMap, 0, 0)
            local r, b = api.WorldFromMap(uiMap, 1, 1)
            if not (u and l and r) then return end
            local _, _, zoom = api.GetView()
            -- never farther than its whole zone
            api.ShowWorld(u, v, math.max(zoom or 1, 1 / math.max(r - l, b - t)))
            return
        end
        -- the game's: a zone is seen whole, unless zoomed in
        local sc = wm.ScrollContainer
        local x0, x1, y0, y1 = sc.scrollXExtentsMin, sc.scrollXExtentsMax, sc.scrollYExtentsMin, sc.scrollYExtentsMax
        if sc.SetPanTarget and x0 and x1 and y0 and y1 and x1 > x0 and wm:GetMapID() == uiMap then
            sc:SetPanTarget(math.min(math.max(x, x0), x1), math.min(math.max(y, y0), y1))
        end
    end)
    return true
end

-- Every known spawn of a creature or a chest, on the world map: it opens on
-- the zone of the nearest one. They stay until the map is closed, a
-- right-click on one of them, or until another one is asked for.
function ns.ShowOnMap(kind, id)
    if not ns.Guide.Has(kind, id) then
        ns.Print(L.GO_NONE)
        return
    end
    if InCombatLockdown() and not (WorldMapFrame and WorldMapFrame:IsShown()) then
        ns.Print(L.COMBAT_BLOCKED) -- the game keeps its panels from addons in combat
        return
    end
    trace = { kind = kind, id = id }
    if not openMap((ns.Guide.ZoneSpot(kind, id))) then
        ns.Print(L.ON_MAP_OPEN) -- kept: there when the player opens it
    end
    refreshMap()
end
function ns.TracedOnMap() return trace end

-- What a button asked to see goes when the map is closed (CampsMap.lua's
-- places too); the layers ticked stay.
local closers = {}
function ns.OnMapClosed(fn) closers[#closers + 1] = fn end
local function closed()
    -- a moment later: the map can be hidden and shown again at once
    if WorldMapFrame:IsShown() then return end
    trace = nil
    for _, fn in ipairs(closers) do fn() end
end

-- ---------------------------------------------------------------------------
-- Minimap: pins placed around the player, from the world positions.
-- ---------------------------------------------------------------------------

-- The minimap's width in yards at each zoom level (HereBeDragons-Pins).
local MINIMAP_YARDS = {
    indoor = { 300, 240, 180, 120, 80, 50 },
    outdoor = { 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3 },
}
local CELL = 250 -- yards: the points by squares, the nine around the player looked at
local MAX_MINI = 200

local cells, anyMini, anyWay = {}, false, false -- [map][square] = { x, y, thing, point, ... }
local miniWalks = {} -- { way, thing }: the patrols' ways
local miniPins = {}

local function squareOf(x, y) return math.floor(x / CELL) * 10000 + math.floor(y / CELL) end

local function collect()
    wipe(cells)
    wipe(miniWalks)
    local seen = {}
    anyMini, anyWay = false, false
    for _, v in ipairs(ns.db and ns.Routes.Ways() or {}) do anyWay = anyWay or v.mini end
    for _, d in ipairs(things()) do
        for _, w in ipairs(d.look.mini and d.look.walk and d.kind == "npc" and not d.points and ns.Guide.Walks(d.id) or {}) do
            if not seen[w.key] then
                seen[w.key], anyWay = true, true
                miniWalks[#miniWalks + 1] = { w, d }
            end
        end
        if d.look.mini then
            for _, p in ipairs(d.points or ns.Guide.Points(d.kind, d.id) or {}) do
                local map, x, y = ns.Guide.World(p)
                if map then
                    local byMap = cells[map]
                    if not byMap then
                        byMap = {}
                        cells[map] = byMap
                    end
                    local k = squareOf(x, y)
                    local c = byMap[k]
                    if not c then
                        c = {}
                        byMap[k] = c
                    end
                    local n = #c
                    c[n + 1], c[n + 2], c[n + 3], c[n + 4] = x, y, d, p
                    anyMini = true
                end
            end
        end
    end
end

-- The routes' ways around the player: each piece cut to the minimap's circle.
local function placeWays(mm, px, py, map, scale, cosF, sinF)
    local way, max = miniWay, mm:GetWidth() / 2 - 6
    way.n = 0
    local reach = max / scale
    if not way.frame then
        way.frame = CreateFrame("Frame", nil, mm)
        way.frame:SetAllPoints(mm)
        way.frame:SetFrameStrata("MEDIUM")
    end
    way.frame:SetFrameLevel(mm:GetFrameLevel() + 5)
    local function screen(p)
        local dx, dy = (py - p.y) * scale, (p.x - px) * scale
        return dx * cosF + dy * sinF, -dx * sinF + dy * cosF
    end
    local function draw(legs, width, color, alpha, over)
        local r, g, b = Y.RGB(color)
        for _, leg in ipairs(legs) do
            for i = 2, leg[1].map == map and #leg or 0 do
                local a, c = leg[i - 1], leg[i]
                if math.min(a.x, c.x) < px + reach and math.max(a.x, c.x) > px - reach
                    and math.min(a.y, c.y) < py + reach and math.max(a.y, c.y) > py - reach then
                    local x1, y1 = screen(a)
                    local x2, y2 = screen(c)
                    local dx, dy = x2 - x1, y2 - y1
                    local A, B, C = dx * dx + dy * dy, x1 * dx + y1 * dy, x1 * x1 + y1 * y1 - max * max
                    local D = B * B - A * C
                    if A > 0 and D > 0 then
                        local s = math.sqrt(D)
                        local t1, t2 = math.max(0, (-B - s) / A), math.min(1, (-B + s) / A)
                        if t1 < t2 then
                            stroke(way, "CENTER", x1 + dx * t1, y1 + dy * t1, x1 + dx * t2, y1 + dy * t2,
                                width, 0, r, g, b, alpha, over)
                        end
                    end
                end
            end
        end
    end
    for _, m in ipairs(miniWalks) do
        local w = m[1]
        if w.map == map and math.abs(w.x - px) < w.reach + reach and math.abs(w.y - py) < w.reach + reach then
            draw(ns.Guide.Legs(w), WALK_MINI, m[2].color, WALK_ALPHA * m[2].look.alpha)
        end
    end
    for _, v in ipairs(ns.Routes.Ways()) do
        if v.mini then draw(v.legs, math.max(1.2, v.width * MINI_WAY), v.color, v.alpha, v.over) end
    end
    hideWay(way)
end

local function placeMinimap()
    local mm = Minimap
    local n = 0
    local px, py, map = ns.Guide.Here()
    local byMap = px and (cells[map] or anyWay and {})
    if miniWay.n > 0 and not (anyWay and byMap) then
        miniWay.n = 0
        hideWay(miniWay)
    end
    if mm and byMap then
        local zoom = mm:GetZoom() + 1
        local yards = (IsIndoors() and MINIMAP_YARDS.indoor or MINIMAP_YARDS.outdoor)[zoom] or 466
        local radius = mm:GetWidth() / 2
        local scale = mm:GetWidth() / yards -- pixels per yard
        local reach = (yards / 2) ^ 2
        local rotate = GetCVar("rotateMinimap") == "1"
        local facing = rotate and GetPlayerFacing and GetPlayerFacing() or nil
        if facing and issecret(facing) then facing = nil end
        local cosF, sinF = facing and math.cos(facing) or 1, facing and math.sin(facing) or 0
        if anyWay then placeWays(mm, px, py, map, scale, cosF, sinF) end
        for sx = -1, 1 do
            for sy = -1, 1 do
                local c = byMap[squareOf(px + sx * CELL, py + sy * CELL)]
                for i = 1, c and #c or 0, 4 do
                    local dn, dw = c[i] - px, c[i + 1] - py -- north, west (yards)
                    if n < MAX_MINI and dn * dn + dw * dw < reach then
                        local dx, dy = -dw * scale, dn * scale -- screen: right = east, up = north
                        if facing then dx, dy = dx * cosF + dy * sinF, -dx * sinF + dy * cosF end
                        if dx * dx + dy * dy < (radius - 6) ^ 2 then
                            n = n + 1
                            local pin, d = miniPins[n], c[i + 2]
                            if not pin then
                                pin = newPin(mm)
                                pin:SetFrameStrata("MEDIUM")
                                miniPins[n] = pin
                            end
                            pin.giver, pin.thing, pin.spot = d.subject, d, c[i + 3]
                            dress(pin, d)
                            local size = sizeOf(d) * MINI_SCALE
                            pin:SetSize(size, size)
                            pin:SetFrameLevel(mm:GetFrameLevel() + 6)
                            pin:ClearAllPoints()
                            pin:SetPoint("CENTER", mm, "CENTER", dx, dy)
                            pin:Show()
                        end
                    end
                end
            end
        end
    end
    for i = n + 1, #miniPins do miniPins[i]:Hide() end
end

local ticker = ns.Guard(CreateFrame("Frame"), "Pins.lua")
local elapsed = 0
ticker:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < 0.1 then return end
    elapsed = 0
    placeMinimap()
end)
ticker:Hide()

local function refresh()
    collect()
    refreshMap()
    ticker:SetShown(anyMini or anyWay)
    placeMinimap()
end
Y.OnChange(refresh)
ns.Guide.OnOpened(function()
    refreshMap()
    placeMinimap()
end)
ns.RedrawMap = function() refreshMap() end -- the world map's alone
ns.RefreshPins = function() -- all of it again
    drawnRev = nil
    refresh()
end

local events = ns.Guard(CreateFrame("Frame"), "Pins.lua")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
    if ns.db then ns.Guide.WatchOpened() end
    local wm = WorldMapFrame
    if not wm then return end
    local safeRefresh, safeFollow = ns.Safe(refreshMap, "Pins.lua"), ns.Safe(follow, "Pins.lua")
    wm:HookScript("OnShow", safeRefresh)
    wm:HookScript("OnHide", function() C_Timer.After(0, ns.Safe(closed, "Pins.lua")) end)
    if wm.OnMapChanged then hooksecurefunc(wm, "OnMapChanged", safeRefresh) end
    if wm.OnCanvasScaleChanged then hooksecurefunc(wm, "OnCanvasScaleChanged", safeFollow) end
    -- moved, or drawn by OpenMap: looked at a few times a second, while open
    local eye, since = ns.Guard(CreateFrame("Frame", nil, wm), "Pins.lua"), 0
    eye:SetScript("OnUpdate", function(_, dt)
        since = since + dt
        if since < 0.05 then return end
        since = 0
        follow()
    end)
end)
