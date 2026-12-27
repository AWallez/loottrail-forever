-- Dump the Loot tab's rows and the tooltip of many creatures (nothing
-- followed, default settings): the same text from 1.15.0 and from Dev.
local name = REG_NAME or "LootTrailForever"
_G[name .. "DB"] = { settingsVersion = 1, collapsed = { world = true, ["h:recent"] = true }, language = "frFR" }
LootFinderForeverDB = LootFinderForeverDB or _G[name .. "DB"] -- 1.15.0 reads the former name
local ns = LoadAddon(name)
FireEvent("ADDON_LOADED", name)
NAMES = ns.data.itemNames
FireEvent("PLAYER_LOGIN")
if ns.ErrorReport then ns.ErrorReport() end
-- what is meant to differ from 1.15.0 since 1.18.0, put back as it was: a
-- single thing said in the singular, and a page of folded sections that opens
-- its first one (tests17 checks both)
local asBefore = function() end
if ns.CountText then
    ns.CountText = function(key, ...) return ns.L[key]:format(...) end
    ns.L.WORLD_TRANCHE1 = ns.L.WORLD_TRANCHE
    asBefore = function()
        for _, r in ipairs(ns.Loot.Rows()) do
            if r.kind == "header" and ns.db.collapsed[r.key] and not ns.Loot.IsCollapsed(r.key) then
                ns.Loot.ToggleSection(r.key)
                return
            end
        end
    end
end
if ns.LockText then ns.LockText = function() end end -- since the map tab, a chest says its lock (tests21)
local ids = {}
for id in pairs(ns.data.creatures) do ids[#ids + 1] = id end
table.sort(ids)
local h, n, sample = 5381, 0, {}
local function add(s)
    s = tostring(s):gsub("LootTrail", "LootFinder"):gsub("loottrail", "lootfinder") -- the name it had in 1.15.0
    n = n + 1
    if n > (FROM or 0) and n <= (TO or 0) then print(s) end
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
end
for i = 1, #ids, 12 do
    local id = ids[i]
    for _, sort in ipairs({ "chance", "quality", "name", "type" }) do
        ns.db.defaultSort = sort
        ns.Loot.SetSubject(nil)
        ns.Loot.SetSubject({ kind = "npc", id = id })
        asBefore()
        for _, r in ipairs(ns.Loot.Rows()) do
            add((r.kind or "item") .. "|" .. tostring(r.key) .. "|" .. tostring(r.text) .. "|" .. tostring(r.id)
                .. "|" .. (r.p and ("%.8f"):format(r.p) or "") .. "|" .. ((r.p and not r.kind) and ns.FormatChance(r.p) or ""))
        end
    end
    ns.db.defaultSort = "chance"
    UNITS.mouseover = { guid = "Creature-0-1-1-1-" .. id .. "-1", name = "X" .. id }
    wipe(TIPLINES)
    TIPCALLS[2](GameTooltip, { guid = UNITS.mouseover.guid })
    for _, l in ipairs(TIPLINES) do add((tostring(l):gsub("|T[^|]*Diamond[^|]*|t", ""))) end -- the blanks that line the names up came with 1.19.0
    if i == 1 then sample = { unpack(TIPLINES) } end
end
print("lines", n, "hash", h)
ns.ErrorReport()
