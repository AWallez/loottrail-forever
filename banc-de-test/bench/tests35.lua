-- Thirty-fifth batch: what a vendor asks besides money, and the look of the
-- creatures no database has one for (27/12).
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 6, language = "frFR", wishlist = {}, learnNames = false, wishTarget = false }
HAS = {}
C_Item.GetItemCount = function(id) return HAS[id] or 0 end
C_Item.GetItemQualityByID = function() return 1 end
C_Item.GetItemIconByID = function(id) return id end
local instant = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(id)
    local sub = ({ [14047] = 5, [248825] = 6 })[id] -- a cloth, Forever's Fel Leather
    if sub then return id, "class7", "sub", "", 1, 7, sub end
    return instant(id)
end
LEVEL, RANKS, CLASS = 60, {}, "WARRIOR"
UnitLevel = function() return LEVEL end
UnitClass = function() return "Classe", CLASS end
C_SkillInfo = {
    GetNumSkillLines = function() return 5 end,
    GetSkillLineInfoByID = function(line)
        local r = RANKS[line]
        return r and r > 0 and { rank = r, modifier = 0, maxRank = 300 } or nil
    end,
}
CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function() return x, y end } end
local SIDE, SPAN = 2500, 40000
local function vec(x, y) return { x = x, y = y, GetXY = function() return x, y end } end
local function zoneBox(ui) -- 10000 + map * 1000 + i * 20 + j
    local n = ui - 10000
    local map = math.floor(n / 1000)
    n = n % 1000
    local i, j = math.floor(n / 20), n % 20
    return map, SPAN / 2 - i * SIDE, SPAN / 2 - j * SIDE
end
C_Map.GetMapPosFromWorldPos = function(map, v, ui)
    if map ~= 0 and map ~= 1 then return nil end
    if not ui then return 1414 + map, vec((SPAN / 2 - v.y) / SPAN, (SPAN / 2 - v.x) / SPAN) end
    if ui < 10000 then return ui, vec((SPAN / 2 - v.y) / SPAN, (SPAN / 2 - v.x) / SPAN) end
    local m, top, left = zoneBox(ui)
    if m ~= map then return nil end
    return ui, vec((left - v.y) / SIDE, (top - v.x) / SIDE)
end
C_Map.GetWorldPosFromMapPos = function(ui, v)
    if ui < 10000 then return nil end
    local m, top, left = zoneBox(ui)
    return m, vec(top - v.y * SIDE, left - v.x * SIDE)
end
C_Map.GetMapInfoAtPosition = function(ui, x, y)
    if ui ~= 1414 and ui ~= 1415 then return nil end
    local z = 10000 + (ui - 1414) * 1000 + math.floor(y * SPAN / SIDE) * 20 + math.floor(x * SPAN / SIDE)
    return C_Map.GetMapInfo(z)
