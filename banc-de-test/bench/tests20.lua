-- Twentieth batch: the creatures followed (Wishlist.lua): their button beside
-- "Go there", their stars on the maps and on the units, their rows in the
-- Followed tab, the star on the rares' cards, the left column.
-- settings' preview, "Where to get it" in two columns, the help.
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 6, language = "frFR", wishlist = {}, learnNames = false, wishTarget = true }
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local shownMenu
local function menuRoot()
    shownMenu = {}
    local root = {}
    function root:CreateTitle() end
    function root:CreateDivider() end
    function root:CreateCheckbox(t, is, set) shownMenu[#shownMenu + 1] = { text = t, is = is, set = set } end
    function root:CreateRadio(t, is, set, data)
        shownMenu[#shownMenu + 1] = { text = t, is = function() return is(data) end, set = function() return set(data) end }
    end
    function root:CreateButton(t, fn)
        shownMenu[#shownMenu + 1] = { text = t, set = fn }
        return not fn and root or nil
    end
    return root
end
MenuUtil = { CreateContextMenu = function(owner, fn) fn(owner, menuRoot()) end }
local function entry(text)
    for _, m in ipairs(shownMenu or {}) do if m.text == text then return m end end
end
local BAGS = {}
C_Item.GetItemCount = function(id) return BAGS[id] or 0 end
C_Item.GetItemQualityByID = function() return 1 end
-- the settings' preview writes its lines here
local realCreate, previewLines = CreateFrame, {}
-- a text as wide as it shows: its colours and icons are not letters
local function width(fs)
    return #(tostring(fs.text_ or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "**")) * 6
end
CreateFrame = function(kind, name, ...)
    local f = realCreate(kind, name, ...)
    local make = f.CreateFontString
    f.CreateFontString = function(self)
        local fs = make(self)
        fs.GetStringWidth, fs.GetUnboundedStringWidth = width, width
        return fs
    end
    if kind == "GameTooltip" then
        function f:SetOwner() wipe(previewLines) end
        function f:AddLine(t) previewLines[#previewLines + 1] = t end
        function f:AddDoubleLine(x, y) previewLines[#previewLines + 1] = x .. "  ||  " .. y end
        _G[name] = f
    end
    return f
end
local function preview() return table.concat(previewLines, "\n") end
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
FireEvent("PLAYER_LOGIN")
local db, L, W, M, F, d = ns.db, ns.L, ns.Wish, ns.Loot, ns.Farm, ns.data
local NOW = 5000
GetTime = function() NOW = NOW + 0.01 return NOW end
local said = {}
ns.Print = function(t) said[#said + 1] = t end
for _ = 1, 400 do
    if ns.Search.IsReady() then break end
    ns.Search.Build()
    RunTimers(1)
    for _, f in ipairs(FRAMES) do if f.shown and f.scripts.OnUpdate then pcall(f.scripts.OnUpdate, f, 0.05) end end
end
ok(ns.Search.IsReady(), "the index is built")
local function at(t, s) return t:find(s, 1, true) ~= nil end
function GameTooltip:SetItemByID(id) TIPLINES[#TIPLINES + 1] = NAMES[id] or L.UNKNOWN_ITEM:format(id) end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "*")) end
local function tip() return plain(table.concat(TIPLINES, "\n")) end
local function enter(f) wipe(TIPLINES) f.scripts.OnEnter(f) return tip() end
local function tall() -- the lists take their size, as on screen
    for i = 1, #FRAMES do
        local s = FRAMES[i].scripts
        if s.OnShow and s.OnShow == s.OnSizeChanged then FRAMES[i].h = 1200 s.OnShow(FRAMES[i]) end
    end
end
local function npcName(id) return ns.SubjectName({ kind = "npc", id = id }) end
UIParent.w = 1920

-- a rare with loot and known spawns, and two items it gives
local RARE, GIVES = nil, {}
for id, s in pairs(d.npcInfo) do
    if s:match(":4$") and d.npcSpawns[id] and (not RARE or id < RARE) then
        local list = {}
        for _, e in ipairs(ns.GetCreatureLoot(id) or {}) do
            if not e.world and not e.quest and NAMES[e.id] and #list < 2 then list[#list + 1] = e.id end
        end
        if #list == 2 then RARE, GIVES = id, list end
    end
end
ok(RARE ~= nil, "a rare that gives two items: " .. tostring(RARE))
local function follow(id) NOW = NOW + 1 W.Toggle(id) RunTimers(1) end

-- the map: a square of 20000 yards on zone 1429, one of 200 on zone 1
CreateVector2D = function(x, y) return { x = x, y = y } end
C_Map.GetMapPosFromWorldPos = function(_, v, ui)
    return ui or 1429, { GetXY = function() return (v.x + 20000) / 40000, (v.y + 20000) / 40000 end }
end
C_Map.GetMapInfo = function(m) return { mapID = m, mapType = 3, name = "Zone" .. m } end
local canvas = CreateFrame("Frame", nil, UIParent)
local mapId = 1429
WorldMapFrame = CreateFrame("Frame", nil, UIParent)
WorldMapFrame.ScrollContainer = { Child = canvas }
WorldMapFrame.GetMapID = function() return mapId end
WorldMapFrame.SetMapID = function(_, m) mapId = m end
WorldMapFrame.shown = true
local function pins(traced)
    local out = {}
    for _, f in ipairs(FRAMES) do
        if f.parent == canvas and f.giver and f.shown and (f.traced == true) == (traced == true) then out[#out + 1] = f end
    end
    return out
end

local BOSS -- one of a dungeon: no way there, its instance's page
for id in pairs(d.npcInfo) do
    if not ns.Guide.Has("npc", id) and ns.PlaceOf("npc", id) and ns.GetCreatureLoot(id) and (not BOSS or id < BOSS) then BOSS = id end
end
ok(BOSS ~= nil, "a creature of an instance: " .. tostring(BOSS))
IsAltKeyDown = function() return ALT == true end
ns.OpenWindow({ kind = "npc", id = RARE })
local h = ns.LootPane.header
local function click(b, button) NOW = NOW + 1 b.scripts.OnClick(b, button or "LeftButton") RunTimers(1) end
local STAR = "* "

-- 1. the button on a creature's page --------------------------------------------------------
do
    h.layer.parent.w = 900
    ns.OpenWindow({ kind = "npc", id = RARE })
    h:FitSub()
    ok(h.button:GetText() == L.GO and h.third:IsShown() and h.third:GetText() == L.WISH_FOLLOW and h.second:GetText() == L.ON_MAP,
        "three buttons: " .. tostring(h.third:GetText()))
    ok(h.third.tip == L.WISH_TIP_NPC, "it says what following does")
    said = {}
    click(h.third)
    ok(W.IsNpc(RARE) and type(db.wishNpcs[RARE]) == "number", "followed, since when")
    ok(#said == 1 and said[1] == L.WISH_ADDED_NPC:format(npcName(RARE)), "the chat says it: " .. tostring(said[1]))
    ok(h.third:GetText() == L.WISH_UNFOLLOW, "the button lets it go")
    ok(plain(h.title.text_) == STAR .. npcName(RARE), "a star before its name: " .. plain(h.title.text_))
    ok(next(db.wishlist) == nil and not W.HasFocus(), "no item is followed for it")
    -- narrow: the map's button gives way first, then this one
    local small = {}
    for _, w in ipairs({ 900, 560, 470, 420, 360 }) do
        h.layer.parent.w = w
        h:FitSub()
        small[#small + 1] = (h.second.icon:IsShown() and "m" or "-") .. (h.third.icon:IsShown() and "s" or "-")
        ok(h.third.icon:IsShown() == (h.third:GetText() == ""), "its star or its words, " .. w)
        ok(not h.third.icon:IsShown() or h.second.icon:IsShown(), "the map's first, " .. w)
    end
    ok(small[1] == "--" and small[#small] == "ms", "whole in a wide window, pictures in a narrow one: " .. table.concat(small, " "))
    h.layer.parent.w = 900
    h:FitSub()
    click(h.third)
    ok(not W.IsNpc(RARE) and h.third:GetText() == L.WISH_FOLLOW, "let go")
    ok(plain(h.title.text_) == npcName(RARE), "no star any more")
    -- in an instance: beside "Dungeon"; nobody knows where: alone
    ns.OpenWindow({ kind = "npc", id = BOSS })
    ok(h.button:GetText() == L.PLACE_GO and h.third:GetText() == L.WISH_FOLLOW and not h.second:IsShown(), "in an instance too")
    local lost
    for id in pairs(d.npcInfo) do
        if not ns.Guide.Has("npc", id) and not ns.PlaceOf("npc", id) and ns.GetCreatureLoot(id) and (not lost or id < lost) then lost = id end
    end
    if lost then
        ns.OpenWindow({ kind = "npc", id = lost })
        ok(h.button:GetText() == L.WISH_FOLLOW and not h.third:IsShown(), "nowhere known: the button alone")
        click(h.button)
        ok(W.IsNpc(lost), "and it follows")
        click(h.button)
    end
    -- none on the other pages
    ns.OpenWindow({ kind = "item", id = GIVES[1] })
    ok(not h.third:IsShown() and h.button:GetText() == L.WISH_FOLLOW, "an item's page: its own button")
    ns.OpenWindow({ kind = "place", id = ns.PlaceGroups().dungeon[1].id })
    ok(not h.third:IsShown(), "a dungeon's: none")
    -- the click that follows, on the title
    ns.OpenWindow({ kind = "npc", id = RARE })
    ALT = true
    h.onClick("LeftButton")
    ALT = false
    ok(W.IsNpc(RARE), "Alt-click on its title follows it")
    ok(at(enter(h.titleHit), L.WISH_CLICK_NPC:format(W.ClickText())), "its tooltip says so")
end

-- 2. the maps and the units ------------------------------------------------------------------
do
    ns.RefreshPins()
    local n = ns.Layers.CountOf("npc", RARE) -- (two of its spawns are one point on this wide map)
    ok(n > 1 and #pins() == n, "a star on each of its spawns: " .. #pins() .. " of " .. n)
    local t = enter(pins()[1])
    ok(at(t, npcName(RARE)) and at(t, STAR .. L.WISH_FOLLOWED), "its tooltip: followed: " .. t)
    follow(GIVES[1])
    local seen = 0
    for _, g in ipairs(W.Givers()) do if g.kind == "npc" and g.id == RARE then seen = seen + 1 end end
    ok(seen == 1 and W.Givers()[1].id == RARE, "once, and first, when it gives a followed item too")
    ok(at(enter(pins()[1]), NAMES[GIVES[1]]), "its tooltip then names the item")
    follow(GIVES[1])
    ok(#pins() == n, "the item let go: its own stars stay")
    db.wishPins = false
    ns.RefreshPins()
    ok(#pins() == 0, "the setting hides them")
    db.wishPins = true
    ns.RefreshPins()
    -- the target's star
    TargetFrame = TargetFrame or CreateFrame("Frame", "TargetFrame", UIParent)
    UnitExists = function(u) return u == "target" end
    local unit = RARE
    UnitGUID = function() return "Creature-0-1-2-3-" .. unit .. "-00001" end
    local function star()
        FireEvent("PLAYER_TARGET_CHANGED")
        for _, f in ipairs(FRAMES) do if f.parent == TargetFrame and f.shown then return true end end
        return false
    end
    ok(star(), "a star on the target")
    unit = BOSS
    ok(not star(), "none on another creature")
    unit = RARE
    db.wishMarks = false
    ok(not star(), "nor when the setting is off")
    db.wishMarks = true
end

-- 3. the Followed tab --------------------------------------------------------------------------
do
    ns.ShowMain("wish")
    RunTimers(1)
    tall()
    local P = ns.MainPane("wish")
    local function nav(key) for _, i in ipairs(P.NavItems()) do if i.key == key then return i end end end
    local function rows()
        local out = {}
        for _, f in ipairs(FRAMES) do if f.entry and f.rate and f.shown then out[#out + 1] = f end end
        return out
    end
    local function row(id) for _, r in ipairs(rows()) do if r.entry.npc == id then return r end end end
    ok(P.header.title.text_ == L.TAB_WISH and at(P.header.sub.text_, "1 monstre suivi"), "its page: " .. tostring(P.header.sub.text_))
    ok(nav("all").text == L.WISH_ALL:format(1) and nav("npcs").text == L.WISH_NPCS:format(1), "the left column counts it")
    local r = row(RARE)
    ok(r and r.name.text_ == npcName(RARE), "a row for it")
    ok(r and at(plain(r.line1.text_), "Niveau") and r.go.shown and r.go:GetText() == L.GO, "its level, where, Go there: " .. plain(r and r.line1.text_))
    local t = enter(r)
    for piece in plain(r.line1.text_):gmatch("[^\194\183]+") do
        piece = piece:match("^%s*(.-)%s*$")
        ok(piece == "" or at(t, piece), "its tooltip has all it says: " .. piece)
    end
    ok(at(t, L.WISH_TIP_RIGHT_NPC) and at(t, L.WISH_TIP_ALT:format(W.ClickText())), "and what its clicks do")
    -- its clicks
    r.scripts.OnClick(r, "RightButton")
    ok(entry(L.WISH_FOLLOW).is() == true and entry(L.GO) and entry(L.ON_MAP), "right-click: its menu")
    local went
    local realGo = ns.Guide.Go
    ns.Guide.Go = function(kind, id) went = kind .. id end
    r.go.scripts.OnClick(r.go)
    ok(went == "npc" .. RARE, "Go there")
    went = nil
    CTRL = true
    r.scripts.OnClick(r, "LeftButton")
    CTRL = false
    ok(went == "npc" .. RARE, "Ctrl-click too")
    ns.Guide.Go = realGo
    r.scripts.OnClick(r, "LeftButton")
    ok(ns.IsMainShowing("loot") and M.Subject().id == RARE, "a click: its page")
    -- with items: after them, and alone from the left column
    follow(GIVES[1])
    follow(GIVES[2])
    W.ToggleNpc(BOSS)
    RunTimers(1)
    ns.ShowMain("wish")
    RunTimers(1)
    local all = rows()
    ok(#all == 4 and all[1].entry.item and all[2].entry.item and row(RARE) and row(BOSS), "two items and two creatures: " .. #all)
    ok(at(P.header.sub.text_, "2 objets et 2 monstres suivis"), "the subtitle counts both: " .. P.header.sub.text_)
    ok(nav("all").text == L.WISH_ALL:format(4), "so does the left column")
    ok(row(BOSS).go:GetText() == L.PLACE_GO, "the one of an instance: its page")
    P.OnNav("npcs")
    ok(#rows() == 2 and rows()[1].entry.npc and rows()[2].entry.npc and nav("npcs").active, "the creatures alone")
    ok(at(P.header.sub.text_, "2 monstres suivis"), "counted: " .. P.header.sub.text_)
    -- a row used for a creature, then for an item: its icon again
    P.OnNav("all")
    for _, x in ipairs(rows()) do
        ok((x.entry.item ~= nil) == (x.icon.portraitKey == nil) or x.entry.npc ~= nil, "each its own icon")
        ok(x.entry.npc or x.icon.w == 30, "an item's icon has its size")
    end
    -- the sorts
    for _, m in ipairs({ "near", "name", "quality", "type", "added" }) do
        db.wishSort = m
        P.OnNav("all")
        P.OnNav("npcs")
        ok(#rows() == 2, "sorted by " .. m)
    end
    db.wishSort = "added"
    db.wishNpcs[RARE], db.wishNpcs[BOSS] = 10, 20
    P.OnNav("npcs")
    ok(rows()[1].entry.npc == BOSS, "the last one followed first")
    db.wishSort = nil
    -- the page's filter
    P.header.filter.onText(npcName(RARE))
    ok(#rows() == 1 and row(RARE), "the filter finds it by name")
    P.header.filter.onText("zzzz")
    local said1
    for _, f in ipairs(FRAMES) do if f.text_ == L.FILTER_NONE:format("zzzz") then said1 = true end end
    ok(#rows() == 0, "or finds nothing")
    P.header.filter.onText("")
    -- the last one let go: the whole page again
    W.ToggleNpc(BOSS)
    ALT = true
    P.OnNav("npcs")
    r = row(RARE)
    NOW = NOW + 1
    r.scripts.OnClick(r, "LeftButton")
    ALT = false
    RunTimers(1)
    ok(not W.IsNpc(RARE) and not nav("npcs") and nav("all").active and #rows() == 2, "none left: the items alone")
    follow(GIVES[1])
    follow(GIVES[2])
    RunTimers(1)
    ok(#rows() == 0 and P.header.sub.text_ == "", "nothing followed: the page says how")
end

-- 4. the rares' star ------------------------------------------------------------------------------
do
    ns.ShowMain("rares")
    RunTimers(1)
    local P = ns.MainPane("rares")
    local function cards()
        local out = {}
        for _, f in ipairs(FRAMES) do if f.entry and f.entry.npc and f.rank and f.shown then out[#out + 1] = f end end
        return out
    end
    P.OnNav("m0")
    local c
    for _, x in ipairs(cards()) do if x.entry.npc == RARE then c = x end end
    if not c then P.OnNav("m1") for _, x in ipairs(cards()) do if x.entry.npc == RARE then c = x end end end
    ok(c and c.follow and not c.follow.on, "its card, its star in grey")
    ok(at(enter(c.follow), L.WISH_TIP_NPC), "what it does")
    click(c.follow)
    ok(W.IsNpc(RARE) and c.follow.on, "a click: followed, in gold")
    ok(at(enter(c), STAR .. npcName(RARE)), "its card's tooltip has the star")
    ok(at(enter(c), L.WISH_CLICK_NPC:format(W.ClickText())), "and the other way to follow")
    ALT = true
    click(c)
    ALT = false
    ok(not W.IsNpc(RARE) and not c.follow.on, "Alt-click on the card: let go")
    click(c, "RightButton")
    ok(ns.IsMainShowing("rares"), "a plain right-click does nothing")
end

-- 5. the left column of the loot, the lists, the search ----------------------------------------------
do
    W.ToggleNpc(RARE)
    ns.OpenWindow({ kind = "npc", id = RARE })
    local P = ns.LootPane
    local function nav(key) for _, i in ipairs(P.NavItems()) do if i.key == key then return i end end end
    ok(nav("nav:npcs") and nav("nav:npcs").text == L.NAV_WISH_NPCS and nav("n:" .. RARE) and nav("n:" .. RARE).active, "a section of its own, it is lit")
    P.OnNav("nav:npcs")
    ok(not nav("n:" .. RARE) and at(nav("nav:npcs").text, "(1)"), "folded: how many")
    P.OnNav("nav:npcs")
    ns.OpenWindow({ kind = "item", id = GIVES[1] })
    P.OnNav("n:" .. RARE)
    ok(M.Subject().kind == "npc" and M.Subject().id == RARE, "a click: its page")
    -- on the item's page: a star before its name among the sources
    ns.OpenWindow({ kind = "item", id = GIVES[1] })
    tall()
    local r
    for _, f in ipairs(FRAMES) do
        if f.shown and f.item and f.item.kind == "source" and f.item.src.id == RARE and f.text then r = f end
    end
    ok(r and plain(r.text.text_):sub(1, 2) == STAR, "a star on the source's row: " .. plain(r and r.text.text_))
    if r then
        ok(at(enter(r), STAR .. npcName(RARE)) and at(tip(), L.WISH_CLICK_NPC:format(W.ClickText())), "its tooltip too")
        ALT = true
        click(r)
        ALT = false
        ok(not W.IsNpc(RARE) and M.Subject().kind == "item", "Alt-click lets it go, the page stays")
    end
end

-- 6. the settings kept --------------------------------------------------------------------------------
do
    local x = { wishlist = { [1] = 1 }, wishNpcs = "bad" }
    W.Check(x)
    ok(type(x.wishNpcs) == "table" and x.wishlist[1] == 1, "a damaged setting is made again")
    x = { wishNpcs = { [RARE] = 12 } }
    W.Check(x)
    ok(x.wishNpcs[RARE] == 12, "kept from one session to the next")
end

-- 7. the texts -----------------------------------------------------------------------------------------
do
    local keys = { "TAB_WISH", "WISH_TIP_NPC", "WISH_ADDED_NPC", "WISH_REMOVED_NPC", "WISH_CLICK_NPC", "NAV_WISH_NPCS",
        "WISH_NPCS", "WISH_GROUP_NPCS", "WISH_SUB_BOTH", "WISH_SUB_NPCS", "WISH_SUB_NPCS1", "WISH_NONE", "WISH_TIP_RIGHT_NPC",
        "SET_WISH_MARKS_DESC", "SET_WISH_PINS_DESC" }
    local fr, en = {}, {}
    ns.ApplyLanguage("enUS") for _, k in ipairs(keys) do en[k] = L[k] end
    ns.ApplyLanguage("frFR") for _, k in ipairs(keys) do fr[k] = L[k] end
    for _, k in ipairs(keys) do
        ok(fr[k] and en[k] and fr[k] ~= en[k], "text in both languages: " .. k)
        ok(select(2, (fr[k] or ""):gsub("%%[sd]", "")) == select(2, (en[k] or ""):gsub("%%[sd]", "")), "the same blanks: " .. k)
        ok(not at(fr[k] or "", " \226\128\148 ") and not at(en[k] or "", " \226\128\148 "), "no dash in the middle: " .. k)
    end
end
print(("BATCH 20 PASS %d   FAIL %d"):format(pass, fail))
ns.ErrorReport()
