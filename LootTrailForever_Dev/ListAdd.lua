local ADDON, ns = ...
local L = ns.L

-- "Add..." (a farm list's page, WishPane.lua and MapPane.lua): what is
-- followed, or what the box finds among every item, creature, chest, vein and
-- herb of the game (Search.lua). A click puts a row in the list, or takes it
-- out. The same chest under several numbers has one row (Layers.lua's groups).

local DEBOUNCE = 0.15 -- seconds after the last key before searching

local GetItemIconByID = C_Item and C_Item.GetItemIconByID
local GetItemQualityByID = C_Item and C_Item.GetItemQualityByID
local CHECK = "|TInterface\\Buttons\\UI-CheckBox-Check:16:16:0:0|t "

local KINDS = { "npc", "object", "item" }
local HEADS = { npc = "SEARCH_CAT_NPC", object = "LIST_CAT_OBJECT", item = "SEARCH_CAT_ITEM" }

-- inset: where the rows go; box: its search box; name: its scroll bar's.
-- Returns { Show(key), Hide(), Refresh(), key, list }.
function ns.NewListAdd(inset, box, name)
    local W, Search = ns.Wish, ns.Search
    local A = {}
    local query, token = "", 0

    local frame = CreateFrame("Frame", nil, inset)
    frame:SetAllPoints()
    frame:Hide()
    A.frame = frame

    local function inList(d)
        return W.InList(W.GetList(A.key), d)
    end

    -- what it is and where, under its name
    local function details(d)
        if d.kind == "npc" then return ns.NpcLevelText(d.id) end
        return ns.LockText(ns.Layers.Group(d.id).ids, true) or ns.ObjectKindText(d.id)
    end

    local function setRow(row, d)
        if d.kind == "head" then
            ns.RowAsText(row, d.text, GameFontNormal, 2)
            return
        elseif d.kind == "note" then
            ns.RowAsText(row, d.text, GameFontDisableSmall, 6)
            return
        end
        local right = inList(d) and (CHECK .. "|cffffd100" .. L.LIST_IN .. "|r") or ("|cff9d9d9d" .. L.LIST_PUT .. "|r")
        if d.kind ~= "item" then
            local place = ns.PlaceText(d.kind, d.id)
            local what = details(d)
            ns.RowAsEntry(row, ns.SubjectIcon(d), ns.Wish.NpcStar(d) .. d.name .. " |cff9d9d9d"
                .. table.concat({ what or place, what and place or nil }, " · ") .. "|r", right, nil)
            return
        end
        local q = (GetItemQualityByID and GetItemQualityByID(d.id)) or 1
        ns.RowAsEntry(row, GetItemIconByID and GetItemIconByID(d.id) or "Interface\\Icons\\INV_Misc_QuestionMark",
            (W.Is(d.id) and (W.STAR .. " ") or "") .. ns.QualityHex(q) .. d.name .. "|r", right, q)
    end

    local function onEnter(row)
        local d = row.item
        if not d or d.kind == "head" or d.kind == "note" then return end
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        if d.kind == "item" then
            GameTooltip:SetItemByID(d.id)
        else
            GameTooltip:AddLine(d.name, 1, 1, 1)
            local what, place = details(d), ns.PlaceText(d.kind, d.id, "all")
            if what then GameTooltip:AddLine(what, 0.8, 0.8, 0.8, true) end
            if place then GameTooltip:AddLine(place, 0.8, 0.8, 0.8, true) end
        end
        GameTooltip:AddLine(inList(d) and L.LIST_CLICK_OUT or L.LIST_CLICK_IN, 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end

    local function onClick(row, mouseButton)
        local d = row.item
        if not d or d.kind == "head" or d.kind == "note" then return end
        if d.kind == "item" then
            if W.IsClick(mouseButton) then
                W.Toggle(d.id)
                return
            end
            if W.ItemMenu(inset, d.id, mouseButton) then return end
        elseif W.SubjectMenu(inset, d, mouseButton) then
            return
        end
        if mouseButton ~= "LeftButton" then return end
        W.PutInList(A.key, d, not inList(d))
        A.Refresh()
        if GameTooltip:IsOwned(row) then onEnter(row) end
    end

    A.list = ns.CreateScrollList(frame, {
        name = name or "LootTrailForeverListAddScrollBar",
        rowHeight = 22,
        rightWidth = 120,
        setRow = setRow,
        onEnter = onEnter,
        onLeave = function() GameTooltip:Hide() end,
        onClick = onClick,
    })
    A.list.frame:SetPoint("TOPLEFT", 8, -6)
    A.list.frame:SetPoint("BOTTOMRIGHT", -24, 6)

    local function show(keepOffset)
        local data = {}
        local text = query:gsub("^%s+", ""):gsub("%s+$", "")
        if #(Search.Fold(text):gsub("%s", "")) < 2 then
            local function items(title, ids)
                if #ids == 0 then return end
                data[#data + 1] = { kind = "head", text = title:format(#ids) }
                for _, id in ipairs(ids) do
                    data[#data + 1] = { kind = "item", id = id, name = ns.ItemName(id) or L.UNKNOWN_ITEM:format(id) }
                end
            end
            local others = {} -- in the list, not followed
            for _, id in ipairs(W.ItemsOf(W.GetList(A.key))) do
                if not W.Is(id) then others[#others + 1] = id end
            end
            local function subjects(title, kind, ids)
                if #ids == 0 then return end
                data[#data + 1] = { kind = "head", text = title:format(#ids) }
                local rows = {}
                for _, id in ipairs(ids) do
                    rows[#rows + 1] = { kind = kind, id = id, name = ns.SubjectName({ kind = kind, id = id }) or "?" }
                end
                table.sort(rows, function(a, b)
                    if a.name ~= b.name then return a.name < b.name end
                    return a.id < b.id
                end)
                for _, r in ipairs(rows) do data[#data + 1] = r end
            end
            local l, npcs, objects, followed = W.GetList(A.key), {}, {}, {}
            for id in pairs(l and l.npcs or {}) do npcs[#npcs + 1] = id end
            for id in pairs(l and l.objects or {}) do objects[#objects + 1] = id end
            for _, id in ipairs(W.Npcs()) do
                if not (l and l.npcs and l.npcs[id]) then followed[#followed + 1] = id end
            end
            subjects(L.LIST_GROUP_NPCS, "npc", npcs)
            subjects(L.LIST_GROUP_OBJECTS, "object", objects)
            items(L.LIST_OTHERS, others)
            items(L.WISHED, W.List())
            subjects(L.WISH_GROUP_NPCS, "npc", followed)
        else
            if not Search.IsReady() then
                data[#data + 1] = { kind = "note", text = L.SEARCH_PREPARING }
            else
                -- the creatures and the objects first: a few, where the items are many
                for _, kind in ipairs(KINDS) do
                    local found, counts = Search.Find(text, { [kind] = true })
                    local rows, seen = {}, {}
                    for _, r in ipairs(found) do
                        local lead = kind == "object" and ns.Layers.Group(r.id).id or r.id
                        if not seen[lead] and (kind == "item" or ns.Guide.Has(kind, r.id) or ns.PlaceOf(kind, r.id)) then
                            seen[lead] = true
                            rows[#rows + 1] = r
                        end
                    end
                    local n = kind == "item" and counts.filtered or #rows
                    if #rows > 0 then
                        data[#data + 1] = { kind = "head", text = L.SEARCH_CAT_COUNT:format(L[HEADS[kind]], n) }
                        for _, r in ipairs(rows) do data[#data + 1] = r end
                        if n > #rows then data[#data + 1] = { kind = "note", text = L.SEARCH_MORE:format(n, #rows) } end
                    end
                end
                if #data == 0 then
                    data[1] = { kind = "note", text = L.SEARCH_NONE:format(text) }
                end
            end
        end
        A.list:SetData(data, keepOffset)
    end

    -- what is in the list changed: the same rows, where they were
    function A.Refresh()
        if frame:IsShown() then show(true) end
    end

    box:SetHint(L.LIST_ADD_HINT)
    box.onText = function(text)
        query = text
        token = token + 1
        local mine = token
        C_Timer.After(DEBOUNCE, function()
            if mine == token and frame:IsShown() then show() end
        end)
    end

    function A.Show(key)
        A.key, query = key, ""
        token = token + 1
        box:Fill("")
        frame:Show()
        show()
        Search.Build(function() -- ready to search by the time a name is typed
            if frame:IsShown() then show(true) end
        end)
        box:SetFocus()
    end

    function A.Hide()
        frame:Hide()
        box:ClearFocus()
    end

    return A
end

-- ---------------------------------------------------------------------------
-- The materials of a craft, as a list with how many of each. l.make = { item,
-- spell, n (how many to make), done (made since), split = { [item] = spell } }:
-- split, the materials nobody farms as they are, so what they are made of is
-- in the list too (a bar's ore, a bolt's cloth). What is needed goes down as
-- those are made, and once the item itself is.
-- ---------------------------------------------------------------------------

local T = {}
ns.Materials = T
local ALCHEMY = 171
local DEEP = 6 -- made of what is made of..., at the most

local function craftOf(item, spell)
    for _, c in ipairs(ns.ItemCrafts(item)) do
        if c.spell == spell then return c end
    end
end

-- How to make a material when that is the way to get it; nil when a creature,
-- a vein or a vendor gives it. A bar is smelted rather than transmuted.
local function madeBy(item)
    local best
    for _, c in ipairs(ns.ItemCrafts(item)) do
        if #c.parts > 0 and (not best or (best.skill == ALCHEMY and c.skill ~= ALCHEMY)) then best = c end
    end
    if not best or ns.Camps.First(item) then return nil end
    for _, v in ipairs(ns.ItemVendors(item)) do
        if (v.max or 0) == 0 then return nil end
    end
    return best
end

-- Fills split and ids (each material once, in order). path: what is being
-- made, never one of its own materials (the transmutations go round).
local function gather(craft, split, ids, path, deep)
    for _, p in ipairs(craft.parts) do
        if not ids[p.id] then
            ids[p.id] = true
            ids[#ids + 1] = p.id
            local c = deep < DEEP and madeBy(p.id)
            for _, q in ipairs(c and c.parts or {}) do
                if path[q.id] or q.id == p.id then c = nil break end
            end
            if c then
                split[p.id] = c.spell
                path[p.id] = true
                gather(c, split, ids, path, deep + 1)
                path[p.id] = nil
            end
        end
    end
end

local needed, reasons -- nil: to work out again (T.Reset)

-- needed: how many of each material all these lists take together; reasons:
-- what for, { { item, n }, ... }. The bars already there take no ore.
local function count()
    if needed then return end
    needed, reasons = {}, {}
    local split, order, seen = {}, {}, {}
    local function ask(c, times)
        for _, p in ipairs(c.parts) do needed[p.id] = (needed[p.id] or 0) + p.n * times end
    end
    local function visit(item) -- after all it is made of
        if seen[item] then return end
        seen[item] = true
        for _, p in ipairs(split[item] and split[item].parts or {}) do visit(p.id) end
        order[#order + 1] = item
    end
    local roots = {}
    for _, l in ipairs(ns.Wish.Lists()) do
        local m = l.make
        local c = m and craftOf(m.item, m.spell)
        if c then
            local left = math.max(0, m.n - m.done)
            for id, spell in pairs(m.split) do split[id] = split[id] or craftOf(id, spell) end
            ask(c, math.ceil(left / c.makes))
            roots[#roots + 1] = c
            for id in pairs(l.items) do
                if left > 0 then
                    reasons[id] = reasons[id] or {}
                    table.insert(reasons[id], { item = m.item, n = left })
                end
            end
        end
    end
    for _, c in ipairs(roots) do
        for _, p in ipairs(c.parts) do visit(p.id) end
    end
    for i = #order, 1, -1 do -- what asks for it comes first
        local id, c = order[i], split[order[i]]
        if c then ask(c, math.ceil(math.max(0, (needed[id] or 0) - ns.Farm.Count(id)) / c.makes)) end
    end
end

-- The bags or the lists changed: worked out again.
function T.Reset() needed = nil end
ns.Wish.OnListsChange(T.Reset)

-- How many of a material the lists take, or nil: it is in none.
function T.Need(id)
    count()
    return needed[id]
end
function T.Each(fn)
    count()
    for id, n in pairs(needed) do fn(id, n) end
end

-- "2 x Truefaith Vestments, 1 x Mooncloth Bag", or nil.
function T.ForText(id)
    count()
    if not reasons[id] then return nil end
    local out = {}
    for _, r in ipairs(reasons[id]) do out[#out + 1] = L.CRAFT_PART:format(r.n, ns.ItemText(r.item)) end
    return table.concat(out, ", ")
end

-- The list that follows what a craft takes, or nil.
function T.ListOf(spell)
    for _, l in ipairs(ns.Wish.Lists()) do
        if l.make and l.make.spell == spell then return l end
    end
end

-- Follows what it takes to make n of them: a list, opened in its own farm
-- window. n changes when there is one already; 0 takes it away.
function T.Follow(item, craft, n)
    local W = ns.Wish
    local l = T.ListOf(craft.spell)
    n = math.floor(tonumber(n) or 0)
    if n < 1 then
        if l then
            W.DeleteList(l.key)
            ns.Print(L.MAT_GONE:format(l.name))
        end
        return
    end
    if l then
        l.make.n, l.make.done = n, 0
        T.Reset()
        W.Rebuild()
        ns.Farm.OpenFor(l.key)
        return l.key
    end
    local split, ids = {}, {}
    gather(craft, split, ids, { [item] = true }, 1)
    local key = W.CreateList(ns.ItemText(item), "items")
    if not key then return end
    l = W.GetList(key)
    l.make = { item = item, spell = craft.spell, n = n, done = 0, split = split }
    W.SetInList(key, ids, true) -- the windows count again
    ns.Farm.OpenFor(key)
    ns.Print(L.MAT_MADE:format(l.name, #ids))
    return key
end

-- Asks how many, then follows.
function T.Ask(item, craft)
    if not ns.Search.IsIndexed() then -- what is farmed and what is made is not known yet
        ns.Search.WhenIndexed(function() T.Ask(item, craft) end)
        return
    end
    local l = T.ListOf(craft.spell)
    ns.Farm.AskNumber(L.MAT_ASK:format(ns.ItemText(item)), l and l.make.n or 1, function(n) T.Follow(item, craft, n) end)
end

function T.MenuEntries(root, item)
    local crafts = ns.ItemCrafts(item)
    for _, c in ipairs(crafts) do
        if #c.parts > 0 then
            root:CreateButton(#crafts > 1 and L.MAT_MENU_BY:format(ns.CraftText(c)) or L.MAT_MENU, function() T.Ask(item, c) end)
        end
    end
end

function T.Tip(craft)
    local l = T.ListOf(craft.spell)
    GameTooltip:AddLine(l and L.MAT_FOLLOWED or L.MAT_FOLLOW, 1, 1, 1)
    GameTooltip:AddLine(l and L.MAT_TIP_ON:format(l.make.n, math.min(l.make.done, l.make.n)) or L.MAT_TIP, nil, nil, nil, true)
end

-- One more made: less to gather.
local maker = ns.Guard(CreateFrame("Frame"), "ListAdd.lua")
maker:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
maker:SetScript("OnEvent", function(_, _, _, _, spell)
    if ns.issecret(spell) or not (ns.db and spell) then return end
    local l = T.ListOf(spell)
    local m = l and l.make
    local c = m and m.done < m.n and craftOf(m.item, m.spell)
    if not c then return end
    m.done = math.min(m.n, m.done + c.makes)
    ns.Farm.Recount()
    if m.done >= m.n then ns.Print(L.MAT_DONE:format(l.name)) end
end)