end
C_Map.GetMapInfo = function(m) return { mapID = m, mapType = m >= 10000 and 3 or 2, name = "Zone" .. m, parentMapID = m >= 10000 and 1414 or 947 } end
C_Map.GetBestMapForUnit = function() return 10000 end
AT = { x = -8010, y = -2120, map = 0 }
UnitPosition = function() if not AT then return nil end return AT.x, AT.y, 0, AT.map end
local ALT = false
IsAltKeyDown = function() return ALT end
local ns = LoadAddon(NAME)
ns.data.zoneUiMap[357] = 10000 + 1000 + math.floor((SPAN / 2 + 3753) / SIDE) * 20 + math.floor((SPAN / 2 - 1098) / SIDE) -- Feralas, on this map
local DRAWN = {}
SetPortraitTextureFromCreatureDisplayID = function(t, d) DRAWN[#DRAWN + 1] = d t:SetTexture(d) end
local LISTS, makeList = {}, ns.CreateScrollList -- the lists by their scroll bar's name
ns.CreateScrollList = function(parent, o)
    local l = makeList(parent, o)
    LISTS[o.name or #LISTS + 1] = l
    return l
end
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames

local realFormat = string.format
string.format = function(f, ...) -- Lua 5.1 takes a fraction for %d
    local a = { ... }
    for i = 1, select("#", ...) do if type(a[i]) == "number" and f:find("%%d") and not f:find("%%%.%d+f") then a[i] = math.floor(a[i]) end end
    return realFormat(f, unpack(a, 1, select("#", ...)))
end
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local canvas = CreateFrame("Frame", nil, UIParent)
canvas.w, canvas.h = 1000, 1000
local mapId, zoom = 10228, 1
canvas.GetScale = function() return zoom end
WorldMapFrame = CreateFrame("Frame", nil, UIParent)
local scrollBox = CreateFrame("Frame", nil, WorldMapFrame)
scrollBox.Child = canvas
scrollBox.GetLeft = false
WorldMapFrame.ScrollContainer = scrollBox
WorldMapFrame.GetMapID = function() return mapId end
WorldMapFrame.SetMapID = function(_, m) mapId = m end
WorldMapFrame.OnMapChanged = function() end
WorldMapFrame.shown = false
hooksecurefunc = hooksecurefunc or function(t, k, fn) local old = t[k] t[k] = function(...) old(...) fn(...) end end
local LINES = {}
local realCreate = CreateFrame
local function withLines(f)
    f.CreateLine = function(self)
        local l = self:CreateTexture()
        l.SetStartPoint = function(s, _, _, x, y) s.x1, s.y1 = x, y end
        l.SetEndPoint = function(s, _, _, x, y) s.x2, s.y2 = x, y end
        l.SetThickness = function(s, t) s.thick = t end
        LINES[#LINES + 1] = l
        return l
    end
    return f
end
CreateFrame = function(...) return withLines(realCreate(...)) end
for _, f in ipairs(FRAMES) do withLines(f) end
local DONE, LOG, SIDE_OF = {}, {}, "Alliance"
C_QuestLog.IsQuestFlaggedCompleted = function(q) return DONE[q] == true end
C_QuestLog.IsOnQuest = function(q) return LOG[q] == true end
UnitFactionGroup = function() return SIDE_OF end
FireEvent("PLAYER_LOGIN")
local db, L, M, d = ns.db, ns.L, ns.Loot, ns.data
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "*")) end
local function has(t, s) return plain(t):find(s, 1, true) ~= nil end
local function tip() return plain(table.concat(TIPLINES, "\n")) end
local function enter(f) TIPLINES = {} ns.ItemRowEnter(f) return tip() end
local function tick() for _, f in ipairs(FRAMES) do if f.shown and f.scripts.OnUpdate and not f.parent then f.scripts.OnUpdate(f, 0.02) end end end
ns.Search.Build()
for _ = 1, 4000 do if ns.Search.IsIndexed() then break end RunTimers(1) tick() end
ok(ns.Search.IsIndexed(), "the index is there")

-- 1. the data: no loop, every step has its title, no Season of Discovery

-- the model the game says a look on
local asked, answers = 0, {}
do
    local create, who = CreateFrame, nil
    CreateFrame = function(kind, ...)
        local f = create(kind, ...)
        if kind == "DressUpModel" then
            f.SetDisplayInfo = function() who = nil end
            f.SetUnit = function() end
            f.SetCreature = function(_, id) asked = asked + 1 who = id end
            f.GetDisplayInfo = function() return answers[who] or 0 end
        end
        return f
    end
end

-- 1. the data: it reads well, and holds what it should
do
    local function each(name, fn)
        local n, bad, first = 0, 0, nil
        for item, s in pairs(d[name]) do
            n = n + 1
            local sellers, good = {}, true
            for _, v in ipairs(ns.ItemVendors(item)) do sellers[v.npc] = true end
            for part in s:gmatch("[^|]+") do
                local vendor, terms = part:match("^(%d+)=(.+)$")
                if vendor and not sellers[tonumber(vendor)] then good = false end
                for term in (terms or part):gmatch("[^+]+") do good = good and fn(term) end
            end
            if not next(sellers) or not good then bad = bad + 1 first = first or item end
        end
        return n, bad, first
    end
    local n, bad, first = each("itemCosts", function(t) return t:match("^[ci]%d+%*%d+$") or t:match("^g%d+$") end)
    ok(n > 300 and bad == 0, "what is handed over: " .. n .. ", " .. bad .. " wrong " .. tostring(first))
    n, bad, first = each("itemNeeds", function(t)
        local f = t:match("^(%d+)%*[5-8]$") or t:match("^(%d+)%*[5-8]!%d+$")
        return f and d.factionNames[tonumber(f)]
    end)
    ok(n > 600 and bad == 0, "the standings asked: " .. n .. ", " .. bad .. " wrong " .. tostring(first))
end

-- 2. what is asked, by vendor, side and race (made-up rows)
local MONEY, COINS, REP = 0, {}, {}
GetMoney = function() return MONEY end
C_CurrencyInfo = { GetCurrencyInfo = function(id) return COINS[id] end }
C_Reputation = { GetFactionDataByID = function(id) return REP[id] end }
FACTION_STANDING_LABEL5, FACTION_STANDING_LABEL8, FACTION_STANDING_LABEL8_FEMALE = "Amical", "Exalté", "Exaltée"
local SEX, RACE = 2, 1
UnitSex = function() return SEX end
UnitRace = function() return "Race", "Race", RACE end
local function said(terms)
    local t = {}
    for i, x in ipairs(terms) do t[i] = x.kind .. ":" .. (x.id or 0) .. ":" .. (x.standing or x.count) end
    return table.concat(t, " ")
end
local SHOP = 272414 -- sold by Pix Xizzix alone
local PIX = 227853
do
    ok(ns.ItemVendors(SHOP)[1].npc == PIX, "who sells it")
    ok(said(ns.VendorTerms(SHOP, PIX)):find("^currency:3469:%d+$"), "a currency: " .. said(ns.VendorTerms(SHOP, PIX)))
    d.itemCosts[1], d.itemNeeds[1] = "c3469*75+i20558*10+g15000", "730*8+72*8!1"
    ok(said(ns.VendorTerms(1, 9)) == "rep:730:8 currency:3469:75 item:20558:10 money:0:15000", "the standing first; a race's own mounts ask it nothing: " .. said(ns.VendorTerms(1, 9)))
    RACE = 4
    ok(said(ns.VendorTerms(1, 9)):find("rep:72:8", 1, true), "the other races it does")
    d.itemCosts[1], d.itemNeeds[1] = "12=i5*60|123=i5*15", "12=730*8|13=729*8"
    ok(said(ns.VendorTerms(1, 12)) == "rep:730:8 item:5:60" and said(ns.VendorTerms(1, 123)) == "item:5:15"
        and said(ns.VendorTerms(1, 13)) == "rep:729:8" and said(ns.VendorTerms(1, 3)) == "", "each vendor its own")
    d.itemCosts[1], d.itemNeeds[1] = nil, nil
    ok(#ns.VendorTerms(1, 12) == 0, "nothing asked")
end

-- 3. in words, with how far the character is
do
    local cur = { kind = "currency", id = 3469, count = 75 }
    ok(has((ns.TermInfo(cur)), "75 x monnaie n° 3469") and select(3, ns.TermInfo(cur)) == nil, "a currency the game does not know")
    COINS[3469] = { name = "Réal terni", quantity = 12, iconFileID = 77 }
    local text, progress, done, icon = ns.TermInfo(cur)
    ok(text == "75 x Réal terni" and progress == "12 / 75" and done == false and icon == 77, "some of it: " .. text .. " " .. tostring(progress))
    COINS[3469].quantity = 80
    ok(select(3, ns.TermInfo(cur)) == true, "enough")
    HAS[20558] = 3
    text, progress, done = ns.TermInfo({ kind = "item", id = 20558, count = 10 })
    ok(progress == "3 / 10" and done == false, "items to hand over")
    local rep = { kind = "rep", id = 730, standing = 8 }
    text, progress, done = ns.TermInfo(rep)
    ok(has(text, "Exalté auprès de Stormpike Guard") and progress == nil and done == nil, "a faction the game says nothing of: " .. text)
    REP[730] = { name = "Garde Foudrepique", reaction = 5, currentStanding = 5340, currentReactionThreshold = 3000, nextReactionThreshold = 9000 }
    local left
    text, progress, done, icon, left = ns.TermInfo(rep)
    ok(text == "Exalté auprès de Garde Foudrepique" and progress == "Amical 2340 / 6000" and done == false, "a standing: " .. text .. " " .. progress)
    ok(has(left, "encore 36660 points jusqu'à Exalté"), "what is left: " .. tostring(left))
    SEX = 3
    ok(has((ns.TermInfo(rep)), "Exaltée auprès"), "a woman's word")
    SEX = 2
    REP[730].reaction = 8
    text, progress, done = ns.TermInfo(rep)
    ok(progress == "Exalté" and done == true, "reached")
    REP[730].reaction = 5
end

-- 4. an item's page: the vendors of one's side first, each with what it asks, in its own row
local PV
do
    local RING = 19325 -- Don Julio's Band: Stormpike's vendors and Frostwolf's
    ns.OpenWindow({ kind = "item", id = RING })
    RunTimers(3) tick()
    local list = LISTS.LootTrailForeverLootScrollBar
    ok(list and #list.data > 0, "the page")
    local seen, bad, others, late = 0, 0, 0, false
    for _, r in ipairs(list.data) do
        if r.kind == "vendor" then
            seen = seen + 1
            local t = r.terms and r.terms[1] or {}
            local wants = r.other and 729 or 730
            if t.id ~= wants or t.standing ~= 8 or #r.terms ~= 1 then bad = bad + 1 end
            if r.other then others = others + 1 elseif others > 0 then late = true end
        elseif r.kind ~= "header" then
            bad = bad + 1 -- nothing on a row of its own
        end
    end
    ok(seen >= 2 and bad == 0, "each with its faction: " .. seen .. " vendors, " .. bad .. " wrong")
    ok(others > 0 and not late, "the other side's last")
    local title
    for _, r in ipairs(list.data) do if r.kind == "header" and has(r.text, "marchands") then title = plain(r.text) end end
    ok(title and title:find("(" .. seen .. ")", 1, true), "the title counts the vendors alone: " .. tostring(title))
    for _, r in ipairs(list.data) do
        if r.kind == "vendor" and not r.other then PV = r break end
    end
    local t = enter({ item = PV })
    ok(has(t, "Exalté auprès de Garde Foudrepique") and not has(t, "prix inconnu") and has(t, "encore 36660 points"),
        "the vendor's tooltip says it whole: " .. t)
    ok(not has(t, "Horde") and not has(t, "Alliance"), "one's own side goes unsaid")
    for _, r in ipairs(list.data) do
        if r.kind == "vendor" and r.other then t = enter({ item = r }) break end
    end
    ok(has(t, "Horde"), "the other side's vendor: its name: " .. t)
    -- drawn: the name, each thing asked with how far one is, the details
    local row = CreateFrame("Button", nil, UIParent)
    row:SetSize(500, 72)
    row.icon, row.border = row:CreateTexture(), row:CreateTexture()
    row.text, row.sub, row.right = row:CreateFontString(), row:CreateFontString(), row:CreateFontString()
    ns.RowAsVendor(row, 5, "Pix", ns.TermLines({ { kind = "rep", id = 730, standing = 8 },
        { kind = "currency", id = 3469, count = 75 } }), "Strangleronce")
    ok(row.text:GetText() == "Pix" and row.sub:GetText() == "Strangleronce" and #row.asked == 2
        and has(row.asked[1].text:GetText(), "Exalté auprès de Garde Foudrepique") and has(row.asked[1].right:GetText(), "2340 / 6000")
        and has(row.asked[2].text:GetText(), "75 x Réal terni") and has(row.asked[2].right:GetText(), "80 / 75"), "drawn in one row")
    ns.RowAsVendor(row, 5, "Pix", ns.TermLines({ { kind = "currency", id = 3469, count = 75 } }), "")
    ok(row.asked[1].text:IsShown() and not row.asked[2].text:IsShown(), "one thing asked: the other line goes")
    ns.RowAsEntry2(row, 5, "Bob", "Gadgetzan", "100 %")
    ok(not row.asked[1].text:IsShown() and not row.asked[1].right:IsShown(), "the row used again for another")
end

-- 5. a vendor's page and an item's tooltip: the price in its currency
do
    local text, paid = ns.CostText(SHOP, PIX)
    ok(paid and text:find("^%d+ |T77:0|t$"), "short: " .. text)
    ok(ns.CostText(2320, 54) and select(2, ns.CostText(2320, 54)) == false, "money stays money")
    ns.OpenWindow({ kind = "npc", id = PIX })
    RunTimers(3) tick()
    local sold, vendor
    for _, r in ipairs(LISTS.LootTrailForeverLootScrollBar.data) do if r.kind == "sold" and r.id == SHOP then sold = r end end
    ok(sold and sold.vendor == PIX, "what he sells knows who sells it")
    local t = enter({ item = sold })
    ok(has(t, "x Réal terni") and not has(t, "prix inconnu"), "its tooltip: " .. t)
    ok(ns.VendorOf(19325) and d.vendorSides[ns.VendorOf(19325)] == "A", "the vendor that speaks for an item is one's own side's")
end

-- 6. a look nobody has: the game's, at once, later, or never
do
    db.looks = {}
    local tex = CreateFrame("Frame", nil, UIParent):CreateTexture()
    answers[990001] = 555
    ok(ns.SetNpcPortrait(tex, 990001) and DRAWN[#DRAWN] == 555 and db.looks[990001] == 555, "said at once, and kept")
    local n = asked
    ok(ns.SetNpcPortrait(tex, 990001) and asked == n, "asked once")
    ok(not ns.SetNpcPortrait(tex, 990002), "not known yet")
    ok(not ns.SetNpcPortrait(tex, 990002) and asked == n + 1, "drawn again meanwhile: not asked twice")
    answers[990002] = 556
    local drawn, refresh = 0, ns.RefreshWindow
    ns.RefreshWindow = function() drawn = drawn + 1 end
    RunTimers(1)
    ok(drawn == 1 and db.looks[990002] == 556 and ns.SetNpcPortrait(tex, 990002), "it came: the window is drawn anew")
    ok(not ns.SetNpcPortrait(tex, 990003), "one the game never says")
    n = asked
    for _ = 1, 40 do RunTimers(1) end
    ok(asked - n < 15 and not ns.SetNpcPortrait(tex, 990003), "left alone after a while: " .. asked - n)
    n = asked
    ok(not ns.SetNpcPortrait(tex, 990003) and asked == n, "for good, this session")
    ok(ns.NpcLook(2496) and asked == n, "one the data has: the game is not asked")
    ns.RefreshWindow = refresh
end
print("passed " .. pass .. ", failed " .. fail)
