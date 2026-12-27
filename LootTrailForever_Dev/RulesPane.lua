local ADDON, ns = ...
local L = ns.L

-- The editor of Settings > Databases (Settings.lua): which database is used
-- for what (Rules.lua). On the left the types, by family, each with what it
-- follows; on the right the chosen one: its box "Automatic", its orders (a
-- box and two arrows per database) and what becomes of the items that only
-- the next databases name. Touching an order unticks "Automatic"; ticking it
-- back returns to the advised orders.

local LINE_H, HEAD_H, GAP = 20, 22, 8
local ROW_H = 24
local LEFT_MIN, LEFT_MAX = 168, 230
local COL_MIN, COL_MAX = 196, 270 -- an order's width; two fit side by side or not
local GREY, OFF = "|cff9d9d9d", "|cff6f6f6f"

-- parent: where it goes. io, the page's draft:
--   rules(), extra()                the tables as they are now (Rules.lua)
--   setRule(type, rule), setExtra(type, how)
--   on(key)                         the database is ticked in the list above
--   arrow(parent, up)               an arrow button
-- Returns E: E.frame, E.Layout(width) (places everything, returns its
-- height), E.Refresh(), E.Select(type), E.Selected().
function ns.NewRuleEditor(parent, io)
    local R, S = ns.Rules, ns.Sources
    local E = {}
    local f = CreateFrame("Frame", nil, parent)
    E.frame = f
    local selected = R.GROUPS[1][1]
    local TYPES = {}
    for _, g in ipairs(R.GROUPS) do
        for _, t in ipairs(g) do TYPES[#TYPES + 1] = t end
    end

    -- Why a database would not be asked now, or nil.
    local function absent(k)
        if not io.on(k) then return L.RULE_DB_OFF end
        local st = S.Status(k)
        if st == "missing" or st == "disabled" or st == "error" or st == "empty" then return L["SRC_ST_" .. st:upper()] end
    end

    -- What a type follows, in a word or two, and whether it is the player's.
    local function follows(t)
        if not R.IsOwn(t, io.rules()) then
            return R.Family(t) == "item" and L.RULE_FOLLOW or L.RULE_AUTO, false
        end
        local order, off = R.Order(t, "list", io.rules())
        for _, k in ipairs(order) do
            if not off[k] and not absent(k) then return S.Short(k), true end
        end
        return L.RULE_NONE, true
    end

    local function orderText(t, which)
        local order, off = R.Order(t, which, io.rules())
        local out = {}
        for _, k in ipairs(order) do
            if not off[k] and not absent(k) then out[#out + 1] = S.Short(k) end
        end
        return #out > 0 and table.concat(out, ", ") or L.RULE_NONE
    end

    -- -----------------------------------------------------------------------
    -- The left column
    -- -----------------------------------------------------------------------
    local heads, buttons = {}, {}
    local function tipOf(t)
        GameTooltip:AddLine(R.Name(t), 1, 1, 1)
        local text, own = follows(t)
        if not own then GameTooltip:AddLine(text, 0.6, 0.6, 0.6) end
        if own or R.Family(t) ~= "item" then
            GameTooltip:AddLine(L.RULE_LINE:format(R.HasRate(t) and L.RULE_LIST or L.RULE_ORDER, orderText(t, "list")), nil, nil, nil, true)
            if R.HasRate(t) then
                GameTooltip:AddLine(L.RULE_LINE:format(L.RULE_RATE, orderText(t, "rate")), nil, nil, nil, true)
            end
        end
    end
    for _, g in ipairs(R.GROUPS) do
        local h = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        h:SetJustifyH("LEFT")
        h:SetWordWrap(false)
        h:SetText(L["RULES_" .. g.key:upper()])
        heads[g.key] = h
        for _, t in ipairs(g) do
            local b = CreateFrame("Button", nil, f)
            b:SetHeight(LINE_H)
            b.on = b:CreateTexture(nil, "BACKGROUND")
            b.on:SetAllPoints()
            ns.SetBand(b.on, 1, 0.82, 0, 0.16)
            b.name = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            b.name:SetPoint("LEFT", b, "LEFT", 8, 0)
            b.name:SetJustifyH("LEFT")
            b.name:SetWordWrap(false)
            b.name:SetText(R.Name(t))
            b.state = b:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
            b.state:SetPoint("RIGHT", b, "RIGHT", -6, 0)
            b.state:SetJustifyH("RIGHT")
            b.state:SetWordWrap(false)
            b:SetScript("OnClick", function() E.Select(t) end)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                tipOf(t)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            ns.SetHover(b)
            buttons[t] = b
        end
    end

    -- -----------------------------------------------------------------------
    -- The right card
    -- -----------------------------------------------------------------------
    local card = CreateFrame("Frame", nil, f)
    card.bg = card:CreateTexture(nil, "BACKGROUND")
    card.bg:SetAllPoints()
    ns.SetBand(card.bg, 0.04, 0.04, 0.05, 0.55)
    card.title = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightMedium")
    card.title:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -10)
    card.title:SetJustifyH("LEFT")
    card.auto = ns.CreateCheck(card, "")
    card.auto:SetPoint("TOPLEFT", card, "TOPLEFT", 6, -30)
    card.hint = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    card.hint:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -56)
    card.hint:SetJustifyH("LEFT")
    card.hint:SetWordWrap(true)
    card.hint:SetTextColor(0.7, 0.7, 0.7)
    E.card = card

    -- The type's two orders as they stand, for a rule of the player's own.
    local function snapshot(t)
        local rule = {}
        for _, which in ipairs(R.HasRate(t) and { "list", "rate" } or { "list" }) do
            rule[which], rule[which .. "Off"] = R.Order(t, which, io.rules())
        end
        return rule
    end
    card.auto:SetScript("OnClick", function(self)
        io.setRule(selected, not self:GetChecked() and snapshot(selected) or nil)
    end)

    local function move(which, i, step)
        local rule = snapshot(selected)
        local order = rule[which]
        if not (order[i] and order[i + step]) then return end
        order[i], order[i + step] = order[i + step], order[i]
        io.setRule(selected, rule)
    end
    local function tick(which, key, on)
        local rule = snapshot(selected)
        rule[which .. "Off"][key] = not on or nil
        io.setRule(selected, rule)
    end

    local orders = {} -- "list", "rate": { title, lines }
    local function lineOf(o, i)
        local r = o.lines[i]
        if r then return r end
        r = CreateFrame("Frame", nil, card)
        r:SetHeight(ROW_H)
        r.check = ns.CreateCheck(r, "")
        r.check:SetSize(22, 22)
        r.check:SetPoint("LEFT", r, "LEFT", 0, 0)
        r.check.label:SetFontObject(GameFontHighlightSmall)
        r.check.label:SetJustifyH("LEFT")
        r.check.label:SetWordWrap(false)
        r.check:SetScript("OnClick", function(self) tick(o.which, r.key, self:GetChecked() and true or false) end)
        r.down = io.arrow(r, false)
        r.down:SetPoint("RIGHT", r, "RIGHT", 0, 0)
        r.up = io.arrow(r, true)
        r.up:SetPoint("RIGHT", r.down, "LEFT", -2, 0)
        r.up:SetScript("OnClick", function() move(o.which, i, -1) end)
        r.down:SetScript("OnClick", function() move(o.which, i, 1) end)
        local function enter(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(S.Title(r.key), 1, 1, 1)
            local why = absent(r.key)
            if why then GameTooltip:AddLine(why, 1, 0.3, 0.3, true) end
            if R.Fixed(selected, r.key) then
                GameTooltip:AddLine(L.RULE_FIXED, nil, nil, nil, true)
            else
                local reader = S.Reader(r.key)
                local desc = L["SRC_DESC_" .. r.key:upper()] or (reader and reader.desc)
                if desc then GameTooltip:AddLine(desc, nil, nil, nil, true) end
            end
            GameTooltip:Show()
        end
        r.check:SetMotionScriptsWhileDisabled(true)
        r.check:SetScript("OnEnter", enter)
        r.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
        o.lines[i] = r
        return r
    end
    for _, which in ipairs({ "list", "rate" }) do
        local o = { which = which, lines = {} }
        o.title = card:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        o.title:SetJustifyH("LEFT")
        o.title:SetWordWrap(false)
        orders[which] = o
    end
    E.orders = orders

    card.extraText = card:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    card.extraText:SetJustifyH("LEFT")
    card.extraText:SetWordWrap(true)
    card.extraText:SetText(L.RULE_EXTRA)
    local function extraName(how) return L["RULE_EXTRA_" .. how:upper()] end
    card.extra = ns.CreateDropdown(card, COL_MIN)
    if card.extra then
        card.extra:SetupMenu(function(_, root)
            for _, how in ipairs(R.EXTRAS) do
                root:CreateRadio(extraName(how),
                    function(x) return R.Extra(selected, io.extra()) == x end,
                    function(x) io.setExtra(selected, x ~= "fold" and x or nil) end, how)
            end
        end)
    end

    -- The orders of the chosen type count: a type of items that follows the
    -- source has none of its own yet, they read greyed.
    local function live() return R.Family(selected) ~= "item" or R.IsOwn(selected, io.rules()) end

    local width = 0
    local function drawOrder(which, x, y, w)
        local o = orders[which]
        local shown = which == "list" or R.HasRate(selected)
        o.title:SetShown(shown)
        local n = 0
        if shown then
            o.title:SetText(R.HasRate(selected) and L["RULE_" .. which:upper()] or L.RULE_ORDER)
            o.title:ClearAllPoints()
            o.title:SetPoint("TOPLEFT", card, "TOPLEFT", x, -y)
            o.title:SetWidth(w)
            local order, off = R.Order(selected, which, io.rules())
            n = #order
            for i, k in ipairs(order) do
                local r = lineOf(o, i)
                r.key = k
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", card, "TOPLEFT", x - 4, -(y + HEAD_H + (i - 1) * ROW_H))
                r:SetWidth(w + 4)
                r.check:SetChecked(not off[k])
                r.check:SetEnabled(not R.Fixed(selected, k))
                local dim = off[k] or absent(k)
                r.check.label:SetText((dim and OFF or "") .. i .. ". " .. S.Title(k) .. (dim and "|r" or ""))
                r.check.label:SetWidth(w - 22 - 2 * 24 - 8)
                r.check:SetHitRectInsets(0, -(w - 22 - 2 * 24 - 8), 0, 0)
                r.up:SetEnabled(i > 1)
                r.down:SetEnabled(i < n)
                r:SetAlpha(live() and 1 or 0.6)
                r:Show()
            end
        end
        for i = n + 1, #o.lines do o.lines[i]:Hide() end
        return shown and HEAD_H + n * ROW_H or 0
    end

    local function drawCard(w)
        local rules = io.rules()
        local own, item = R.IsOwn(selected, rules), R.Family(selected) == "item"
        card.title:SetText(R.Name(selected))
        card.auto:SetChecked(not own)
        card.auto.label:SetText(item and L.RULE_FOLLOW_BOX or L.RULE_AUTO_BOX)
        card.auto:SetHitRectInsets(0, -((card.auto.label:GetStringWidth() or 0) + 6), 0, 0)
        local none = own and orderText(selected, "list") == L.RULE_NONE
        card.hint:SetText(none and L.RULE_HINT_NONE or (own and (item and L.RULE_HINT_ITEM or L.RULE_HINT_OWN))
            or (item and L.RULE_HINT_FOLLOW or L.RULE_HINT_AUTO))
        card.hint:SetWidth(w - 20)
        local y = 56 + math.max(12, card.hint:GetStringHeight() or 0) + 12
        local colW = math.min(COL_MAX, math.floor((w - 20 - 16) / 2))
        if colW >= COL_MIN and R.HasRate(selected) then
            local a, b = drawOrder("list", 10, y, colW), drawOrder("rate", 10 + colW + 16, y, colW)
            y = y + math.max(a, b)
        else
            colW = math.min(COL_MAX, w - 20)
            y = y + drawOrder("list", 10, y, colW)
            if R.HasRate(selected) then y = y + 10 end
            y = y + drawOrder("rate", 10, y, colW)
        end
        local extras = R.HasRate(selected) and live()
        card.extraText:SetShown(extras)
        if card.extra then card.extra:SetShown(extras) end
        if extras then
            y = y + 12
            card.extraText:ClearAllPoints()
            card.extraText:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -y)
            card.extraText:SetWidth(w - 20)
            y = y + math.max(14, card.extraText:GetStringHeight() or 0) + 6
            if card.extra then
                card.extra:ClearAllPoints()
                card.extra:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -y)
                card.extra:SetWidth(math.min(w - 20, COL_MAX))
                card.extra:OverrideText(extraName(R.Extra(selected, io.extra())))
                y = y + 26
            end
        end
        return y + 10
    end

    function E.Layout(w)
        width = w
        local leftW = math.min(LEFT_MAX, math.max(LEFT_MIN, math.floor(w * 0.36)))
        local y = 0
        for n, g in ipairs(R.GROUPS) do
            if n > 1 then y = y + GAP end
            local h = heads[g.key]
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -y - 4)
            h:SetWidth(leftW - 4)
            y = y + HEAD_H
            for _, t in ipairs(g) do
                local b = buttons[t]
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
                b:SetWidth(leftW)
                b.on:SetShown(t == selected)
                local text, own = follows(t)
                b.state:SetText((own and "|cffffd100" or GREY) .. text .. "|r")
                -- the name first; what it follows in the room left
                local room = leftW - 8 - 6 - 8 - math.ceil(b.name:GetStringWidth() or 0)
                b.state:SetWidth(math.max(1, room))
                b.state:SetShown(room > 30)
                y = y + LINE_H
            end
        end
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", f, "TOPLEFT", leftW + 10, -2)
        local cardW = w - leftW - 10
        card:SetWidth(cardW)
        local h = drawCard(cardW)
        local tall = math.max(y, h + 2)
        card:SetHeight(tall - 2)
        f:SetSize(w, tall)
        return tall
    end

    function E.Refresh()
        if width > 0 then return E.Layout(width) end
        return 0
    end
    function E.Selected() return selected end
    function E.Select(t)
        selected = t
        if io.redraw then io.redraw() end
    end

    -- What the settings' search looks through.
    function E.SearchText()
        local out = { L.RULE_LIST, L.RULE_RATE, L.RULE_EXTRA }
        for _, t in ipairs(TYPES) do out[#out + 1] = R.Name(t) end
        return table.concat(out, " ")
    end
    return E
end
