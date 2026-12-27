local ADDON, ns = ...
local L = ns.L

-- "Where to farm" on an item's page (Loot.lua): a card for the best place of
-- each zone (Camps.lua), with a button to see the zone's on the map and one to
-- go there.

local F = ns.Camps
local DOT = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Dot"
local GOLD = { 0.85, 0.69, 0.24 }

-- A number in a disc, black around it.
function ns.NewBadge(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.edge = f:CreateTexture(nil, "BACKGROUND")
    f.edge:SetPoint("TOPLEFT", f, "TOPLEFT", -1.5, 1.5)
    f.edge:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 1.5, -1.5)
    f.edge:SetTexture(DOT)
    f.edge:SetVertexColor(0, 0, 0)
    f.disc = f:CreateTexture(nil, "ARTWORK")
    f.disc:SetAllPoints()
    f.disc:SetTexture(DOT)
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.text:SetPoint("CENTER", 0, 0)
    f.text:SetTextColor(0.05, 0.05, 0.05)
    f.text:SetShadowOffset(0, 0)
    f.Say = function(n, r, g, b)
        f.text:SetText(n)
        f.disc:SetVertexColor(r, g, b)
    end
    return f
end

-- ---------------------------------------------------------------------------
-- The rows
-- ---------------------------------------------------------------------------

local WAY_NAME = { npc = "FARM_WAY_NPC", pickpocket = "FARM_WAY_PICKPOCKET", skinning = "FARM_WAY_SKINNING", chest = "FARM_WAY_CHEST",
    mining = "FARM_WAY_MINING", herb = "FARM_WAY_HERB", fish = "FARM_WAY_FISH" }
ns.FARM_WAY_NAME = WAY_NAME

