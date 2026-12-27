-- Seventeenth batch: the tour of the interface. Texts that count one thing,
-- "1 in N" above two thirds, cards in a narrow window, creatures without a
-- known portrait.
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 6, language = "frFR", wishlist = {}, learnNames = false }
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
local L = ns.L

-- 1. counts ------------------------------------------------------------------------------
local KEYS = { "PLACE_MORE", "PLACES_SUB", "PLACES_FOUND", "PLACES_SUB_YOU", "RARES_SUB", "RARES_SUB_YOU",
    "TIP_VENDORS", "TIP_MORE_QUESTS", "SRC_WORLD", "MORE_SOURCES", "MORE_COUNT", "WORLD_COUNT", "WISH_COUNT",
    "SEARCH_N_NPC", "SEARCH_N_PNJ", "SEARCH_N_BOX" }
for _, lang in ipairs({ "enUS", "frFR" }) do
    ns.ApplyLanguage(lang)
    for _, k in ipairs(KEYS) do
        local one, many = ns.CountText(k, 1, 20), ns.CountText(k, 12, 20)
        ok(one:find("1", 1, true) and not one:find("12", 1, true), lang .. " one: " .. one)
        ok(many:find("12", 1, true), lang .. " many: " .. many)
        ok(not one:find("%%"), lang .. " no code left: " .. one)
    end
    ok(not L.WORLD_TRANCHE1:format("1", 1):find("%%"), lang .. " a range's creature")
end
ok(ns.CountText("MORE_COUNT", 1) == "+ 1 autre objet", "one item left: " .. ns.CountText("MORE_COUNT", 1))
ok(ns.CountText("MORE_COUNT", 2) == "+ 2 autres objets", "two: " .. ns.CountText("MORE_COUNT", 2))
ok(ns.CountText("PLACES_FOUND", 0) == "0 lieu de ce nom", "none, in French: " .. ns.CountText("PLACES_FOUND", 0))
ns.ApplyLanguage("enUS")
ok(ns.CountText("PLACES_FOUND", 0) == "0 places of that name", "none, in English: " .. ns.CountText("PLACES_FOUND", 0))
ns.ApplyLanguage("frFR")

-- 2. "1 in N" ----------------------------------------------------------------------------
ns.db.oddsMax = 100
ok(ns.FormatOdds(0.758) == nil, "three in four is not 1 in 1")
ok(ns.FormatOdds(1) == nil, "nor is a sure one worth saying")
ok(ns.FormatOdds(0.6) == L.ODDS:format("2"), "1 in 2 still said: " .. tostring(ns.FormatOdds(0.6)))
ns.db.oddsMax = 20
ok(ns.FormatOdds(0.25) == nil and ns.FormatOdds(0.05) == L.ODDS:format("20"), "the setting still counts")

-- 3. the cards -----------------------------------------------------------------------------
local cols, w = ns.CardColumns(395, 15)
ok(cols == 1 and w == 395, "one column in a narrow window: " .. cols .. ", " .. w)
cols, w = ns.CardColumns(618, 15)
ok(cols == 2 and w == 301, "two in the usual one: " .. cols .. ", " .. w)
cols = ns.CardColumns(1400, 15)
ok(cols == 2, "two in a wide one")

-- 4. a row without a portrait ----------------------------------------------------------------
local list = ns.CreateScrollList(CreateFrame("Frame", nil, UIParent), { rowHeight = 20, rightWidth = 100,
    setRow = function(row, d) ns.RowAsEntry(row, d.icon, d.text, "") end })
list.frame:SetSize(300, 200)
local sized = list.frame.scripts and list.frame.scripts.OnSizeChanged
if sized then sized(list.frame, 300, 200) end
list:SetData({
    { text = "none", icon = function() return false end },
    { text = "one", icon = function(t) t:SetTexture("portrait") t.portraitKey = 7 return true end },
})
local rows = list.rows or {}
ok(#rows >= 2, "two rows: " .. #rows)
if #rows >= 2 then
    local drawn = {} -- the bench's textures do not remember theirs
    for i = 1, 2 do rows[i].icon.SetTexture = function(_, t) drawn[i] = t end end
    list:Refresh()
    ok(rows[1].icon:IsShown() and tostring(drawn[1]):find("QuestionMark", 1, true), "a question mark, not a hole: "
        .. tostring(drawn[1]))
    ok(rows[1].ringed and rows[1].icon.portraitKey == nil, "in its ring, and drawn again when known")
    ok(drawn[2] == "portrait" and rows[2].icon.portraitKey == 7, "a known portrait stays")
end

-- 5. a page never opens empty ------------------------------------------------------------------
local M = ns.Loot
ns.Search.Build()
for _ = 1, 60000 do
    if ns.Search.IsReady() then break end
    for _, f in ipairs(FRAMES) do
        if f.scripts and f.scripts.OnUpdate and f:IsShown() then f.scripts.OnUpdate(f, 0.02) end
    end
end
ok(ns.Search.IsReady(), "the index is ready")
local function kinds()
    local heads, others = 0, 0
    for _, d in ipairs(M.Rows()) do
        if d.kind == "header" then heads = heads + 1 elseif d.kind ~= "note" then others = others + 1 end
    end
    return heads, others
end
ns.db.collapsed["src:craft"] = true
M.SetSubject({ kind = "item", id = 15056 })
local h, o = kinds()
ok(h == 1 and o > 0, "its only section, folded elsewhere, shows open: " .. h .. ", " .. o)
ok(ns.db.collapsed["src:craft"] == true, "the choice kept for the other pages")
M.ToggleSection("src:craft")
h, o = kinds()
ok(h == 1 and o == 0, "a click folds it, and it stays so: " .. h .. ", " .. o)
h, o = kinds()
ok(o == 0 and ns.db.collapsed["src:craft"] == true, "still folded, still kept")
M.ToggleSection("src:craft")
h, o = kinds()
ok(o > 0 and not ns.db.collapsed["src:craft"], "another opens it for good")
-- a page with something to see keeps its folded sections
ns.db.collapsed.world = true
M.SetSubject({ kind = "npc", id = 113 })
M.Rows()
ok(M.IsCollapsed("world"), "the world drops stay folded next to its own loot")

-- 6. the left column: one entry lit --------------------------------------------------------------
ns.Wish.Toggle(15056)
ns.OpenWindow({ kind = "npc", id = 113 })
ns.OpenWindow({ kind = "item", id = 15056 })
local lit = {}
for _, it in ipairs(ns.MainPane("loot").NavItems()) do
    if it.active and it.key:find("^[ws]:") then lit[#lit + 1] = it.key end
end
ok(#lit == 1 and lit[1] == "w:15056", "followed and recent, lit once: " .. table.concat(lit, " "))
ns.Wish.Toggle(15056)
lit = {}
for _, it in ipairs(ns.MainPane("loot").NavItems()) do
    if it.active and it.key:find("^[ws]:") then lit[#lit + 1] = it.key end
end
ok(#lit <= 1, "no longer followed, once at most: " .. table.concat(lit, " "))

print(("tests17: %d passed, %d failed"):format(pass, fail))
