local ADDON, ns = ...
local L = ns.L

-- Laid out like the game's Options pages: a gold label on the left, its
-- control on the right, white section titles. Each section and each row is a
-- block; the page stacks the blocks of the chosen category ("all" by
-- default) that match the search.
local LABEL_X, LABEL_W = 16, 190
local CONTROL_X, CONTROL_W = 214, 190
local ROW_H = 32
-- Item classes found in Classic loot, in display order.
local ITEM_CLASSES = { 2, 4, 0, 7, 5, 9, 12, 15, 1, 6, 11, 13 }
local SORTS = { "priority", "chance", "quality", "name", "type" }

-- Opening Blizzard's settings panel is blocked in combat.
local function openCategory(categoryID, scrollTo)
    if InCombatLockdown() then
        ns.Print(L.COMBAT_BLOCKED)
        return
    end
    if categoryID and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(categoryID, scrollTo)
    end
end

-- Options > AddOns > LootTrail Forever
function ns.OpenSettings()
    local category = ns.settingsCategory
    openCategory(category and category:GetID())
end

-- The keys of the loot window and of the farm window, set here the way
-- Options > Keybindings does it (SetBinding, then SaveBindings), so the
-- game's panel need not be opened. Blizzard's rows are never embedded in our
-- pages (that taints secure code). A key taken by another action moves
-- over, as in Blizzard's panel, and the chat says which action lost it.
-- Bindings cannot change in combat.
local OPEN_ACTION = "LOOTTRAIL_OPEN"
local FARM_ACTION = "LOOTTRAIL_FARM" -- Bindings.xml, FarmWindow.lua; the others: Main.lua, KEYS

local function keyName(key)
    return (GetBindingText and GetBindingText(key)) or key
end

-- slots: the two keys of the game's panel, each nil (as it is), false
-- (none) or a key. Every key of the action is freed, then the chosen ones
-- are bound again (a key taken by another action moves over).
local function setKeys(action, slots)
    if InCombatLockdown() then
        ns.Print(L.COMBAT_BLOCKED)
        return
    end
    local current = { GetBindingKey(action) }
    local final, seen = {}, {}
    for i = 1, 2 do
        local k = slots[i]
        if k == nil then k = current[i] end
        if k and not seen[k] then
            seen[k] = true
            final[#final + 1] = k
        end
    end
    for _, old in ipairs(current) do SetBinding(old, nil) end
    for _, key in ipairs(final) do
        local previous = GetBindingAction(key)
        if SetBinding(key, action) then
            if previous and previous ~= "" and previous ~= action then
                ns.Print(L.KEY_REPLACED:format(keyName(key), _G["BINDING_NAME_" .. previous] or previous))
            end
        else
            ns.Print(L.KEY_FAILED:format(keyName(key)))
        end
    end
    SaveBindings(GetCurrentBindingSet())
    if action == OPEN_ACTION then ns.db.keyAssigned = true end
end

-- Key pickers: the middle, 4th and 5th mouse buttons count as keys.
local MOUSE_KEYS = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }
-- the mouse buttons a click shortcut may use (Wishlist.lua reads them back)
local CLICK_BUTTONS = { LeftButton = true, RightButton = true, MiddleButton = true }
local MODIFIER_KEYS = { LSHIFT = "SHIFT", RSHIFT = "SHIFT", LCTRL = "CTRL", RCTRL = "CTRL",
    LALT = "ALT", RALT = "ALT", LMETA = "META", RMETA = "META" }

-- The key with the modifiers held, as bindings write it ("ALT-CTRL-SHIFT-L").
local function chordOf(key)
    if CreateKeyChordStringUsingMetaKeyState then
        return CreateKeyChordStringUsingMetaKeyState(key)
    end
    return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
        .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
end

