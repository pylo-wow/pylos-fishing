-- SkillCheck.lua: a page of the journal (Journal.lua) to plan with: what does the water of a zone ask for, what do I
-- wear and carry, and what is there that would be better? The zone is where you stand or one picked from a list with a
-- search box (check.place). Nothing here is used by a click: the cast key and the fish window do that.
local _, fm = ...
local L, LF = fm.L, fm.LF
local check = {}
fm.check = check

local SECRET_BAIT = 268880 -- "Secret" Bait: only listed when it is there
local PAD = 14
local PLACE_H = 34 -- the dropdown with the zone; under it the catch chance, what it is made of, a hint, the list
local PERCENT_W = 82 -- room of the big number
local CHIP_H, CHIP_GAP, SIGN_W = 18, 4, 13
local ROW_H, SCROLL_W = 18, 14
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

-- The skill the best pole (with the line, when there is one to put on) and the best gear would give, of all that is worn, in
-- the bags and in the bank
local function Reach()
    local data = fm.data
    local function Have(id) return fm.ItemCount(id) > 0 or fm.BankCount(id) > 0 end
    local _, rank = fm.skill.Total()
    local line = rank and rank >= data.LINE.skill and Have(data.LINE.id) and data.LINE.bonus or 0
    local best, gear = {}, 0
    local function Add(slot, total) best[slot] = math.max(best[slot] or 0, total) end
    for _, item in ipairs(fm.rod.FishingItems()) do
        if item.slot then Add(item.slot, item.total + (item.kind == "pole" and not item.line and line or 0))
        elseif item.worn then gear = gear + item.total end -- a ring or trinket
    end
    for _, entry in ipairs(data.FISHING_GEAR) do
        if Have(entry[1]) then Add(entry[3], entry[2] + (entry[3] == fm.MAIN_HAND and line or 0)) end
    end
    for slot, total in pairs(best) do
        if slot ~= fm.MAIN_HAND then gear = gear + total end
    end
    return best[fm.MAIN_HAND] or 0, gear
end

