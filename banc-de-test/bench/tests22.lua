-- Twenty-second batch: the map's farming kinds (pools, pockets, skins, cloth),
-- the colors by difficulty. The start is tests21's: the maps' layers, the Map tab
-- (MapPane.lua), the small window on the world map (MapWindow.lua), the
-- chests' locks (Locks.lua), the lists that hold creatures and chests.
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 6, language = "frFR", wishlist = {}, learnNames = false, wishTarget = false,
    farmLists = { { key = "l1", name = "Ancienne", items = { [2589] = true }, on = true },
        { key = "l2", name = "Pas active", items = { [2589] = true } } } }
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local shownMenu
local function menuRoot()
    shownMenu = {}
    local root = {}
    function root:CreateTitle(t) shownMenu.title = t end
    function root:CreateDivider() end
    function root:CreateCheckbox(t, is, set) shownMenu[#shownMenu + 1] = { text = t, is = is, set = set } end
    function root:CreateRadio(t, is, set, data)
        shownMenu[#shownMenu + 1] = { text = t, is = function() return is(data) end, set = function() return set(data) end }
    end
    function root:CreateButton(t, fn) shownMenu[#shownMenu + 1] = { text = t, set = fn } end
    return root
end
MenuUtil = { CreateContextMenu = function(owner, fn) fn(owner, menuRoot()) end }
local function entry(text)
    for _, m in ipairs(shownMenu or {}) do if m.text == text then return m end end
end
C_Item.GetItemCount = function() return 0 end
C_Item.GetItemQualityByID = function() return 1 end
C_Item.GetItemIconByID = function(id) return id end
local LOCKPICK, HERB, MINE, SKIN, FISH = 100, 0, 65, 155, 60
local LEVEL = 34
UnitLevel = function() return LEVEL end
UnitClass = function() return "Voleur", "ROGUE" end
C_SkillInfo = {
    GetNumSkillLines = function() return 5 end,
    GetSkillLineInfoByID = function(line)
        local r = line == 633 and LOCKPICK or line == 393 and SKIN or line == 356 and FISH or line == 186 and MINE or line == 182 and HERB
        return r and r > 0 and { rank = r, modifier = 0, maxRank = 300 } or nil
    end,
}
-- the map: a square of 40000 yards, whatever its number; world points as is
CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function() return x, y end } end
C_Map.GetMapPosFromWorldPos = function(_, v, ui)
    return ui or 1429, { GetXY = function() return (v.x + 20000) / 40000, (v.y + 20000) / 40000 end }
end
C_Map.GetWorldPosFromMapPos = nil
C_Map.GetMapInfo = function(m) return { mapID = m, mapType = 3, name = "Zone" .. m } end
C_Map.GetBestMapForUnit = function() return 1437 end

local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
local canvas = CreateFrame("Frame", nil, UIParent)
canvas.w, canvas.h = 1000, 1000
local mapId, zoom = 1437, 1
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
FireEvent("PLAYER_LOGIN")
local db, L, W, Y, d = ns.db, ns.L, ns.Wish, ns.Layers, ns.data
local NOW = 5000
GetTime = function() NOW = NOW + 0.01 return NOW end
ns.Print = function() end
local function at(t, s) return t:find(s, 1, true) ~= nil end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "*")) end
local function tip() return plain(table.concat(TIPLINES, "\n")) end
function GameTooltip:SetItemByID(id) TIPLINES[#TIPLINES + 1] = NAMES[id] or "?" end

local function enter(f) wipe(TIPLINES) f.scripts.OnEnter(f) return tip() end
local function click(f, button) NOW = NOW + 1 f.scripts.OnClick(f, button or "LeftButton") RunTimers(1) end
local function frames(n, stop)
    for i = 1, n do
        RunTimers(1)
        for _, f in ipairs(FRAMES) do
            if f.shown and f.scripts.OnUpdate and not f.parent then f.scripts.OnUpdate(f, 0.02) end
        end
        if stop and stop() then return i end
    end
end
UIParent.w = 1920
Minimap.GetZoom = function() return 0 end
Minimap.w, Minimap.h = 140, 140
IsIndoors = function() return false end
GetCVar = function() return "0" end
WorldMapFrame:Show()
local clock = os.clock
if not ns.Search.IsIndexed() then
    ok(select(2, Y.GoodNpcs("cloth", 2589)) == false, "the sources are not read yet: it says so")
    frames(60000, function() return ns.Search.IsIndexed() end)
end
ok(ns.Search.IsIndexed(), "the sources are read")
local function has(list, id) for _, s in ipairs(list) do if s.id == id then return s end end end
local function ids(key) local t = {} for _, e in ipairs(Y.Entries(key)) do t[e.id] = e end return t end

-- 1. the steps ----------------------------------------------------------------------------------------------
do
    local function step(which, need) return ns.SkillStep(which, need) end
    ok(step("pick", 101) == 1 and step("pick", 100) == 2 and step("pick", 76) == 2 and step("pick", 75) == 3
        and step("pick", 51) == 3 and step("pick", 50) == 4 and step("pick", 1) == 4, "the professions' colors")
    LOCKPICK = 101
    FireEvent("SKILL_LINES_CHANGED")
    ok(step("pick", 1) == 5, "grey 100 above")
    LOCKPICK = 100
    FireEvent("SKILL_LINES_CHANGED")
    ok(ns.SkinNeed(5) == 1 and ns.SkinNeed(15) == 50 and ns.SkinNeed(20) == 100 and ns.SkinNeed(31) == 155, "the skinning asked for")
    ok(ns.LevelStep(39) == 1 and ns.LevelStep(37) == 2 and ns.LevelStep(34) == 3 and ns.LevelStep(28) == 4 and ns.LevelStep(20) == 5,
        "a creature's level next to the player's")
end

-- 2. pockets ------------------------------------------------------------------------------------------------
do
    local all = Y.GoodNpcs("pick", 16883, true)
    ok(#all > 100, "the worn junkbox: " .. #all .. " creatures")
    local n = #Y.Entries("pick")
    ok(n > 400, "every box: " .. n)
    for _, s in ipairs(all) do
        local loot = d.pickpocket[tonumber(d.npcPickpocket[s.id])]
        if loot and not (";" .. loot):find(";16883:", 1, true) then ok(false, "no such box in the pocket of " .. s.id) break end
    end
    Y.Put("pick", "can", true)
    local e = ids("pick")
    local heavy = Y.GoodNpcs("pick", 16885)
    ok(#heavy == 0 and #Y.GoodNpcs("pick", 16883) > 0, "what I can open: not the heavy ones at 100")
    Y.Put("pick", "can", nil)
    Y.Put("pick", "gain", true)
    ok(#Y.GoodNpcs("pick", 16883) > 0 and #Y.GoodNpcs("pick", 16882) > 0 and #Y.GoodNpcs("pick", 16884) == 0, "what raises my lockpicking")
    Y.Put("pick", "gain", nil)
    Y.PutIn("pick", "off", "other", false)
    local more = #Y.Entries("pick")
    ok(more > n, "the other pockets when ticked: " .. more)
    Y.PutIn("pick", "off", "other", true)
    Y.Put("pick", "diff", true)
    local hex
    for _, x in ipairs(Y.Entries("pick")) do if #x.lines == 1 and x.lines[1].line.id == 16885 then hex = x.color end end
    ok(hex == ns.STEP_COLORS[1], "red: a box out of reach")
    Y.Put("pick", "diff", nil)
end

-- 3. skins --------------------------------------------------------------------------------------------------
do
    Y.Put("skin", "can", true)
    local bad, n = nil, 0
    for _, e in ipairs(Y.Entries("skin")) do
        n = n + 1
        local info = ns.NpcInfo(e.id)
        if info and ns.SkinNeed(info.max) > 155 then bad = e.id end
    end
    ok(n > 100 and not bad, "only what 155 skins: " .. n)
    Y.Put("skin", "gain", true)
    local low
    for _, e in ipairs(Y.Entries("skin")) do
        local info = ns.NpcInfo(e.id)
        if info and ns.SkinNeed(info.max) <= 55 then low = e.id end
    end
    ok(not low and #Y.Entries("skin") < n, "and what still teaches")
    Y.Put("skin", "can", nil)
    Y.Put("skin", "gain", nil)
    Y.Put("skin", "lo", 30)
    Y.Put("skin", "hi", 35)
    local out
    for _, e in ipairs(Y.Entries("skin")) do
        local info = ns.NpcInfo(e.id)
        if info.max < 30 or info.min > 35 then out = e.id end
    end
    ok(not out and #Y.Entries("skin") > 20, "beasts of 30 to 35")
    Y.Put("skin", "lo", nil)
    Y.Put("skin", "hi", nil)
    ok(plain(ns.SkinText(31, 32)) == L.NEED_SKIN:format(L.LEVEL_RANGE:format(155, 160)), "Skinning 155 to 160")
end

-- 4. cloth --------------------------------------------------------------------------------------------------
do
    local n = #Y.GoodNpcs("cloth", 4306)
    ok(n > 100, "silk: " .. n)
    local low
    for _, s in ipairs(Y.GoodNpcs("cloth", 4306)) do if s.p < 0.1 then low = s.id end end
    ok(not low, "from 10 % up")
    Y.Put("cloth", "near", true)
    local far
    for _, e in ipairs(Y.Entries("cloth")) do
        local step = ns.LevelStep(ns.NpcInfo(e.id).max)
        if step == 1 or step == 5 then far = e.id end
    end
    ok(not far and #Y.Entries("cloth") > 50, "about my level")
    local before = #Y.Entries("cloth")
    Y.Put("cloth", "noElite", true)
    local elite
    for _, e in ipairs(Y.Entries("cloth")) do local r = ns.NpcInfo(e.id).rank if r >= 1 and r <= 3 then elite = e.id end end
    ok(not elite and #Y.Entries("cloth") <= before, "no elites")
    LEVEL = 60
    FireEvent("PLAYER_LEVEL_UP", 60)
    RunTimers(2)
    local seen
    for _, e in ipairs(Y.Entries("cloth")) do if ns.NpcInfo(e.id).max < 45 then seen = e.id end end
    ok(not seen, "read again when the player levels")
    LEVEL = 34
    Y.Put("cloth", "near", nil)
    Y.Put("cloth", "noElite", nil)
end

-- 5. pools --------------------------------------------------------------------------------------------------
do
    ok(#Y.Entries("fish") > 15, "the pools")
    Y.Put("fish", "can", true)
    local far
    for _, e in ipairs(Y.Entries("fish")) do if (ns.NeedLevel(e.id) or 0) > 60 then far = e.id end end
    ok(not far, "where 60 can fish")
    Y.Put("fish", "can", nil)
    ok(at(plain(ns.LockText(180682)), "Pêche"), "its level said: " .. plain(ns.LockText(180682)))
end

-- 6. saved, put right ---------------------------------------------------------------------------------------
do
    local s = Y.Clean({ near = true, noElite = 1, diff = true, noGrey = true, bad = 1 })
    ok(s.near and s.noElite and s.diff and s.noGrey and s.bad == nil, "the new settings are kept")
end

-- 7. the page and the small window --------------------------------------------------------------------------
do
    local pane
    for _, k in ipairs({ "fish", "pick", "skin", "cloth", "chest", "mining", "rare", "mob" }) do
        ns.OpenMapPane(k)
        RunTimers(1)
        pane = ns.MainPane("map")
        ok(pane.header.title:GetText() == L["MAP_KIND_" .. k:upper()], "the page of " .. k)
        local boxes, rows = {}, {}
        for _, f in ipairs(FRAMES) do
            if f.shown and f.key and f.label and f.fillTip then boxes[f.key] = f end
            if f.shown and f.d and f.swatch and f.d.key then rows[f.d.key] = f end
        end
        ok(boxes.diff, k .. ": color by difficulty")
        ok((boxes.grey ~= nil) == (k == "fish" or k == "chest" or k == "mining"), k .. ": the greyed ones where one opens")
        if Y.GOODS[k] then
            ok(boxes.near and boxes.noElite, k .. ": the creatures' boxes")
            ok((boxes.can ~= nil) == (k ~= "cloth"), k .. ": what I can")
            ok(at(enter(boxes.near), L.MAP_NEAR_TIP), k .. ": said in a tooltip")
        end
        if k == "pick" then
            ok(rows[16883] and rows.other and rows[16883].check:GetChecked() and not rows.other.check:GetChecked(), "a box each")
            ok(at(plain(rows[16883].sub:GetText()), "70"), "with its lockpicking: " .. plain(rows[16883].sub:GetText()))
            rows.other.d.click(rows.other, "LeftButton")
            ok(not Y.Get("pick", "off").other, "a click ticks it")
            Y.PutIn("pick", "off", "other", true)
        elseif k == "cloth" then
            ok(rows[2589] and rows[14047], "each cloth")
        elseif k == "skin" then
            ok(rows[4304] and rows[2318], "each skin")
        end
    end
    ns.HideMain()
    local win = _G.LootTrailForeverMapWindow
    if not win.shown then click(_G.LootTrailForeverMapButton) end
    RunTimers(1)
    local function lines()
        local t = {}
        for _, f in ipairs(FRAMES) do if f.parent == win and f.key and f.shown then t[f.key] = f end end
        return t
    end
    local t = lines()
    ok(t.pick and t.skin and t.fish and t.cloth, "the small window: the skills the character has")
    SKIN = 0
    FireEvent("SKILL_LINES_CHANGED")
    RunTimers(1)
    ok(not lines().skin, "not those he lacks")
    Y.SetOn("skin", true)
    RunTimers(1)
    ok(lines().skin, "unless ticked")
    Y.SetOn("skin", false)
    SKIN = 155
    FireEvent("SKILL_LINES_CHANGED")
end

-- 8. how long ------------------------------------------------------------------------------------------------
do
    for _, k in ipairs({ "chest", "rare", "pick", "skin", "cloth" }) do
        ns.Layers.Changed()
        local t0 = clock()
        local e = Y.Entries(k)
        local t1 = clock()
        local c = Y.Count(k)
        local t2 = clock()
        Y.SetOn(k, true)
        local t3 = clock()
        ns.RefreshPins()
        local t4 = clock()
        Y.SetOn(k, false)
        print(("%s: %d things %.0f ms, %d points counted %.0f ms, drawn %.0f ms"):format(k, #e, (t1 - t0) * 1000, c, (t2 - t1) * 1000, (t4 - t3) * 1000))
    end
end

-- 9. both languages ------------------------------------------------------------------------------------------
do
    local en, fr = {}, {}
    ns.SetLanguage("enUS")
    for k, v in pairs(ns.L) do if type(k) == "string" and (k:match("^MAP_") or k:match("^PIN_") or k:match("^NEED_")) then en[k] = v end end
    ns.SetLanguage("frFR")
    for k, v in pairs(en) do
        ok(ns.L[k] ~= v or k == "MAP_POINTS" or k == "MAP_POINTS1" or k == "PIN_ALSO", "said in French too: " .. k)
    end
end

ok(#(ns.Errors and ns.Errors() or {}) == 0, "no error kept")
ns.ErrorReport()
print("passed " .. pass .. ", failed " .. fail)
