-- Fifteenth batch: the creatures the data has no name for, the auction
-- house's price in the farm windows, how long a creature takes to come back.
local NAME = "LootTrailForever_Dev"
_G[NAME .. "DB"] = { settingsVersion = 6, language = "frFR", wishlist = {}, learnNames = true }
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local tickers, asked, answers = {}, {}, {}
C_Timer.NewTicker = function(_, fn)
    local t = { fn = fn }
    function t.Cancel() t.off = true end
    tickers[#tickers + 1] = t
    return t
end
local clock = 1000
function GetTime() return clock end
function UnitAffectingCombat() return false end
C_TooltipInfo = { GetHyperlink = function(link)
    local id = tonumber(link:match("0%-(%d+)%-0000000000$"))
    asked[#asked + 1] = id
    return answers[id] and { lines = { { leftText = answers[id] } } } or nil
end }
BAGS = {}
C_Item.GetItemCount = function(id) return BAGS[id] or 0 end
GetItemCount = C_Item.GetItemCount
local ns = LoadAddon(NAME)
FireEvent("ADDON_LOADED", NAME)
NAMES = ns.data.itemNames
local db, L, M, F = ns.db, ns.L, ns.Loot, ns.Farm

-- 1. names ----------------------------------------------------------------------------
-- (the data finds names as it goes: two creatures lose theirs here, there are always some)
for _, id in ipairs({ 259866, 269090 }) do ns.data.creatureNames[id] = nil end
local none = ns.NamelessCreatures()
local set, raids = {}, 0
for _, id in ipairs(none) do
    set[id] = true
    if ns.data.creatureNames[id] then ok(false, "has a name: " .. id) end
end
ok(#none >= 2 and #none <= 65 and set[259866] and set[269090], "the nameless: " .. #none)
local someone, other = 259866, none[1] == 259866 and none[2] or none[1]
local function found(q)
    local r, n = ns.Search.Find(q), 0
    for _, x in ipairs(r) do if x.kind == "npc" and x.id == someone then n = n + 1 end end
    return n
end
ok(found("Gardien du Tumulus") == 0, "not found before the game names it")
answers[someone] = "Gardien du Tumulus Brisé"
wipe(asked)
local first = #tickers + 1
ns.StartLearningNames()
ok(#tickers >= first and ns.IsLearningNames(), "the learning starts")
for _ = 1, 40 * #none do
    clock = clock + 1
    tickers[first].fn()
    if db.npcNames[someone] then break end
end
ok(set[asked[1]], "the nameless are asked first: " .. tostring(asked[1]))
ok(db.npcNames[someone] == answers[someone], "the game's name is kept")
ok(ns.SubjectName({ kind = "npc", id = someone }) == answers[someone], "and shown")
ok(found("gardien du tumulus") == 1, "found by it, once: " .. found("gardien du tumulus"))
ok(found("brise") == 1, "accents or not")
ok(#(ns.Search.Find("Monstre n°")) == 0, "a number is no name to find")
do
    local known, total = ns.NameProgress()
    local n = #none
    for _ in pairs(ns.data.creatureNames) do n = n - 1 end
    local english = 0
    for _ in pairs(ns.data.creatureNames) do english = english + 1 end
    ok(total == english + #none and known >= 1, "the count has them: " .. known .. " / " .. total)
    db.npcNamesMissing[other] = 1
    local text = ns.NamesListText("npc", 5000)
    ok(text and text:find("#" .. other .. " ?", 1, true), "one without an answer: listed without a name")
end
ns.StopLearningNames()
-- another database names it too: one result all the same
do
    local real = ns.Sources.Names
    ns.Sources.Names = function(kind) return kind == "npc" and { [someone] = "Barrow Warden" } or real(kind) end
    ok(found("gardien du tumulus") == 1 and found("barrow warden") == 1, "another database's name: once too")
    ns.Sources.Names = real
end

-- 2. the auction house ------------------------------------------------------------------
local cloth, boar = 2589, 113
do
    ok(ns.AuctionPrice(cloth) == nil, "no Auctionator: no price")
    Auctionator = {}
    ok(ns.AuctionPrice(cloth) == nil, "still loading: no price")
    local who
    local prices = { [cloth] = 1234 }
    Auctionator.API = { v1 = { GetAuctionPriceByItemID = function(caller, id)
        who = caller
        if id == 1 then error("no") end
        return prices[id]
    end } }
    ok(ns.AuctionPrice(cloth) == 1234 and who == "LootTrailForever", "its price")
    ok(ns.AuctionPrice(2592) == nil and ns.AuctionPrice(1) == nil, "never seen, or an error: none")
    local seen = {}
    for _, k in ipairs(F.COLUMNS) do seen[k] = true end
    ok(#F.COLUMNS == 20 and seen.auction and seen.auctionvalue, "two more columns: " .. #F.COLUMNS)
    for _, k in ipairs({ "auction", "auctionvalue" }) do
        for _, loc in ipairs({ "", "_TIP" }) do
            ok(L["FARM_COL_" .. k:upper() .. loc] and L["FARM_COL_" .. k:upper() .. loc] ~= "", k .. loc .. ": its words")
        end
        ok(not F.Shown(k), k .. ": hidden until asked for")
    end
    ns.Wish.Toggle(cloth)
    ns.Wish.Toggle(2592)
    BAGS[cloth] = 3
    F.SetShown("auction", true)
    F.SetShown("auctionvalue", true)
    F.Open(1)
    FireEvent("BAG_UPDATE_DELAYED")
    RunTimers(3)
    local function texts(id)
        for _, r in ipairs(F.rows or {}) do if r.id == id then return r.texts end end
        for _, f in ipairs(FRAMES) do
            if type(f.item) == "table" and f.item.id == id and f.item.texts and f.cells then return f.item.texts end
        end
    end
    local t = texts(cloth)
    ok(t and t.auction == "1234c" and t.auctionvalue == "3702c", "one, then the three: " .. tostring(t and t.auction)
        .. " " .. tostring(t and t.auctionvalue))
    t = texts(2592)
    ok(t and t.auction == "" and t.auctionvalue == "", "never seen: empty")
    prices[cloth] = 2000
    FireEvent("AUCTION_HOUSE_CLOSED")
    RunTimers(2)
    t = texts(cloth)
    ok(t and t.auction == "2000c", "the auction house left: its new price " .. tostring(t and t.auction))
end

-- 3. coming back --------------------------------------------------------------------------
do
    local d = ns.data.respawns
    local n = 0
    for id, v in pairs(d) do
        n = n + 1
        local text = ns.RespawnText(id)
        if not text or text:find("^0") or text:find("%%") then ok(false, id .. ": " .. tostring(text)) end
    end
    ok(n > 2500, "creatures with a time: " .. n)
    local said = {}
    local function says(v, want)
        d[-1] = v
        local got = ns.RespawnText(-1)
        ok(got == want, tostring(v) .. ": " .. tostring(got) .. ", expected " .. want)
        d[-1] = nil
    end
    says(300, "5 min")
    says(275, "5 min")
    says("240:360", "4 à 6 min")
    says("1800:5400", "30 à 90 min")
    says(3600, "1 h")
    says("5400:9000", "1,5 à 2,5 h")
    says("115200:172800", "32 à 48 h")
    says("172800:345600", "2 à 4 jours")
    ok(ns.RespawnText(someone) == nil and ns.RespawnText(646) == nil, "Forever's own, or a dungeon's: none")
    M.SetSubject({ kind = "npc", id = boar })
    local rows = M.Rows()
    local want = L.RESPAWN:format(ns.RespawnText(boar))
    ok(rows[1].kind == "note" and rows[1].text == want, "first on its page: " .. tostring(rows[1].text))
    ok(want:find("Classic", 1, true), "said to be Classic's")
    local times = 0
    for _, r in ipairs(rows) do if r.text == want then times = times + 1 end end
    ok(times == 1, "once")
    M.SetSubject({ kind = "npc", id = someone })
    for _, r in ipairs(M.Rows()) do
        ok(not (r.text and r.text:find("Réapparition", 1, true)), "nothing said when it is not known")
    end
    M.SetSubject({ kind = "item", id = cloth })
    for _, r in ipairs(M.Rows()) do
        ok(not (r.text and r.text:find("Réapparition", 1, true)), "nor on an item's page")
    end
end
ns.ErrorReport()
print(("tests15: %d passed, %d failed"):format(pass, fail))
