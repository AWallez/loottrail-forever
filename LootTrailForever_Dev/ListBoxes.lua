local ADDON, ns = ...
local L = ns.L

-- A farm list's page (WishPane.lua), over its items: what the tooltips show
-- while the list is on, as boxes to tick (Groups.lua, Wishlist.lua). One box
-- for the whole page; one over each family (the followed items, how it is
-- got, its type, its quality), greyed when some of its boxes alone are
-- ticked; then the boxes. Beside the window, the tooltip as the list makes
-- it, drawn again at each box (ns.NewTipPreview). The page of the lists on
-- together (W.Every) has the same boxes, greyed: each says in its tooltip
-- which lists tick it.

local BOX_H, HEAD_H, COL_MIN = 24, ns.FAMILY_H, 160
local FOLD_FROM = 12 -- more followed items than that: folded until opened

local GetItemQualityByID = C_Item and C_Item.GetItemQualityByID

local function boxEnter(self)
    if not self.fillTip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    self.fillTip()
    GameTooltip:Show()
end
local function boxLeave() GameTooltip:Hide() end

-- content: where the rows go. Returns B: Layout(list, width, query, items)
-- draws the boxes from the top and returns how tall they are (the list's own
-- items, `items` of them shown, go under their title); Hide().
function ns.NewListBoxes(content)
    local W, G = ns.Wish, ns.Groups
    local B = {}
    local heads, boxes, used = {}, {}, 0
    local open -- the followed items, unfolded by the player (nil: by their number)
    local list, query, width, y

    -- The page's own row: every box at once.
    local top = CreateFrame("Frame", nil, content)
    top:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    top.check = ns.CreateCheck(top, L.LIST_EVERY)
    top.check:SetPoint("TOPLEFT", top, "TOPLEFT", 0, 0)
    top.check.label:SetFontObject(GameFontNormal)
    top.check:SetScript("OnClick", function() W.SetAll(list.key, W.PageState(list) ~= "all") end)
    top.check.fillTip = function()
        GameTooltip:AddLine(L.LIST_EVERY, 1, 1, 1)
        GameTooltip:AddLine(list.set and (list.base and L.LISTS_EVERY_BASE or L.LISTS_EVERY_HOW) or L.LIST_EVERY_TIP, nil, nil, nil, true)
    end
    top.text = top:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    top.text:SetPoint("TOPLEFT", top, "TOPLEFT", 4, -30)
    top.text:SetJustifyH("LEFT")
    top.text:SetTextColor(0.7, 0.7, 0.7)
    top.check:SetScript("OnEnter", boxEnter)
    top.check:SetScript("OnLeave", boxLeave)
    B.top = top

    -- A family's title: its box, its name, how many of its boxes are ticked.
    local function head(key, text, state, onToggle, tip, fold)
        local h = heads[key]
        if not h then
            h = ns.NewFamilyHead(content, boxEnter, boxLeave)
            heads[key] = h
        end
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        h:SetWidth(width)
        h.check.label:SetText(text)
        h.check:SetHitRectInsets(0, -((h.check.label:GetStringWidth() or 0) + 6), 0, 0)
        ns.SetCheckState(h.check, state)
        ns.SetCheckReadOnly(h.check, list.set ~= nil)
        h.state, h.used = state, true
        h.check:SetScript("OnClick", function() onToggle(h.state ~= "all") end)
        h.check.fillTip = function()
            GameTooltip:AddLine(text, 1, 1, 1)
            GameTooltip:AddLine(tip, nil, nil, nil, true)
            if not list.set then GameTooltip:AddLine(L.LIST_HEAD_TIP, 0.6, 0.6, 0.6, true) end
        end
        ns.SetFamilyFold(h, fold and fold.closed, fold and fold.toggle)
        h:Show()
        y = y + HEAD_H + 2
    end

    -- Boxes in columns: rows = { { text, on, set(on), tip() } }.
    local function grid(rows, columns)
        local colW = math.floor(width / columns)
        for i, r in ipairs(rows) do
            used = used + 1
            local cb = boxes[used]
            if not cb then
                cb = ns.CreateCheck(content, "")
                cb.label:SetJustifyH("LEFT")
                cb.label:SetWordWrap(false)
                cb:SetScript("OnEnter", boxEnter)
                cb:SetScript("OnLeave", boxLeave)
                boxes[used] = cb
            end
            local col = (i - 1) % columns
            cb:ClearAllPoints()
            cb:SetPoint("TOPLEFT", content, "TOPLEFT", 8 + col * colW, -(y + math.floor((i - 1) / columns) * BOX_H))
            cb.label:SetText(r.text)
            cb.label:SetWidth(colW - 36)
            cb:SetHitRectInsets(0, -(colW - 36), 0, 0)
            ns.SetCheckState(cb, r.on)
            ns.SetCheckReadOnly(cb, list.set ~= nil)
            cb.key = r.key
            cb:SetScript("OnClick", function(self) r.set(self:GetChecked() and true or false) end)
            cb.fillTip = r.tip
            cb:Show()
        end
        y = y + math.ceil(#rows / columns) * BOX_H + 8
    end

    -- on the page of the lists on together: those that tick this one
    local function from(names)
        GameTooltip:AddLine(#names > 0 and L.LISTS_EVERY_IN:format(table.concat(names, ", ")) or L.LISTS_EVERY_OUT,
            1, 0.82, 0, true)
    end

    local function matches(name)
        return query == "" or ns.Matches(name, query)
    end

    local function followed(key)
        local all, rows = W.List(), {}
        local closed
        if open ~= nil then closed = not open else closed = #all > FOLD_FROM end
        if query ~= "" then closed = false end -- looking for one
        for _, id in ipairs(all) do
            local name = ns.ItemName(id) or L.UNKNOWN_ITEM:format(id)
            if matches(name) then
                rows[#rows + 1] = { key = id, on = W.ShowsFollowed(list, id),
                    text = ns.QualityHex((GetItemQualityByID and GetItemQualityByID(id)) or 1) .. name .. "|r",
                    set = function(on) W.SetFollowed(key, on, id) end,
                    tip = function()
                        GameTooltip:SetItemByID(id)
                        if list.set then from(W.FollowedIn(list, id)) end
                    end }
            end
        end
        if #rows == 0 and query ~= "" then return end
        head("follow", L.LIST_FOLLOWED:format(#all), W.FollowedState(list), function(on) W.SetFollowed(key, on) end,
            L.LIST_FOLLOWED_TIP, #rows > 0 and { closed = closed, toggle = function()
                open = closed
                B.onFold()
            end } or nil)
        if not closed and #rows > 0 then grid(rows, math.max(1, math.floor(width / 240))) else y = y + 6 end
    end

    function B.Layout(l, w, q, items)
        list, width, query, y, used = l, w, q, 0, 0
        for _, h in pairs(heads) do h.used = false end
        local key, base = l.key, l.key == W.BASE
        top:SetWidth(w)
        top.text:SetWidth(w - 8)
        top.text:SetText(l.set and (l.base and L.LISTS_EVERY_BASE or L.LISTS_EVERY_HOW) or base and L.LIST_BASE_HOW or L.LIST_HOW)
        ns.SetCheckState(top.check, W.PageState(l))
        ns.SetCheckReadOnly(top.check, l.set ~= nil)
        top:SetHeight(30 + (top.text:GetStringHeight() or 12))
        top:Show()
        y = 30 + math.max(12, top.text:GetStringHeight() or 0) + 10

        followed(key)
        for _, f in ipairs(G.FAMILIES) do
            local rows = {}
            for _, g in ipairs(f) do
                if matches(G.Name(g)) then
                    rows[#rows + 1] = { key = g, text = G.Label(g), on = not l.off[g],
                        set = function(on) W.SetBox(key, g, on) end,
                        tip = function()
                            GameTooltip:AddLine(G.Label(g), 1, 1, 1)
                            GameTooltip:AddLine(G.Tip(g), nil, nil, nil, true)
                            if l.set then from(W.TickedIn(l, g)) end
                        end }
                end
            end
            if #rows > 0 then
                head(f.key, G.FamilyName(f), G.State(f, l.off), function(on) W.SetFamily(key, f.key, on) end,
                    L["GROUPS_TIP_" .. f.key:upper()])
                grid(rows, math.max(2, math.floor(w / COL_MIN)))
            end
        end
        -- the list's own items: their title, then the page's cards
        local n = W.Count(l)
        if not base and (items > 0 or query == "") and (n > 0 or not l.set) then
            head("own", L.LIST_OWN:format(n), W.OwnState(l), function(on) W.SetOwn(key, on) end, L.LIST_OWN_TIP)
            heads.own.check:SetEnabled(n > 0 and not l.set)
            y = y + 4
        end
        for _, h in pairs(heads) do if not h.used then h:Hide() end end
        for i = used + 1, #boxes do boxes[i]:Hide() end
        B.boxes, B.heads, B.used = boxes, heads, used
        return y
    end

    function B.Hide()
        top:Hide()
        for _, h in pairs(heads) do h:Hide() end
        for _, cb in ipairs(boxes) do cb:Hide() end
    end

    B.onFold = function() end -- the page is to be laid out again (WishPane.lua)
    return B
end

-- ---------------------------------------------------------------------------
-- The tooltip as a list makes it (or the settings: Settings.lua), beside the
-- window
-- ---------------------------------------------------------------------------

local ROOM = 200     -- less than that on both sides of the window: no preview
local TABS_W = 44    -- the window's tabs, on its right edge
local TRY = 12       -- how many of the creatures seen last are tried
-- When none of them gives anything the list shows: loot of every kind (a
-- boss, an ogre with pockets, a wolf, two more bosses, a vein, an herb, a chest).
local EXAMPLES = { { "npc", 639 }, { "npc", 11440 }, { "npc", 1922 }, { "npc", 10363 }, { "npc", 11502 },
    { "object", 1731 }, { "object", 1618 }, { "object", 2850 } }

local BAG, CLOTH = 4632, 2592 -- the settings' examples: an Ornate Bronze Lockbox, Wool Cloth
function ns.NewTipPreview(pane, name)
    local W = ns.Wish
    local P = {}
    local tip, subject

    -- What to show the list on: what it was, else the creature or the chest
    -- seen last that gives something of it; world drops alone if nothing else.
    -- only: that kind alone.
    local function pick(l, only)
        local try, tried, world = {}, 0, nil
        local function add(kind, id)
            if not only or kind == only then try[#try + 1] = { kind = kind, id = id } end
        end
        if subject then add(subject.kind, subject.id) end
        for _, r in ipairs(ns.db.recent or {}) do
            if (r.kind == "npc" or r.kind == "object") and tried < TRY then
                tried = tried + 1
                add(r.kind, r.id)
            end
        end
        for _, e in ipairs(EXAMPLES) do add(e[1], e[2]) end
        for _, s in ipairs(try) do
            local shows = W.Shows(s.kind, s.id, l)
            if shows == "named" then return s end
            world = world or shows and s
        end
        return world or try[1]
    end

    -- On the window's right, after its tabs, or on its left: where there is
    -- room for it (need: its width).
    local function place(main, need)
        local scale = (main:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
        local left, right = main:GetLeft(), main:GetRight()
        if not (left and right) then return true end
        left, right = left * scale, (UIParent:GetWidth() or 0) - right * scale - TABS_W
        if math.max(left, right) < ROOM then return false end
        tip:ClearAllPoints()
        if right >= need or (left < need and right >= left) then
            tip:SetPoint("TOPLEFT", main, "TOPRIGHT", TABS_W, -30)
        else
            tip:SetPoint("TOPRIGHT", main, "TOPLEFT", -4, -30)
        end
        return true
    end

    function P.Hide()
        if tip then tip:Hide() end
    end

    -- fill(tip) writes it.
    local function draw(fill)
        local main = _G.LootTrailForeverMainFrame
        -- the page may be drawn again with the window closed (names that load):
        -- nothing would take the tooltip off the screen then
        if not (main and pane:IsVisible()) then return P.Hide() end
        if not tip then
            tip = CreateFrame("GameTooltip", name or "LootTrailForeverListPreview", UIParent, "GameTooltipTemplate")
            tip:SetClampedToScreen(true)
            P.tip = tip
        end
        tip:SetOwner(pane, "ANCHOR_NONE")
        if not place(main, 300) then return P.Hide() end
        fill(tip)
        place(main, (tip:GetWidth() or 0) + 8) -- its real width, now that it is written
        tip:SetFrameStrata("HIGH") -- as the window: the game's own tooltips stay over it
    end

    P.Show = ns.Safe(function(l)
        if not l then return P.Hide() end
        subject = pick(l)
        P.subject = subject
        draw(function(t) ns.PreviewTip(t, l, subject) end)
    end, "ListBoxes.lua")

    -- As the settings make it: over(key), a setting not saved yet, or nil;
    -- what: "npc", "object" (a chest), "item" (a bag) or "source" (where to
    -- get an item).
    P.ShowSettings = ns.Safe(function(over, what)
        if what == "item" or what == "source" then
            P.subject = { kind = "item", id = what == "item" and BAG or CLOTH, what = what }
        else
            subject = pick(W.Every() or W.Base(), what)
            P.subject = subject
        end
        draw(function(t) ns.PreviewSettings(t, P.subject, over) end)
    end, "ListBoxes.lua")

    pane:HookScript("OnHide", P.Hide)
    return P
end
