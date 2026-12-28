local ADDON, ns = ...
local L = ns.L

-- The other ways to get an item (docs/plan-sources.md), from
-- Data/Sources.lua: pickpocketing and skinning (by creature), fishing (by
-- area), vendors (with price and stock) and quests (rewards, item given at
-- the start, items asked for); and what a creature is (monster, vendor,
-- quest giver...). Quest titles come from the game in the player's
-- language, the English one standing in.

local GetTitleForQuestID = C_QuestLog and C_QuestLog.GetTitleForQuestID
local RequestLoadQuestByID = C_QuestLog and C_QuestLog.RequestLoadQuestByID

local function split(s, sep)
    local out = {}
    for part in (s or ""):gmatch("[^" .. sep .. "]+") do out[#out + 1] = part end
    return out
end

-- ---------------------------------------------------------------------------
-- Creatures: what they are, pickpocketing, skinning
-- ---------------------------------------------------------------------------

-- "LPSVQ": L loot, P pickpocketing, S skinning, V vendor, Q quest giver.
function ns.NpcRoles(npc)
    return ns.data.npcRoles and ns.data.npcRoles[npc] or ""
end

function ns.NpcHas(npc, role)
    return ns.NpcRoles(npc):find(role, 1, true) ~= nil
end

-- A creature that is not a monster to kill: it sells or gives quests and
-- has no loot of its own.
function ns.IsNpcOnly(npc)
    local r = ns.NpcRoles(npc)
    return (r:find("V", 1, true) or r:find("Q", 1, true)) and not r:find("L", 1, true) and true or false
end

-- "Vendor · Quests" for titles and rows, or nil.
function ns.NpcRoleText(npc)
    local parts = {}
    if ns.NpcHas(npc, "V") then parts[#parts + 1] = L.ROLE_VENDOR end
    if ns.NpcHas(npc, "Q") then parts[#parts + 1] = L.ROLE_QUESTS end
    return #parts > 0 and table.concat(parts, " · ") or nil
end

local lootCache = ns.Recent()
local function decoded(kind, id, str)
    local key = kind .. id
    local v = lootCache.Get(key)
    if v == nil then
        v = str and ns.DecodeLoot(str) or false
        lootCache.Set(key, v)
    end
    return v or nil
end

function ns.GetPickpocketLoot(npc)
    local d = ns.data
    local loot = d.npcPickpocket and d.npcPickpocket[npc]
    return ns.Sources.Merge("pickpocket", npc, loot and decoded("p", loot, d.pickpocket[loot]) or nil)
end

function ns.GetSkinningLoot(npc)
    local d = ns.data
    local loot = d.npcSkinning and d.npcSkinning[npc]
    return ns.Sources.Merge("skinning", npc, loot and decoded("s", loot, d.skinning[loot]) or nil)
end

-- Whether an item can come from a creature's skin: a leather, a hide or a
-- scale. Players' records also count as skinned what was on the next corpse
-- they opened, a cloth or a weapon. classic-db says which (the few things it
-- gives a single kind of skin count there only), the game for Forever's own.
local LEATHER, TRADE = 6, 7 -- the game's subclass and class
local skins -- item -> true, or the only skin that has it
function ns.IsSkin(item, npc)
    local d = ns.data
    if not skins then
        skins = {}
        for loot, str in pairs(d.skinning or {}) do
            for _, e in ipairs(ns.DecodeLoot(str) or {}) do
                skins[e.id] = skins[e.id] == nil and loot or skins[e.id] == loot and loot or true
            end
        end
    end
    local on = skins[item]
    if on == true or (on and npc and d.npcSkinning and d.npcSkinning[npc] == on) then return true end
    local class = ns.ItemClass(item)
    return class.id == TRADE and class.subID == LEATHER
end

-- ---------------------------------------------------------------------------
-- Vendors
-- ---------------------------------------------------------------------------

-- price in copper, count sold at once (or nil)
function ns.ItemPrice(item)
    local s = ns.data.itemPrices and ns.data.itemPrices[item]
    if not s then return nil end
    local price, count = s:match("^(%d+):(%d+)$")
    return tonumber(price), tonumber(count)
end

-- What an item sells for at a vendor (copper): the game's price once it
-- knows the item (Forever may have changed it), else classic-db's.
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local prices = {} -- item -> what the game answered, asked once: a tooltip adds up some 280 of them
function ns.SellPrice(item)
    local price = prices[item]
    if price then return price end
    price = select(11, GetItemInfo(item))
    prices[item] = price
    return price or ns.data.sellPrices and ns.data.sellPrices[item] or 0
end

-- What one last cost at the auction house (copper), as the Auctionator
-- addon saw it, or nil: not installed, or never seen there.
function ns.AuctionPrice(item)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    local read = api and api.GetAuctionPriceByItemID
    if not read then return nil end
    local ok, price = pcall(read, "LootTrailForever", item)
    return ok and tonumber(price) or nil
end

-- How long a creature takes to come back, in words ("5 min", "32 to 48 h"),
-- or nil: Classic's times (Data/Respawns.lua), outside instances only.
function ns.RespawnText(npc)
    local s = ns.data.respawns and ns.data.respawns[npc]
    if not s then return nil end
    local lo, hi = tostring(s):match("^(%d+):?(%d*)$")
    lo = tonumber(lo)
    if not lo then return nil end
    hi = tonumber(hi) or lo
    local unit, size, step = L.TIME_MIN, 60, 1
    if lo >= 172800 then
        unit, size = L.TIME_DAYS, 86400
    elseif lo >= 3600 then
        unit, size, step = L.TIME_HOURS, 3600, 0.5
    end
    local function say(t)
        local n = math.max(step, math.floor(t / size / step + 0.5) * step)
        return (("%g"):format(n):gsub("%.", L.DECIMAL))
    end
    local a, b = say(lo), say(hi)
    return unit:format(a == b and a or L.TIME_RANGE:format(a, b))
end

-- The money a creature or a container drops: low, high (copper), or nil.
local MONEY = { npc = "npcGold", item = "itemMoney" }
function ns.LootMoney(kind, id)
    local t = MONEY[kind] and ns.data[MONEY[kind]]
    local s = t and t[id]
    if not s then return nil end
    local lo, hi = s:match("^(%d+):(%d+)$")
    return tonumber(lo), tonumber(hi)
end

-- Whether classic-db knows a creature (Data/Creatures.lua's npcKnown, ranges
-- of ids, searched by halves).
local known
local function isKnown(id)
    if not known then
        known = {}
        for a, b in (ns.data.npcKnown or ""):gmatch("(%d+)%-?(%d*)") do
            known[#known + 1] = { tonumber(a), tonumber(b) or tonumber(a) }
        end
    end
    local lo, hi = 1, #known
    while lo <= hi do
        local mid = math.floor((lo + hi) / 2)
        local r = known[mid]
        if id < r[1] then
            hi = mid - 1
        elseif id > r[2] then
            lo = mid + 1
        else
            return true
        end
    end
    return false
end

ns.NpcKnown = isKnown

-- What the data says of a creature's loot: "loot" (it has some), "money"
-- (only money), "none" (classic-db knows it and gives it no loot), or
-- "unknown" (not in classic-db: one of Forever's own, most likely).
function ns.NpcLootState(id)
    if ns.GetCreatureLoot(id) then return "loot" end
    if not ((ns.data.npcInfo and ns.data.npcInfo[id]) or isKnown(id)) then return "unknown" end
    if ns.LootMoney("npc", id) then return "money" end
    return "none"
end

-- What one loot is worth on average at a vendor (copper): each item's
-- chance x its average count x its sell price, plus the average money.
-- Quest drops are left out: they only drop for the quest.
function ns.LootValue(list, kind, id)
    local total = 0
    for _, e in ipairs(list or {}) do
        if not e.quest then
            total = total + e.p * ((e.mn or 1) + (e.mx or e.mn or 1)) / 2 * ns.SellPrice(e.id)
        end
    end
    local lo, hi = ns.LootMoney(kind, id)
    if lo then total = total + (lo + hi) / 2 end
    return math.floor(total + 0.5)
end

-- { { npc, max } } (max: limited stock, 0 = no limit)
function ns.ItemVendors(item)
    local out = {}
    for _, part in ipairs(split(ns.data.itemVendors and ns.data.itemVendors[item], ",")) do
        local npc, max = part:match("^(%d+):(%d+)$")
        if npc then out[#out + 1] = { npc = tonumber(npc), max = tonumber(max) } end
    end
    return out
end

-- What a vendor sells: { { item, max } }, built once from the item lists.
local sells
function ns.NpcSells(npc)
    if not sells then
        sells = {}
        for item, s in pairs(ns.data.itemVendors or {}) do
            for _, part in ipairs(split(s, ",")) do
                local n, max = part:match("^(%d+):(%d+)$")
                n = tonumber(n)
                if n then
                    sells[n] = sells[n] or {}
                    table.insert(sells[n], { item = item, max = tonumber(max) })
                end
            end
        end
    end
    return sells[npc] or {}
end

-- "1 po 20 pa" with the game's coin icons. The game's function moved
-- (C_CurrencyInfo on recent clients); without it, the coins by hand.
local COINS = {
    { 10000, "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t" },
    { 100, "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t" },
    { 1, "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t" },
}
function ns.MoneyText(copper)
    if not copper or copper <= 0 then return L.FREE end
    local fn = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
    if fn then
        local ok, s = pcall(fn, copper)
        if ok and type(s) == "string" and s ~= "" and not s:match("^%d+$") then return s end
    end
    local parts, rest = {}, copper
    for _, c in ipairs(COINS) do
        local n = math.floor(rest / c[1])
        rest = rest - n * c[1]
        if n > 0 then parts[#parts + 1] = n .. c[2] end
    end
    return table.concat(parts, " ")
end

-- A vendor's price, or that it is not known (Forever's own items).
function ns.PriceText(copper)
    return copper and ns.MoneyText(copper) or L.PRICE_UNKNOWN
end

-- ---------------------------------------------------------------------------
-- What a vendor asks besides money (Data/Prices.lua)
-- ---------------------------------------------------------------------------

-- What `name` says of an item at that vendor: one text for all of them, or
-- "<vendor>=text|<vendor>=text".
local function termsAt(name, item, vendor)
    local s = ns.data[name] and ns.data[name][item]
    if not s or not s:find("=", 1, true) then return s end
    return ("|" .. s .. "|"):match("|" .. vendor .. "=([^|]*)|")
end

-- { { kind = "currency" | "item" | "money", id, count } or { kind = "rep",
-- id (the faction), standing (5 friendly to 8 exalted) } }: the standing
-- first, it comes first.
local COST = { c = "currency", i = "item", g = "money" }
function ns.VendorTerms(item, vendor)
    local out = {}
    for _, part in ipairs(split(termsAt("itemNeeds", item, vendor), "+")) do
        local id, standing, spared = part:match("^(%d+)%*(%d)!?(%d*)$")
        -- a race's own mounts ask nothing of it
        if id and not (spared ~= "" and select(3, UnitRace("player")) == tonumber(spared)) then
            out[#out + 1] = { kind = "rep", id = tonumber(id), standing = tonumber(standing) }
        end
    end
    for _, part in ipairs(split(termsAt("itemCosts", item, vendor), "+")) do
        local kind, id, count = part:match("^(%a)(%d+)%*?(%d*)$")
        if kind == "g" then
            out[#out + 1] = { kind = "money", count = tonumber(id) }
        elseif COST[kind] then
            out[#out + 1] = { kind = COST[kind], id = tonumber(id), count = tonumber(count) or 1 }
        end
    end
    return out
end

-- Whether a vendor serves the character's side.
function ns.VendorServes(npc)
    local side = ns.data.vendorSides and ns.data.vendorSides[npc]
    return not side or side == (ns.IsHorde() and "H" or "A")
end

-- A side's name, "A" or "H", in the game's own words.
function ns.SideName(side)
    if side == "A" then return FACTION_ALLIANCE or "Alliance" end
    return FACTION_HORDE or "Horde"
end

-- The vendor whose terms speak for an item: the first of the character's own
-- side, else the first.
function ns.VendorOf(item)
    local list = ns.ItemVendors(item)
    for _, v in ipairs(list) do
        if ns.VendorServes(v.npc) then return v.npc end
    end
    return list[1] and list[1].npc
end

-- "Exalted", in the game's own words and the character's gender.
local function standingName(n)
    local key = "FACTION_STANDING_LABEL" .. n
    return UnitSex and UnitSex("player") == 3 and _G[key .. "_FEMALE"] or _G[key] or L.STANDINGS[n] or "?"
end

local function big(n) return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n) end

local function currency(id)
    local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(id)
    if type(info) == "table" and info.name and info.name ~= "" then return info end
    return { name = L.CURRENCY:format(id) }
end

local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount
local getIcon = C_Item and C_Item.GetItemIconByID
local getQuality = C_Item and C_Item.GetItemQualityByID

-- A term in words: its text, how far the character is ("12 / 75", "Friendly
-- 2,340 / 6,000", nil when the game does not say), whether he has it, its
-- icon, and what is left to earn of a standing.
function ns.TermInfo(t)
    if t.kind == "money" then
        return ns.MoneyText(t.count), nil, (GetMoney and GetMoney() or 0) >= t.count, 133784 -- a coin
    elseif t.kind == "rep" then
        local name = ns.FactionName(t.id) or ns.data.factionNames and ns.data.factionNames[t.id] or "?"
        local text = L.NEED_STANDING:format(standingName(t.standing), name)
        local r = C_Reputation and C_Reputation.GetFactionDataByID and C_Reputation.GetFactionDataByID(t.id)
        local now = type(r) == "table" and r.reaction
        if not now or ns.issecret(now) then return text, nil, nil, 236681 end
        if now >= t.standing then return text, standingName(now), true, 236681 end
        local points, low, high = r.currentStanding or 0, r.currentReactionThreshold or 0, r.nextReactionThreshold or 0
        local progress = standingName(now)
        if high > low then progress = progress .. " " .. L.HAVE_OF:format(big(points - low), big(high - low)) end
        local goal = ns.STANDING_POINTS[t.standing]
        return text, progress, false, 236681, goal and L.NEED_LEFT:format(big(math.max(goal - points, 0)), standingName(t.standing))
    end
    local name, have, icon
    if t.kind == "currency" then
        local info = currency(t.id)
        name, have, icon = info.name, info.quantity, info.iconFileID
    else
        name = ns.QualityHex(getQuality and getQuality(t.id) or 1) .. ns.ItemText(t.id) .. "|r"
        have, icon = getCount and getCount(t.id, true), getIcon and getIcon(t.id)
    end
    if ns.issecret(have) then have = nil end
    return L.CRAFT_PART:format(t.count, name), have and L.HAVE_OF:format(big(have), big(t.count)), have and have >= t.count, icon
end
ns.STANDING_POINTS = { [5] = 3000, [6] = 9000, [7] = 21000, [8] = 42000 }

-- Green when the character has it, red when he has not, plain when nobody knows.
function ns.TermColor(ok, text)
    return (ok and "|cff40ff40" or ok == false and "|cffff6060" or "|cffffffff") .. text .. "|r"
end

-- What an item costs at a vendor, short: "75 (icon)" for a currency, else its
-- price in money. `standing`: with what is asked of a faction.
function ns.CostText(item, vendor, standing)
    local parts, needs = {}, {}
    for _, t in ipairs(vendor and ns.VendorTerms(item, vendor) or {}) do
        local text, _, ok, icon = ns.TermInfo(t)
        if t.kind == "rep" then
            needs[#needs + 1] = ns.TermColor(ok, text)
        elseif t.kind == "money" then
            parts[#parts + 1] = text
        else
            parts[#parts + 1] = big(t.count) .. (icon and " |T" .. icon .. ":0|t" or " " .. text)
        end
    end
    local text = #parts > 0 and table.concat(parts, "  ") or ns.PriceText((ns.ItemPrice(item)))
    if standing and #needs > 0 then text = text .. ", " .. table.concat(needs, ", ") end
    return text, #parts > 0
end

-- Terms, a line each: { { text (its icon first), right (where the character
-- is), left (what is left to earn) }, ... }
function ns.TermLines(terms)
    local out = {}
    for i, t in ipairs(terms) do
        local text, progress, ok, icon, left = ns.TermInfo(t)
        out[i] = { text = (icon and "|T" .. icon .. ":14|t " or "") .. text,
            right = progress and ns.TermColor(ok, progress), left = left }
    end
    return out
end

-- The same in a tooltip.
function ns.TipTerms(tooltip, item, vendor)
    for _, l in ipairs(ns.TermLines(ns.VendorTerms(item, vendor))) do
        if l.right then
            tooltip:AddDoubleLine(l.text, l.right, 1, 1, 1, 1, 1, 1)
        else
            tooltip:AddLine(l.text, 1, 1, 1)
        end
        if l.left then tooltip:AddLine(l.left, 0.63, 0.63, 0.63) end
    end
end

-- ---------------------------------------------------------------------------
-- Quests
-- ---------------------------------------------------------------------------

local function people(list)
    local out = {}
    for _, g in ipairs(split(list, ",")) do
        out[#out + 1] = { kind = g:sub(1, 1) == "O" and "object" or "npc", id = tonumber(g:sub(2)) }
    end
    return out
end

-- { level, min, title (English), givers = { { kind, id } }, ends = who takes
-- it back, when not who gives it, item = what starts it, when nobody gives
-- it } or nil
local questCache = {}
function ns.QuestInfo(q)
    local v = questCache[q]
    if v == nil then
        local s = ns.data.quests and ns.data.quests[q]
        v = false
        if s then
            local lvl, min, givers, title = s:match("^(%-?%d+):(%d+):([^|]*)|(.*)$")
            if lvl then
                local ends = ns.data.questEnds and ns.data.questEnds[q]
                v = { level = tonumber(lvl), min = tonumber(min), title = title, givers = people(givers),
                    ends = ends and people(ends) }
                local item = #v.givers == 0 and ns.data.questItems and tonumber(ns.data.questItems[q])
                v.item = item and { kind = "item", id = item } or nil
            end
        end
        questCache[q] = v
    end
    return v or nil
end

local asked = {}
-- The quest's title in the player's language, else the English one.
function ns.QuestTitle(q)
    local title = GetTitleForQuestID and GetTitleForQuestID(q)
    if type(title) == "string" and title ~= "" then return title end
    if RequestLoadQuestByID and not asked[q] then
        asked[q] = true
        pcall(RequestLoadQuestByID, q)
    end
    local info = ns.QuestInfo(q)
    return info and info.title or L.QUEST_NAME:format(q)
end

-- The character's own quests, as the game knows them: finished once, or in
-- the log right now.
local function asks(name, q)
    local f = C_QuestLog and C_QuestLog[name]
    local ok, yes = pcall(f or function() return false end, q)
    return ok and not ns.issecret(yes) and yes == true
end
function ns.QuestDone(q) return asks("IsQuestFlaggedCompleted", q) end
function ns.QuestOn(q) return asks("IsOnQuest", q) end

-- Whom to go and see for a quest now: who takes it back when it is in the
-- log (second value: true), else who gives it, or the item that starts it;
-- nil when nothing is known.
function ns.QuestWho(q)
    local info = ns.QuestInfo(q)
    if not info then return nil end
    local on = ns.QuestOn(q)
    if info.ends and on then return info.ends[1], true end
    if info.givers[1] then return info.givers[1], on end
    return info.item, false
end

local CLASSES = { { "WARRIOR", 1 }, { "PALADIN", 2 }, { "HUNTER", 4 }, { "ROGUE", 8 }, { "PRIEST", 16 },
    { "SHAMAN", 64 }, { "MAGE", 128 }, { "WARLOCK", 256 }, { "DRUID", 1024 } }

-- Whom a quest is for: is the character one of them, and their names
-- ("Horde", "Paladin, Mage"), nil when it is for everyone.
function ns.QuestFor(q)
    local s = ns.data.questFor and ns.data.questFor[q]
    if not s then return true end
    local side, mask = s:match("^([AH]?)(%d*)$")
    local mine, names = true, {}
    if side == "A" or side == "H" then
        mine = UnitFactionGroup("player") == (side == "A" and "Alliance" or "Horde")
        names[1] = ns.SideName(side)
    end
    mask = tonumber(mask)
    if mask then
        local _, own = UnitClass("player")
        local has, list = false, {}
        for _, c in ipairs(CLASSES) do
            if mask % (c[2] * 2) >= c[2] then
                has = has or c[1] == own
                list[#list + 1] = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c[1]] or c[1]
            end
        end
        mine = mine and has
        names[#names + 1] = table.concat(list, ", ")
    end
    return mine, table.concat(names, " · ")
end

-- One clause of what comes before a quest: a quest, or several of which one
-- is enough. The one to show: done, else in the log, else for this
-- character; then the others he could do, and whether it only has to be
-- under way ("~").
local function pick(clause)
    local list, best, rank = {}, nil, 0
    for n in clause:gmatch("%d+") do
        local q = tonumber(n)
        local mine = ns.QuestFor(q)
        local r = ns.QuestDone(q) and 4 or ns.QuestOn(q) and 3 or mine and 2 or 1
        if r > rank then best, rank = q, r end
        if mine then list[#list + 1] = q end
    end
    for i = #list, 1, -1 do
        if list[i] == best then table.remove(list, i) end
    end
    return best, list, clause:sub(1, 1) == "~"
end

-- Every quest to finish before this one, the first to do first: { { quest,
-- state, others }, ... }, how many are done, and whether nothing is left.
-- state: "done", "on" (in the log), "next" (nothing before it is left),
-- "later". What comes before a quest already done and was not done itself
-- was not needed: left out.
function ns.QuestSteps(q)
    local before = ns.data.questBefore or {}
    local out, seen, done = {}, { [q] = true }, 0
    local function walk(quest, passed)
        local ready = true
        for clause in (before[quest] or ""):gmatch("[^,]+") do
            local step, others, underway = pick(clause)
            local finished = ns.QuestDone(step)
            if not finished and not (underway and ns.QuestOn(step)) then ready = false end
            if not seen[step] and (finished or not passed) then
                seen[step] = true
                local free = walk(step, finished)
                out[#out + 1] = { quest = step, others = others,
                    state = finished and "done" or ns.QuestOn(step) and "on" or free and "next" or "later" }
                if finished then done = done + 1 end
            end
        end
        return ready
    end
    local ready = walk(q, ns.QuestDone(q))
    return out, done, ready
end

local DONE, ON, LEFT, NOT_MINE = "|cff40ff40", "|cffffd100", "|cffff9933", "|cffff5050"

-- Where the character stands with a quest: "done", "in progress", "3 quests
-- to do first", "for Horde only"; nil when there is nothing to say.
function ns.QuestStatus(q)
    local mine, whom = ns.QuestFor(q)
    if not mine then return NOT_MINE .. L.QUEST_ONLY:format(whom) .. "|r" end
    if ns.QuestDone(q) then return DONE .. L.QUEST_DONE .. "|r" end
    if ns.QuestOn(q) then return ON .. L.QUEST_ON .. "|r" end
    local steps, done, ready = ns.QuestSteps(q)
    if ready then return nil end
    return LEFT .. ns.CountText("QUEST_LEFT", #steps - done) .. "|r"
end

-- { { quest, role } }: role R fixed reward, C reward to choose, S given at
-- the start, N asked for.
function ns.ItemQuests(item)
    local out = {}
    for _, part in ipairs(split(ns.data.itemQuests and ns.data.itemQuests[item], ",")) do
        local role, q = part:match("^(%a)(%d+)$")
        if role then out[#out + 1] = { quest = tonumber(q), role = role } end
    end
    return out
end

-- What a quest gives: { pick = items to choose one from, sure = items,
-- maybe = items nobody says which way ({ { id, count, quest, role } }), all = the
-- three in a row, money (copper), xp (at the quest's level), rep = { { faction,
-- value } } } or nil.
local rewardCache = {}
function ns.QuestRewards(q)
    local v = rewardCache[q]
    if v == nil then
        v = false
        local pick, sure, maybe, money, xp, rep = (ns.data.questRewards and ns.data.questRewards[q] or "")
            :match("^([^|]*)|([^|]*)|([^|]*)|(%d+)|(%d+)|([^|]*)$")
        if pick then
            v = { all = {}, money = tonumber(money), xp = tonumber(xp), rep = {} }
            for key, list in pairs({ pick = pick, sure = sure, maybe = maybe }) do
                v[key] = {}
                for _, part in ipairs(split(list, ",")) do
                    local id, n = part:match("^(%d+)%*?(%d*)$")
                    table.insert(v[key], { kind = "reward", id = tonumber(id), count = tonumber(n) or 1,
                        quest = q, role = key == "pick" and "C" or "R" })
                end
            end
            for _, list in ipairs({ v.pick, v.sure, v.maybe }) do
                for _, e in ipairs(list) do v.all[#v.all + 1] = e end
            end
            for f, n in rep:gmatch("(%d+)=(%-?%d+)") do v.rep[#v.rep + 1] = { faction = tonumber(f), value = tonumber(n) } end
        end
        rewardCache[q] = v
    end
    return v or nil
end

-- A faction's name in the player's language, or nil.
function ns.FactionName(id)
    local info = C_Reputation and C_Reputation.GetFactionDataByID and C_Reputation.GetFactionDataByID(id)
    if type(info) == "table" and info.name then return info.name end
    return GetFactionInfoByID and (GetFactionInfoByID(id)) or nil
end

-- The quests a creature or an object gives: { quest ids }, built once; and
-- those of others it takes back. Read from the text alone: a page about each
-- of the thousands of quests (QuestInfo) would stay in memory for nothing.
local given, ended
local function note(out, who, q)
    for w in (who or ""):gmatch("%a%d+") do
        out[w] = out[w] or {}
        table.insert(out[w], q)
    end
end
local function byPeople(kind, id, field)
    if not given then
        given, ended = {}, {}
        for q, text in pairs(ns.data.quests or {}) do
            note(given, text:match("^%-?%d+:%d+:([^|]*)|"), q)
            note(ended, ns.data.questEnds and ns.data.questEnds[q], q)
        end
        for _, t in ipairs({ given, ended }) do
            for _, list in pairs(t) do table.sort(list) end
        end
    end
    return (field == "ends" and ended or given)[(kind == "npc" and "N" or "O") .. id] or {}
end
function ns.QuestsGivenBy(kind, id) return byPeople(kind, id) end
function ns.QuestsEndedBy(kind, id) return byPeople(kind, id, "ends") end

-- Quest titles arrive later, and quests get done: refresh what shows them,
-- once for all that comes together (a long chain asks for many titles).
local events, waiting = ns.Guard(CreateFrame("Frame"), "Obtain.lua"), false
for _, ev in ipairs({ "QUEST_DATA_LOAD_RESULT", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN" }) do
    pcall(events.RegisterEvent, events, ev)
end
events:SetScript("OnEvent", function(_, event, q)
    if waiting or (event == "QUEST_DATA_LOAD_RESULT" and not asked[q]) then return end
    waiting = true
    C_Timer.After(0.3, function()
        waiting = false
        if ns.RefreshWindow then ns.RefreshWindow() end
    end)
end)

-- ---------------------------------------------------------------------------
-- Made by using an item on a creature or an object (quests: a jar filled on
-- an ooze's corpse, a vessel on an owlbeast). tools/build_data.py follows
-- the item's spell to what it creates and to its targets.
-- ---------------------------------------------------------------------------

-- What a creature ("npc") or an object gives that way: { { item, tool } }.
function ns.UseGives(kind, id)
    local d = ns.data
    local t = kind == "npc" and d.npcUse or (kind == "object" and d.objectUse) or nil
    local out = {}
    for item, tool in ((t and t[id]) or ""):gmatch("(%d+):(%d+)") do
        out[#out + 1] = { item = tonumber(item), tool = tonumber(tool) }
    end
    return out
end

-- Where an item is made that way: { { kind = "npc" | "object", id, tool } }.
function ns.ItemUse(item)
    local s = ns.data.itemUse and ns.data.itemUse[item]
    local out = {}
    for k, id, tool in (s or ""):gmatch("(%a)(%d+):(%d+)") do
        out[#out + 1] = { kind = k == "n" and "npc" or "object", id = tonumber(id), tool = tonumber(tool) }
    end
    return out
end

-- ---------------------------------------------------------------------------
-- The ways that are not in a place of their own (Data/Crafts.lua): made by a
-- profession, disenchanted, conjured by a class, made by using another
-- item, fished in a pool.
-- ---------------------------------------------------------------------------

local SKILL_ICONS = {
    [129] = "Spell_Holy_SealOfSacrifice", [164] = "Trade_BlackSmithing", [165] = "Trade_LeatherWorking",
    [171] = "Trade_Alchemy", [182] = "Trade_Herbalism", [185] = "INV_Misc_Food_15", [186] = "Trade_Mining",
    [197] = "Trade_Tailoring", [202] = "Trade_Engineering", [333] = "Trade_Engraving",
    [356] = "Trade_Fishing", [393] = "INV_Misc_Pelt_Wolf_01",
}

-- An item's name, or "Item #123".
function ns.ItemText(id)
    return ns.SubjectName({ kind = "item", id = id }) or L.UNKNOWN_ITEM:format(id)
end

-- What makes it: { { way = "craft", skill, level (nil: not known), spell,
-- parts = { { id, n } }, recipes = { ids }, trainer, makes (how many at once) } }.
function ns.ItemCrafts(item)
    local out = {}
    for _, s in ipairs(split(ns.data.crafts and ns.data.crafts[item], ";")) do
        local skill, level, spell, parts, recipes, how, makes = s:match("^(%d+):(%d+):(%d+):([^:]*):([^:]*):(%a*):?(%d*)$")
        if skill then
            local c = { way = "craft", skill = tonumber(skill), spell = tonumber(spell), parts = {}, recipes = {},
                trainer = how == "T", makes = tonumber(makes) or 1 }
            level = tonumber(level)
            c.level = level > 0 and level or nil
            for id, n in parts:gmatch("(%d+)%*(%d+)") do
                c.parts[#c.parts + 1] = { id = tonumber(id), n = tonumber(n) }
            end
            for id in recipes:gmatch("%d+") do c.recipes[#c.recipes + 1] = tonumber(id) end
            out[#out + 1] = c
        end
    end
    return out
end

-- "Tailoring (175)"
function ns.CraftText(c)
    local name = L["SKILL_" .. c.skill] or "?"
    return c.level and L.CRAFT_LEVEL:format(name, c.level) or name
end

function ns.CraftIcon(c)
    return "Interface\\Icons\\" .. (SKILL_ICONS[c.skill] or "Trade_Engineering")
end

-- "3 x Bolt of Linen Cloth, 1 x Coarse Thread"
function ns.CraftParts(c)
    local out = {}
    for _, p in ipairs(c.parts) do out[#out + 1] = L.CRAFT_PART:format(p.n, ns.ItemText(p.id)) end
    return table.concat(out, ", ")
end

-- How it is learnt: from a trainer, from which recipes; nil: not known.
function ns.CraftLearn(c)
    local out = {}
    if c.trainer then out[#out + 1] = L.CRAFT_TRAINER end
    for _, id in ipairs(c.recipes) do out[#out + 1] = ns.ItemText(id) end
    return #out > 0 and table.concat(out, " · ") or nil
end

-- The others: { way = "disenchant", quality, class (2 weapon, 4 armour), lo,
-- hi (item levels), p, q (chances) }, { way = "spell", class }, { way =
-- "useitem", tool }, { way = "pool", maps }.
function ns.ItemWays(item)
    local out = {}
    for _, s in ipairs(split(ns.data.itemWays and ns.data.itemWays[item], ";")) do
        local kind, rest = s:sub(1, 1), s:sub(2)
        if kind == "D" then
            local quality, class, lo, hi, p, q = rest:match("^(%d+):(%d+):(%d+):(%d+):([%d%.]+):([%d%.]+)$")
            if quality then
                out[#out + 1] = { way = "disenchant", quality = tonumber(quality), class = tonumber(class),
                    lo = tonumber(lo), hi = tonumber(hi), p = tonumber(p) / 100, q = tonumber(q) / 100 }
            end
        elseif kind == "S" then
            out[#out + 1] = { way = "spell", class = rest }
        elseif kind == "I" then
            out[#out + 1] = { way = "useitem", tool = tonumber(rest) }
        elseif kind == "P" then
            local maps = {}
            for m in rest:gmatch("%d+") do maps[#maps + 1] = tonumber(m) end
            out[#out + 1] = { way = "pool", maps = maps }
        end
    end
    return out
end

local WAY_ICONS = { disenchant = "INV_Enchant_Disenchant", pool = "Trade_Fishing" }
function ns.WayIcon(w)
    if w.way == "craft" then return ns.CraftIcon(w) end
    if w.way == "useitem" then return ns.SubjectIcon({ kind = "item", id = w.tool }) end
    if w.way == "spell" then
        return "Interface\\Icons\\ClassIcon_" .. w.class:sub(1, 1) .. w.class:sub(2):lower()
    end
    return "Interface\\Icons\\" .. (WAY_ICONS[w.way] or "INV_Misc_QuestionMark")
end

-- A way in words: "Made: Tailoring (175)", "Disenchanting: rare weapons,
-- item level 46-50", "Conjured by: Mage", "By using: X", "Pools: Tanaris".
function ns.OtherWayText(w)
    if w.way == "craft" then
        return L.WAY_CRAFT:format(ns.CraftText(w))
    elseif w.way == "disenchant" then
        local what = L[(w.class == 2 and "DISENCHANT_WEAPON_" or "DISENCHANT_ARMOR_") .. w.quality] or "?"
        return L.WAY_DISENCHANT:format(what, w.lo == w.hi and tostring(w.lo) or (w.lo .. "-" .. w.hi))
    elseif w.way == "spell" then
        return L.WAY_SPELL:format(LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[w.class]
            or L["CLASS_" .. w.class] or w.class)
    elseif w.way == "useitem" then
        return L.WAY_USEITEM:format(ns.ItemText(w.tool))
    elseif w.way == "pool" then
        local names = {}
        for _, m in ipairs(w.maps) do
            local ok, info = pcall(C_Map and C_Map.GetMapInfo or error, m)
            if ok and type(info) == "table" and info.name then names[#names + 1] = info.name end
        end
        table.sort(names)
        return #names > 0 and L.WAY_POOL:format(table.concat(names, ", ")) or L.WAY_POOL_ONLY
    end
    return "?"
end

-- The levels of the creatures that drop it as world drop, or nil.
function ns.WorldLevels(item)
    local lmin, lmax
    for _, w in ipairs(ns.Search.ItemWorld(item)) do
        local s = ns.data.worldRefs and ns.data.worldRefs[w.ref] or ""
        local a, b = s:match("^(%d+):(%d+):") -- (not "s and s:match": it would drop the second)
        a, b = tonumber(a), tonumber(b)
        if a then
            lmin = math.min(lmin or a, a)
            lmax = math.max(lmax or b, b)
        end
    end
    return lmin, lmax
end

-- The first `most` of them in the tooltip on screen.
function ns.AddOtherWays(item, most)
    local list = ns.OtherWays(item)
    for i = 1, math.min(most, #list) do
        GameTooltip:AddLine(list[i].text, 0.8, 0.8, 0.8, true)
        if list[i].more then GameTooltip:AddLine(list[i].more, 0.62, 0.62, 0.62, true) end
    end
    if #list > most then GameTooltip:AddLine(ns.CountText("MORE_SOURCES", #list - most), 0.62, 0.62, 0.62) end
end

local MOST_SOURCES = 3 -- fishing zones and bags named, each

-- Every way with no creature or chest to go to, in words, the surest first:
-- { { text, more (a second line), way } }; `count`: how many in all. The
-- bags and the fishing zones come from the search index, once built.
function ns.OtherWays(item)
    local out, count = {}, 0
    local function add(text, more, way)
        out[#out + 1] = { text = text, more = more, way = way }
    end
    for _, c in ipairs(ns.ItemCrafts(item)) do
        local parts, learn = ns.CraftParts(c), ns.CraftLearn(c)
        add(ns.OtherWayText(c), parts ~= "" and parts or learn, "craft")
        count = count + 1
    end
    local ways = ns.ItemWays(item)
    count = count + #ways
    for _, w in ipairs(ways) do
        if w.way == "useitem" or w.way == "spell" then add(ns.OtherWayText(w), nil, w.way) end
    end
    if ns.Search.IsIndexed() then
        local sources = ns.Search.ItemSources(item)
        for _, kind in ipairs({ "item", "fishing" }) do
            local n = 0
            for _, src in ipairs(sources) do
                if src.kind == kind then
                    n, count = n + 1, count + 1
                    if n <= MOST_SOURCES then
                        local name = ns.SubjectName({ kind = kind == "item" and "item" or "zone", id = src.id }) or "?"
                        add((kind == "item" and L.WAY_BAG or L.WAY_FISHING):format(name, ns.FormatPct(src.p)), nil, kind)
                    end
                end
            end
        end
        local lo, hi = ns.WorldLevels(item)
        if lo then
            add(L.TIP_WORLD_SOURCES:format(lo, hi), nil, "world")
            count = count + 1
        end
    end
    for _, w in ipairs(ways) do
        if w.way == "disenchant" then
            local chance = ns.FormatPct(w.p)
            if w.q ~= w.p then chance = chance .. " - " .. ns.FormatPct(w.q) end
            add(ns.OtherWayText(w) .. " · " .. chance, nil, w.way)
        elseif w.way == "pool" then
            add(ns.OtherWayText(w), nil, w.way)
        end
    end
    return out, count
end
