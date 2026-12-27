local ADDON, ns = ...
local L = ns.L

-- The Rares tab, after Polestar's rares (GPL-3.0; the code is ours), on
-- loot: every rare creature (rare, rare elite) as a card. On top, the
-- painting of its zone on its nearest spawn (MapArt.lua), its portrait, its
-- name, the star that follows it and the followed items it gives; under it its
-- level, how far it is, and Go there. A click opens its loot. The left column: for your level, where you are, those that give a
-- followed item, those looted already, then each continent and the
-- instances. The cards come zone by zone under a title, or the nearest first.

local ART_H, CARD_H, GAP, PAD = 72, 106, 12, 3
local HEAD_H = 28
local ZOOM_POINT = 2.1
local ICON = 28
local MARKER = 18
local STAR_W, STAR_H, STAR = 22, 18, 14 -- the star that follows a rare: its button, its picture
local SPOT_ATLASES = { "Waypoint-MapPin-Untracked", "Waypoint-MapPin-Tracked" }
local RARE_RANKS = { [2] = true, [4] = true }
local LEVEL_BELOW, LEVEL_ABOVE = 3, 5 -- "for your level": this far around the player's
local TIP_ITEMS = 6 -- followed items named in a card's tooltip
local CARD_ITEMS = 5 -- and shown on its painting
local SORTS = { "zone", "near" }
local INSTANCE_GROUPS = { dungeon = true, raid = true, battleground = true, other = true }

local function capital(t)
    return t and (t:sub(1, 1):upper() .. t:sub(2)) or nil
end

-- ---------------------------------------------------------------------------
-- The rares
-- ---------------------------------------------------------------------------