-- An item's cards: { kind = "camp", zone, place, rank, item, blind }, under a
-- title per way when there are several. opts: sort; pass(zone): the page's
-- filters; folded(key). Returns whether something was left out by the filters.
function ns.FarmRows(data, item, opts)
    local res = F.Get(item)
    if not res then
        data[#data + 1] = { kind = "note", text = L.FARM_PREPARING }
        return false
    end
    local parts, easy, left = {}, false, false
    for _, hard in ipairs({ false, true }) do
        for _, w in ipairs(res.ways) do
            local zones = hard and w.hard or w.zones
            -- what is not for the character now: folded, under the rest
            if #zones > 0 then parts[#parts + 1] = { way = w.way, zones = zones, hard = hard, later = res.main > 0 and (hard or not w.can) } end
            easy = easy or #w.zones > 0
        end
    end
    local now, later = {}, {}
    for _, part in ipairs(parts) do table.insert(part.later and later or now, part) end
    for _, part in ipairs(later) do now[#now + 1] = part end
    parts = now
    data[#data + 1] = { kind = "note", text = (easy and L.FARM_BEST or L.FARM_ALL_HARD):format(res.level) }
    for _, part in ipairs(parts) do
        local rows = {}
        for _, z in ipairs(F.Order(part.zones, opts.sort)) do
            if opts.pass(z) then
                rows[#rows + 1] = { kind = "camp", zone = z, place = z.list[1], rank = #rows + 1, item = item, blind = res.blind }
            else
                left = true
            end
        end
        local key = (part.later and "later:" or "farm:") .. part.way .. (part.hard and ":hard" or "")
        if #parts > 1 and #rows > 0 then
            local name = L[WAY_NAME[part.way]]
            data[#data + 1] = { kind = "header", key = key, count = #rows,
                text = (part.hard and L.FARM_HARDER:format(name) or name) .. " · " .. ns.CountText("FARM_ZONES", #rows) }
        end
        if #parts == 1 or not opts.folded(key) then
            for _, r in ipairs(rows) do data[#data + 1] = r end
        end
    end
    if #data > 1 then
        data[#data + 1] = { kind = "note", text = L.FARM_NOTE, grey = true }
        data[#data + 1] = { kind = "note", text = L.FARM_NOTE_TIME, grey = true }
        if res.unknown then data[#data + 1] = { kind = "note", text = L.FARM_NOTE_UNKNOWN, grey = true } end
    end
    return left
end

-- ---------------------------------------------------------------------------
-- A card
-- ---------------------------------------------------------------------------

local function tip(self, title, text)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title, 1, 1, 1)
    GameTooltip:AddLine(text, nil, nil, nil, true)
    GameTooltip:Show()
end

local function build(row)
    local c = CreateFrame("Frame", nil, row)
    c:SetAllPoints()
    local function text(font, point, x, y, grey)
        local t = c:CreateFontString(nil, "ARTWORK", font)
        t:SetPoint(point, c, point, x, y)
        t:SetWordWrap(false)
        t:SetJustifyH(point == "TOPLEFT" and "LEFT" or "RIGHT")
        if grey then t:SetTextColor(grey, grey, grey) end
        return t
    end
    c.badge = ns.NewBadge(c, 24)
    c.badge:SetPoint("LEFT", c, "LEFT", 10, 0)
    c.odds = text("GameFontHighlight", "TOPRIGHT", -114, -6)
    c.pass = text("GameFontHighlightSmall", "TOPRIGHT", -114, -37, 0.63)
    c.name = text("GameFontNormal", "TOPLEFT", 46, -5)
    c.name:SetPoint("RIGHT", c.odds, "LEFT", -8, 0)
    c.facts = text("GameFontHighlightSmall", "TOPLEFT", 46, -21, 0.9)
    c.facts:SetPoint("RIGHT", c, "RIGHT", -114, 0)
    c.far = text("GameFontHighlightSmall", "TOPLEFT", 46, -37, 0.63)
    c.far:SetPoint("RIGHT", c.pass, "LEFT", -8, 0)
    local function button(y, label, about, fn)
        local b = CreateFrame("Button", nil, c, "UIPanelButtonTemplate")
        b:SetSize(100, 21)
        b:SetPoint("TOPRIGHT", c, "TOPRIGHT", -5, y)
        b:SetScript("OnClick", function()
            GameTooltip:Hide()
            if row.item then fn(row.item) end
        end)
        b:SetScript("OnEnter", function(self) tip(self, L[label], L[about]) end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return b
    end
    c.map = button(-5, "ON_MAP", "FARM_MAP_TIP", function(d) ns.ShowFarm(d.item, d.zone, d.blind) end)
    c.go = button(-28, "GO", "FARM_GO_TIP", function(d) F.Go(d.place) end)
    row.camp = c
    return c
end

function ns.RowAsCamp(row, d)
    ns.RowAsText(row, "")
    row:EnableMouse(true)
    local c, e = row.camp or build(row), d.place
    c:Show()
    c.badge.Say(d.rank, GOLD[1], GOLD[2], GOLD[3])
    c.name:SetText(F.Name(e) .. (e.name and "  |cff9d9d9d" .. d.zone.name .. "|r" or ""))
    local facts = { F.CountText(e) }
    facts[#facts + 1] = F.LevelText(e)
    facts[#facts + 1] = F.BackText(e)
    c.facts:SetText(table.concat(facts, " · "))
    local more = #d.zone.list - 1
    local far = F.FarText(e)
    c.far:SetText((far or "") .. (more > 0 and (far and "   " or "") .. "|cffffd100" .. ns.CountText("FARM_PLACES_MORE", more) .. "|r" or ""))
    c.odds:SetText(d.blind and "" or F.OddsText(e.p))
    c.pass:SetText(not d.blind and F.PassText(e) or "")
    c.map:SetText(L.ON_MAP)
    c.go:SetText(L.GO)
end

function ns.CampEnter(row)
    local d = row.item
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddDoubleLine(F.Name(d.place), d.place.name and d.zone.name or " ", 1, 0.82, 0, 0.62, 0.62, 0.62)
    F.Tip(d.place, d.blind)
    local far = F.FarText(d.place)
    if far then GameTooltip:AddLine(far, 0.8, 0.8, 0.8) end
    for i = 2, #d.zone.list do
        local v = d.zone.list[i]
        if i == 2 then GameTooltip:AddLine(L.FARM_ALSO_HERE, 1, 0.82, 0) end
        GameTooltip:AddDoubleLine(i .. " · " .. (v.name or F.WhoText(v, 1)), F.CountText(v), 1, 1, 1, 0.8, 0.8, 0.8)
    end
    GameTooltip:AddLine(L.FARM_CLICK, 0.6, 0.6, 0.6)
    GameTooltip:Show()
end
