-- Thirty-second batch: LootFinder Forever becomes LootTrail Forever (27/12).
-- What was kept under the former name comes along once, the keys too; the
-- former settings stay as they were.
local pass, fail = 0, 0
local function ok(cond, what)
    if cond then pass = pass + 1 else fail = fail + 1 print("FAIL  " .. what) end
end
local PRINTED = {}
local out = print
local function said(what)
    for _, l in ipairs(PRINTED) do if l:find(what, 1, true) then return true end end
    return false
end
-- the game's keys: two under former actions, one of the player's own
local KEYS, SAVED = {}, 0
GetBindingKey = function(action)
    local o = {}
    for k, a in pairs(KEYS) do if a == action then o[#o + 1] = k end end
    table.sort(o)
    return table.unpack(o)
end
GetBindingAction = function(key) return KEYS[key] or "" end
SetBinding = function(key, action) KEYS[key] = action return true end
SaveBindings = function() SAVED = SAVED + 1 end
GetCurrentBindingSet = function() return 1 end

local function start(name)
    for _, f in ipairs(FRAMES) do f.events = {} end -- the session before is over
    PRINTED = {}
    print = function(...) PRINTED[#PRINTED + 1] = table.concat({ tostring((...)) }, " ") end
    local ns = LoadAddon(name)
    FireEvent("ADDON_LOADED", name)
    NAMES = ns.data.itemNames
    FireEvent("PLAYER_LOGIN")
    RunTimers(6)
    print = out
    return ns, ns.db
end

for _, name in ipairs({ "LootTrailForever", "LootTrailForever_Dev" }) do
    local former = name:gsub("LootTrail", "LootFinder")
    local DB, OLD = name .. "DB", former .. "DB"
    -- a player who comes from the former name
    _G[DB] = nil
    _G[OLD] = { settingsVersion = 6, language = "frFR", learnNames = false, keyAssigned = true, minimapAngle = 77, wishlist = { [2592] = 3 },
        farmLists = { { key = "l1", name = "Tissu", items = { [2592] = true }, off = {}, skip = {}, on = true, only = true } }, farmNext = 1,
        farmGoals = { [2592] = 20 } }
    KEYS, SAVED = { ["ALT-L"] = "LOOTODDS_OPEN", F6 = "LOOTFINDER_FARM", ["CTRL-F6"] = "LOOTFINDER_FARM", F7 = "LOOTFINDER_PAUSE", L = "TOGGLEQUESTLOG" }, 0
    local ns, db = start(name)
    ok(db == _G[DB] and db ~= _G[OLD], name .. ": its own settings, a copy")
    ok(db.minimapAngle == 77 and db.wishlist[2592] == 3 and db.farmGoals[2592] == 20 and ns.Wish.GetList("l1").items[2592] and db.language == "frFR",
        "what the player had came along")
    ok(db.wishlist ~= _G[OLD].wishlist and _G[OLD].tipCreature == nil and _G[OLD].farmLists[1].items[2592], "the former settings: as they were")
    ok(KEYS["ALT-L"] == "LOOTTRAIL_OPEN" and KEYS.F6 == "LOOTTRAIL_FARM" and KEYS["CTRL-F6"] == "LOOTTRAIL_FARM" and KEYS.F7 == "LOOTTRAIL_PAUSE"
        and KEYS.L == "TOGGLEQUESTLOG" and SAVED == 1, "the keys: the same ones, on the same actions")
    ok(said(ns.L.RENAMED) and not said(ns.L.KEY_ASSIGNED:sub(1, 9)), "one line says so")
    -- the next login: its own settings, whatever the former ones say
    db.minimapAngle, _G[OLD].minimapAngle = 120, 5
    ns, db = start(name)
    ok(db.minimapAngle == 120 and not said(ns.L.RENAMED) and SAVED == 1, "the next login: nothing is taken again")
    -- another character, with keys of its own: they move at its login
    KEYS.F9 = "LOOTFINDER_MAP"
    start(name)
    ok(KEYS.F9 == "LOOTTRAIL_MAP" and SAVED == 2, "a character's own keys, later")
    -- a new player: the default settings and the default key
    _G[DB], _G[OLD], KEYS, SAVED = nil, nil, {}, 0
    ns, db = start(name)
    ok(db.minimapAngle == ns.DEFAULTS.minimapAngle and not said(ns.L.RENAMED), "a new player: the defaults, not a word")
    ok(KEYS["ALT-L"] == "LOOTTRAIL_OPEN" and db.keyAssigned and SAVED == 1, "and the default key")
    -- damaged former settings: as a new player
    _G[DB], _G[OLD] = nil, "x"
    ns, db = start(name)
    ok(type(db) == "table" and db.minimapAngle == ns.DEFAULTS.minimapAngle, "former settings that cannot be read: the defaults")
    _G[OLD] = nil
end

-- the command: /loottrail, and nothing of the former names
ok(SLASH_LOOTTRAIL1 == "/loottrail" and SLASH_LOOTTRAIL2 == nil and SlashCmdList.LOOTTRAIL and not SlashCmdList.LOOTFINDER, "one command")
for f, src in pairs(FILES) do
    if not f:find("^Data/") then
        for n, line in ipairs((function() local t = {} for l in src:gmatch("[^\n]*") do t[#t + 1] = l end return t end)()) do
            local l = line:lower()
            if (l:find("lootfinder", 1, true) or l:find("lootodds", 1, true) or l:find("lootorigins", 1, true)) and f ~= "Core.lua" and not line:find("RENAMED", 1, true) then
                ok(false, "the former name: " .. f .. " " .. n)
            end
        end
    end
end
-- a route given by someone still on the former name is read
local ns = start("LootTrailForever")
if ns.Routes.Decode then
    ok(select(2, ns.Routes.Decode("LFR2:x:AAAA")) == ns.L.ROUTE_NEWER and select(2, ns.Routes.Decode("LTR2:x:AAAA")) == ns.L.ROUTE_NEWER, "both ways of starting a route's text")
end
print(("TESTS32 PASS %d   FAIL %d"):format(pass, fail))