-- Every rare creature with its zone (read once): { npc, rank, min, max,
-- zoneKey, zoneName, group (its continent "m0", "m1", or an instance's) }.
local all
local function rares()
    if all then return all end
    all = {}
    for id, s in pairs(ns.data.npcInfo or {}) do
        local rank = tonumber(s:match(":(%d+)$"))
        local info = RARE_RANKS[rank] and ns.NpcInfo(id)
        if info then
            local z = ns.PlaceZones("npc", id)[1]
            all[#all + 1] = {
                npc = id, rank = rank, min = info.min or 0, max = info.max or 0,
                zoneKey = z and z.key or "?", zoneName = z and z.name or L.WISH_NOWHERE,
                group = z and z.group or "other", groupName = z and z.groupName or L.PLACE_OTHER,
            }
        end
    end
    -- Forever's own, from the other databases (Sources.lua)
    ns.Sources.EachRare(function(id, info)
        local z = ns.PlaceZones("npc", id)[1]
        all[#all + 1] = {
            npc = id, rank = info.rank, min = info.min or 0, max = info.max or info.min or 0,
            zoneKey = z and z.key or "?", zoneName = z and z.name or L.WISH_NOWHERE,
            group = z and z.group or "other", groupName = z and z.groupName or L.PLACE_OTHER,
        }
    end)
    return all
end

ns.AllRares = rares -- the maps' (Layers.lua)

-- The other databases changed: the list is read again.
function ns.ResetRares() all = nil end

-- The key of where the player is ("Z<area>" a zone, "I<map>" an instance).
local function hereKey()
    local here = ns.CurrentPlace()
    if not here then return nil end
    return (here.kind == "area" and "Z" .. here.id) or (here.kind == "place" and "I" .. ns.WingMap(here.id)) or nil
end

local function playerLevel()
    local l = UnitLevel and UnitLevel("player")
    if ns.issecret(l) or type(l) ~= "number" or l < 1 then return 1 end
    return l
end

-- It gives something the player follows; how many times they looted it
-- (Stats.lua: in a group, only the corpses they opened).
local function gives(npc) return ns.Wish.Gives("npc", npc) and true or false end
local function kills(npc)
    local s = ns.Stats.Get("npc", npc)
    return s and s.n or 0
end

-- ---------------------------------------------------------------------------
-- Cards
-- ---------------------------------------------------------------------------

local function setMarker(t)
    for _, a in ipairs(SPOT_ATLASES) do
        if ns.SetAtlas(t, a) then
            local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(a)
            local w = MARKER
            if info and info.width and info.height and info.height > 0 then
                w = math.floor(MARKER * info.width / info.height + 0.5)
            end
            t:SetSize(w, MARKER)
            return
        end
    end
    t:SetTexture("Interface\\Common\\FavoritesIcon")
    t:SetTexCoord(0, 1, 0, 1)
    t:SetSize(MARKER, MARKER)
end

local function borderOf(card)
    local h = card.entry and card.entry.here
    card:SetBackdropBorderColor(h and 1 or 0.35, h and 0.82 or 0.35, h and 0 or 0.35, 1)
end

local function cardEnter(self)
    if self.SetBackdropBorderColor then self:SetBackdropBorderColor(1, 0.76, 0.22, 1) end
    local e = self.entry
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local s = { kind = "npc", id = e.npc }
    GameTooltip:AddLine(ns.Wish.NpcStar(s) .. (ns.SubjectName(s) or "?"), 1, 1, 1)
    -- all the card says, whole: a narrow window cuts it
    if e.here then GameTooltip:AddLine(L.CHIP_HERE, 1, 0.82, 0) end
    local what = ns.NpcLevelText(e.npc) or capital(L.RANK[e.rank]) -- the level says the rank too
    if what then GameTooltip:AddLine(what, 0.8, 0.8, 0.8, true) end
    local where = { ns.PlaceText("npc", e.npc, "all") or e.zoneName }
    if e.dist then where[#where + 1] = ns.AwayText(e.dist) end
    if #where > 0 then GameTooltip:AddLine(table.concat(where, " · "), 0.8, 0.8, 0.8, true) end
    local n = kills(e.npc)
    if n > 0 then GameTooltip:AddLine(ns.CountText("RARE_KILLED_TIP", n), 0.25, 1, 0.25, true) end
    if not ns.GetCreatureLoot(e.npc) then GameTooltip:AddLine(L.RARES_NO_LOOT, 0.8, 0.8, 0.8, true) end
    if gives(e.npc) then ns.Wish.TipGiven("npc", e.npc, TIP_ITEMS) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L.SEARCH_CLICK_LOOT, 0.6, 0.6, 0.6)
    local hint = ns.Wish.ClickHint(true)
    if hint then GameTooltip:AddLine(hint, 0.6, 0.6, 0.6) end
    GameTooltip:Show()
end

local function cardLeave(self)
    if self.SetBackdropBorderColor then borderOf(self) end
    GameTooltip:Hide()
end

local function cardClick(self, mouseButton)
    local e = self.entry
    if not e then return end
    GameTooltip:Hide()
    if ns.Wish.IsClick(mouseButton) then
        ns.Wish.ToggleNpc(e.npc)
        return
    end
    if mouseButton == "RightButton" then return end
    ns.OpenWindow({ kind = "npc", id = e.npc })
end

-- The star that follows the rare: gold once followed, grey before.
local function paintStar(b, on)
    b.on = on
    b.icon:SetDesaturated(not on)
    b.icon:SetAlpha((on or b.over) and 1 or 0.75)
end

local function starEnter(self)
    self.over = true
    paintStar(self, self.on)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(self.on and L.WISH_UNFOLLOW or L.WISH_FOLLOW, 1, 1, 1)
    GameTooltip:AddLine(L.WISH_TIP_NPC, nil, nil, nil, true)
    GameTooltip:Show()
end

local function starLeave(self)
    self.over = nil
    paintStar(self, self.on)
    GameTooltip:Hide()
end

local function starClick(self)
    if not self.npc then return end
    GameTooltip:Hide()
    ns.Wish.ToggleNpc(self.npc) -- the cards are filled again (W.OnChange)
end

local function goEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(self:GetText(), 1, 1, 1)
    GameTooltip:AddLine(L.GO_TIP, nil, nil, nil, true)
    GameTooltip:Show()
end

local function newCard(parent)
    local card = CreateFrame("Button", nil, parent, "BackdropTemplate")
    card:SetHeight(CARD_H)
    card:RegisterForClicks("LeftButtonUp", "RightButtonUp") -- right: the click that follows may be one
    if card.SetBackdrop then
        card:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        card:SetBackdropColor(0.04, 0.04, 0.05, 0.75)
        card:SetBackdropBorderColor(0.35, 0.35, 0.35, 1)
    end
    -- the painting, and what stands in without one
    card.art = ns.MapArt.Create(card, 100, ART_H)
    card.art.frame:SetPoint("TOPLEFT", PAD, -PAD)
    card.blank = card:CreateTexture(nil, "ARTWORK")
    card.blank:SetPoint("TOPLEFT", PAD, -PAD)
    card.blank:SetHeight(ART_H)
    card.blank:SetColorTexture(0.11, 0.12, 0.14, 1)
    -- over the painting (a frame above it: the painting is a frame too)
    card.over = CreateFrame("Frame", nil, card)
    card.over:SetPoint("TOPLEFT", PAD, -PAD)
    card.over:SetHeight(ART_H)
    card.over:SetFrameLevel(card.art.frame:GetFrameLevel() + 3)
    card.fade = card.over:CreateTexture(nil, "ARTWORK")
    card.fade:SetPoint("BOTTOMLEFT")
    card.fade:SetPoint("BOTTOMRIGHT")
    card.fade:SetHeight(math.floor(ART_H * 0.62))
    card.fade:SetColorTexture(1, 1, 1, 1)
    if card.fade.SetGradient and CreateColor then
        card.fade:SetGradient("VERTICAL", CreateColor(0.04, 0.04, 0.05, 0.9), CreateColor(0.04, 0.04, 0.05, 0))
    else
        card.fade:SetColorTexture(0.04, 0.04, 0.05, 0.5)
    end
    card.marker = card.over:CreateTexture(nil, "OVERLAY")
    card.marker:Hide()
    -- the creature on the painting: its portrait in the header's ring, its name
    card.icon = card.over:CreateTexture(nil, "OVERLAY")
    card.icon:SetSize(ICON, ICON)
    card.icon:SetPoint("BOTTOMLEFT", 10, 8)
    card.ring = card.over:CreateTexture(nil, "OVERLAY", nil, 1)
    card.name = card.over:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    card.name:SetPoint("LEFT", card.icon, "RIGHT", 9, 0)
    card.name:SetPoint("RIGHT", -9, 0)
    card.name:SetJustifyH("LEFT")
    card.name:SetWordWrap(false)
    card.name:SetTextColor(1, 1, 1)
    card.name:SetShadowColor(0, 0, 0, 1)
    card.name:SetShadowOffset(1, -1)
    card.follow = CreateFrame("Button", nil, card.over)
    card.follow:SetSize(STAR_W, STAR_H)
    card.follow:SetPoint("TOPLEFT", 6, -5) -- on the chips' line, as tall
    card.follow.bg = card.follow:CreateTexture(nil, "BACKGROUND")
    card.follow.bg:SetAllPoints()
    ns.SetBand(card.follow.bg, 0.04, 0.04, 0.05, 0.7) -- a badge, like the chips
    card.follow.icon = card.follow:CreateTexture(nil, "OVERLAY")
    card.follow.icon:SetSize(STAR, STAR)
    card.follow.icon:SetPoint("CENTER")
    ns.DrawStar(card.follow.icon)
    card.follow:SetScript("OnEnter", starEnter)
    card.follow:SetScript("OnLeave", starLeave)
    card.follow:SetScript("OnClick", starClick)
    card.rank = ns.NewChip(card.over)
    card.items = CreateFrame("Frame", nil, card.over) -- the followed items it gives (UI.lua's icons)
    card.items:SetPoint("TOPRIGHT", -6, -5)
    card.items:SetSize(1, 26)
    card.killed = ns.NewChip(card.over)
    card.here = ns.NewChip(card.over)
    -- under it: level and zone, Go there
    card.line1 = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    card.line1:SetPoint("LEFT", card, "BOTTOMLEFT", 12, 17) -- on the button's middle
    card.line1:SetJustifyH("LEFT")
    card.line1:SetWordWrap(false)
    card.line1:SetTextColor(0.78, 0.78, 0.78)
    card.go = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
    card.go:SetSize(90, 20)
    card.go:SetPoint("BOTTOMRIGHT", -9, 7)
    card.go:SetText(L.GO)
    card.go:SetScript("OnEnter", goEnter)
    card.go:SetScript("OnLeave", function() GameTooltip:Hide() end)
    card.go:Hide()

    card:SetScript("OnEnter", cardEnter)
    card:SetScript("OnLeave", cardLeave)
    ns.SetHover(card, 0.08, 3)
    card:SetScript("OnClick", cardClick)
    return card
end

-- A card's name (cheap: every card listed). The rest, dear (a portrait
-- renders a model), comes in dressCard, for the cards in view only.
local function fillCard(card, e, cw)
    card.entry = e
    card.paintKey, card.dressKey = nil, nil
    card.name:SetText(ns.SubjectName({ kind = "npc", id = e.npc }) or "?")
    card.icon:Hide()
    card.ring:Hide()
    card.line1:SetText("")
    card.go:Hide()
    card.follow.npc = e.npc
    paintStar(card.follow, ns.Wish.IsNpc(e.npc))
    for _, c in ipairs({ card.rank, card.killed, card.here }) do c:Hide() end
    ns.RowShots(card.items, nil)
    if card.SetBackdropBorderColor then borderOf(card) end
end

-- What it gives of the followed items, each once, the likeliest first.
local function givenItems(npc)
    local out, seen = {}, {}
    for _, e in ipairs(gives(npc) and ns.Wish.From("npc", npc) or {}) do
        if not seen[e.id] then
            seen[e.id] = true
            out[#out + 1] = e
        end
    end
    return out
end

-- On the painting's top: from the left, after its star, its rank, looted
-- already, "you are here"; on the right the followed items it gives, as many
-- as the first two leave. What has no room in a narrow card is not there (the
-- tooltip has all, whole).
local function dressTop(card, e, cw)
    local n = kills(e.npc)
    local left, room = 6 + STAR_W + 6, cw - 2 * PAD - 6
    local function chip(c, text, r, g, b)
        local w = ns.SetChip(c, text, r, g, b)
        if w == 0 then return end
        if left + w > room then return c:Hide() end
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", card.over, "TOPLEFT", left, -5)
        left = left + w + 6
    end
    chip(card.rank, capital(L.RANK[e.rank]), 0.82, 0.84, 0.9)
    local killed = n > 0 and ns.CountText("RARE_KILLED", n) or nil
    local items = givenItems(e.npc)
    local free = room - left - (killed and ns.SetChip(card.killed, killed, 0.25, 1, 0.25) + 6 or 0)
    if #items * 31 > free then free = free - 22 end -- "+3" before them
    local _, taken = ns.RowShots(card.items, items, { room = free, most = CARD_ITEMS, right = 0,
        onEnter = ns.ItemRowEnter, onClick = ns.ItemRowClick })
    room = room - (taken and taken + 1 or 0)
    chip(card.killed, killed, 0.25, 1, 0.25)
    chip(card.here, e.here and L.CHIP_HERE or nil, 1, 0.82, 0)
end

-- A card's portrait, chips, level, distance and button (once the card is in
-- view). Its zone is the title over it, but when the nearest come first.
local function dressCard(card, cw)
    local e = card.entry
    if not e then return end
    local key = e.npc .. ":" .. cw
    if card.dressKey == key then return end
    card.dressKey = key
    dressTop(card, e, cw)
    local s = { kind = "npc", id = e.npc }
    local name = ns.SubjectName(s) or "?"
    local draw = ns.SubjectIcon(s)
    card.icon:SetTexCoord(0, 1, 0, 1)
    if type(draw) == "function" and draw(card.icon) then
        card.icon:Show()
        if ns.DrawRing then ns.DrawRing(card.ring, card.icon, ICON) end
    else
        card.icon:Hide()
        card.ring:Hide()
    end
    local yards = ns.Guide.Distance("npc", e.npc)
    e.dist = yards and math.floor(yards + 0.5)
    local words = {}
    if e.min > 0 then -- its rank is the chip's
        words[1] = L.LEVEL:format(e.min == e.max and e.min or (e.min .. "-" .. e.max))
    end
    if e.dist then words[#words + 1] = ns.AwayText(e.dist) end
    if ns.db.raresSort == "near" then words[#words + 1] = e.zoneName end -- last: a narrow card may cut it
    card.line1:SetText(table.concat(words, " · "))
    local go = card.go
    if ns.Guide.Has("npc", e.npc) then
        go:SetScript("OnClick", function() ns.Guide.Go("npc", e.npc, name) end)
        go:SetWidth(math.max(80, (go:GetFontString():GetStringWidth() or 0) + 26))
        go:Show()
    else
        go:Hide()
    end
    local room = cw - 12 - (go:IsShown() and (go:GetWidth() + 16) or 10)
    card.line1:SetWidth(math.max(60, room))
end

-- A card's painting (dear: only the cards in view).
local function paintCard(card, cw)
    local e = card.entry
    if not e then return end
    local key = e.npc .. ":" .. cw
    if card.paintKey == key then return end
    card.paintKey = key
    local w = cw - 2 * PAD
    ns.MapArt.Resize(card.art, w, ART_H)
    card.blank:SetWidth(w)
    card.over:SetWidth(w)
    local m, x, y, how, marker = ns.MapArt.Spot("npc", e.npc)
    local painted = m and ns.MapArt.Paint(card.art, m, x, y, how == "zone" and 1.25 or ZOOM_POINT)
        or ns.MapArt.PaintWorld(card.art)
    card.art.frame:SetShown(painted)
    card.blank:SetShown(not painted)
    card.marker:Hide()
    if painted and marker == "spot" then
        local px, py = card.art.pointX, card.art.pointY
        if px >= MARKER and px <= w - MARKER and py >= MARKER / 2 and py <= ART_H - MARKER / 2 then
            setMarker(card.marker)
            card.marker:ClearAllPoints()
            card.marker:SetPoint("CENTER", card.over, "TOPLEFT", px, -py)
            card.marker:Show()
        end
    end
end

-- ---------------------------------------------------------------------------
-- The pane
-- ---------------------------------------------------------------------------

function ns.BuildRaresPane(pane)
    -- the left column's choice: "level", "here", "gives", "killed", "m0", "m1", "inst"
    local current
    local query = "" -- the page's filter: a rare's name or its zone's, among them all
    local entries, cards, heads = {}, {}, {}
    local cardW = 200

    local header = ns.CreatePageHeader(pane)
    header:SetTitle(L.TAB_RARES)

    local inset = ns.NewInset(pane)
    inset:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -(ns.PAGE_HEADER_H + 8))
    inset:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)

    local scroll = ns.NewScrollFrame(inset, "LootTrailForeverRaresScroll", 40)
    scroll:SetPoint("TOPLEFT", 12, -10)
    scroll:SetPoint("BOTTOMRIGHT", -30, 10)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)

    local note = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    note:SetPoint("TOPLEFT", 4, -4)
    note:SetJustifyH("LEFT")
    note:SetTextColor(0.7, 0.7, 0.7)
    note:SetText(L.RARES_NONE)

    -- The rares the filter finds.
    local function found()
        local out = {}
        for _, r in ipairs(rares()) do
            if ns.Matches(ns.SubjectName({ kind = "npc", id = r.npc }), query) or ns.Matches(r.zoneName, query) then
                out[#out + 1] = r
            end
        end
        return out
    end

    -- Which rares a key lists.
    local function picks(key, level, here)
        local out = {}
        for _, r in ipairs(rares()) do
            local keep
            if key == "level" then
                keep = r.max >= level - LEVEL_BELOW and r.min <= level + LEVEL_ABOVE
            elseif key == "here" then
                keep = here ~= nil and r.zoneKey == here
            elseif key == "gives" then
                keep = gives(r.npc)
            elseif key == "killed" then
                keep = kills(r.npc) > 0
            elseif key == "inst" then
                keep = INSTANCE_GROUPS[r.group]
            else
                keep = r.group == key
            end
            if keep then out[#out + 1] = r end
        end
        return out
    end

    -- The cards to lay out: zone by zone (the zones by level), each zone's
    -- rares by level, a title over each zone but where you are. Or the
    -- nearest first, without titles: those of another continent last.
    local function build(key)
        wipe(entries)
        local level, here = playerLevel(), hereKey()
        local list = query ~= "" and found() or picks(key, level, here)
        for _, r in ipairs(list) do r.here = here ~= nil and r.zoneKey == here end
        if ns.db.raresSort == "near" then
            for _, r in ipairs(list) do
                r.dist = ns.Guide.Distance("npc", r.npc)
                entries[#entries + 1] = r
            end
            table.sort(entries, function(a, b)
                local da, db = a.dist or math.huge, b.dist or math.huge
                if da ~= db then return da < db end
                if a.min ~= b.min then return a.min < b.min end
                return a.npc < b.npc
            end)
            return #list
        end
        local zones, order = {}, {}
        for _, r in ipairs(list) do
            local z = zones[r.zoneKey]
            if not z then
                z = { key = r.zoneKey, name = r.zoneName, min = r.min, rares = {} }
                zones[r.zoneKey] = z
                order[#order + 1] = z
            end
            if r.min < z.min then z.min = r.min end
            z.rares[#z.rares + 1] = r
        end
        table.sort(order, function(a, b)
            if (a.key == here) ~= (b.key == here) then return a.key == here end
            if (a.key == "?") ~= (b.key == "?") then return b.key == "?" end -- nobody knows where: last
            if a.min ~= b.min then return a.min < b.min end
            return a.name < b.name
        end)
        for _, z in ipairs(order) do
            table.sort(z.rares, function(a, b)
                if a.min ~= b.min then return a.min < b.min end
                return a.npc < b.npc
            end)
            if key ~= "here" or query ~= "" then
                entries[#entries + 1] = { head = L.SEARCH_CAT_COUNT:format(z.name, #z.rares) }
            end
            for _, r in ipairs(z.rares) do
                entries[#entries + 1] = r
            end
        end
        return #list
    end

    local function paintVisible()
        local top = scroll:GetVerticalScroll() or 0
        local view = scroll:GetHeight() or 0
        for _, card in ipairs(cards) do
            if card:IsShown() and card.y and card.y < top + view + CARD_H and card.y + CARD_H > top - CARD_H then
                dressCard(card, cardW)
                paintCard(card, cardW)
            end
        end
    end

    local function layout()
        local width = math.max(240, (scroll:GetWidth() or 480) - 2)
        local cols
        cols, cardW = ns.CardColumns(width, GAP)
        content:SetWidth(width)
        local y, col, nCard, nHead = 0, 0, 0, 0
        for _, e in ipairs(entries) do
            if e.head then
                if col > 0 then y, col = y + CARD_H + GAP, 0 end
                nHead = nHead + 1
                local h = heads[nHead]
                if not h then
                    h = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
                    h:SetJustifyH("LEFT")
                    heads[nHead] = h
                end
                h:SetText(e.head)
                h:ClearAllPoints()
                h:SetPoint("TOPLEFT", content, "TOPLEFT", 4, -(y + 6))
                h:Show()
                y = y + HEAD_H
            else
                nCard = nCard + 1
                local card = cards[nCard]
                if not card then
                    card = newCard(content)
                    cards[nCard] = card
                end
                card:SetWidth(cardW)
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", content, "TOPLEFT", col * (cardW + GAP), -y)
                card.y = y
                fillCard(card, e, cardW)
                card:Show()
                if col == cols - 1 then
                    y, col = y + CARD_H + GAP, 0
                else
                    col = 1
                end
            end
        end
        if col > 0 then y = y + CARD_H + GAP end
        for i = nCard + 1, #cards do cards[i]:Hide() end
        for i = nHead + 1, #heads do heads[i]:Hide() end
        content:SetHeight(math.max(1, y))
        note:SetShown(nCard == 0)
        paintVisible()
    end

    local function show()
        if not current then
            -- where you are when it has rares, else your level
            local here = hereKey()
            current = (here and #picks("here", 1, here) > 0) and "here" or "level"
        end
        local n = build(current)
        note:SetText(query ~= "" and L.FILTER_NONE:format(query) or L.RARES_NONE)
        if current == "level" and query == "" then
            header.sub:SetText(ns.CountText("RARES_SUB_YOU", n, playerLevel()))
        elseif (current == "gives" or current == "killed") and query == "" then
            header.sub:SetText(ns.CountText("RARES_SUB_" .. current:upper(), n))
        else
            header.sub:SetText(ns.CountText("RARES_SUB", n))
        end
        scroll:SetVerticalScroll(0)
        layout()
        ns.RefreshNav()
    end

    local function sortText(m) return L["RARES_SORT_" .. (m == "near" and "NEAR" or "ZONE")] end
    local sortDD = ns.CreateDropdown(pane, 150)
    if sortDD then
        header:SetMenu(sortDD)
        sortDD:SetupMenu(function(_, root)
            if root.CreateTitle then root:CreateTitle(L.WISH_SORT) end
            for _, m in ipairs(SORTS) do
                root:CreateRadio(sortText(m), function(x) return (ns.db.raresSort or "zone") == x end, function(x)
                    ns.db.raresSort = x
                    sortDD:OverrideText(sortText(x))
                    show()
                end, m)
            end
        end)
        sortDD:OverrideText(sortText(ns.db.raresSort))
    end

    -- followed, let go, or the search index ready: who gives what changed
    ns.Wish.OnChange(function()
        if not (pane:IsVisible() and current) then return end
        if current == "gives" then
            local y = scroll:GetVerticalScroll() or 0
            show()
            scroll:SetVerticalScroll(math.min(y, scroll:GetVerticalScrollRange() or 0)) -- where the page was
        else
            layout()
            ns.RefreshNav()
        end
    end)

    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange() or 0
        self:SetVerticalScroll(math.max(0, math.min(range, self:GetVerticalScroll() - delta * (CARD_H + GAP))))
    end)
    scroll:HookScript("OnVerticalScroll", paintVisible)
    scroll:SetScript("OnSizeChanged", function()
        if pane:IsShown() then layout() end
    end)

    header:SetFilter(L.FILTER_RARES, function(text)
        query = text
        show()
    end)

    -- a new zone: where you are changes
    local events = ns.Guard(CreateFrame("Frame"), "RaresPane.lua")
    events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    events:SetScript("OnEvent", function()
        if pane:IsShown() then show() end
    end)

    -- each continent's name, from the rares themselves
    local function groupName(key)
        for _, r in ipairs(rares()) do
            if r.group == key then return r.groupName end
        end
        return key
    end

    return {
        header = header,
        OnSelect = function() show() end,
        State = function()
            return { current = current, query = query, scroll = scroll:GetVerticalScroll() }
        end,
        Restore = function(state)
            current, query = state.current or current, state.query or ""
            header.filter:Fill(query)
            show()
            scroll:SetVerticalScroll(state.scroll or 0)
        end,
        NavItems = function()
            local level, here = playerLevel(), hereKey()
            local items = { { kind = "header", fold = "rares", text = L.TAB_RARES } }
            local function item(key, label)
                local n = #picks(key, level, here)
                if n > 0 then
                    items[#items + 1] = { key = key, text = L.SEARCH_CAT_COUNT:format(label, n),
                        active = query == "" and current == key }
                end
            end
            item("level", L.PLACES_FOR_YOU)
            if here then
                local name
                for _, r in ipairs(rares()) do
                    if r.zoneKey == here then name = r.zoneName break end
                end
                if name then item("here", name) end
            end
            item("gives", L.RARES_GIVES)
            item("killed", L.RARES_KILLED)
            items[#items + 1] = { kind = "header", fold = "continents", text = L.RARES_BY_CONTINENT }
            item("m0", groupName("m0"))
            item("m1", groupName("m1"))
            item("inst", L.PLACES_INSTANCES)
            return items
        end,
        OnNav = function(key)
            current, query = key, ""
            header.filter:Fill("")
            show()
        end,
    }
end