-- The list: { { name, reach = see Reach (pole and gear only), active = skill it gives now (nil: not known), items = { { id, bonus, state = "on" | "bag" | "bank" |
-- "missing", count = in the bags, bank = in the bank, auto = true for the one the cast key would take and those with the same bonus }, ... }, auto = the answer of check.Auto }, ... }, in a
-- group the strongest first. Missing gear only when it beats what is there; lures and food all
-- but the "Secret" Bait.
function check.Groups(place)
    local data, supply = fm.data, fm.supply
    local lureOn, foodOn = Active()
    local groups = {}
    local function Group(name, active, items, reach)
        for _, item in ipairs(items) do
            item.bank = fm.BankCount(item.id)
            if item.state == "missing" and item.bank > 0 then item.state = "bank" end
        end
        table.sort(items, function(a, b)
            if a.last ~= b.last then return b.last == true end
            if a.bonus ~= b.bonus then return a.bonus > b.bonus end
            return a.id < b.id
        end)
        groups[#groups + 1] = { name = name, active = active, items = items, reach = reach }
    end
    local poleReach, gearReach = Reach()

    local poles, gear, best, poleOn, gearOn = {}, {}, {}, 0, 0
    local held, anyLine
    local listed = {}
    for _, item in ipairs(fm.rod.FishingItems()) do
        if item.kind == "pole" or item.bonus > 0 then
            local into = item.kind == "pole" and poles or gear
            into[#into + 1] = { id = item.id, bonus = item.bonus, state = item.worn and "on" or "bag", count = item.worn and 0 or 1 }
            listed[item.id] = true
        end
        if item.slot then best[item.slot] = math.max(best[item.slot] or -1, item.bonus) end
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
    Group("Pole and line", poleOn + (lineOn and line.bonus or 0), poles, poleReach)
    Group("Gear", gearOn, gear, gearReach)

    -- lures and food: all there are. `auto`: what the cast key would take (check.Auto)
    local function Used(name, set, bonusOf, active, activeID, auto)
        local items = {}
        for id, value in pairs(set) do
            local bonus, count = bonusOf(value), fm.ItemCount(id)
            local on = active ~= nil and active > 0 and id == activeID
            if id ~= SECRET_BAIT or on or count > 0 or fm.BankCount(id) > 0 then
                items[#items + 1] = { id = id, bonus = bonus, count = count, state = on and "on" or count > 0 and "bag" or "missing",
                    auto = auto.id ~= nil and bonus == bonusOf(set[auto.id]) }
            end
        end
        Group(name, active, items)
        groups[#groups].auto = auto
    end
    local lure, food = check.Auto(place)
    Used("Lure", data.LURES, LureBonus, lureOn, supply.lureID, lure)
    Used("Food", data.FOODS, FoodBonus, foodOn, supply.foodID, food)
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

local parts = { rows = {}, fit = 0 } -- fit: the rows there is room for

local function Row(i)
    local row = CreateFrame("Button", nil, parts.list)
    row:SetHeight(ROW_H)
    row:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight", "ADD")
    row:SetScript("OnClick", function() -- only the heads take the mouse
        local folded = fm.db.checkFolded
        folded[row.group] = not folded[row.group] or nil
        check.Draw()
    end)
    row.fold = row:CreateTexture(nil, "ARTWORK")
    row.fold:SetSize(12, 12)
    row.fold:SetPoint("LEFT")
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    row:SetPoint("TOPRIGHT", -SCROLL_W, -(i - 1) * ROW_H)
    row.head = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.head:SetPoint("LEFT", 16, 0)
    row.rule = row:CreateTexture(nil, "BACKGROUND")
    row.rule:SetColorTexture(1, 0.82, 0, 0.25)
    row.rule:SetHeight(1)
    row.rule:SetPoint("BOTTOMLEFT", 0, 1)
    row.rule:SetPoint("BOTTOMRIGHT", 0, 1)
    row.mark = row:CreateTexture(nil, "BACKGROUND") -- the one the cast key would take
    row.mark:SetAllPoints()
    row.mark:SetColorTexture(1, 0.82, 0, 0.12)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_H - 3, ROW_H - 3)
    row.icon:SetPoint("LEFT", 4, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.bonus = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.bonus:SetPoint("RIGHT")
    row.bonus:SetWidth(34)
    row.bonus:SetJustifyH("RIGHT")
    row.state = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.state:SetPoint("RIGHT", -36, 0)
    row.state:SetJustifyH("RIGHT")
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", ROW_H + 6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    parts.rows[i] = row
    return row
end

local COLORS = { on = { 0.25, 1, 0.25 }, bag = { 1, 1, 1 }, bank = { 1, 1, 1 }, missing = { 0.55, 0.55, 0.55 } }

local function DrawRow(row, line)
    local item = line.id and line or nil
    row:EnableMouse(not item)
    row.fold:SetShown(not item)
    row.head:SetShown(not item)
    row.rule:SetShown(not item)
    row.mark:SetShown(item ~= nil and item.auto == true)
    row.icon:SetShown(item ~= nil)
    row.name:SetShown(item ~= nil)
    row.state:SetShown(item ~= nil)
    if not item then
        row.group = line.name
        row.fold:SetTexture(fm.db.checkFolded[line.name] and "Interface/Buttons/UI-PlusButton-Up" or "Interface/Buttons/UI-MinusButton-Up")
        local notes, auto = {}, line.auto or {}
        if auto.off then notes[1] = L("off") end
        if auto.none then notes[#notes + 1] = L(auto.none) end
        row.head:SetText(L(line.name) .. (#notes > 0 and "  " .. GREY .. L("Auto") .. ": " .. table.concat(notes, ", ") .. "|r" or ""))
        row.bonus:SetWidth(90)
        row.bonus:SetText((line.active and "+" .. line.active or "?") .. (line.reach and " (" .. line.reach .. ")" or ""))
        row.bonus:SetTextColor(1, 0.82, 0)
        return
    end
    local c = COLORS[item.state]
    row.icon:SetTexture(fm.ItemIcon(item.id) or "Interface/Icons/INV_Misc_QuestionMark")
    row.icon:SetDesaturated(item.state == "missing")
    row.icon:SetAlpha(item.state == "missing" and 0.6 or 1)
    row.name:SetText(fm.ItemName(item.id) or "...")
    row.name:SetPoint("RIGHT", row.state, "LEFT", -6, 0)
    local where = {} -- none of it: empty, the grey says it
    local function Add(what, count) where[#where + 1] = L(what) .. (count > 1 and " x" .. count or "") end
    if item.state == "on" then Add("in use", 1) end
    if item.count > 0 or item.state == "bag" then Add("bags", item.count) end
    if item.bank > 0 then Add("bank", item.bank) end
    local text = table.concat(where, ", ")
    row.state:SetText(text)
    row.bonus:SetWidth(34)
    row.bonus:SetText("+" .. item.bonus)
    for _, part in ipairs({ row.name, row.state, row.bonus }) do part:SetTextColor(c[1], c[2], c[3]) end
end

local function DrawRows()
    local lines = parts.lines
    parts.scroll.Fit(#lines, parts.fit)
    for i = 1, math.max(parts.fit, #parts.rows) do
        local line = i <= parts.fit and lines[i + parts.scroll.offset] or nil
        local row = parts.rows[i] or Row(i)
        if line then DrawRow(row, line) end
        row:SetShown(line ~= nil)
    end
    -- "Auto" once for marked rows that follow each other, in the middle of their height, left of the longest text
    local used, i = 0, 1
    while i <= parts.fit do
        local first, wide = i, 0
        while i <= parts.fit and (lines[i + parts.scroll.offset] or {}).auto == true do
            wide = math.max(wide, parts.rows[i].state:GetStringWidth())
            i = i + 1
        end
        if i > first then
            used = used + 1
            local tag = parts.tags[used] or parts.over:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            parts.tags[used] = tag
            tag:SetText(L("Auto"))
            local right = -36 - wide - (wide > 0 and 8 or 0)
            tag:ClearAllPoints()
            tag:SetPoint("RIGHT", parts.over, "TOPRIGHT", right - SCROLL_W, -(first + i - 2) * ROW_H / 2)
            for k = first, i - 1 do parts.rows[k].name:SetPoint("RIGHT", right - tag:GetStringWidth() - 6, 0) end
            tag:Show()
        else
            i = i + 1
        end
    end
    for k = used + 1, #parts.tags do parts.tags[k]:Hide() end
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
        return fs
    end
    parts.percent = Text("GameFontNormalHuge4")
    parts.percent:SetPoint("TOPLEFT", PAD, -PLACE_H)
    parts.text, parts.hint = Text("GameFontHighlight"), Text("GameFontHighlight")
    parts.chips = {}
    parts.list = CreateFrame("Frame", nil, content)
    parts.over = CreateFrame("Frame", nil, parts.list) -- the "Auto" of the rows, above them
    parts.over:SetAllPoints()
    parts.over:SetFrameLevel(parts.list:GetFrameLevel() + 5)
    parts.tags = {}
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
    parts.lines = {}
    for _, group in ipairs(learned and check.Groups(check.place) or {}) do
        parts.lines[#parts.lines + 1] = group
        for _, item in ipairs(fm.db.checkFolded[group.name] and {} or group.items) do parts.lines[#parts.lines + 1] = item end
    end
    parts.fit = math.max(1, math.floor((content:GetHeight() - y) / ROW_H))
    parts.list:ClearAllPoints()
    parts.list:SetPoint("TOPLEFT", PAD, -y)
    parts.list:SetPoint("TOPRIGHT", -PAD, -y)
    parts.list:SetHeight(parts.fit * ROW_H)
    DrawRows()
end
