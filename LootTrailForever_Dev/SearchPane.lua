local ADDON, ns = ...
local L = ns.L

-- The Search tab (docs/plan-recherche.md, step 4). The window's search box
-- looks for items, creatures and chests in the whole data (Search.lua); the
-- left column picks a kind; a click opens the page of what was clicked in
-- the Loot tab: a creature's or a chest's loot, an item's contents and
-- sources. Shift-click puts an item's link in the chat.
-- After Polestar's search (GPL-3.0; the code is ours): an empty box shows
-- the recent searches; under "All" the results come by kind, the first ones
-- of each then "See all"; up and down choose a result, Enter opens it.

local DEBOUNCE = 0.15 -- seconds after the last key before searching
local GROUP_SIZE = 5  -- results shown for each kind under "All"
local HISTORY_MAX = 8 -- recent searches kept
local GREY = "|cffa0a0a0"
local RECENT_ICON = "Interface\\Icons\\INV_Misc_Spyglass_03"

local GetItemIconByID = C_Item and C_Item.GetItemIconByID
local GetItemQualityByID = C_Item and C_Item.GetItemQualityByID
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

function ns.BuildSearchPane(pane)
    local Search = ns.Search
    local CATS = {
        { key = "all", label = L.SEARCH_CAT_ALL },
        { key = "item", label = L.SEARCH_CAT_ITEM, kinds = { item = true } },
        { key = "npc", label = L.SEARCH_CAT_NPC, kinds = { npc = true } },
        { key = "pnj", label = L.SEARCH_CAT_PNJ, kinds = { pnj = true } },
        { key = "chest", label = L.SEARCH_CAT_CHEST, kinds = { object = true, container = true } },
    }
    -- "All": the results by kind (a chest's kind: objects; bags are items)
    local GROUPS = {
        { key = "item", label = L.SEARCH_CAT_ITEM, kinds = { item = true } },
        { key = "npc", label = L.SEARCH_CAT_NPC, kinds = { npc = true } },
        { key = "pnj", label = L.SEARCH_CAT_PNJ, kinds = { pnj = true } },
        { key = "chest", label = L.SEARCH_CAT_CHEST, kinds = { object = true } },
    }
    local current = "all"
    local query = ""
    local counts, placeCount
    local token = 0
    local show -- below

    -- Recent searches (db.searchHistory, newest first): a search is kept
    -- once a result was opened from it.
    local function history()
        ns.db.searchHistory = ns.db.searchHistory or {}
        return ns.db.searchHistory
    end

    local function remember(q)
        q = (q or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if #(Search.Fold(q):gsub("%s", "")) < 2 then return end
        local h, fq = history(), Search.Fold(q)
        for i = #h, 1, -1 do
            if Search.Fold(h[i]) == fq then table.remove(h, i) end
        end
        table.insert(h, 1, q)
        while #h > HISTORY_MAX do table.remove(h) end
    end

    local function forget(q)
        local h = history()
        for i = #h, 1, -1 do
            if h[i] == q then table.remove(h, i) end
        end
    end

    -- What the keyboard can choose: not the notes and titles.
    local function selectable(d)
        return d and d.kind ~= "note" and d.kind ~= "head"
    end

    local header = ns.CreatePageHeader(pane)
    header:SetTitle(L.TAB_SEARCH)

    local inset = ns.NewInset(pane)
    inset:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -(ns.PAGE_HEADER_H + 8))
    inset:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)

    local function catCount(key)
        if not counts then return nil end
        if key == "all" then return counts.item + counts.npc + counts.pnj + counts.object + (placeCount or 0) end
        if key == "item" then return counts.item end
        if key == "npc" then return counts.npc end
        if key == "pnj" then return counts.pnj end
        return counts.object + counts.container
    end

    local function itemQuality(id)
        return (GetItemQualityByID and GetItemQualityByID(id)) or 1
    end

    -- An item's best source for the player and its chance ("Stanley  80 %");
    -- without a creature or a chest, how many sources it has. Kept until
    -- another search: it depends on where the player is.
    local best = {}
    -- A vendor or a quest gives it for sure: how, rather than "100 %".
    local SURE = { vendor = true, quest = true, use = true }
    local function chanceOf(b)
        return SURE[b.way] and ns.WishWayText(b) or ns.FormatPct(b.p)
    end
    local function sourceOf(d)
        local e = best[d.id]
        if e then return e end
        local own, world = Search.SourceCount(d.id)
        local b = own > 0 and ns.Wish.Best(d.id) or nil
        if b then
            e = { name = ns.SubjectName({ kind = b.kind, id = b.id }) or "?", chance = "  " .. chanceOf(b) }
        else
            local said = {}
            if own > 0 then said[#said + 1] = ns.SourcesText(own) end
            if world > 0 then said[#said + 1] = L.SEARCH_WORLD_SHORT end
            if d.container then said[#said + 1] = L.SEARCH_CONTAINER end
            e = { name = table.concat(said, " · "), chance = "" }
        end
        if Search.IsIndexed() then best[d.id] = e end
        return e
    end

    -- On the row's right, over half of it at most: a long name is cut, never
    -- its chance (the tooltip has it whole).
    local function setSource(row, d)
        local e, fs = sourceOf(d), row.right
        local most = math.max(row.rightBase or 0, (row:GetWidth() or 0) / 2)
        local name, cut = e.name, false
        local function width()
            fs:SetText(GREY .. name .. (cut and "..." or "") .. "|r" .. e.chance)
            return (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0
        end
        local w = width()
        while w > most and #name > 3 do
            name, cut = name:gsub("[^\128-\191][\128-\191]*$", ""):gsub("%s+$", ""), true -- one letter, whole
            w = width()
        end
        fs:SetWidth(math.max(row.rightBase or 0, math.ceil(w) + 2))
    end

    local function setRow(row, d)
        if d.kind == "note" then
            ns.RowAsText(row, d.text, d.font or GameFontDisableSmall, 6)
            return
        end
        if d.kind == "head" then -- a group's title
            ns.RowAsText(row, d.text, GameFontNormal, 2)
            return
        end
        if d.kind == "more" or d.kind == "moreplaces" then
            ns.RowAsEntry(row, nil, "|cffffd100" .. d.text .. "|r", "")
            return
        end
        if d.kind == "recent" then
            ns.RowAsEntry(row, RECENT_ICON, d.text, "")
            return
        end
        if d.kind == "place" or d.kind == "area" then
            ns.SetPlaceRow(row, d) -- a dungeon, raid, battleground or zone
            return
        end
        if d.kind == "item" then
            local q = itemQuality(d.id)
            ns.RowAsEntry(row, GetItemIconByID and GetItemIconByID(d.id) or nil,
                ns.QualityHex(q) .. d.name .. "|r", "", q)
            setSource(row, d)
        else
            -- creatures and chests: the name over where they are
            local subjectKind = d.kind == "pnj" and "npc" or d.kind
            local place = ns.PlaceText(subjectKind, d.id) or ""
            if d.kind == "npc" then
                ns.RowAsEntry2(row, ns.SubjectIcon({ kind = "npc", id = d.id }), d.name, place,
                    "|cffa0a0a0" .. (ns.NpcLevelText(d.id) or "") .. "|r")
            elseif d.kind == "pnj" then
                -- an NPC: what it is (vendor, quests) instead of its level
                ns.RowAsEntry2(row, ns.SubjectIcon({ kind = "npc", id = d.id }), d.name, place,
                    "|cffa0a0a0" .. (ns.NpcRoleText(d.id) or "") .. "|r")
            else
                local lock = ns.LockText(d.id)
                ns.RowAsEntry2(row, ns.ObjectIcon(d.id), d.name, lock and (lock .. " · " .. place) or place,
                    "|cffa0a0a0" .. ns.ObjectKindText(d.id) .. "|r")
            end
        end
    end

    local function onEnter(row)
        local d = row.item
        if not selectable(d) or d.kind == "more" or d.kind == "moreplaces" then return end
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        if d.kind == "recent" then
            GameTooltip:AddLine(d.text, 1, 1, 1)
            GameTooltip:AddLine(L.SEARCH_RECENT_TIP, 0.6, 0.6, 0.6)
            GameTooltip:Show()
            return
        end
        if d.kind == "place" or d.kind == "area" then
            ns.PlaceRowEnter(d)
        elseif d.kind == "item" then
            GameTooltip:SetItemByID(d.id)
            local own, world = Search.SourceCount(d.id)
            local said = {}
            if own > 0 then said[#said + 1] = ns.SourcesText(own) end
            if world > 0 then said[#said + 1] = L.SEARCH_WORLD end
            if d.container then said[#said + 1] = L.SEARCH_CONTAINER end
            local b = own > 0 and ns.Wish.Best(d.id)
            if b then -- the row's, whole: how it gives it, where
                local how = {}
                if not SURE[b.way] then how[1] = ns.WishWayText(b) end
                how[#how + 1] = b.kind == "npc" and ns.NpcLevelText(b.id) or nil
                how[#how + 1] = ns.PlaceText(b.kind, b.id)
                if b.dist then how[#how + 1] = ns.AwayText(b.dist) end
                GameTooltip:AddDoubleLine(ns.SubjectName({ kind = b.kind, id = b.id }) or "?", chanceOf(b),
                    1, 1, 1, 1, 1, 1)
                if #how > 0 then GameTooltip:AddLine(table.concat(how, " · "), 0.8, 0.8, 0.8, true) end
            end
            if #said > 0 then GameTooltip:AddLine(table.concat(said, " · "), 0.8, 0.8, 0.8, true) end
            ns.AddOtherWays(d.id, 3)
            GameTooltip:AddLine(L.CLICK_ITEM_PAGE, 0.6, 0.6, 0.6)
            local hint = ns.Wish.ClickHint()
            if hint then GameTooltip:AddLine(hint, 0.6, 0.6, 0.6) end
            GameTooltip:AddLine(L.SEARCH_SHIFT_LINK, 0.6, 0.6, 0.6)
        else
            GameTooltip:AddLine(d.name, 1, 1, 1)
            local roles = d.kind == "pnj" and ns.NpcRoleText(d.id)
            if roles then GameTooltip:AddLine(roles, 0.8, 0.8, 0.8) end
            local place = ns.PlaceText(d.kind == "pnj" and "npc" or d.kind, d.id, "all")
            if place then GameTooltip:AddLine(place, 0.8, 0.8, 0.8, true) end
            if d.kind == "npc" or d.kind == "pnj" then
                local lvl = ns.NpcLevelText(d.id)
                if lvl then GameTooltip:AddLine(lvl, 0.8, 0.8, 0.8) end
                GameTooltip:AddLine(L.SEARCH_CLICK_LOOT, 0.6, 0.6, 0.6)
                local hint = ns.Wish.ClickHint(true)
                if hint then GameTooltip:AddLine(hint, 0.6, 0.6, 0.6) end
            else
                GameTooltip:AddLine(ns.ObjectFacts(d.id, true, true), 0.8, 0.8, 0.8)
                GameTooltip:AddLine(L.SEARCH_CLICK_CONTENTS, 0.6, 0.6, 0.6)
            end
        end
        GameTooltip:Show()
    end

    -- Open a result (a click, or Enter on the chosen one).
    local function open(d, mouseButton)
        if not selectable(d) then return end
        if d.kind == "recent" then
            if mouseButton == "RightButton" then
                forget(d.text)
                show()
            else
                query = d.text
                ns.SetSearchText(query)
                show()
                ns.FocusSearch()
            end
            return
        end
        if d.kind == "more" then -- that kind's whole list
            current = d.cat
            show()
            return
        end
        if d.kind == "moreplaces" then -- the Places tab, on this search
            ns.ShowMain("places")
            ns.MainPane("places").Restore({ query = query })
            return
        end
        if d.kind == "item" and ns.Wish.IsClick(mouseButton) then -- follow it, or stop
            ns.Wish.Toggle(d.id)
            return
        end
        if (d.kind == "npc" or d.kind == "pnj") and ns.Wish.IsClick(mouseButton) then
            ns.Wish.ToggleNpc(d.id)
            return
        end
        if d.kind == "item" and ns.Wish.ItemMenu(inset, d.id, mouseButton) then return end
        if d.kind == "item" and IsModifiedClick and IsModifiedClick("CHATLINK") then
            local _, link = GetItemInfo(d.id)
            if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
            return
        end
        GameTooltip:Hide()
        remember(query)
        ns.OpenWindow({ kind = d.kind == "pnj" and "npc" or d.kind, id = d.id,
            name = d.kind == "object" and d.name or nil })
    end

    local function onClick(row, mouseButton)
        open(row.item, mouseButton)
    end

    local list = ns.CreateScrollList(inset, {
        name = "LootTrailForeverSearchScrollBar",
        rowHeight = 20,
        rightWidth = 150,
        -- creatures, NPCs and chests: a name over where they are
        units = function(d) return (d.kind == "npc" or d.kind == "pnj" or d.kind == "object") and 2 or 1 end,
        striped = function(d) return d.kind ~= "head" and d.kind ~= "note" and d.kind ~= "more" and d.kind ~= "moreplaces" end,
        setRow = setRow,
        onEnter = onEnter,
        onLeave = function() GameTooltip:Hide() end,
        onClick = onClick,
    })
    list.frame:SetPoint("TOPLEFT", 8, -6)
    list.frame:SetPoint("BOTTOMRIGHT", -24, 6)

    local function notes(...)
        local data = {}
        for i = 1, select("#", ...) do
            data[#data + 1] = { kind = "note", text = (select(i, ...)) }
        end
        return data
    end

    -- The places (instances, zones) whose name holds `q`: rows { kind =
    -- "place" | "area", id, name }, by level (the Places tab lists them all).
    local function placeRows(q)
        local rows = {}
        local fq = (Search.Fold(q or ""):gsub("^%s+", ""):gsub("%s+$", ""))
        if fq == "" then return rows end
        for _, p in ipairs(ns.EveryPlace()) do
            local name = ns.SubjectName(p) or ""
            if Search.Fold(name):find(fq, 1, true) then
                rows[#rows + 1] = { kind = p.kind, id = p.id, name = name }
            end
        end
        return rows
    end

    -- "All": the places named so, then each kind's first results, its count
    -- and "See all" when there are more. The fewer the kinds that have some,
    -- the more of each: a single one, all that was found.
    local function grouped(results, places)
        local data = {}
        local kinds = #places > 0 and 1 or 0
        for _, g in ipairs(GROUPS) do
            for _, r in ipairs(results) do
                if g.kinds[r.kind] then
                    kinds = kinds + 1
                    break
                end
            end
        end
        local most = kinds == 1 and math.huge or kinds == 2 and 2 * GROUP_SIZE or GROUP_SIZE
        if #places > 0 then
            data[#data + 1] = { kind = "head", text = L.SEARCH_CAT_COUNT:format(L.TAB_PLACES, #places) }
            for i = 1, math.min(most, #places) do data[#data + 1] = places[i] end
            if #places > most then
                data[#data + 1] = { kind = "moreplaces", text = L.SEARCH_SEE_ALL:format(#places) }
            end
        end
        for _, g in ipairs(GROUPS) do
            local rows = {}
            for _, r in ipairs(results) do
                if g.kinds[r.kind] then rows[#rows + 1] = r end
            end
            if #rows > 0 then
                local total = math.max(#rows, catCount(g.key) or 0)
                data[#data + 1] = { kind = "head", text = L.SEARCH_CAT_COUNT:format(g.label, total) }
                for i = 1, math.min(most, #rows) do data[#data + 1] = rows[i] end
                if total > math.min(most, #rows) then
                    data[#data + 1] = { kind = "more", cat = g.key, text = L.SEARCH_SEE_ALL:format(total) }
                end
            end
        end
        return data
    end

    function show()
        local valid = #(Search.Fold(query):gsub("%s", "")) >= 2
        local places = placeRows(valid and query or "")
        placeCount = #places
        if not Search.IsReady() then
            header.sub:SetText(L.SEARCH_PREPARING)
            list:SetData(notes(L.SEARCH_PREPARING))
            return
        end
        if not valid then
            -- the recent searches, then how to search
            counts = nil
            header.sub:SetText(L.SEARCH_SUB_HINT)
            local data = {}
            local h = history()
            if #h > 0 then
                data[#data + 1] = { kind = "head", text = L.SEARCH_RECENT }
                for _, q in ipairs(h) do data[#data + 1] = { kind = "recent", text = q } end
                data[#data + 1] = { kind = "note", text = " " }
            end
            for _, n in ipairs(notes(L.SEARCH_HELP_1, L.SEARCH_HELP_2, L.SEARCH_HELP_3, L.SEARCH_HELP_KEYS)) do
                data[#data + 1] = n
            end
            list:SetData(data)
            ns.RefreshNav()
            return
        end
        local cat
        for _, c in ipairs(CATS) do
            if c.key == current then cat = c end
        end
        local results, c = Search.Find(query, cat and cat.kinds)
        counts = c
        wipe(best)
        local found = {} -- only the kinds that have some
        for _, k in ipairs({ { "WISH_COUNT", c.item }, { "SEARCH_N_NPC", c.npc }, { "SEARCH_N_PNJ", c.pnj },
            { "SEARCH_N_BOX", c.object + c.container } }) do
            if k[2] > 0 then found[#found + 1] = ns.CountText(k[1], k[2]) end
        end
        header.sub:SetText(#found > 0 and table.concat(found, ", ") or L.SEARCH_SUB_HINT)
        local data = results
        if current == "all" then
            data = grouped(results, places)
        end
        if #data == 0 then
            data = notes(L.SEARCH_NONE:format(query))
        elseif current ~= "all" and c.filtered > #results then
            data[#data + 1] = { kind = "note", text = L.SEARCH_MORE:format(c.filtered, #results) }
        end
        list:SetData(data)
        ns.RefreshNav()
    end

    -- Search a moment after the last key, not at every one.
    local function schedule()
        token = token + 1
        local mine = token
        C_Timer.After(DEBOUNCE, function()
            if mine == token then show() end
        end)
    end

    return {
        header = header,
        -- back to this tab: the last search again, ready to type
        OnSelect = function()
            Search.Build(show)
            show()
            if ns.SetSearchText then ns.SetSearchText(query) end
            if ns.FocusSearch then ns.FocusSearch() end
        end,
        OnSearch = function(text)
            query = text or ""
            schedule()
        end,
        State = function()
            return { query = query, current = current, offset = list.offset, selected = list.selected }
        end,
        Label = function(state)
            return state.query ~= "" and L.NAV_SEARCH_OF:format(state.query) or L.TAB_SEARCH
        end,
        -- as it was (Back), or on what was typed from another page
        Restore = function(state)
            query, current = state.query or "", state.current or "all"
            token = token + 1 -- a search still waiting is not this one
            ns.SetSearchText(query)
            Search.Build(show)
            show()
            if state.offset then
                list.offset = state.offset
                list:SetData(list.data, true)
            end
            if state.selected then list:Select(state.selected) end
        end,
        NavItems = function()
            local items = { { kind = "header", fold = "search", text = L.TAB_SEARCH } }
            for _, c in ipairs(CATS) do
                local n = catCount(c.key)
                items[#items + 1] = {
                    key = c.key,
                    text = n and L.SEARCH_CAT_COUNT:format(c.label, n) or c.label,
                    active = (c.key == current),
                }
            end
            return items
        end,
        OnNav = function(key)
            current = key
            show()
        end,
        -- the keyboard in the box: up and down choose a result, Enter
        -- opens it (the first one when none is chosen)
        OnArrow = function(key)
            if key ~= "UP" and key ~= "DOWN" then return end
            local data = list.data or {}
            local step = key == "DOWN" and 1 or -1
            local i = list.selected or (step == 1 and 0 or #data + 1)
            repeat i = i + step until i < 1 or i > #data or selectable(data[i])
            if i >= 1 and i <= #data then list:Select(i) end
        end,
        OnEnterKey = function()
            local data = list.data or {}
            local i = list.selected
            if not i then
                for k, d in ipairs(data) do
                    if selectable(d) then
                        i = k
                        break
                    end
                end
            end
            if i then open(data[i], "LeftButton") end
        end,
    }
end
