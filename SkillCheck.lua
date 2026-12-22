-- SkillCheck.lua: a page of the journal (Journal.lua) to plan with: what does the water of a zone ask for, what do I
-- wear and carry, and what is there that would be better? The zone is where you stand or one picked from a list with a
-- search box (check.place). Nothing here is used by a click: the cast key and the fish window do that.
local _, fm = ...
local L, LF = fm.L, fm.LF
local check = {}
fm.check = check

local SECRET_BAIT = 268880 -- "Secret" Bait: only listed when it is there
local PAD = 10
local PLACE_H = 34 -- the dropdown with the zone; under it the catch chance, what it is made of, a hint, the list
local PERCENT_W = 82 -- room of the big number
local CHIP_H, CHIP_GAP, SIGN_W = 20, 4, 13
local ROW_H, SCROLL_W = 20, 14
local GREEN, ORANGE, GREY, GOLD = "|cff40ff40", "|cffff9933", "|cff999999", "|cffffd100"

-- what works now: bonus of the lure (nil: one this addon did not put on) and of the meal
local function Active()
    local supply = fm.supply
    local lure = 0
    if supply.lureSeconds then lure = fm.data.LURES[supply.lureID] end
    local food = 0
    if supply.FoodOn() then
        local _, points = supply.FoodTimer()
        local eaten = fm.data.FOODS[supply.foodID]
        food = points or eaten and eaten[1] or 0
    end
    return lure, food
end

local function FoodBonus(value) return value[1] end
local function LureBonus(value) return value end

-- The one thing not planned with (in the bags or the bank) that helps most:
-- { id, gain, bank = true when it is only there }. The bags come first, then the smallest that is enough.
-- `best`: the piece planned for each slot.
local function Tip(best, lure, food, missing, rank)
    local data, supply = fm.data, fm.supply
    local tip
    local function Try(id, gain)
        local bags = fm.ItemCount(id) > 0
        if gain <= 0 or not bags and fm.BankCount(id) == 0 then return end
        local new = { id = id, gain = gain, bank = not bags, helps = math.min(gain, missing) }
        if tip then
            if new.helps ~= tip.helps then if new.helps < tip.helps then return end
            elseif new.bank ~= tip.bank then if new.bank then return end
            elseif gain ~= tip.gain then if gain > tip.gain then return end
            elseif id > tip.id then return end
        end
        tip = new
    end
    local function Total(slot) return best[slot] and best[slot].total or 0 end
    for _, entry in ipairs(data.FISHING_GEAR) do Try(entry[1], entry[2] - Total(entry[3])) end
    local pole = best[fm.MAIN_HAND]
    if pole then -- line and lure go on a pole
        if not pole.line and rank >= data.LINE.skill then Try(data.LINE.id, data.LINE.bonus) end
        for id, bonus in pairs(lure and data.LURES or {}) do
            if supply.UsableLure(id, true) then Try(id, bonus - lure) end
        end
    end
    for id, value in pairs(data.FOODS) do
        if supply.UsableFood(id, true) then Try(id, value[1] - food) end
    end
    return tip
end