-- The modifiers down now, plus `extra` (the one just pressed), in binding
-- order: "ALT-CTRL", and how many.
local MOD_ORDER = { "ALT", "CTRL", "SHIFT" }
local MOD_DOWN = { ALT = IsAltKeyDown, CTRL = IsControlKeyDown, SHIFT = IsShiftKeyDown }
local function modifierCombo(extra)
    local parts = {}
    for _, m in ipairs(MOD_ORDER) do
        if m == extra or MOD_DOWN[m]() then parts[#parts + 1] = m end
    end
    return table.concat(parts, "-"), #parts
end

local function className(classID)
    local name = C_Item and C_Item.GetItemClassInfo and C_Item.GetItemClassInfo(classID)
    if not name and GetItemClassInfo then
        name = GetItemClassInfo(classID)
    end
    return name or (L.TYPE_OTHER .. " " .. classID)
end

-- Build the settings into `parent`. Returns the page:
--   page.sections = { { key, label } }, page.Show(key), page.Search(text),
--   page.Reset(key), page.Refresh(), page.Save()
-- Nothing changes before "Save" (bottom right): the page works on a draft.
-- Saving applies it at once, without reloading the interface; the game
-- writes it to disk when the player logs out.
local SAVE_BAR = 34 -- room under the settings for the Save button

-- place(button, label): where the Save button goes, outside the page (the
-- window puts it in its bottom band); without it, under the settings.
function ns.BuildSettings(parent, top, place)
    -- The draft: values by setting, tables copied on their first change,
    -- and the windows' keys (pendingKeys[action][i]: a key, false: none).
    local draft, draftTables, pendingKeys = {}, {}, {}
    local saveButton, unsaved
    local updateDeps -- settings that depend on another one (defined below)
    local relayout -- places the rows again, the page not scrolled (defined below)
    local updatePreview -- the tooltip beside the window (defined below)
    local function isDirty()
        return next(draft) ~= nil or next(draftTables) ~= nil or next(pendingKeys) ~= nil
    end
    local function changed()
        local dirty = isDirty()
        if saveButton then saveButton:SetEnabled(dirty) end
        if unsaved then unsaved:SetShown(dirty) end
        if updateDeps then updateDeps() end
        if updatePreview then updatePreview() end
    end
    local touched -- the setting changed last: what the preview is on
    local function get(key)
        if draft[key] ~= nil then return draft[key] end
        return ns.db[key]
    end
    local function set(key, v)
        touched = key
        if v == ns.db[key] then draft[key] = nil else draft[key] = v end
        changed()
    end
    local function getIn(t, k)
        return (draftTables[t] or ns.db[t] or {})[k]
    end
    local function setIn(t, k, v)
        if not draftTables[t] then draftTables[t] = ns.CopyDefault(ns.db[t] or {}) end
        draftTables[t][k] = v
        changed()
    end
    local function resetKey(key)
        if key == "collapsed.world" then
            setIn("collapsed", "world", true)
        elseif key == "prioState" then -- how each group shows
            for _, g in ipairs(ns.Prio.All()) do
                setIn("prioHidden", g, ns.DEFAULTS.prioHidden[g])
                setIn("collapsed", "p:" .. g, ns.DEFAULTS.collapsed["p:" .. g])
            end
        elseif key == "routeSkip" then -- none, until a box is unticked
            draftTables[key] = {}
            changed()
        elseif type(ns.DEFAULTS[key]) == "table" then
            draftTables[key] = ns.CopyDefault(ns.DEFAULTS[key])
            changed()
        else
            set(key, ns.DEFAULTS[key])
        end
    end

    local host, scroll = parent, nil
    local ok, sf = pcall(ns.NewScrollFrame, parent, nil, ROW_H) -- the game's minimal scroll bar (UI.lua)
    if ok and sf then
        scroll = sf
        sf:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, top or -4)
        sf:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -26, place and 4 or SAVE_BAR)
        host = CreateFrame("Frame", nil, sf)
        host:SetSize(CONTROL_X + CONTROL_W + 20, 10)
        sf:SetScrollChild(host)
        sf:SetScript("OnSizeChanged", function(_, w)
            host:SetWidth(math.max(CONTROL_X + CONTROL_W + 20, w or 0))
        end)
        -- One wheel notch or arrow click = one setting row.
        sf:SetScript("OnMouseWheel", function(self, delta)
            local range = self:GetVerticalScrollRange() or 0
            local v = math.max(0, math.min(range, self:GetVerticalScroll() - delta * ROW_H))
            self:SetVerticalScroll(v)
        end)
        if sf.ScrollBar then
            sf.ScrollBar.scrollStep = ROW_H
        end
    end

    local page = { sections = {} }
    local sections, refreshers, deps = {}, {}, {}
    local current, query = "all", ""
    local NORMAL = NORMAL_FONT_COLOR or { r = 1, g = 0.82, b = 0 }
    local INDENT = 18

    -- opts.alone: shown only when chosen, never in All settings (Shortcuts:
    -- its rows are in their own sections too)
    local function section(key, label, resets, opts)
        local s = { key = key, label = label, rows = {}, resets = resets or {}, alone = opts and opts.alone }
        s.title = CreateFrame("Frame", nil, host)
        s.title:SetHeight(40)
        local fs = s.title:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
        fs:SetPoint("BOTTOMLEFT", s.title, "BOTTOMLEFT", 4, 8)
        fs:SetText(label)
        sections[#sections + 1] = s
        page.sections[#page.sections + 1] = { key = key, label = label }
        return s
    end

    -- A smaller title inside a section, over the rows that follow it; it
    -- shows while one of them does.
    local function subsection(s, label)
        local r = CreateFrame("Frame", nil, host)
        r:SetHeight(30)
        r.isSub = true
        local fs = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        fs:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", LABEL_X - 4, 6)
        fs:SetText(label)
        s.rows[#s.rows + 1] = r
        s.sub = r
        return r
    end

    -- As in the game's options: hovering a row lights it up (a faint white
    -- band) and its tooltip gives the setting's name, then what it does in
    -- gold. The zone is the label's; the row's controls show the same.
    -- title and desc may be functions, for a row whose subject changes.
    local function hoverable(r, title, desc, zoneHeight)
        local hl = r:CreateTexture(nil, "BACKGROUND")
        hl:SetPoint("TOPLEFT", r, "TOPLEFT", 2, 0)
        hl:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -2, 0)
        ns.SetBand(hl, 1, 1, 1, 0.07)
        hl:Hide()
        local zone = CreateFrame("Frame", nil, r)
        zone:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
        if zoneHeight then
            zone:SetSize(CONTROL_X - 6, zoneHeight)
        else
            zone:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", CONTROL_X - 6, 0)
        end
        zone:SetFrameLevel(r:GetFrameLevel()) -- under the controls
        zone:EnableMouse(true)
        local function enter()
            hl:Show()
            GameTooltip:SetOwner(zone, "ANCHOR_RIGHT")
            GameTooltip:SetText(type(title) == "function" and title() or title, 1, 1, 1)
            local d = type(desc) == "function" and desc() or desc
            if d and d ~= "" then
                GameTooltip:AddLine(d, NORMAL.r, NORMAL.g, NORMAL.b, true)
            end
            GameTooltip:Show()
        end
        local function leave()
            hl:Hide()
            GameTooltip:Hide()
        end
        zone:SetScript("OnEnter", enter)
        zone:SetScript("OnLeave", leave)
        r.hoverEnter, r.hoverLeave = enter, leave
    end

    -- The row's tooltip on its controls too (a slider's parts included).
    local function hoverControl(r, ctl)
        if not (ctl and r.hoverEnter) then return end
        for _, f in ipairs({ ctl, ctl.Slider, ctl.Back, ctl.Forward }) do
            if f and f.HookScript then
                f:HookScript("OnEnter", r.hoverEnter)
                f:HookScript("OnLeave", r.hoverLeave)
            end
        end
    end

    -- A row: gold label on the left, control column from CONTROL_X. A long
    -- label wraps and the row grows to fit it (never cut); fit() runs again
    -- at each layout, once the game has measured the text. opts: desc (the
    -- tooltip), indent (under the setting it depends on), on() (false:
    -- greyed and disabled), zoneHeight (the hover zone's, for tall rows),
    -- when() (false: not on the page).
    local function row(s, label, height, searchText, opts)
        opts = opts or {}
        local r = CreateFrame("Frame", nil, host)
        local base = height or ROW_H
        r:SetHeight(base)
        r.searchText = (searchText or label or "") .. " " .. (opts.desc or "")
        r.sub = s.sub
        r.when = opts.when
        r.controls = {}
        local x = LABEL_X + (opts.indent and INDENT or 0)
        if label and label ~= "" then
            local fs = r:CreateFontString(nil, "ARTWORK", "GameFontNormal")
            fs:SetPoint(opts.zoneHeight and "TOPLEFT" or "LEFT", r, opts.zoneHeight and "TOPLEFT" or "LEFT",
                x, opts.zoneHeight and -6 or 0)
            fs:SetWidth((opts.labelW or LABEL_W) - (x - LABEL_X))
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(true)
            fs:SetText(label)
            if not opts.zoneHeight then
                function r.fit()
                    local h = (fs:GetStringHeight() or 0) + 12
                    r:SetHeight(math.max(base, h))
                end
                r.fit()
            end
            hoverable(r, label, opts.desc, opts.zoneHeight)
        end
        if opts.on then deps[#deps + 1] = { row = r, on = opts.on } end
        s.rows[#s.rows + 1] = r
        return r
    end

    -- A setting's label and its description: L.SET_<id>, L.SET_<id>_DESC.
    local function texts(id, opts)
        opts = opts or {}
        opts.desc = opts.desc or L["SET_" .. id .. "_DESC"]
        return L["SET_" .. id] or id, opts
    end

    local function check(s, id, getValue, setValue, opts)
        local label
        label, opts = texts(id, opts)
        local r = row(s, label, nil, nil, opts)
        local cb = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
        cb:SetSize(26, 26)
        if cb.Text then cb.Text:SetText("") end
        if cb.text then cb.text:SetText("") end
        cb:SetPoint("LEFT", r, "LEFT", CONTROL_X, 0)
        cb:SetScript("OnClick", function(self) setValue(self:GetChecked() and true or false) end)
        r.controls[#r.controls + 1] = cb
        hoverControl(r, cb)
        refreshers[#refreshers + 1] = function() cb:SetChecked(getValue() and true or false) end
    end

    local function checkKey(s, id, key, opts)
        check(s, id, function() return get(key) end, function(v) set(key, v) end, opts)
    end

    local function slider(s, id, key, lo, hi, format, opts)
        local label
        label, opts = texts(id, opts)
        local r = row(s, label, nil, nil, opts)
        local sl = ns.CreateSlider(r, CONTROL_W - 40, lo, hi,
            function() return get(key) end,
            function(v) set(key, v) end, format)
        sl:SetPoint("LEFT", r, "LEFT", CONTROL_X, 0)
        r.controls[#r.controls + 1] = sl
        hoverControl(r, sl)
        refreshers[#refreshers + 1] = sl.Refresh
    end

    local function dropdown(s, id, setup, refresh, opts)
        local label
        label, opts = texts(id, opts)
        local r = row(s, label, nil, nil, opts)
        local dd = ns.CreateDropdown(r, CONTROL_W)
        if dd then
            dd:SetPoint("LEFT", r, "LEFT", CONTROL_X, 0)
            setup(dd)
            r.controls[#r.controls + 1] = dd
            hoverControl(r, dd)
            refreshers[#refreshers + 1] = function() refresh(dd) end
        end
    end

    local function button(s, id, text, onClick)
        local label, opts = texts(id)
        local r = row(s, label, ROW_H, (label or "") .. " " .. text, opts)
        local b = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        b:SetSize(CONTROL_W, 22)
        b:SetPoint("LEFT", r, "LEFT", CONTROL_X, 0)
        b:SetText(text)
        b:SetScript("OnClick", onClick)
        hoverControl(r, b)
    end

    -- Check boxes over the keys of a table in which false means "hidden",
    -- under a gold label, `perRow` to a row.
    -- shownTrue: true means "shown" instead (the table holds the shown ones);
    -- "left": true means "left out".
    local function grid(s, label, keys, tableKey, textOf, perRow, colWidth, desc, shownTrue)
        local lines = math.ceil(#keys / perRow)
        local names = { label }
        for _, k in ipairs(keys) do names[#names + 1] = textOf(k):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
        local r = row(s, label, 28 + lines * 26 + 6, table.concat(names, " "), { desc = desc, zoneHeight = 26 })
        for i, k in ipairs(keys) do
            local col = (i - 1) % perRow
            local line = math.floor((i - 1) / perRow)
            local cb = ns.CreateCheck(r, textOf(k))
            cb:SetPoint("TOPLEFT", r, "TOPLEFT", LABEL_X + 8 + col * colWidth, -28 - line * 26)
            cb:SetScript("OnClick", function(self)
                if shownTrue == "left" then
                    setIn(tableKey, k, not self:GetChecked() or nil)
                elseif shownTrue then
                    setIn(tableKey, k, self:GetChecked() and true or false)
                else
                    setIn(tableKey, k, (not self:GetChecked()) and false or nil)
                end
            end)
            refreshers[#refreshers + 1] = function()
                local v = getIn(tableKey, k)
                if shownTrue == "left" then
                    cb:SetChecked(v ~= true)
                elseif shownTrue then cb:SetChecked(v == true) else cb:SetChecked(v ~= false) end
            end
        end
    end

    -- A color of the maps: its dot, and those to choose from on a click.
    local function color(s, id, key)
        local label, opts = texts(id)
        local r = row(s, label, nil, nil, opts)
        local b = CreateFrame("Button", nil, r)
        b:SetSize(26, 26)
        b:SetPoint("LEFT", r, "LEFT", CONTROL_X, 0)
        local dot = b:CreateTexture(nil, "ARTWORK")
        dot:SetSize(18, 18)
        dot:SetPoint("CENTER")
        dot:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\Dot")
        local function show() dot:SetVertexColor(ns.Layers.RGB(get(key))) end
        ns.SetHover(b, 0.15, 0, 1, 1, 1)
        b:SetScript("OnClick", function(self)
            GameTooltip:Hide()
            ns.PickColor(self, get(key), function(c)
                set(key, c)
                show()
            end)
        end)
        r.controls[#r.controls + 1] = b
        hoverControl(r, b)
        refreshers[#refreshers + 1] = show
    end

    -- A shortcut's button, drawn like the game's key binding buttons (dark,
    -- a light edge; the key in white, "Not bound" greyed). Click, then:
    --   a key (opts.click nil): press it. How keys combine:
    --     chord: as in key bindings, Alt / Ctrl / Shift held with a key
    --            belong to it ("ALT-L"); a lone modifier does not count;
    --     combo: keys held together over a tooltip: a key with modifiers
    --            ("CTRL-F"), modifiers together ("CTRL-SHIFT", set as soon as
    --            the second is down) or one modifier alone (set when released);
    --   a click (opts.click): click it again holding Alt, Ctrl or Shift
    --     ("ALT-RightButton"); a plain click cancels.
    -- Escape cancels, right-click removes it. opts: text() the current
    -- shortcut's name (nil: none), set(value), clear(). The row's tooltip
    -- (L.SET_<id>_DESC) says how.
    local BIND_W, BIND_GAP = 124, 6
    local BIND_X = CONTROL_X + CONTROL_W - 2 * BIND_W - BIND_GAP

    -- The game's own key binding button (Blizzard_Settings_Shared's
    -- KeyBindingFrameBindingButtonTemplate is this template, plus the glow
    -- of the selected one): the silver-edged button, the blue glow under the
    -- mouse, darker while pressed. Only the look is borrowed: its row is ours.
    local SELECTED_GLOW = "Interface\\Buttons\\UI-Silver-Button-Select"
    local function grey(text)
        if GRAY_FONT_COLOR and GRAY_FONT_COLOR.WrapTextInColorCode then
            return GRAY_FONT_COLOR:WrapTextInColorCode(text)
        end
        return "|cff808080" .. text .. "|r"
    end

    local function bindButton(r, opts)
        local ok, b = pcall(CreateFrame, "Button", nil, r, "UIMenuButtonStretchTemplate")
        if not ok or not b then b = CreateFrame("Button", nil, r, "UIPanelButtonTemplate") end
        b:SetSize(BIND_W, 22)
        b:RegisterForClicks("AnyUp")
        local glow = b:CreateTexture(nil, "OVERLAY")
        glow:SetTexture(SELECTED_GLOW)
        glow:SetBlendMode("ADD")
        glow:SetSize(BIND_W, 20)
        glow:SetPoint("CENTER", 0, -3)
        glow:Hide()
        local fs = b:GetFontString()
        if fs then
            fs:SetWidth(BIND_W - 10)
            fs:SetWordWrap(false)
        end
        local waiting, lone = false, nil
        -- as the game does it: a key in white, "Not bound" greyed on a
        -- button at 80 %; the one waiting glows
        local function show()
            local name = opts.text()
            glow:SetShown(waiting)
            local hl = b:GetHighlightTexture()
            if hl then hl:SetAlpha(waiting and 0 or 1) end
            if waiting then
                b:SetText(NORMAL_FONT_COLOR_CODE and (NORMAL_FONT_COLOR_CODE
                    .. (opts.click and L.SET_DO_CLICK or L.SET_PRESS_KEY) .. "|r")
                    or (opts.click and L.SET_DO_CLICK or L.SET_PRESS_KEY))
                b:SetAlpha(1)
            elseif name then
                b:SetText(name)
                b:SetAlpha(1)
            else
                b:SetText(grey(L.NOT_BOUND))
                b:SetAlpha(0.8)
            end
        end
        b.show = show
        local function stop()
            waiting, lone = false, nil
            b:SetScript("OnKeyDown", nil)
            b:SetScript("OnKeyUp", nil)
            b:EnableKeyboard(false)
            show()
        end
        local function setKey(key)
            stop()
            opts.set(key)
            show()
        end
        local function finish(key)
            if opts.chord or opts.combo then
                key = chordOf(key)
            else
                key = MODIFIER_KEYS[key] or key
            end
            setKey(key)
        end
        local function onKeyDown(_, key)
            if key == "ESCAPE" then
                stop()
            elseif opts.click then
                return -- a click is awaited: Alt, Ctrl, Shift are held for it
            elseif MODIFIER_KEYS[key] then
                if opts.combo then
                    local combo, n = modifierCombo(MODIFIER_KEYS[key])
                    if n >= 2 then
                        setKey(combo)
                    else
                        lone = MODIFIER_KEYS[key] -- alone so far: wait for its release
                    end
                elseif not opts.chord then
                    finish(key)
                end
            else
                finish(key)
            end
        end
        local function onKeyUp(_, key)
            if lone and MODIFIER_KEYS[key] then
                setKey(lone)
            end
        end
        b:SetScript("OnClick", function(_, mouse)
            if waiting and opts.click then
                -- the click itself, with what is held; a plain one cancels
                local mods, n = modifierCombo(nil)
                if n > 0 and CLICK_BUTTONS[mouse] then
                    setKey(mods .. "-" .. mouse)
                else
                    stop()
                end
                return
            end
            if waiting and MOUSE_KEYS[mouse] then
                finish(MOUSE_KEYS[mouse])
                return
            end
            if mouse == "RightButton" then
                stop()
                opts.clear()
                show()
                return
            end
            if mouse ~= "LeftButton" then return end
            if waiting then
                stop()
                return
            end
            if InCombatLockdown() then
                ns.Print(L.COMBAT_BLOCKED)
                return
            end
            waiting = true
            b:EnableKeyboard(true)
            pcall(b.SetPropagateKeyboardInput, b, false)
            b:SetScript("OnKeyDown", onKeyDown)
            b:SetScript("OnKeyUp", onKeyUp)
            show()
        end)
        b:SetScript("OnHide", function()
            if waiting then stop() end
        end)
        return b
    end

    -- A shortcut's row, as in the game's key bindings: its name on the left,
    -- two buttons (two keys, or two clicks, for the same thing).
    local function binding(s, id, slots)
        local label, rowOpts = texts(id)
        rowOpts.labelW = BIND_X - LABEL_X - 8
        local r = row(s, label, nil, nil, rowOpts)
        for i, opts in ipairs(slots) do
            local b = bindButton(r, opts)
            b:SetPoint("LEFT", r, "LEFT", BIND_X + (i - 1) * (BIND_W + BIND_GAP), 0)
            r.controls[#r.controls + 1] = b
            hoverControl(r, b)
            refreshers[#refreshers + 1] = b.show
        end
    end

    -- Greyed and disabled while what they depend on is off.
    updateDeps = function()
        for _, d in ipairs(deps) do
            local on = d.on() and true or false
            d.row:SetAlpha(on and 1 or 0.45)
            for _, c in ipairs(d.row.controls) do
                if c.SetEnabled then pcall(c.SetEnabled, c, on) end
            end
        end
    end

    local function sortText(m) return L["SORT_" .. (m or "chance"):upper()] end
    local function sortDropdown(s, id, key)
        dropdown(s, id, function(dd)
            dd:SetupMenu(function(_, root)
                for _, mode in ipairs(SORTS) do
                    root:CreateRadio(sortText(mode),
                        function(m) return get(key) == m end,
                        function(m)
                            set(key, m)
                            dd:OverrideText(sortText(m))
                        end, mode)
                end
            end)
        end, function(dd) dd:OverrideText(sortText(get(key))) end)
    end

    -- -----------------------------------------------------------------------
    -- General: the addon's language (English by default; game names keep the
    -- game's language), the minimap icon, the windows back in place.
    -- -----------------------------------------------------------------------
    local function languageName(key)
        for _, lang in ipairs(ns.LANGUAGES) do
            if lang.key == key then return lang.name end
        end
        return key
    end
    local sGen = section("general", L.SET_GENERAL, { "language", "minimap" })
    dropdown(sGen, "LANGUAGE_LABEL", function(dd)
        dd:SetupMenu(function(_, root)
            for _, lang in ipairs(ns.LANGUAGES) do
                root:CreateRadio(lang.name,
                    function(k) return get("language") == k end,
                    function(k)
                        set("language", k)
                        dd:OverrideText(languageName(k))
                    end, lang.key)
            end
        end)
    end, function(dd) dd:OverrideText(languageName(get("language"))) end)
    checkKey(sGen, "MINIMAP", "minimap")
    button(sGen, "RESET_PLACES", L.SET_RESET_PLACES_GO, function() ns.PutWindowsBack() end)
    button(sGen, "WELCOME", L.SET_WELCOME_OPEN, function() ns.ShowWelcome() end)

    -- -----------------------------------------------------------------------
    -- The shortcuts: each one in the section of what it does, and all of them
    -- again in Shortcuts, which All settings leaves out (no row twice there).
    -- Both rows read and write the same draft. slots() makes a row's buttons.
    -- -----------------------------------------------------------------------
    local shortcuts = {}
    local function shortcut(s, id, slots)
        binding(s, id, slots())
        shortcuts[#shortcuts + 1] = { id = id, slots = slots, of = s.label }
    end
    -- a window's keys: the game's own binding, two keys as in its panel;
    -- pendingKeys[action][i]: the key chosen, false for none, until Save
    local function keySlot(action, i)
        local function choose(key)
            pendingKeys[action] = pendingKeys[action] or {}
            pendingKeys[action][i] = key
            changed()
        end
        return {
            chord = true,
            text = function()
                local p = pendingKeys[action] and pendingKeys[action][i]
                if p == false then return nil end
                if p then return keyName(p) end
                local k = select(i, GetBindingKey(action))
                return k and keyName(k) or nil
            end,
            set = choose,
            clear = function() choose(false) end,
        }
    end
    local function windowKeys(action)
        return function() return { keySlot(action, 1), keySlot(action, 2) } end
    end
    -- held over a tooltip: "see more" (Ctrl by default: Shift often modifies
    -- spell key bindings) and "where to get it" (Alt), any key the player picks
    local function heldName(k)
        k = k or "NONE"
        return k ~= "NONE" and ns.MoreKeyName(k) or nil
    end
    local function moreSlot(key)
        return {
            combo = true,
            text = function() return heldName(get(key)) end,
            set = function(k) set(key, k) end,
            clear = function() set(key, "NONE") end,
        }
    end
    -- "where to get it" is on while one of its keys is set
    local SOURCE_KEYS = { "tipSourceKey", "tipSourceKey2" }
    local function sourceSlot(key)
        return {
            combo = true,
            text = function() return get("tipSources") and heldName(get(key)) or nil end,
            set = function(k)
                if not get("tipSources") then -- off: its old keys do not come back
                    for _, other in ipairs(SOURCE_KEYS) do set(other, "NONE") end
                end
                set(key, k)
                set("tipSources", true)
            end,
            clear = function()
                set(key, "NONE")
                local any = false
                for _, other in ipairs(SOURCE_KEYS) do
                    if (get(other) or "NONE") ~= "NONE" then any = true end
                end
                if not any then set("tipSources", false) end
            end,
        }
    end
    -- the click that follows an item (Wishlist.lua): in the window, the bags...
    local function clickSlot(key)
        return {
            click = true,
            text = function() return ns.Wish.ClickName(get(key)) end,
            set = function(v) set(key, v) end,
            clear = function() set(key, "NONE") end,
        }
    end

    -- -----------------------------------------------------------------------
    -- Window: its keys, its size, its background (0 % invisible, 50 % the
    -- game's translucency, 100 % opaque), then the Loot tab as a page opens.
    -- -----------------------------------------------------------------------
    local sWin = section("window", L.SET_WINDOW, {
        "mainScale", "opacity", "followTarget", "combatHide", "defaultSort", "collapsed.world", "defaultCats", "defaultQuals", "defaultTypes",
    })
    shortcut(sWin, "KEY", windowKeys(OPEN_ACTION))
    shortcut(sWin, "SEARCH_KEY", windowKeys("LOOTTRAIL_SEARCH"))
    local function percent(v) return v .. " %" end
    slider(sWin, "MAIN_SCALE", "mainScale", 70, 130, percent)
    slider(sWin, "OPACITY", "opacity", 0, 100, percent)
    checkKey(sWin, "FOLLOW_TARGET", "followTarget")
    checkKey(sWin, "COMBAT_HIDE", "combatHide")
    subsection(sWin, L.SET_DEFAULTS)
    sortDropdown(sWin, "DEFAULT_SORT", "defaultSort")
    check(sWin, "FOLD_WORLD",
        function() return getIn("collapsed", "world") == true end,
        function(v) setIn("collapsed", "world", v or nil) end)
    grid(sWin, L.F_CATS, { "own", "quest", "world" }, "defaultCats", function(c)
        return L["CAT_" .. c:upper()]
    end, 3, 120, L.SET_DEFAULT_FILTERS_DESC)
    grid(sWin, L.F_QUALS, { 0, 1, 2, 3, 4 }, "defaultQuals", function(q)
        return ns.QualityHex(q) .. L.QUALITY[q] .. "|r"
    end, 5, 76, L.SET_DEFAULT_FILTERS_DESC)
    grid(sWin, L.F_TYPES, ITEM_CLASSES, "defaultTypes", className, 3, 130, L.SET_DEFAULT_FILTERS_DESC)

    -- -----------------------------------------------------------------------
    -- Tooltip: what shows, the chances (kept together), the extra lines, the
    -- keys held over it.
    -- -----------------------------------------------------------------------
    local sTip = section("tooltip", L.SET_TOOLTIP, {
        "tipCreature", "tipContainer", "tipObject", "creatureLines", "containerLines", "tipSort",
        "tipExtra", "oddsMax", "showOdds", "tipValue",
        "tipHeader", "tipCounts", "tipRest", "tipLegend", "tipHint",
        "combatTip", "tipMoreKey", "tipMoreKey2", "tipMoreLines",
        "tipSources", "tipSourceKey", "tipSourceKey2", "tipSourceLines",
    })
    subsection(sTip, L.SUB_TIP_SHOW)
    checkKey(sTip, "TIP_CREATURE", "tipCreature")
    slider(sTip, "LINES_NPC", "creatureLines", 0, 100, nil, {
        indent = true, on = function() return get("tipCreature") end,
    })
    checkKey(sTip, "TIP_CONTAINER", "tipContainer")
    checkKey(sTip, "TIP_OBJECT", "tipObject")
    slider(sTip, "LINES_ITEM", "containerLines", 0, 100, nil, {
        indent = true, on = function() return get("tipContainer") or get("tipObject") end,
    })
    sortDropdown(sTip, "TIP_SORT", "tipSort")
    -- which items: the boxes of the lists (ListBoxes.lua); here, the way there
    button(sTip, "TIP_ITEMS", L.SET_TIP_ITEMS_OPEN, function() ns.Farm.OpenListPage(ns.Wish.BASE) end)
    checkKey(sTip, "COMBAT_TIP", "combatTip")

    -- next to each chance: "1 in N", the player's own counts, both or nothing
    subsection(sTip, L.SUB_TIP_ODDS)
    local EXTRAS = { "both", "odds", "own", "none" }
    local function extraText(k) return L["EXTRA_" .. (k or "both"):upper()] end
    dropdown(sTip, "TIP_EXTRA", function(dd)
        dd:SetupMenu(function(_, root)
            for _, k in ipairs(EXTRAS) do
                root:CreateRadio(extraText(k),
                    function(v) return (get("tipExtra") or "both") == v end,
                    function(v)
                        set("tipExtra", v)
                        dd:OverrideText(extraText(v))
                    end, k)
            end
        end)
    end, function(dd) dd:OverrideText(extraText(get("tipExtra"))) end)
    local function oddsShown()
        local e = get("tipExtra") or "both"
        return e == "both" or e == "odds" or get("showOdds")
    end
    slider(sTip, "ODDS_MAX", "oddsMax", 0, 100, function(v) return v .. " %" end, {
        indent = true, on = oddsShown,
    })
    checkKey(sTip, "ODDS", "showOdds")
    checkKey(sTip, "TIP_VALUE", "tipValue")

    subsection(sTip, L.SUB_TIP_LINES)
    checkKey(sTip, "TIP_HEADER", "tipHeader")
    checkKey(sTip, "TIP_COUNTS", "tipCounts")
    checkKey(sTip, "TIP_REST", "tipRest")
    checkKey(sTip, "TIP_LEGEND", "tipLegend")
    checkKey(sTip, "TIP_HINT", "tipHint")

    subsection(sTip, L.SUB_TIP_KEYS)
    shortcut(sTip, "MORE_KEY", function() return { moreSlot("tipMoreKey"), moreSlot("tipMoreKey2") } end)
    slider(sTip, "MORE_LINES", "tipMoreLines", 5, 100, nil, {
        indent = true, on = function()
            return (get("tipMoreKey") or "NONE") ~= "NONE" or (get("tipMoreKey2") or "NONE") ~= "NONE"
        end,
    })
    shortcut(sTip, "SOURCE_KEY", function() return { sourceSlot("tipSourceKey"), sourceSlot("tipSourceKey2") } end)
    slider(sTip, "SOURCE_LINES", "tipSourceLines", 1, 100, nil, {
        indent = true, on = function() return get("tipSources") end,
    })

    -- -----------------------------------------------------------------------
    -- Followed items (Wishlist.lua, Pins.lua): the click that follows one,
    -- what tells them apart. What they change happens on Save, see page.Save.
    -- -----------------------------------------------------------------------
    local sWish = section("wish", L.SET_WISH, { "wishClick", "wishClick2", "wishAlert", "wishItemStars",
        "wishMarks", "wishPins" })
    shortcut(sWish, "WISH_CLICK", function() return { clickSlot("wishClick"), clickSlot("wishClick2") } end)
    shortcut(sWish, "FOLLOW_KEY", windowKeys("LOOTTRAIL_FOLLOW"))
    shortcut(sWish, "WISH_KEY", windowKeys("LOOTTRAIL_WISH"))
    checkKey(sWish, "WISH_ALERT", "wishAlert")
    checkKey(sWish, "WISH_ITEM_STARS", "wishItemStars")
    checkKey(sWish, "WISH_MARKS", "wishMarks")
    checkKey(sWish, "WISH_PINS", "wishPins")

    -- -----------------------------------------------------------------------
    -- Farm: the windows (FarmWindow.lua), shown, what they say, their columns,
    -- their key; then where to farm an item (Camps.lua, CampsPage.lua).
    -- -----------------------------------------------------------------------
    local sFarm = section("farm", L.SET_FARM, { "wishTarget", "wishTargetNone", "farmBank", "farmTell", "farmSound", "farmCols",
        "farmFirst", "farmAbove", "farmWait" })
    subsection(sFarm, L.SUB_FARM_WIN)
    local function farmOn() return get("wishTarget") end
    checkKey(sFarm, "WISH_TARGET", "wishTarget")
    checkKey(sFarm, "WISH_TARGET_NONE", "wishTargetNone", { indent = true, on = farmOn })
    checkKey(sFarm, "FARM_BANK", "farmBank", { indent = true, on = farmOn })
    checkKey(sFarm, "FARM_TELL", "farmTell")
    checkKey(sFarm, "FARM_SOUND", "farmSound")
    grid(sFarm, L.SET_FARM_COLS, ns.Farm.COLUMNS, "farmCols", ns.Farm.ColumnName, 3, 150,
        L.SET_FARM_COLS_DESC, true)
    shortcut(sFarm, "FARM_KEY", windowKeys(FARM_ACTION))
    subsection(sFarm, L.SUB_FARM_WHERE)
    checkKey(sFarm, "FARM_FIRST", "farmFirst")
    slider(sFarm, "FARM_ABOVE", "farmAbove", 0, 10, function(v) return v > 0 and "+" .. v or "0" end)
    slider(sFarm, "FARM_WAIT", "farmWait", 5, 60, function(v) return L.TIME_MIN:format(v) end)

    -- -----------------------------------------------------------------------
    -- The maps (Layers.lua, Pins.lua) and the farm routes (Routes.lua): what
    -- counts for all of them. Each kind's own look is in the Map tab, one
    -- click away.
    -- -----------------------------------------------------------------------
    local sMap = section("map", L.SET_MAP, { "mapHide", "mapSize", "mapButton", "learnSpawns", "routeSkip", "fixColor" })
    subsection(sMap, L.SUB_MAP_POINTS)
    check(sMap, "MAP_POINTS", function() return not get("mapHide") end, function(v) set("mapHide", not v) end)
    button(sMap, "MAP_OPEN", L.SET_MAP_OPEN_GO, function() ns.ShowMain("map") end)
    slider(sMap, "MAP_SIZE", "mapSize", 50, 200, percent)
    checkKey(sMap, "MAP_BUTTON", "mapButton")
    checkKey(sMap, "LEARN_SPAWNS", "learnSpawns")
    shortcut(sMap, "MAP_KEY", windowKeys("LOOTTRAIL_MAP"))
    shortcut(sMap, "POINTS_KEY", windowKeys("LOOTTRAIL_POINTS"))
    subsection(sMap, L.SUB_MAP_ROUTES)
    grid(sMap, L.SET_ROUTE_NOTES, ns.Routes.KINDS, "routeSkip", ns.Routes.KindName, 3, 150, L.SET_ROUTE_NOTES_DESC, "left")
    color(sMap, "FIX_COLOR", "fixColor")
    shortcut(sMap, "ROUTE_KEY", windowKeys("LOOTTRAIL_ROUTE"))
    shortcut(sMap, "PAUSE_KEY", windowKeys("LOOTTRAIL_PAUSE"))

    -- -----------------------------------------------------------------------
    -- The loot databases (Sources.lua): what to install, those in use (a box
    -- each), which one is used for what (RulesPane.lua), how chances show.
    -- -----------------------------------------------------------------------
    local Src = ns.Sources
    local sSrc = section("sources", L.SET_SOURCES,
        { "sourceOff", "sourceRules", "sourceExtra", "showSource", "sourceCompare", "trackLoot", "showLuck" })
    local function textRow(s, textOf, search)
        local r = row(s, nil, 30, search)
        local fs = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", r, "TOPLEFT", LABEL_X, -6)
        fs:SetWidth(CONTROL_X + CONTROL_W - LABEL_X)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        function r.fit()
            r:SetHeight(math.max(30, (fs:GetStringHeight() or 0) + 14))
        end
        refreshers[#refreshers + 1] = function()
            fs:SetText(textOf())
            r.fit()
        end
    end
    -- the game's scroll arrows; plain buttons if this client lacks them
    local ARROW_W, ARROW_H = 22, 20
    local function arrow(r, up)
        local ok, b = pcall(CreateFrame, "Button", nil, r,
            up and "UIPanelScrollUpButtonTemplate" or "UIPanelScrollDownButtonTemplate")
        if not (ok and b) then
            b = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
            b:SetText(up and "^" or "v")
        end
        b:SetSize(ARROW_W, ARROW_H)
        return b
    end
    textRow(sSrc, function()
        local lacking = Src.Lacking()
        if #lacking > 0 then return L.SRC_ADVICE_SET:format(table.concat(lacking, ", ")) end
        return L.SRC_ADVICE_OK
    end, L.SET_SOURCES)
    local function sourceOn(k) return not getIn("sourceOff", k) end
    local function sourcesOn()
        local n = 0
        for _, k in ipairs(Src.KEYS) do n = n + (sourceOn(k) and 1 or 0) end
        return n
    end
    local GREEN, GREY = "|cff33ff99", "|cff9d9d9d"
    -- under a database's name: read or not, and how much
    local function stateLine(k)
        if not sourceOn(k) then return GREY .. L.SRC_ST_OFF .. "|r" end
        if k == "base" then return L.SRC_ST_BASE end
        if ns.Personal.Is(k) then
            local sources, loots = ns.Personal.Size(k)
            return loots > 0 and L.SRC_ST_COUNTS:format(loots, sources) or L.SRC_ST_OWN
        end
        if not Src.IsOn(k) then return L.SRC_ST_PENDING end -- put back: read once saved
        local text = Src.StatusText(k) or ""
        if Src.Status(k) ~= "ready" then text = GREY .. text .. "|r" end
        return text
    end
    local function describe(k)
        local reader = Src.Reader(k)
        return L["SRC_DESC_" .. k:upper()] or (reader and (reader.desc or (reader.personal and L.SRC_DESC_PERSONAL))) or nil
    end
    subsection(sSrc, L.SUB_SRC_USED)
    textRow(sSrc, function() return L.SRC_RULE end, L.SRC_RULE)
    local SRC_ROW_H, REMOVE_W = 40, 90
    local editor
    for i = 1, Src.MAX do
        local key -- the database of this row
        local r = row(sSrc, nil, SRC_ROW_H, L.SUB_SRC_USED .. " " .. L.SRC_RULE,
            { when = function() return Src.KEYS[i] ~= nil end })
        local name = r:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        name:SetPoint("TOPLEFT", r, "TOPLEFT", LABEL_X, -6)
        name:SetWidth(LABEL_W)
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)
        local st = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        st:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
        st:SetWidth(CONTROL_X - LABEL_X - 8)
        st:SetJustifyH("LEFT")
        st:SetWordWrap(false)
        hoverable(r, function() return key and Src.Title(key) or "" end,
            function() return key and describe(key) or nil end)
        local cb = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
        cb:SetSize(26, 26)
        if cb.Text then cb.Text:SetText("") end
        if cb.text then cb.text:SetText("") end
        cb:SetPoint("LEFT", r, "LEFT", CONTROL_X, 0)
        cb:SetScript("OnClick", function(self)
            setIn("sourceOff", key, not self:GetChecked() or nil)
            page.Refresh()
        end)
        r.check = cb
        hoverControl(r, cb)
        -- another player's counts can go for good (Personal.lua)
        local rm = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        rm:SetSize(REMOVE_W, 22)
        rm:SetPoint("LEFT", cb, "RIGHT", 10, 0)
        rm:SetText(L.SRC_REMOVE)
        rm:SetScript("OnClick", function()
            if key then StaticPopup_Show("LOOTTRAIL_BOOK_DELETE", L.SRC_REMOVE_ASK:format(Src.Title(key)), nil, key) end
        end)
        hoverControl(r, rm)
        r.remove = rm
        refreshers[#refreshers + 1] = function()
            key = Src.KEYS[i]
            r.source = key
            if not key then return end
            local reader, on = Src.Reader(key), sourceOn(key)
            name:SetText(Src.Title(key) .. (reader and reader.best and ("  " .. GREEN .. L.SRC_BEST .. "|r") or ""))
            name:SetAlpha(on and 1 or 0.6)
            st:SetText(stateLine(key))
            cb:SetChecked(on)
            cb:SetEnabled(not on or sourcesOn() > 1) -- one stays, at least
            rm:SetShown(key ~= "own" and ns.Personal.Is(key))
        end
    end

    checkKey(sSrc, "TRACK", "trackLoot") -- what the player's own one holds
    checkKey(sSrc, "LUCK", "showLuck", { indent = true, on = function() return get("trackLoot") end })

    -- which one is used for what
    subsection(sSrc, L.SUB_RULES)
    textRow(sSrc, function() return L.RULES_INTRO end, L.RULES_INTRO)
    do
        local r
        editor = ns.NewRuleEditor(host, {
            rules = function() return draftTables.sourceRules or ns.db.sourceRules end,
            extra = function() return draftTables.sourceExtra or ns.db.sourceExtra end,
            setRule = function(t, rule)
                setIn("sourceRules", t, rule)
                page.Refresh()
            end,
            setExtra = function(t, how)
                setIn("sourceExtra", t, how)
                page.Refresh()
            end,
            on = sourceOn,
            arrow = arrow,
            redraw = function() page.Refresh() end,
        })
        r = row(sSrc, nil, 200, L.SUB_RULES .. " " .. L.RULES_INTRO .. " " .. editor.SearchText())
        editor.frame:SetParent(r)
        editor.frame:SetPoint("TOPLEFT", r, "TOPLEFT", LABEL_X - 4, -4)
        page.rules = editor
        local tall
        function r.fit()
            local w = math.min(840, math.max(400, (host:GetWidth() or 0) - LABEL_X))
            tall = editor.Layout(w) + 12
            r:SetHeight(tall)
        end
        refreshers[#refreshers + 1] = function()
            local before = tall
            r.fit()
            if before and before ~= tall and r:IsShown() then relayout() end
        end
        -- the window was made wider or narrower
        host:HookScript("OnSizeChanged", function(_, w)
            if r:IsShown() and w ~= r.laidFor then
                r.laidFor = w
                relayout()
            end
        end)
    end
    subsection(sSrc, L.SUB_SRC_SHOW)
    checkKey(sSrc, "SHOW_SOURCE", "showSource")
    checkKey(sSrc, "SRC_COMPARE", "sourceCompare")
    textRow(sSrc, function() return L.SRC_OTHERS end, L.SRC_OTHERS)
    Src.OnChange(function()
        if parent:IsVisible() then page.Refresh() end
    end)

    -- -----------------------------------------------------------------------
    -- Priorities (Priority.lua): where they apply, then the groups in their
    -- order, one per row: its place and name, arrows to move it up or down,
    -- and how it shows. The player's own groups are farm lists now, in the
    -- Followed tab.
    -- -----------------------------------------------------------------------
    local sPrio = section("prio", L.SET_PRIO, { "tipSort", "defaultSort", "prioWorld", "prioOrder", "prioState" })
    local function sortCheck(id, key)
        check(sPrio, id, function() return get(key) == "priority" end, function(v)
            set(key, v and "priority" or "chance")
            page.Refresh() -- the two "order" menus say it too, the rows below wake up
        end)
    end
    sortCheck("PRIO_TIP", "tipSort")
    sortCheck("PRIO_WIN", "defaultSort")
    local function prioOn() return get("tipSort") == "priority" or get("defaultSort") == "priority" end
    local function worldText(m) return L["PRIO_WORLD_" .. (m or "apart"):upper()] end
    dropdown(sPrio, "PRIO_WORLDS", function(dd)
        dd:SetupMenu(function(_, root)
            for _, mode in ipairs(ns.Prio.WORLD_MODES) do
                root:CreateRadio(worldText(mode),
                    function(m) return (get("prioWorld") or "apart") == m end,
                    function(m)
                        set("prioWorld", m)
                        dd:OverrideText(worldText(m))
                    end, mode)
            end
        end)
    end, function(dd) dd:OverrideText(worldText(get("prioWorld"))) end, { on = prioOn })
    local function prioState(g)
        if getIn("prioHidden", g) then return "hide" end
        return getIn("collapsed", "p:" .. g) and "fold" or "show"
    end
    local function setPrioState(g, state)
        setIn("prioHidden", g, state == "hide" or nil)
        setIn("collapsed", "p:" .. g, state == "fold" or nil)
    end
    -- the groups at places i and j trade places
    local function swapPrio(i, j)
        local a, b = getIn("prioOrder", i), getIn("prioOrder", j)
        if not (a and b) then return end
        setIn("prioOrder", i, b)
        setIn("prioOrder", j, a)
        page.Refresh()
    end
    local function stateText(state)
        return L["PRIO_" .. state:upper()]
    end
    subsection(sPrio, L.SUB_PRIO_ORDER)
    local groupNames = {}
    for _, g in ipairs(ns.Prio.GROUPS) do groupNames[#groupNames + 1] = ns.Prio.Name(g) end
    local count = #ns.Prio.GROUPS
    for i = 1, count do
        local r = row(sPrio, nil, ROW_H, nil, { on = prioOn })
        r.searchText = L.SUB_PRIO_ORDER .. " " .. L.SET_PRIO_RANK_DESC .. " " .. table.concat(groupNames, " ")
        local fs = r:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        fs:SetPoint("LEFT", r, "LEFT", LABEL_X, 0)
        fs:SetWidth(LABEL_W)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        hoverable(r, L.PRIO_RANK:format(i), L.SET_PRIO_RANK_DESC)
        local up, down = arrow(r, true), arrow(r, false)
        up:SetPoint("LEFT", r, "LEFT", CONTROL_X, 0)
        down:SetPoint("LEFT", up, "RIGHT", 4, 0)
        up:SetScript("OnClick", function() swapPrio(i, i - 1) end)
        down:SetScript("OnClick", function() swapPrio(i, i + 1) end)
        for _, b in ipairs({ up, down }) do
            b:HookScript("OnEnter", r.hoverEnter)
            b:HookScript("OnLeave", r.hoverLeave)
        end
        local dd = ns.CreateDropdown(r, CONTROL_W - 2 * ARROW_W - 14)
        if dd then
            dd:SetPoint("LEFT", down, "RIGHT", 8, 0)
            dd:SetupMenu(function(_, root)
                for _, state in ipairs(ns.Prio.STATES) do
                    root:CreateRadio(stateText(state),
                        function(x) return prioState(getIn("prioOrder", i)) == x end,
                        function(x)
                            setPrioState(getIn("prioOrder", i), x)
                            page.Refresh()
                        end, state)
                end
            end)
            r.controls[#r.controls + 1] = dd -- greyed with the row; the arrows below
            hoverControl(r, dd)
        end
        refreshers[#refreshers + 1] = function()
            local g = getIn("prioOrder", i)
            local state = g and prioState(g) or "show"
            local name = g and ns.Prio.Name(g) or ""
            -- a group hidden or folded reads greyed, as in the Loot tab
            fs:SetText(i .. ". " .. (state == "show" and name or ("|cff9d9d9d" .. name .. "|r")))
            if dd then dd:OverrideText(stateText(state)) end
            local on = prioOn()
            up:SetEnabled(on and i > 1)
            down:SetEnabled(on and i < count)
        end
    end
    textRow(sPrio, function() return L.PRIO_LISTS_NOTE end, L.PRIO_LISTS_NOTE)

    -- -----------------------------------------------------------------------
    -- Shortcuts: all of them, on a page of their own (each is in its section
    -- too). Defaults here: the held keys and the click; the windows' keys are
    -- the game's bindings, as in its panel.
    -- -----------------------------------------------------------------------
    local sKeys = section("keys", L.SET_KEYS, { "tipMoreKey", "tipMoreKey2", "tipSources", "tipSourceKey",
        "tipSourceKey2", "wishClick", "wishClick2" }, { alone = true })
    local under -- the section the shortcuts before were in: its name over them
    for _, k in ipairs(shortcuts) do
        if k.of ~= under then
            under = k.of
            subsection(sKeys, under)
        end
        binding(sKeys, k.id, k.slots())
    end

    -- -----------------------------------------------------------------------
    -- Advanced: names learned in the background (Learn.lua) for the search,
    -- debug messages, the history, the version and the data.
    -- -----------------------------------------------------------------------
    local sAdv = section("advanced", L.SET_ADVANCED, { "learnNames", "debug" })
    checkKey(sAdv, "LEARN_NAMES", "learnNames")
    local function progressRow(id, textOf)
        local label, opts = texts(id, { indent = true, on = function() return get("learnNames") end })
        local r = row(sAdv, label, nil, nil, opts)
        local text = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        text:SetPoint("LEFT", r, "LEFT", CONTROL_X, 0)
        text:SetPoint("RIGHT", r, "RIGHT", -4, 0)
        text:SetJustifyH("LEFT")
        local function update()
            text:SetText(textOf())
        end
        local elapsed = 0
        r:SetScript("OnUpdate", function(_, dt)
            elapsed = elapsed + dt
            if elapsed >= 1 then
                elapsed = 0
                update()
            end
        end)
        refreshers[#refreshers + 1] = update
    end
    progressRow("NAMES_PROGRESS", ns.NameProgressText)
    progressRow("ITEM_NAMES_PROGRESS", ns.ItemNameProgressText)
    checkKey(sAdv, "DEBUG", "debug")
    button(sAdv, "HISTORY", L.SET_CLEAR, ns.ClearHistory)
    do
        local r = row(sAdv, nil, 44, "")
        local info = r:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        info:SetPoint("TOPLEFT", r, "TOPLEFT", LABEL_X, -12)
        info:SetWidth(CONTROL_X + CONTROL_W - LABEL_X)
        info:SetJustifyH("LEFT")
        local d = ns.data
        local rev = d.revision or "?"
        info:SetText(ns.VersionText() .. "\n"
            .. L.SET_DATA:format(d.source or "?", rev:sub(1, 7), rev:match("%s(.+)$") or "?")
            .. (d.foreverSource and ("\n" .. L.SET_DATA_FOREVER:format(d.foreverSource, d.foreverBuilt or "?")) or ""))
        function r.fit()
            r:SetHeight(math.max(44, (info:GetStringHeight() or 0) + 16))
        end
    end

    local function layout(keepScroll)
        local y = -2
        for _, s in ipairs(sections) do
            local visible = (current == "all" and not s.alone) or current == s.key
            local any = false
            for _, r in ipairs(s.rows) do
                if not r.isSub then
                    r.match = visible and (not r.when or r.when()) and (query == "" or ns.Matches(r.searchText, query) or ns.Matches(s.label, query))
                    any = any or r.match
                end
            end
            -- a subsection's title shows while one of its rows does
            for _, r in ipairs(s.rows) do
                if r.isSub then
                    r.match = false
                    for _, x in ipairs(s.rows) do
                        if x.sub == r and x.match then
                            r.match = true
                            break
                        end
                    end
                end
            end
            if visible and any then
                s.title:SetShown(current == "all") -- on its own page, the header says it
                if current == "all" then
                    s.title:ClearAllPoints()
                    s.title:SetPoint("TOPLEFT", host, "TOPLEFT", 0, y)
                    s.title:SetPoint("RIGHT", host, "RIGHT", 0, 0)
                    y = y - s.title:GetHeight()
                end
                for _, r in ipairs(s.rows) do
                    if r.match then
                        r:ClearAllPoints()
                        r:SetPoint("TOPLEFT", host, "TOPLEFT", 0, y)
                        r:SetPoint("RIGHT", host, "RIGHT", 0, 0)
                        r:Show()
                        if r.fit then r.fit() end
                        y = y - r:GetHeight()
                    else
                        r:Hide()
                    end
                end
            else
                s.title:Hide()
                for _, r in ipairs(s.rows) do r:Hide() end
            end
        end
        if host ~= parent then
            host:SetHeight(-y + 16)
        end
        if scroll and not keepScroll then
            scroll:SetVerticalScroll(0)
        end
    end

    relayout = function() layout(true) end

    local groupCount -- groups the page was laid out for (Priority.lua)
    function page.Refresh()
        -- a group made or deleted meanwhile: in the draft's order too
        if draftTables.prioOrder then draftTables.prioOrder = ns.Prio.Fix(draftTables.prioOrder) end
        local count = #ns.Prio.All() * 100 + #ns.Sources.KEYS
        if groupCount ~= count then
            if groupCount then layout(true) end
            groupCount = count
        end
        for _, fn in ipairs(refreshers) do
            fn()
        end
        updateDeps()
        if updatePreview then updatePreview() end
    end

    function page.Show(key)
        current, touched = key or "all", nil
        layout()
        page.Refresh() -- a shortcut changed on one page shows on the other
    end

    -- On the Tooltip page, the tooltip as its settings make it, beside the
    -- window, unsaved changes included: a creature's, or what the setting
    -- changed last is about (a chest's, a bag's, "Where to get it").
    local PREVIEW_ON = { tipObject = "object", containerLines = "object", tipContainer = "item",
        tipSources = "source", tipSourceLines = "source", tipSourceKey = "source", tipSourceKey2 = "source" }
    local preview = place and ns.NewTipPreview(parent, "LootTrailForeverSettingsPreview")
    if preview then
        page.preview = preview
        updatePreview = function()
            if current == "tooltip" and parent:IsVisible() then
                preview.ShowSettings(function(k)
                    if draft[k] ~= nil then return draft[k] end
                    return draftTables[k]
                end, PREVIEW_ON[touched] or "npc")
            else
                preview.Hide()
            end
        end
        ns.RefreshSettingsPreview = updatePreview -- names have loaded (Tooltip.lua)
    end

    function page.Search(text)
        query = text or ""
        layout()
    end

    -- "Defaults" puts the defaults in the draft: saved like any change.
    function page.Reset(key)
        for _, s in ipairs(sections) do
            if (key == "all" and not s.alone) or key == s.key then
                for _, k in ipairs(s.resets) do
                    -- the language is only reset with its own section
                    if not (key == "all" and k == "language") then resetKey(k) end
                end
            end
        end
        touched = nil
        page.Refresh()
    end

    -- Save: the draft becomes the settings and applies at once (no
    -- reload); the game writes the settings to disk at logout.
    function page.Save()
        local oldLanguage = ns.db.language
        local sourcesChanged = draftTables.sourceOff or draftTables.sourceRules or draftTables.sourceExtra
        local mapChanged = draft.mapHide ~= nil or draft.mapSize ~= nil or draft.fixColor ~= nil
        local farmChanged = draft.farmAbove ~= nil or draft.farmWait ~= nil
        local oldScale = ns.db.mainScale
        for k, v in pairs(draft) do ns.db[k] = v end
        for k, t in pairs(draftTables) do
            if k == "collapsed" then
                -- shared with the Loot tab's folded sections: only its settings
                ns.db.collapsed.world = t.world
                for _, g in ipairs(ns.Prio.All()) do ns.db.collapsed["p:" .. g] = t["p:" .. g] end
            else
                ns.db[k] = t
            end
        end
        wipe(draft)
        wipe(draftTables)
        ns.Prio.Check(ns.db)
        if sourcesChanged then ns.Sources.Apply() end
        if farmChanged then ns.Camps.Reset() end
        if mapChanged then ns.Layers.Changed() end
        if ns.ApplyScale and ns.db.mainScale ~= oldScale then ns.ApplyScale(oldScale) end
        local keys = pendingKeys
        pendingKeys = {}
        if next(keys) ~= nil then
            if InCombatLockdown() then
                pendingKeys = keys -- bindings cannot change in combat: kept for later
                ns.Print(L.COMBAT_BLOCKED)
            else
                for action, slots in pairs(keys) do setKeys(action, slots) end
            end
        end
        if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
        if ns.UpdateMapButton then ns.UpdateMapButton() end
        if ns.ApplyOpacity then ns.ApplyOpacity() end
        if ns.db.learnNames then ns.StartLearningNames() else ns.StopLearningNames() end
        if ns.RefreshWindow then ns.RefreshWindow() end
        if ns.Wish then ns.Wish.Rebuild() end -- stars and map pins follow their settings
        page.Refresh()
        changed()
        if ns.db.language ~= oldLanguage then
            -- once this click is over: the page this button is on is built again
            local waiting = next(pendingKeys) ~= nil
            C_Timer.After(0, function()
                ns.SetLanguage(ns.db.language)
                if not waiting then ns.Print(L.SAVED) end
            end)
        elseif next(pendingKeys) == nil then
            ns.Print(L.SAVED)
        end
    end

    -- Bottom right: Save, enabled while something waits, and a word saying so.
    saveButton = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    saveButton:SetSize(130, 22)
    saveButton:SetText(L.SAVE)
    saveButton:SetScript("OnClick", page.Save)
    saveButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L.SAVE, 1, 1, 1)
        GameTooltip:AddLine(L.SAVE_TIP, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    saveButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if saveButton.SetMotionScriptsWhileDisabled then saveButton:SetMotionScriptsWhileDisabled(true) end
    unsaved = saveButton:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    unsaved:SetPoint("RIGHT", saveButton, "LEFT", -10, 0)
    unsaved:SetText(L.UNSAVED)
    if place then
        place(saveButton, unsaved)
    else
        saveButton:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -4, 6)
    end
    changed()

    -- Leaving the page (another tab, the window closed, the Options panel
    -- left) with changes not saved: the player says whether to save them;
    -- otherwise they are dropped, and the page shows the settings again.
    function page.IsDirty() return isDirty() end
    function page.Discard()
        wipe(draft)
        wipe(draftTables)
        pendingKeys = {}
        page.Refresh()
        changed()
    end
    parent:HookScript("OnHide", function()
        if isDirty() then ns.AskSaveSettings(page) end
    end)

    parent:HookScript("OnShow", page.Refresh)
    page.Refresh()
    layout()
    return page
end

-- One of the personal databases, deleted for good (Personal.lua).
StaticPopupDialogs["LOOTTRAIL_BOOK_DELETE"] = {
    text = "%s",
    button1 = DELETE,
    button2 = CANCEL,
    OnAccept = function(_, key) ns.Personal.Remove(key) end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

-- "Save your changes?": Save, or Don't save (the changes are dropped). No
-- Escape: the window it came from is already closed, a choice is needed.
StaticPopupDialogs["LOOTTRAIL_UNSAVED"] = {
    text = "%s",
    button1 = SAVE,
    button2 = CANCEL,
    OnAccept = function(_, page) if page then page.Save() end end,
    OnCancel = function(_, page) if page then page.Discard() end end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = false,
    preferredIndex = 3,
}

function ns.AskSaveSettings(page)
    local dialog = StaticPopupDialogs["LOOTTRAIL_UNSAVED"]
    if StaticPopup_Visible and StaticPopup_Visible("LOOTTRAIL_UNSAVED") then return end
    dialog.button1, dialog.button2 = L.SAVE, L.UNSAVED_DISCARD -- in the addon's language
    StaticPopup_Show("LOOTTRAIL_UNSAVED", L.UNSAVED_ASK, nil, page)
end

-- Options > AddOns > LootTrail Forever: the same controls, plus a way to the window.
function ns.OnDatabaseReady()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then
        return
    end
    local panel = CreateFrame("Frame")
    panel:Hide() -- so the settings panel's Show() fires OnShow and refreshes it
    panel.name = ns.TITLE

    -- The panel's contents, in a frame of their own: built again, in the
    -- new language, when the language changes (the old one stays hidden).
    local body
    local function fill()
        if body then body:Hide() end
        body = CreateFrame("Frame", nil, panel)
        body:SetAllPoints(panel)

        local heading = body:CreateFontString(nil, "ARTWORK",
            _G.GameFontHighlightHuge and "GameFontHighlightHuge" or "GameFontHighlightLarge")
        heading:SetPoint("TOPLEFT", 16, -16)
        heading:SetText(ns.TITLE)

        -- Opens over the settings panel; closing Blizzard's panel from addon
        -- code could taint its UI panel manager, so it is left to the player.
        local open = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
        open:SetSize(220, 22)
        open:SetPoint("TOPRIGHT", -16, -18)
        open:SetText(L.SET_OPEN_MAIN)
        open:SetScript("OnClick", function()
            ns.ShowMain()
        end)

        ns.BuildSettings(body, -56)
    end
    fill()
    ns.RebuildOptionsPanel = fill

    local category = Settings.RegisterCanvasLayoutCategory(panel, ns.TITLE)
    Settings.RegisterAddOnCategory(category)
    ns.settingsCategory = category
end

-- A new language, on Save: the texts change in place (Locales.lua), then
-- the window and the Options panel are built again in it. No reload.
function ns.SetLanguage(lang)
    ns.ApplyLanguage(lang)
    if ns.RebuildMain then ns.RebuildMain() end
    if ns.RenameMapWindow then ns.RenameMapWindow() end
    if ns.RebuildOptionsPanel then ns.RebuildOptionsPanel() end
end
