local ADDON, ns = ...

-- A zone's world map painting in a band, framed on a point (the Places
-- tab's cards): the base tiles and every exploration overlay of the zone's
-- map (Data/Maps.lua, tools/build_maps.py), laid out the way the world map
-- lays them out (Blizzard_SharedMapDataProviders/MapExplorationDataProvider),
-- so the zone shows whole, without fog of war. Only the tiles in view are
-- drawn. The idea comes from Polestar's zone art (GPL-3.0); the code is ours.
--
--   MapArt.Create(parent, width, height) -> art   (the caller anchors art.frame)
--   MapArt.Paint(art, uiMap, x, y, zoom, focusX, focusY) -> true | false
--     x, y: the point to frame (0-1 on the map); zoom: how far past "the
--     map's width fills the band" (1); focusX, focusY: where in the band
--     the point lands (0-1, default: the middle, a little above). False: no
--     painting for that map.
--   MapArt.Clear(art)
--   MapArt.Width(uiMap) -> the map's width in its own pixels, or nil
--   MapArt.PlaceSpot(s) -> uiMap, x, y, how   (a place's painting, below)

local A = {}
ns.MapArt = A

local DESAT = 0.3   -- some colour out, so every zone sits in the window's dark palette
local SHADE = 0.85  -- and a little darker: the parchment is bright
local WORLD = 947    -- Azeroth's map
local FOCUS_Y = 0.42 -- where the framed point lands, from the band's top

local parsed = {}
local function parse(uiMap)
    local p = parsed[uiMap]
    if p ~= nil then return p or nil end
    local s = ns.data.mapArt and uiMap and ns.data.mapArt[uiMap]
    local head, base, overlays = (s or ""):match("^([^|]*)|([^|]*)|(.*)$")
    if not head then
        parsed[uiMap] = false
        return nil
    end
    local w, h, t = head:match("(%d+),(%d+),(%d+)")
    p = { w = tonumber(w), h = tonumber(h), t = tonumber(t), base = {}, overlays = {} }
    for f in base:gmatch("%d+") do p.base[#p.base + 1] = tonumber(f) end
    for o in overlays:gmatch("[^;]+") do
        local v = {}
        for n in o:gmatch("%d+") do v[#v + 1] = tonumber(n) end
        p.overlays[#p.overlays + 1] = v -- { width, height, x, y, tiles row-major }
    end
    parsed[uiMap] = p
    return p
end

function A.Has(uiMap)
    return parse(uiMap) ~= nil
end

function A.Width(uiMap)
    local p = parse(uiMap)
    return p and p.w or nil
end

-- A dungeon's or a raid's entrance on its zone's map: uiMap, x, y; or nil.
function A.Entrance(map)
    local e = ns.data.instanceEntrance and ns.data.instanceEntrance[map]
    local m, x, y = (e or ""):match("^(%d+),([%d.]+),([%d.]+)$")
    if m then return tonumber(m), tonumber(x), tonumber(y) end
    local p = ns.Sources.Places()[map] -- another database's (Forever's own)
    if p and p.ui then return p.ui, p.x, p.y end
end

-- What a place's painting frames (Data/Maps.lua): how is "zone" (a zone
-- whole, on its middle), "spot" (a zone without a map of its own, on the
-- map holding it) or "entrance" (a dungeon or raid, on its entrance in
-- its zone). nil without one.
function A.PlaceSpot(s)
    local d = ns.data
    if s.kind == "area" then
        local m = d.zoneUiMap and d.zoneUiMap[s.id]
        if m then return m, 0.5, 0.5, "zone" end
        local mm, x, y = ((d.zonePaint and d.zonePaint[s.id]) or ""):match("^(%d+),([%d.]+),([%d.]+)$")
        if mm then return tonumber(mm), tonumber(x), tonumber(y), "spot" end
    elseif s.kind == "place" then
        local m, x, y
        if ns.WingMap(s.id) ~= s.id then m, x, y = ns.Guide.ZoneSpot("place", s.id) end -- its own door
        if not m then m, x, y = A.Entrance(ns.WingMap(s.id)) end
        if m then return m, x, y, "entrance" end
    end
end

-- The marker of a dungeon's or a raid's entrance (the world map's).
function A.PlaceMarker(s)
    return (ns.MapTypeText(s.id) == ns.L.PLACE_RAID) and "Raid" or "Dungeon"
end

-- What a page's painting frames (the Loot tab's header, the Followed tab's
-- cards): a creature's or a chest's spawn nearest to the player (else its
-- dungeon's entrance), a place itself ("zone": a fishing zone too).
-- uiMap, x, y, how, marker; nil without one. how: "zone" (a zone whole)
-- or "point"; marker: "spot" (a map pin), an entrance's atlas, or nil.
function A.Spot(kind, id)
    if kind == "place" or kind == "area" or kind == "zone" then
        local s = { kind = kind == "zone" and "area" or kind, id = id }
        local m, x, y, how = A.PlaceSpot(s)
        if not (m and A.Has(m)) then return nil end
        return m, x, y, how == "zone" and "zone" or "point", how == "entrance" and A.PlaceMarker(s) or nil
    end
    if kind ~= "npc" and kind ~= "object" then return nil end
    local m, x, y = ns.Guide.ZoneSpot(kind, id)
    if m and A.Has(m) then return m, x, y, "point", "spot" end
    local map = ns.PlaceOf(kind, id)
    if map then return A.Spot("place", map) end
end

function A.Create(parent, width, height)
    local art = { textures = {}, used = 0 }
    -- a scroll frame clips what lies past the band
    local clip = CreateFrame("ScrollFrame", nil, parent)
    clip:SetSize(width, height)
    clip:EnableMouse(false)
    local canvas = CreateFrame("Frame", nil, clip)
    canvas:SetSize(width, height)
    clip:SetScrollChild(canvas)
    art.frame, art.canvas, art.width, art.height = clip, canvas, width, height
    return art
end

function A.Resize(art, width, height)
    art.width, art.height = width, height
    art.frame:SetSize(width, height)
    art.canvas:SetSize(width, height)
end

local function texture(art)
    art.used = art.used + 1
    local t = art.textures[art.used]
    if not t then
        t = art.canvas:CreateTexture(nil, "ARTWORK")
        if t.SetDesaturation then pcall(t.SetDesaturation, t, DESAT) end
        t:SetVertexColor(SHADE, SHADE, SHADE)
        art.textures[art.used] = t
    end
    return t
end

function A.Clear(art)
    for i = 1, #art.textures do art.textures[i]:Hide() end
    art.used = 0
end

-- The file's size for a tile's pixels: the world map's power of two from 16.
local function fileSize(pixels)
    local size = 16
    while size < pixels do size = size * 2 end
    return size
end

-- Somewhere in the world, nobody says where: its map, both continents in view.
function A.PaintWorld(art)
    return A.Paint(art, WORLD, 0.5, 0.45)
end

function A.Paint(art, uiMap, fx, fy, zoom, focusX, focusY)
    A.Clear(art)
    local p = parse(uiMap)
    if not p then return false end
    local bw, bh = art.width, art.height
    local s = (bw / p.w) * (zoom or 1)
    local mw, mh = p.w * s, p.h * s
    -- the point lands in the band's upper middle (or where asked), the map
    -- always covering it
    local ox = bw * (focusX or 0.5) - (fx or 0.5) * mw
    local oy = bh * (focusY or FOCUS_Y) - (fy or 0.5) * mh
    ox = math.min(0, math.max(bw - mw, ox))
    oy = math.min(0, math.max(bh - mh, oy))
    if mh < bh then oy = (bh - mh) / 2 end
    -- what of the map is in view, in its own pixels
    local vx0, vy0, vx1, vy1 = -ox / s, -oy / s, (bw - ox) / s, (bh - oy) / s
    local function place(file, x, y, w, h, u, v)
        if x + w < vx0 or y + h < vy0 or x > vx1 or y > vy1 or file == 0 then return end
        local t = texture(art)
        t:SetTexture(file)
        t:SetTexCoord(0, u, 0, v)
        t:SetSize(w * s, h * s)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", art.canvas, "TOPLEFT", ox + x * s, -(oy + y * s))
        t:Show()
    end
    local tile = p.t
    local cols = math.ceil(p.w / tile)
    for i, file in ipairs(p.base) do
        local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
        place(file, c * tile, r * tile, tile, tile, 1, 1)
    end
    for _, o in ipairs(p.overlays) do
        local ow, oh, x0, y0 = o[1], o[2], o[3], o[4]
        local wide, tall = math.ceil(ow / tile), math.ceil(oh / tile)
        for j = 1, tall do
            local ph, fh = tile, tile
            if j == tall then
                ph = oh % tile
                if ph == 0 then ph = tile end
                fh = fileSize(ph)
            end
            for k = 1, wide do
                local pw, fw = tile, tile
                if k == wide then
                    pw = ow % tile
                    if pw == 0 then pw = tile end
                    fw = fileSize(pw)
                end
                local file = o[4 + (j - 1) * wide + k]
                if file then place(file, x0 + tile * (k - 1), y0 + tile * (j - 1), pw, ph, pw / fw, ph / fh) end
            end
        end
    end
    -- where the point fell, for a marker
    art.pointX, art.pointY = ox + (fx or 0.5) * mw, oy + (fy or 0.5) * mh
    return true
end