-- Fishing there with the best gear and what the cast key would take, also while those options are off: { state, skill = rank + gear + lure + food, need, percent = of the fish hooked that
-- are caught, poleID, lureID, foodID, missing, tip = see Tip }. `place`: { map, sub } of a chosen zone, nil = where you stand:
-- there a lure or meal that is on counts as it is, the cast key does not replace it.
--   "unlearned", "unknown" (no numbers for this water), "plain" (enough without lure and food), "full" (enough with them),
--   "part" (some get away)
function check.Look(place)
    local now, rank = fm.skill.Total()
    if not now then return { state = "unlearned" } end
    local lureOn, foodOn = Active()
    local gear, best = now - rank - (lureOn or 0) - foodOn, {} -- an unknown lure stays in it
    for _, item in ipairs(fm.rod.FishingItems()) do
        local slot = item.slot
        if slot and (not best[slot] or item.total > best[slot].total) then best[slot] = item end
    end
    gear = gear + fm.rod.Plan()
    local autoLure, autoFood = check.Auto(place)
    local function Taken(auto, on, onID, bonusOf, set)
        if not on or on > 0 and not place then return on or 0, onID end
        if not auto.id then return 0 end
        return bonusOf(set[auto.id]), auto.id
    end
    local lure, lureID = Taken(autoLure, lureOn, fm.supply.lureID, LureBonus, fm.data.LURES)
    local food, foodID = Taken(autoFood, foodOn, fm.supply.foodID, FoodBonus, fm.data.FOODS)
    local base, need
    if place then base, need = fm.skill.NeedsOf(place.map, place.sub)
    else base, need = fm.skill.ZoneNeeds((fm.Whereabouts())) end
    local pole = best[fm.MAIN_HAND]
    local info = { rank = rank, gear = gear, lure = lure, food = food, skill = rank + gear + lure + food, need = need,
        poleID = pole and pole.id, lureID = lureID, foodID = foodID }
    if not base then info.state = "unknown" return info end
    info.percent = math.max(0, math.min(100, 5 + info.skill - base)) -- 5 % are caught at the base, 1 % more per point
    if lureOn and rank + gear >= need then info.state = "plain"
    elseif info.skill >= need then info.state = "full"
    else
        info.state, info.missing = "part", need - info.skill
        info.tip = Tip(best, lureOn and lure, food, info.missing, rank)
    end
    return info
end

-- the texts: the big number, what it means, and the hint under it (nil: none)
function check.Words(info)
    local s = info.state
    if s == "unlearned" then return "", GREY .. L("You have not learned Fishing") .. "|r" end
    if s == "unknown" then
        return GREY .. "?|r", L("Nobody has measured yet what this water asks for.") .. "\n" .. GREY .. LF("Skill %d", info.skill) .. "|r"
    end
    local color = info.percent == 100 and GREEN or info.percent >= 50 and GOLD or ORANGE
    local hint
    if s == "plain" then
        hint = GREY .. L(fm.supply.Luremaster() and "No lure and no food needed. Use the cheapest lure anyway for Luremaster."
            or "No lure and no food needed.") .. "|r"
    elseif info.tip then
        hint = GOLD .. LF("With %s (+%d, %s): %d%%", fm.ItemName(info.tip.id) or "?", info.tip.gain, L(info.tip.bank and "bank" or "bags"),
            math.max(0, math.min(100, 100 - info.missing + info.tip.gain))) .. "|r"
    elseif s == "part" then
        hint = GOLD .. LF("Your items give no more than that. %d missing.", info.missing) .. "|r"
    end
    return color .. info.percent .. "%|r", L(s == "part" and "of the fish on the hook are yours." or "No fish gets away.") .. "\n"
        .. GREY .. LF("Skill %d, needed %d", s == "plain" and info.rank + info.gear or info.skill, info.need) .. "|r", hint
end

-- What the cast key would take there, for lure and food { id = item id, off = true when the option is off (it says what the
-- key would take if it were on), none = why it takes none }. The lure is chosen with the gear from the bags on, as the key
-- puts that on first.
function check.Auto(place)
    local db, supply = fm.db, fm.supply
    local gain, pole = fm.rod.Plan()
    local lure = { off = db.keyPrepares == false or db.autoLure == false }
    if supply.SkipLure(place, gain) then lure.none = "none needed here"
    else lure.id = pole and supply.Lure(false, place, gain) or nil end
    local food = { off = db.keyPrepares == false or db.autoFood == false, id = supply.Food() }
    for _, auto in ipairs({ lure, food }) do
        if not auto.id then auto.none = auto.none or "nothing usable in the bags" end
    end
    return lure, food
end

