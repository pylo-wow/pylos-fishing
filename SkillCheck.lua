-- SkillCheck.lua: a page of the extra window (Extras.lua) that answers one question: is my fishing skill enough for this
-- water, and if not, what closes the gap? Enough: it says so, and that lure and food are not needed. Too little: how many
-- fish get away, and only the things from the bags that help, as buttons. What is worn and what buffs run is not listed:
-- the fish window shows that. A dropdown with a search box asks the same for another zone (check.place).
local _, fm = ...
local L, LF = fm.L, fm.LF
local check = {}
fm.check = check

local PLACE_H = 32 -- the dropdown with the zone, over the heading
local TOP, PAD, BUTTON_X = PLACE_H + 28, 14, 14 -- under the heading (as on the page of the Extravaganza)
local ICON, GAP, LABEL_H, BOTTOM = 40, 16, 34, 6 -- the buttons as on the Camping page
local GREEN, ORANGE, GREY = "|cff40ff40", "|cffff9933", "|cff999999"
local CAMPER = 291005 -- the Camper's Lure costs nothing
local SHOP = { 6529, 6530, 6532, 6533 } -- lures anyone can get (trader or auction house), weakest first

-- The things of a bag table that add something now, weakest first: { id, bonus, more = skill on top of what is active }
local function Offers(set, bonusOf, usable, active)
    local list = {}
    for id in pairs(set) do
        local bonus = bonusOf(id)
        if bonus > active and usable(id) then list[#list + 1] = { id = id, bonus = bonus, more = bonus - active } end
    end
    table.sort(list, function(a, b)
        if a.bonus ~= b.bonus then return a.bonus < b.bonus end
        return a.id < b.id
    end)
    return list
end

-- The lure and the meal that close `gap`: the weakest pair that does (the free Camper's Lure first), else the strongest.
-- Returns lure, food (each nil when not needed), the skill they add.
function check.Pair(gap, lures, foods)
    local best
    for i = 0, #lures do
        for k = 0, #foods do
            local lure, food = lures[i], foods[k]
            local more = (lure and lure.more or 0) + (food and food.more or 0)
            local cost = (lure and lure.id ~= CAMPER and lure.bonus + 0.1 or 0) + (food and food.bonus + 0.1 or 0)
            local enough = more >= gap
            local better = not best or (enough and not best.enough)
                or (enough == best.enough and (enough and cost < best.cost or not enough and more > best.more))
            if better then best = { lure = lure, food = food, more = more, cost = cost, enough = enough } end
        end
    end
    return best.lure, best.food, best.more
end

-- What the page says: { state, now, need, loss, rest, get, steps = { { kind = "gear" | "lure" | "food", id, more }, ... } }
--   "unlearned", "unknown" (no numbers for this water), "free" (enough without lure and food), "held" (enough while they
--   last), "short" (loss = percent of the fish that get away now, rest = what is missing even with all steps,
--   get = a lure not in the bags that would help)
-- `place`: { map, sub } of a chosen zone, nil = where you stand
function check.Look(place)
    local now, rank = fm.skill.Total()
    if not now then return { state = "unlearned" } end
    local base, need
    if place then base, need = fm.skill.NeedsOf(place.map, place.sub)
    else base, need = fm.skill.ZoneNeeds((fm.Whereabouts())) end
    if not base then return { state = "unknown", now = now } end
    local data, supply = fm.data, fm.supply
    local info = { now = now, need = need }
    local lureOn = supply.lureSeconds and data.LURES[supply.lureID] -- nil also for a lure this addon did not put on
    local lureUnknown = supply.lureSeconds and not lureOn
    lureOn = lureOn or 0
    local foodOn = 0
    if supply.FoodOn() then
        local _, points = supply.FoodTimer()
        local eaten = data.FOODS[supply.foodID]
        foodOn = points or eaten and eaten[1] or 0
    end
    if now >= need then
        info.state = (now - lureOn - foodOn >= need and not lureUnknown) and "free" or "held"
        return info
    end
    info.state, info.steps = "short", {}
    info.loss = math.min(100, 95 - (now - base)) -- 5 % at the base, 1 % more per point
    local gain, pieces = fm.rod.Better()
    if pieces[1] then info.steps[1] = { kind = "gear", id = pieces[1].id, more = gain, pieces = pieces } end
    local gap = need - now - gain
    if gap <= 0 then return info end
    local lures = lureUnknown and {} or Offers(data.LURES, function(id) return data.LURES[id] end, supply.UsableLure, lureOn)
    local foods = Offers(data.FOODS, function(id) return data.FOODS[id][1] end, supply.UsableFood, foodOn)
    local lure, food, more = check.Pair(gap, lures, foods)
    if lure then info.steps[#info.steps + 1] = { kind = "lure", id = lure.id, more = lure.more } end
    if food then info.steps[#info.steps + 1] = { kind = "food", id = food.id, more = food.more } end
    if gap <= more or lureUnknown then
        info.rest = gap > more and gap - more or nil
        return info
    end
    info.rest = gap - more
    local have = lure and lure.bonus or lureOn
    for _, id in ipairs(SHOP) do -- the weakest that is enough, else the strongest
        if rank >= (data.LURE_MIN_SKILL[id] or 1) and data.LURES[id] > have then
            info.get = id
            if data.LURES[id] - have >= info.rest then break end
        end
    end
    return info
end

-- heading, its number, the text under it
function check.Words(info)
    local s = info.state
    if s == "unlearned" then return GREY .. L("You have not learned Fishing") .. "|r", "", "" end
    if s == "unknown" then
        return GREY .. L("Not known here") .. "|r", tostring(info.now), L("Nobody has measured yet what this water asks for.")
    end
    local number = ("%d / %d"):format(info.now, info.need)
    if s == "free" then
        return GREEN .. L("Skill is enough") .. "|r", number, L("Nothing gets away, even without lure and food.")
    elseif s == "held" then
        return GREEN .. L("Skill is enough") .. "|r", number, L("Nothing gets away as long as lure and food last.")
    end
    local text = LF("About %d%% of the fish get away.", info.loss)
    if info.steps[1] then
        text = text .. " " .. (info.rest and LF("This helps, but %d are still missing:", info.rest) or L("This is enough:"))
    end
    if info.get then
        text = text .. "\n" .. LF("Better: get %s (+%d).", fm.ItemName(info.get) or "...", fm.data.LURES[info.get])
    end
    return ORANGE .. LF("%d skill short", info.need - info.now) .. "|r", number, text
end

-- upper case to lower case, the umlauts and accents of UTF-8 too (string.lower leaves them)
local function Fold(text)
    return (text:lower():gsub("\195([\128-\158])", function(c) return "\195" .. string.char(c:byte() + 32) end))
end

-- Every zone (and sub-zone with a skill of its own) of the table whose name contains `query`, by name:
-- { map, sub, name }. Names come from the game; a zone it does not know is left out, one with two maps is there once.
function check.Places(query)
    local list, seen = {}, {}
    query = Fold(query or ""):match("^%s*(.-)%s*$")
    local function Add(map, name, sub)
        if seen[name] or not Fold(name):find(query, 1, true) then return end
        seen[name] = true
        list[#list + 1] = { map = map, sub = sub, name = name }
    end
    for map in pairs(fm.data.ZONE_BASE) do
        local info = C_Map.GetMapInfo(map)
        if info and info.name then
            Add(map, info.name)
            for sub in pairs(fm.data.SUBZONE_BASE[map] or {}) do Add(map, info.name .. ": " .. sub, sub) end
        end
    end
    table.sort(list, function(a, b) return Fold(a.name) < Fold(b.name) end)
    return list
end

local ROWS, ROW_H, SEARCH_H, LIST_PAD, BAR_W = 12, 18, 26, 8, 14
local field, list -- the dropdown on the page and its list

local function PlaceName()
    if check.place then return check.place.name end
    local _, name = fm.Whereabouts()
    return LF("Here: %s", name or "?")
end

local function Pick(place) -- false = where you stand
    check.place = place or nil
    list:Hide()
    fm.extras.Refresh()
end

local function DrawList()
    local last = math.max(0, #list.places - ROWS)
    list.offset = math.max(0, math.min(list.offset, last))
    for i, row in ipairs(list.rows) do
        local place = list.places[i + list.offset]
        row.place = place
        if place ~= nil then
            row.text:SetText(place and place.name or L("Where I am"))
            local chosen = (place and place.name) == (check.place and check.place.name)
            row.text:SetTextColor(1, chosen and 0.82 or 1, chosen and 0 or 1)
        end
        row:SetShown(place ~= nil)
    end
    list.none:SetShown(#list.places == 0)
    list.bar:SetShown(last > 0)
    if last > 0 then
        list.syncing = true -- setting the bar reports a scroll of its own
        list.bar:SetVisibleExtentPercentage(ROWS / #list.places)
        list.bar:SetPanExtentPercentage(1 / last)
        list.bar:SetScrollPercentage(list.offset / last)
        list.syncing = false
    end
end

local function Search()
    local text = list.search:GetText() or ""
    list.places, list.offset = check.Places(text), 0
    list.hint:SetShown(text == "")
    if text == "" then table.insert(list.places, 1, false) end
    DrawList()
end

-- On fm.Root(), not on the page: the page is hidden and shown again with every tick, the search box would lose the cursor.
local function CreateList()
    list = CreateFrame("Frame", "PylosFishingPlaceList", fm.Root())
    list:SetFrameStrata("FULLSCREEN_DIALOG")
    list:SetClampedToScreen(true)
    list:EnableMouse(true)
    list:SetHeight(2 * LIST_PAD + SEARCH_H + ROWS * ROW_H)
    fm.ApplyWindowStyle(list, 4)
    local search = CreateFrame("EditBox", nil, list, "InputBoxTemplate")
    search:SetHeight(20)
    search:SetPoint("TOPLEFT", LIST_PAD + 6, -LIST_PAD)
    search:SetPoint("TOPRIGHT", -LIST_PAD, -LIST_PAD)
    search:SetAutoFocus(false)
    search:SetMaxLetters(40)
    list.hint = search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    list.hint:SetPoint("LEFT", 2, 0)
    list.hint:SetText(L("Search"))
    search:SetScript("OnTextChanged", Search)
    search:SetScript("OnEscapePressed", function() list:Hide() end)
    search:SetScript("OnEnterPressed", function() -- the first hit
        if list.places[1] ~= nil then Pick(list.places[1]) end
    end)
    list.search, list.rows, list.places, list.offset = search, {}, {}, 0
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, list)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", LIST_PAD, -(LIST_PAD + SEARCH_H + (i - 1) * ROW_H))
        row:SetPoint("TOPRIGHT", -(LIST_PAD + BAR_W), -(LIST_PAD + SEARCH_H + (i - 1) * ROW_H))
        row:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight", "ADD")
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.text:SetPoint("LEFT", 4, 0)
        row.text:SetPoint("RIGHT", -4, 0)
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(false)
        row:SetScript("OnClick", function(self) Pick(self.place) end)
        list.rows[i] = row
    end
    list.none = list:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    list.none:SetPoint("TOPLEFT", LIST_PAD + 4, -(LIST_PAD + SEARCH_H + 2))
    list.none:SetText(L("No zone found"))
    local bar = CreateFrame("EventFrame", nil, list, "MinimalScrollBar")
    bar:SetPoint("TOPRIGHT", -LIST_PAD, -(LIST_PAD + SEARCH_H))
    bar:SetPoint("BOTTOMRIGHT", -LIST_PAD, LIST_PAD)
    if ScrollBarMixin then
        bar:RegisterCallback(ScrollBarMixin.Event.OnScroll, function(_, percent)
            if list.syncing then return end
            list.offset = math.floor(percent * math.max(0, #list.places - ROWS) + 0.5)
            DrawList()
        end, list)
    end
    list.bar = bar
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) list.offset = list.offset - delta * 3; DrawList() end)
    list:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
    list:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN"); search:ClearFocus() end)
    list:SetScript("OnEvent", function(self) -- a mouse press outside the list and the dropdown closes it
        if not self:IsMouseOver() and not field:IsMouseOver() then self:Hide() end
    end)
    list:SetScript("OnUpdate", function(self) if not field:IsVisible() then self:Hide() end end) -- the page was closed
    list:Hide()
end

local function ToggleList()
    if not list then CreateList() end
    if list:IsShown() then list:Hide() return end
    list:SetScale(field:GetEffectiveScale() / fm.Root():GetEffectiveScale())
    list:SetWidth(field:GetWidth())
    list:ClearAllPoints()
    local under = (field:GetBottom() or 0) >= list:GetHeight() + 8
    list:SetPoint(under and "TOP" or "BOTTOM", field, under and "BOTTOM" or "TOP", 0, under and -6 or 6)
    list.search:SetText("")
    Search()
    list:Show()
    list.search:SetFocus()
end

local parts = { cells = {} }
local LABELS = { gear = "Gear", lure = "Lure", food = "Food" }

local function Cell(i)
    local b = CreateFrame("Button", nil, parts.content, "SecureActionButtonTemplate")
    b:SetSize(ICON, ICON)
    b:SetPoint("TOP", parts.content, "TOPLEFT", 0, -TOP) -- explicit frame: a protected frame refuses an implicit anchor
    b:RegisterForClicks("LeftButtonUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    fm.extras.Dress(b, ICON)
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.label:SetPoint("TOP", b, "BOTTOM", 0, -12)
    b:SetScript("OnEnter", function(self)
        local step = self.step
        if not step then return end
        local lines = { fm.ItemName(step.id) or "..." }
        for n, piece in ipairs(step.pieces or {}) do if n > 1 then lines[#lines + 1] = fm.ItemName(piece.id) or "..." end end
        lines[#lines + 1] = { self.blocked and "First take the fishing pole in your hand." or step.kind == "gear" and "Click: put on" or "Click: use",
            0.6, 0.6, 0.6 }
        fm.ShowTip(self, "ANCHOR_RIGHT", lines)
    end)
    b:SetScript("OnLeave", function() fm.HideTooltip() end)
    b:HookScript("PostClick", function(self)
        local step = self.step
        if not step or self.blocked then return end
        if step.kind == "gear" then fm.rod.WearBest() else fm.steps.Used(step.kind, step.id) end
    end)
    parts.cells[i] = b
    return b
end

-- the button of a step: a lure is used as an item on the pole (as Keys.lua does), a meal by a macro, gear by Rod.lua
local function Load(b, step)
    b.step = step
    b.blocked = step.kind == "lure" and not fm.rod.Held()
    local lure = step.kind == "lure" and not b.blocked and fm.ItemName(step.id) or nil
    b:SetAttribute("type", lure and "item" or step.kind == "food" and "macro" or nil)
    b:SetAttribute("item", lure)
    b:SetAttribute("target-slot", lure and fm.MAIN_HAND or nil)
    b:SetAttribute("macrotext", step.kind == "food" and "/use item:" .. step.id or nil)
end

local function Build(content)
    parts.content = content
    field = CreateFrame("DropdownButton", nil, content, "WowStyle1DropdownTemplate") -- the game's look with a list of our own
    field:SetPoint("TOPLEFT", BUTTON_X, -2)
    field:SetPoint("TOPRIGHT", -PAD, -2)
    field.SetMenuOpen = ToggleList -- what a click on it calls; the game's menu has no search box
    parts.head = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    parts.head:SetPoint("TOPLEFT", BUTTON_X, -PLACE_H - 4)
    parts.number = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    parts.number:SetPoint("TOPRIGHT", -PAD, -PLACE_H - 2)
    parts.text = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    parts.text:SetPoint("TOPLEFT", BUTTON_X, -TOP)
    parts.text:SetPoint("TOPRIGHT", -PAD, -TOP)
    parts.text:SetJustifyH("LEFT")
    parts.text:SetWordWrap(true)
end

-- returns the height of the page (drawn only out of combat, Extras.lua)
local function Draw(content)
    field:OverrideText(PlaceName())
    local info = check.Look(check.place)
    local head, number, text = check.Words(info)
    parts.head:SetText(head)
    parts.number:SetText(number)
    parts.text:SetText(text)
    local height = TOP + (text ~= "" and parts.text:GetStringHeight() or 0)
    local steps = info.steps or {}
    local width = content:GetWidth()
    local column = (type(width) == "number" and width > 0 and width or 300) / math.max(1, #steps)
    for i, step in ipairs(steps) do
        local b = parts.cells[i] or Cell(i)
        Load(b, step)
        b:ClearAllPoints()
        b:SetPoint("TOP", content, "TOPLEFT", column * (i - 0.5), -(height + GAP))
        b.icon:SetTexture(fm.ItemIcon(step.id) or "Interface/Icons/INV_Misc_QuestionMark")
        b.icon:SetAlpha(b.blocked and 0.5 or 1)
        local n = step.kind ~= "gear" and fm.ItemCount(step.id) or 1
        b.count:SetText(n > 1 and n or "")
        b.label:SetText(L(LABELS[step.kind]) .. (step.more > 0 and " |cffffffff+" .. step.more .. "|r" or ""))
        b:Show()
    end
    for i = #steps + 1, #parts.cells do parts.cells[i].step = nil; parts.cells[i]:Hide() end
    if #steps > 0 then return height + GAP + ICON + LABEL_H + BOTTOM end
    return height + 10 + BOTTOM
end

fm.extras.Add{ key = "boosts", name = "Skill check", icon = "Interface/Icons/INV_Misc_Food_26", -- the key is saved (extrasPage)
    visible = function() return true end,
    attention = function() return fm.mode.on and check.Look().state == "short" or false end, -- the dot: fish get away now
    Build = Build, Draw = Draw }