-- The list: { { name, active = skill it gives now (nil: not known), reach = what the sum at the top counts of it, best = ids of
-- the items that stand for it, items = { { id, bonus, state = "on" | "bag" | "bank" | "missing", count = in the bags, bank = in
-- the bank, auto = true for the one the cast key would take and those with the same bonus }, ... }, auto = the answer of
-- check.Auto (lure and food only) }, ... }, in a group the strongest first. Missing gear only when it beats what is there;
-- lures and food all but the "Secret" Bait.
function check.Groups(place)
    local data, supply = fm.data, fm.supply
    local lureOn, foodOn = Active()
    local groups = {}
    local function Group(name, active, items, reach, top)
        for _, item in ipairs(items) do
            item.bank = fm.BankCount(item.id)
            if item.state == "missing" and item.bank > 0 then item.state = "bank" end
        end
        table.sort(items, function(a, b)
            if a.last ~= b.last then return b.last == true end
            if a.bonus ~= b.bonus then return a.bonus > b.bonus end
            return a.id < b.id
        end)
        groups[#groups + 1] = { name = name, active = active, items = items, reach = reach, best = top }
    end

    local poles, gear, best, poleOn, gearOn = {}, {}, {}, 0, 0
    local held, anyLine
    local listed, tops, loose = {}, {}, 0 -- tops: the best piece for each slot, as rod.Plan takes them
    for _, item in ipairs(fm.rod.FishingItems()) do
        if item.kind == "pole" or item.bonus > 0 then
            local into = item.kind == "pole" and poles or gear
            into[#into + 1] = { id = item.id, bonus = item.bonus, state = item.worn and "on" or "bag", count = item.worn and 0 or 1 }
            listed[item.id] = true
        end
        if item.slot then
            best[item.slot] = math.max(best[item.slot] or -1, item.bonus)
            if not tops[item.slot] or item.total > tops[item.slot].total then tops[item.slot] = item end
        elseif item.worn then loose = loose + item.bonus end -- a ring or trinket
        if item.worn then
            if item.kind == "pole" then poleOn, held = item.bonus, item else gearOn = gearOn + item.bonus end
        end
        anyLine = anyLine or item.line
    end
    local side, stored = UnitFactionGroup("player"), {}
    for _, entry in ipairs(data.FISHING_GEAR) do
        local bonus, slot = entry[2], entry[3]
        if fm.BankCount(entry[1]) > 0 then stored[slot] = math.max(stored[slot] or -1, bonus) end
    end
    for _, entry in ipairs(data.FISHING_GEAR) do
        local id, bonus, slot = entry[1], entry[2], entry[3]
        local count = fm.ItemCount(id)
        local beat = best[slot] or (slot == fm.MAIN_HAND and -1 or 0)
        if count == 0 then beat = math.max(beat, stored[slot] or -1) end
        if not listed[id] and (fm.BankCount(id) > 0 or bonus > beat and (not entry.side or entry.side == side)) then
            local into = slot == fm.MAIN_HAND and poles or gear
            into[#into + 1] = { id = id, bonus = bonus, state = count > 0 and "bag" or "missing", count = count }
        end
    end
    local line, lineOn = data.LINE, held and held.line
    local lines = fm.ItemCount(line.id)
    poles[#poles + 1] = { id = line.id, bonus = line.bonus, count = lines, last = true, -- it stays on the pole once it is put on
        state = lineOn and "on" or (anyLine or lines > 0) and "bag" or "missing" }
    local top, worth, gearIDs = tops[fm.MAIN_HAND], loose, {}
    for slot = 1, 18 do
        local item = slot ~= fm.MAIN_HAND and tops[slot]
        if item and item.total > 0 then worth, gearIDs[#gearIDs + 1] = worth + item.total, item.id end
    end
    Group("Pole and line", poleOn + (lineOn and line.bonus or 0), poles, top and top.total or 0, top and { top.id } or {})
    Group("Gear", gearOn, gear, worth, gearIDs)

    -- lures and food: all there are. `auto`: what the cast key would take (check.Auto)
    local function Used(name, set, bonusOf, active, activeID, auto, reach, id)
        local items = {}
        for id, value in pairs(set) do
            local bonus, count = bonusOf(value), fm.ItemCount(id)
            local on = active ~= nil and active > 0 and id == activeID
            if id ~= SECRET_BAIT or on or count > 0 or fm.BankCount(id) > 0 then
                items[#items + 1] = { id = id, bonus = bonus, count = count, state = on and "on" or count > 0 and "bag" or "missing",
                    auto = auto.id ~= nil and bonus == bonusOf(set[auto.id]) }
            end
        end
        Group(name, active, items, reach or 0, { id })
        groups[#groups].auto = auto
    end
    local lure, food = check.Auto(place)
    local info = check.Look(place)
    Used("Lure", data.LURES, LureBonus, lureOn, supply.lureID, lure, info.lure, info.lureID)
    Used("Food", data.FOODS, FoodBonus, foodOn, supply.foodID, food, info.food, info.foodID)
    return groups
end

-- A scroll bar and the wheel for a frame that shows some lines of a longer list: s.offset is the first line less one,
-- s.Fit(count, rows) keeps it in range and sets the bar, `draw` is called after a scroll.
local function Scroller(frame, draw)
    local s = { offset = 0, last = 0 }
    local bar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
    s.bar = bar
    if ScrollBarMixin then
        bar:RegisterCallback(ScrollBarMixin.Event.OnScroll, function(_, percent)
            if s.syncing then return end
            s.offset = math.floor(percent * s.last + 0.5)
            draw()
        end, s)
    end
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta) s.offset = s.offset - delta * 3; draw() end)
    function s.Fit(count, rows)
        s.last = math.max(0, count - rows)
        s.offset = math.max(0, math.min(s.offset, s.last))
        bar:SetShown(s.last > 0)
        if s.last == 0 then return end
        s.syncing = true -- setting the bar reports a scroll of its own
        bar:SetVisibleExtentPercentage(rows / count)
        bar:SetPanExtentPercentage(1 / s.last)
        bar:SetScrollPercentage(s.offset / s.last)
        s.syncing = false
    end
    return s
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

local PLACES, SEARCH_H, LIST_PAD = 12, 26, 8
local field, list -- the dropdown on the page and its list

local function PlaceName()
    if check.place then return check.place.name end
    local _, name = fm.Whereabouts()
    return LF("Here: %s", name or "?")
end

local function Pick(place) -- false = where you stand
    check.place = place or nil
    list:Hide()
    check.Draw()
end

local function DrawList()
    list.scroll.Fit(#list.places, PLACES)
    for i, row in ipairs(list.rows) do
        local place = list.places[i + list.scroll.offset]
        row.place = place
        if place ~= nil then
            row.text:SetText(place and place.name or L("Where I am"))
            local chosen = (place and place.name) == (check.place and check.place.name)
            row.text:SetTextColor(1, chosen and 0.82 or 1, chosen and 0 or 1)
        end
        row:SetShown(place ~= nil)
    end
    list.none:SetShown(#list.places == 0)
end

local function Search()
    local text = list.search:GetText() or ""
    list.places, list.scroll.offset = check.Places(text), 0
    list.hint:SetShown(text == "")
    if text == "" then table.insert(list.places, 1, false) end
    DrawList()
end

-- On fm.Root(), not on the page: it lies over all windows and may reach out of the page.
local function CreateList()
    list = CreateFrame("Frame", "PylosFishingPlaceList", fm.Root())
    list:SetFrameStrata("FULLSCREEN_DIALOG")
    list:SetClampedToScreen(true)
    list:EnableMouse(true)
    list:SetHeight(2 * LIST_PAD + SEARCH_H + PLACES * ROW_H)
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
    list.search, list.rows, list.places = search, {}, {}
    for i = 1, PLACES do
        local row = CreateFrame("Button", nil, list)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", LIST_PAD, -(LIST_PAD + SEARCH_H + (i - 1) * ROW_H))
        row:SetPoint("TOPRIGHT", -(LIST_PAD + SCROLL_W), -(LIST_PAD + SEARCH_H + (i - 1) * ROW_H))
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
    list.scroll = Scroller(list, DrawList)
    list.scroll.bar:SetPoint("TOPRIGHT", -LIST_PAD, -(LIST_PAD + SEARCH_H))
    list.scroll.bar:SetPoint("BOTTOMRIGHT", -LIST_PAD, LIST_PAD)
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

local parts = { rows = {}, height = 0, width = 0 } -- height, width: of the list

-- the game's font a point bigger
local function Bigger(fs)
    local file, size, flags = fs:GetFont()
    if file then fs:SetFont(file, size + 1, flags) end
end

local COLORS = { on = { 0.25, 1, 0.25 }, bag = { 1, 1, 1 }, bank = { 1, 1, 1 }, missing = { 0.55, 0.55, 0.55 } }
-- The lines of the list, each group a box: its head, the titles of the columns, the items there are, one line with those
-- that are missing (a click lists them too), a gap.
local HEIGHTS = { head = 22, cols = 15, item = ROW_H, miss = 23, gap = 6 }
local CELL_W, CELLS_X = 50, 78 -- one missing item: icon and bonus; where they start

local function Solid(row, layer, sub, r, g, b, a)
    local t = row:CreateTexture(nil, layer, nil, sub)
    t:SetColorTexture(r, g, b, a or 1)
    return t
end

local function Row(i)
    local row = CreateFrame("Button", nil, parts.list)
    row:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight", "ADD")
    row:SetScript("OnClick", function() -- only the heads and the lines of the missing take the mouse
        local set = row.kind == "miss" and fm.db.checkMissing or fm.db.checkFolded
        set[row.group] = not set[row.group] or nil
        check.Draw()
    end)
    row.back = Solid(row, "BACKGROUND", -3, 0.08, 0.08, 0.08)
    row.back:SetAllPoints()
    row.title = Solid(row, "BACKGROUND", -2, 1, 0.82, 0, 0.10)
    row.title:SetAllPoints()
    row.mark = Solid(row, "BACKGROUND", -1, 1, 0.82, 0, 0.14) -- the one the cast key would take
    row.mark:SetAllPoints()
    row.bar = Solid(row, "ARTWORK", 0, 1, 0.82, 0)
    row.bar:SetPoint("TOPLEFT", 1, 0)
    row.bar:SetPoint("BOTTOMLEFT", 1, 0)
    row.bar:SetWidth(3)
    row.left, row.right = Solid(row, "BORDER", 0, 0.40, 0.38, 0.34), Solid(row, "BORDER", 0, 0.40, 0.38, 0.34)
    row.top, row.bottom = Solid(row, "BORDER", 0, 0.40, 0.38, 0.34), Solid(row, "BORDER", 0, 0.40, 0.38, 0.34)
    for edge, at in pairs({ left = { "TOPLEFT", "BOTTOMLEFT" }, right = { "TOPRIGHT", "BOTTOMRIGHT" }, top = { "TOPLEFT", "TOPRIGHT" }, bottom = { "BOTTOMLEFT", "BOTTOMRIGHT" } }) do
        row[edge]:SetPoint(at[1])
        row[edge]:SetPoint(at[2])
        row[edge]:SetSize(1, 1)
    end
    row.fold = row:CreateTexture(nil, "ARTWORK")
    row.fold:SetSize(12, 12)
    row.fold:SetPoint("LEFT", 7, 0)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_H - 3, ROW_H - 3)
    row.icon:SetPoint("LEFT", 7, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local function Text(font, justify, right, width)
        local fs = row:CreateFontString(nil, "OVERLAY", font)
        fs:SetJustifyH(justify)
        fs:SetWordWrap(false)
        Bigger(fs)
        if right then fs:SetPoint("RIGHT", right, 0) end
        if width then fs:SetWidth(width) end
        return fs
    end
    row.bonus = Text("GameFontHighlightSmall", "RIGHT", -7, 36)
    row.bank = Text("GameFontHighlightSmall", "RIGHT", -47, 44)
    row.bags = Text("GameFontHighlightSmall", "RIGHT", -95, 52)
    row.name = Text("GameFontHighlightSmall", "LEFT", -150)
    row.name:SetPoint("LEFT", ROW_H + 9, 0)
    row.value = Text("GameFontHighlightSmall", "RIGHT", -7)
    row.head = Text("GameFontNormalSmall", "LEFT")
    row.head:SetPoint("LEFT", 24, 0)
    row.head:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
    row.cells = {}
    parts.rows[i] = row
    return row
end

-- the missing items of a group: icon and bonus each, in gold what is as strong as the choice of the cast key
local function DrawCells(row, items, width)
    local room = math.max(1, math.floor((width - CELLS_X - 14) / CELL_W)) -- the last 14: "..." when there are more
    for i = 1, math.max(math.min(#items, room), #row.cells) do
        local item, cell = i <= room and items[i] or nil, row.cells[i]
        if not cell then
            cell = CreateFrame("Frame", nil, row)
            cell:SetSize(CELL_W - 4, 18)
            cell:SetPoint("LEFT", CELLS_X + (i - 1) * CELL_W, 0)
            cell.gold = Solid(cell, "BACKGROUND", 0, 1, 0.82, 0)
            cell.gold:SetAllPoints()
            cell.back = Solid(cell, "BACKGROUND", 1, 0.08, 0.08, 0.08)
            cell.back:SetPoint("TOPLEFT", 1, -1)
            cell.back:SetPoint("BOTTOMRIGHT", -1, 1)
            cell.icon = cell:CreateTexture(nil, "ARTWORK")
            cell.icon:SetSize(14, 14)
            cell.icon:SetPoint("LEFT", 2, 0)
            cell.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            cell.icon:SetDesaturated(true)
            cell.icon:SetAlpha(0.7)
            cell.text = cell:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            cell.text:SetPoint("LEFT", 18, 0)
            row.cells[i] = cell
        end
        cell:SetShown(item ~= nil)
        if item then
            cell.icon:SetTexture(fm.ItemIcon(item.id) or "Interface/Icons/INV_Misc_QuestionMark")
            cell.text:SetText("+" .. item.bonus)
            cell.gold:SetShown(item.auto == true)
        end
    end
    row.value:SetText(#items > room and "..." or "")
end

-- what stands beside the name of a group: folded, the best that is there; then why the cast key takes none
local function HeadNotes(group, folded)
    local notes, auto = {}, group.auto or {}
    if folded then
        for _, id in ipairs(group.best) do notes[#notes + 1] = fm.ItemName(id) end
        if #notes == 0 and not group.auto then notes[1] = L("none in the bags") end
    end
    local why = {}
    if auto.off then why[1] = L("off") end
    if auto.none then why[#why + 1] = L(auto.none) end
    if #why > 0 then notes[#notes + 1] = L("Auto") .. ": " .. table.concat(why, ", ") end
    return #notes > 0 and "  " .. GREY .. table.concat(notes, ", ") .. "|r" or ""
end

local function DrawRow(row, line, width)
    local kind, group, item = line.kind, line.group, line.item
    local head, miss = kind == "head", kind == "miss"
    row.kind, row.group = kind, group and group.name
    row:EnableMouse(head or miss)
    for _, part in ipairs({ row.back, row.left, row.right }) do part:SetShown(kind ~= "gap") end
    row.top:SetShown(head or miss)
    row.bottom:SetShown(line.last == true)
    row.title:SetShown(head)
    row.fold:SetShown(head or miss)
    row.head:SetShown(head or miss)
    row.value:SetShown(head or miss)
    row.mark:SetShown(item ~= nil and item.auto == true)
    row.bar:SetShown(item ~= nil and item.auto == true)
    row.icon:SetShown(item ~= nil)
    row.name:SetShown(item ~= nil)
    row.bonus:SetShown(item ~= nil)
    row.bags:SetShown(item ~= nil or kind == "cols")
    row.bank:SetShown(item ~= nil or kind == "cols")
    local open = miss and fm.db.checkMissing[row.group] or head and not fm.db.checkFolded[row.group]
    row.fold:SetTexture(open and "Interface/Buttons/UI-MinusButton-Up" or "Interface/Buttons/UI-PlusButton-Up")
    DrawCells(row, miss and not open and line.items or {}, width)
    if miss then
        row.head:SetText(GREY .. L("Missing") .. "|r")
    elseif head then
        local active, reach = group.active, group.reach
        row.head:SetText(L(group.name) .. HeadNotes(group, not open))
        row.value:SetText(not active and "?" or reach > active and LF("%d of %d", active, reach) or tostring(active))
    elseif kind == "cols" then
        row.bags:SetText(L("bags"))
        row.bank:SetText(L("bank"))
        for _, part in ipairs({ row.bags, row.bank }) do part:SetTextColor(0.6, 0.6, 0.6) end
    elseif item then
        local c, missing = COLORS[item.state], item.state == "missing"
        row.icon:SetTexture(fm.ItemIcon(item.id) or "Interface/Icons/INV_Misc_QuestionMark")
        row.icon:SetDesaturated(missing)
        row.icon:SetAlpha(missing and 0.6 or 1)
        row.name:SetText((fm.ItemName(item.id) or "...") .. (item.state == "on" and " (" .. L("in use") .. ")" or ""))
        local bags = item.state == "bag" and math.max(1, item.count) or item.count -- a line on a pole in the bags
        row.bags:SetText(missing and "" or bags > 0 and tostring(bags) or "-")
        row.bank:SetText(missing and "" or item.bank > 0 and tostring(item.bank) or "-")
        row.bonus:SetText("+" .. item.bonus)
        for _, part in ipairs({ row.name, row.bonus, row.bags, row.bank }) do part:SetTextColor(c[1], c[2], c[3]) end
    end
end

-- the lines of all groups, see HEIGHTS
local function Lines(groups)
    local lines = {}
    local function Add(kind, group, item, items)
        lines[#lines + 1] = { kind = kind, group = group, item = item, items = items }
    end
    for _, group in ipairs(groups) do
        if #lines > 0 then Add("gap") end
        Add("head", group)
        if not fm.db.checkFolded[group.name] then
            local there, missing = {}, {}
            for _, item in ipairs(group.items) do
                local into = item.state == "missing" and missing or there
                into[#into + 1] = item
            end
            if #there > 0 then Add("cols", group) end
            for _, item in ipairs(there) do Add("item", group, item) end
            if #missing > 0 then Add("miss", group, nil, missing) end
            for _, item in ipairs(fm.db.checkMissing[group.name] and missing or {}) do Add("item", group, item) end
        end
        lines[#lines].last = true
    end
    return lines
end

local function DrawRows()
    local lines, tail, sum = parts.lines, 0, 0
    while tail < #lines and sum + HEIGHTS[lines[#lines - tail].kind] <= parts.height do -- so many fit at the end
        sum = sum + HEIGHTS[lines[#lines - tail].kind]
        tail = tail + 1
    end
    parts.scroll.Fit(#lines, math.max(1, tail))
    local right = parts.scroll.last > 0 and SCROLL_W or 0 -- room for the scroll bar only while there is one
    local y, used = 0, 0
    for i = parts.scroll.offset + 1, #lines do
        local h = HEIGHTS[lines[i].kind]
        if y + h > parts.height then break end
        used = used + 1
        local row = parts.rows[used] or Row(used)
        row:SetHeight(h)
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", -right, -y)
        DrawRow(row, lines[i], parts.width - right)
        row:Show()
        y = y + h
    end
    for i = used + 1, #parts.rows do parts.rows[i]:Hide() end
end

-- builds the page into `content`, a frame of the journal
function check.Build(content)
    parts.content = content
    field = CreateFrame("DropdownButton", nil, content, "WowStyle1DropdownTemplate") -- the game's look with a list of our own
    field:SetPoint("TOPLEFT", PAD, -2)
    field:SetPoint("TOPRIGHT", -PAD, -2)
    field.SetMenuOpen = ToggleList -- what a click on it calls; the game's menu has no search box
    local function Text(font)
        local fs = content:CreateFontString(nil, "OVERLAY", font)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        Bigger(fs)
        return fs
    end
    parts.percent = Text("GameFontNormalHuge4")
    parts.percent:SetPoint("TOPLEFT", PAD, -PLACE_H)
    parts.text, parts.hint = Text("GameFontHighlight"), Text("GameFontHighlight")
    parts.chips = {}
    parts.list = CreateFrame("Frame", nil, content)
    parts.scroll = Scroller(parts.list, DrawRows)
    parts.scroll.bar:SetPoint("TOPRIGHT")
    parts.scroll.bar:SetPoint("BOTTOMRIGHT")
end

-- a box of the sum: a sign in front, an icon, a text; the result has neither icon nor border
local function Chip(i)
    local chip = CreateFrame("Frame", nil, parts.content)
    chip:SetHeight(CHIP_H)
    chip.edge = chip:CreateTexture(nil, "BACKGROUND", nil, -2)
    chip.edge:SetAllPoints()
    chip.edge:SetColorTexture(0.40, 0.38, 0.34, 1)
    chip.back = chip:CreateTexture(nil, "BACKGROUND", nil, -1)
    chip.back:SetPoint("TOPLEFT", 1, -1)
    chip.back:SetPoint("BOTTOMRIGHT", -1, 1)
    chip.back:SetColorTexture(0.08, 0.08, 0.08, 1)
    chip.icon = chip:CreateTexture(nil, "ARTWORK")
    chip.icon:SetSize(CHIP_H - 4, CHIP_H - 4)
    chip.icon:SetPoint("LEFT", 2, 0)
    chip.sign = chip:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    chip.sign:SetPoint("CENTER", chip, "LEFT", -SIGN_W / 2, 0)
    chip.text = chip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    Bigger(chip.sign)
    Bigger(chip.text)
    parts.chips[i] = chip
    return chip
end

-- rank + gear + lure + food = skill, from `y` down, as many lines as it takes; returns their height
local function DrawSum(info, y, width)
    local list = {}
    if info then
        list[1] = { text = info.rank .. " " .. L("Skill") }
        for _, part in ipairs({ { info.gear, "Gear", info.poleID }, { info.lure, "Lure", info.lureID }, { info.food, "Food", info.foodID } }) do
            if part[1] ~= 0 then
                list[#list + 1] = { sign = part[1] < 0 and "-" or "+", text = math.abs(part[1]) .. " " .. L(part[2]), icon = part[3] and fm.ItemIcon(part[3]) }
            end
        end
        list[#list + 1] = { sign = "=", text = tostring(info.skill), sum = true }
    end
    local x, down = 0, 0
    for i = 1, math.max(#list, #parts.chips) do
        local entry, chip = list[i], parts.chips[i] or Chip(i)
        chip:SetShown(entry ~= nil)
        if entry then
            chip.text:SetText(entry.text)
            chip.sign:SetText(entry.sign or "")
            chip.icon:SetShown(entry.icon ~= nil)
            if entry.icon then chip.icon:SetTexture(entry.icon) end
            chip.edge:SetShown(not entry.sum)
            chip.back:SetShown(not entry.sum)
            local left = entry.sum and 0 or entry.icon and CHIP_H + 1 or 6
            chip.text:ClearAllPoints()
            chip.text:SetPoint("LEFT", left, 0)
            local w = left + math.ceil(chip.text:GetStringWidth()) + (entry.sum and 0 or 6)
            local at = x + (entry.sign and SIGN_W or 0)
            if x > 0 and at + w > width then at, down = SIGN_W, down + CHIP_H + CHIP_GAP end
            chip:SetWidth(w)
            chip:ClearAllPoints()
            chip:SetPoint("TOPLEFT", PAD + at, -(y + down))
            x = at + w
        end
    end
    return info and down + CHIP_H or 0
end

-- fills the page; the list takes the height the rest leaves
function check.Draw()
    local content = parts.content
    field:OverrideText(PlaceName())
    local info = check.Look(check.place)
    local learned = info.state ~= "unlearned"
    local width = content:GetWidth()
    width = (type(width) == "number" and width > 0 and width or 300) - 2 * PAD
    local percent, text, hint = check.Words(info)
    parts.percent:SetText(percent)
    parts.text:ClearAllPoints()
    parts.text:SetPoint("TOPLEFT", PAD + (learned and PERCENT_W or 0), -PLACE_H)
    parts.text:SetPoint("TOPRIGHT", -PAD, -PLACE_H)
    parts.text:SetText(text)
    local y = PLACE_H + math.max(learned and parts.percent:GetStringHeight() or 0, parts.text:GetStringHeight()) + 8
    local sum = DrawSum((info.state == "full" or info.state == "part") and info or nil, y, width)
    if sum > 0 then y = y + sum + 8 end
    parts.hint:SetText(hint or "")
    parts.hint:ClearAllPoints()
    parts.hint:SetPoint("TOPLEFT", PAD, -y)
    parts.hint:SetPoint("TOPRIGHT", -PAD, -y)
    if hint then y = y + parts.hint:GetStringHeight() + 8 end
    parts.lines = Lines(learned and check.Groups(check.place) or {})
    parts.height, parts.width = math.max(ROW_H, content:GetHeight() - y), width
    parts.list:ClearAllPoints()
    parts.list:SetPoint("TOPLEFT", PAD, -y)
    parts.list:SetPoint("TOPRIGHT", -PAD, -y)
    parts.list:SetHeight(parts.height)
    DrawRows()
end
