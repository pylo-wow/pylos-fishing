-- SkillCheck.lua: a page of the journal (Journal.lua) to plan with: what does the water of a zone ask for, what do I
-- wear and carry, and what is there that would be better? The zone is where you stand or one picked from a list with a
-- search box (check.place). Nothing here is used by a click: the cast key and the fish window do that.
local _, fm = ...
local L, LF = fm.L, fm.LF
local check = {}
fm.check = check

local SECRET_BAIT = 268880 -- "Secret" Bait: only listed when it is there
local PAD = 14
local PLACE_H = 34 -- the dropdown with the zone; under it the three numbers, the bar, the verdict, the list
local NUMBER_H, BAR_H = 18, 10
local STROKE_W = 3
local ROW_H, SCROLL_W = 18, 14
local GREEN, ORANGE, GREY, BLUE = "|cff40ff40", "|cffff9933", "|cff999999", "|cffa6d1ff"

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

-- the strongest thing of a bag table that can be used now
local function Best(set, bonusOf, usable)
    local best = 0
    for id, value in pairs(set) do
        if bonusOf(value) > best and usable(id) then best = bonusOf(value) end
    end
    return best
end

-- the skill with the best of everything carried, `bank`: and of what is in the bank
local function Reach(now, rank, bank)
    local data, supply = fm.data, fm.supply
    local lureOn, foodOn = Active()
    local function Has(id) return fm.ItemCount(id) > 0 or bank and fm.BankCount(id) > 0 end
    local more = {}
    for _, entry in ipairs(data.FISHING_GEAR) do
        if Has(entry[1]) then more[#more + 1] = { slot = entry[3], total = entry[2] } end
    end
    local gain, pole = fm.rod.Plan(more)
    local value = now + gain + math.max(0, Best(data.FOODS, FoodBonus, function(id) return Has(id) and supply.UsableFood(id, bank) end) - foodOn)
    if pole then -- line and lure go on a pole
        if not pole.line and rank >= data.LINE.skill and Has(data.LINE.id) then value = value + data.LINE.bonus end
        if lureOn then value = value + math.max(0, Best(data.LURES, LureBonus, function(id) return Has(id) and supply.UsableLure(id, bank) end) - lureOn) end
    end
    return value
end

-- The numbers: { state, now, bags = with the best of everything carried, all = with that of the bank too, base, need, loss = percent of the fish that get away
-- even then }. `place`: { map, sub } of a chosen zone, nil = where you stand.
--   "unlearned", "unknown" (no numbers for this water), "free" (enough without lure and food), "held" (enough while they
--   last), "bags" (enough with what is carried), "bank" (only with the bank), "short"
function check.Look(place)
    local now, rank = fm.skill.Total()
    if not now then return { state = "unlearned" } end
    local lureOn, foodOn = Active()
    local bags, all = Reach(now, rank, false), Reach(now, rank, true)
    local base, need
    if place then base, need = fm.skill.NeedsOf(place.map, place.sub)
    else base, need = fm.skill.ZoneNeeds((fm.Whereabouts())) end
    local info = { now = now, bags = bags, all = all, base = base, need = need }
    if not base then info.state = "unknown"
    elseif now >= need then info.state = lureOn and now - lureOn - foodOn >= need and "free" or "held"
    elseif bags >= need then info.state = "bags"
    elseif all >= need then info.state = "bank"
    else
        info.state = "short"
        info.loss = math.min(100, 95 - (all - base)) -- 5 % are caught at the base, 1 % more per point
    end
    return info
end

function check.Words(info)
    local s = info.state
    if s == "unlearned" then return GREY .. L("You have not learned Fishing") .. "|r" end
    if s == "unknown" then return GREY .. L("Nobody has measured yet what this water asks for.") .. "|r" end
    if s == "free" then return GREEN .. L("Nothing gets away, even without lure and food.") .. "|r" end
    if s == "held" then return GREEN .. L("Nothing gets away as long as lure and food last.") .. "|r" end
    if s == "bags" then return BLUE .. L("Enough with the best from your bags.") .. "|r" end
    if s == "bank" then return BLUE .. L("Enough with the best of your items, but part of it is in the bank.") .. "|r" end
    return ORANGE .. LF("Even with the best of your items %d are missing: about %d%% of the fish get away.", info.need - info.all, info.loss) .. "|r"
end

-- What the cast key would take there, for lure and food { id = item id, off = true when the option is off (it says what the
-- key would take if it were on), none = why it takes none }. The lure is chosen with the gear from the bags on, as the key
-- puts that on first.
function check.Auto(place)
    local db, supply = fm.db, fm.supply
    local gain, pole = fm.rod.Plan()
    if db.autoGear == false then gain = 0 end
    local lure = { off = db.keyPrepares == false or db.autoLure == false }
    if supply.SkipLure(place, gain) then lure.none = "none needed here"
    else lure.id = pole and supply.Lure(false, place, gain) or nil end
    local food = { off = db.keyPrepares == false or db.autoFood == false, id = supply.Food() }
    for _, auto in ipairs({ lure, food }) do
        if not auto.id then auto.none = auto.none or "nothing usable in the bags" end
    end
    return lure, food
end

-- The list: { { name, active = skill it gives now (nil: not known), items = { { id, bonus, state = "on" | "bag" | "bank" |
-- "missing", count = in the bags, bank = in the bank, auto = true for the one the cast key would take }, ... }, auto = the answer of check.Auto }, ... }, in a
-- group the strongest first. Missing gear only when it beats what is there; lures and food all
-- but the "Secret" Bait.
function check.Groups(place)
    local data, supply = fm.data, fm.supply
    local lureOn, foodOn = Active()
    local groups = {}
    local function Group(name, active, items)
        for _, item in ipairs(items) do
            item.bank = fm.BankCount(item.id)
            if item.state == "missing" and item.bank > 0 then item.state = "bank" end
        end
        table.sort(items, function(a, b)
            if a.last ~= b.last then return b.last == true end
            if a.bonus ~= b.bonus then return a.bonus > b.bonus end
            return a.id < b.id
        end)
        groups[#groups + 1] = { name = name, active = active, items = items }
    end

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
    Group("Pole and line", poleOn + (lineOn and line.bonus or 0), poles)
    Group("Gear", gearOn, gear)

    -- lures and food: all there are. `auto`: what the cast key would take (check.Auto)
    local function Used(name, set, bonusOf, active, activeID, auto)
        local items = {}
        for id, value in pairs(set) do
            local bonus, count = bonusOf(value), fm.ItemCount(id)
            local on = active ~= nil and active > 0 and id == activeID
            if id ~= SECRET_BAIT or on or count > 0 or fm.BankCount(id) > 0 then
                items[#items + 1] = { id = id, bonus = bonus, count = count, state = on and "on" or count > 0 and "bag" or "missing",
                    auto = id == auto.id }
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
    local row = CreateFrame("Frame", nil, parts.list)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    row:SetPoint("TOPRIGHT", -SCROLL_W, -(i - 1) * ROW_H)
    row.head = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.head:SetPoint("LEFT")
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
    row.name:SetPoint("RIGHT", row.state, "LEFT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    parts.rows[i] = row
    return row
end

local COLORS = { on = { 0.25, 1, 0.25 }, bag = { 1, 1, 1 }, bank = { 1, 1, 1 }, missing = { 0.55, 0.55, 0.55 } }

local function DrawRow(row, line)
    local item = line.id and line or nil
    row.head:SetShown(not item)
    row.rule:SetShown(not item)
    row.mark:SetShown(item ~= nil and item.auto == true)
    row.icon:SetShown(item ~= nil)
    row.name:SetShown(item ~= nil)
    row.state:SetShown(item ~= nil)
    if not item then
        local notes, auto = {}, line.auto or {}
        if auto.off then notes[1] = L("off") end
        if auto.none then notes[#notes + 1] = L(auto.none) end
        row.head:SetText(L(line.name) .. (#notes > 0 and "  " .. GREY .. L("Auto") .. ": " .. table.concat(notes, ", ") .. "|r" or ""))
        row.bonus:SetText(line.active and "+" .. line.active or "?")
        row.bonus:SetTextColor(1, 0.82, 0)
        return
    end
    local c = COLORS[item.state]
    row.icon:SetTexture(fm.ItemIcon(item.id) or "Interface/Icons/INV_Misc_QuestionMark")
    row.icon:SetDesaturated(item.state == "missing")
    row.icon:SetAlpha(item.state == "missing" and 0.6 or 1)
    row.name:SetText(fm.ItemName(item.id) or "...")
    local where = {} -- none of it: empty, the grey says it
    local function Add(what, count) where[#where + 1] = L(what) .. (count > 1 and " x" .. count or "") end
    if item.state == "on" then Add("in use", 1) end
    if item.count > 0 or item.state == "bag" then Add("bags", item.count) end
    if item.bank > 0 then Add("bank", item.bank) end
    local text = table.concat(where, ", ")
    if item.auto then text = "|cffffd100" .. L("Auto") .. "|r  " .. text end
    row.state:SetText(text)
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
end

-- builds the page into `content`, a frame of the journal
function check.Build(content)
    parts.content = content
    field = CreateFrame("DropdownButton", nil, content, "WowStyle1DropdownTemplate") -- the game's look with a list of our own
    field:SetPoint("TOPLEFT", PAD, -2)
    field:SetPoint("TOPRIGHT", -PAD, -2)
    field.SetMenuOpen = ToggleList -- what a click on it calls; the game's menu has no search box
    local function Number(point, x)
        local fs = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint(point, x, -PLACE_H)
        return fs
    end
    parts.now, parts.all, parts.need = Number("TOPLEFT", PAD), Number("TOP", 0), Number("TOPRIGHT", -PAD)
    -- the bar: from 0 to what the water asks for; filled up to the skill now, in blue what the items would add, a stroke at the
    -- end of both (white and blue, as the numbers)
    local bar = CreateFrame("Frame", nil, content)
    bar:SetHeight(BAR_H)
    bar:SetPoint("TOPLEFT", PAD, -(PLACE_H + NUMBER_H))
    bar:SetPoint("TOPRIGHT", -PAD, -(PLACE_H + NUMBER_H))
    local edge = bar:CreateTexture(nil, "BACKGROUND", nil, -2)
    edge:SetPoint("TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", 1, -1)
    edge:SetColorTexture(0.40, 0.38, 0.34, 1)
    local back = bar:CreateTexture(nil, "BACKGROUND", nil, -1)
    back:SetAllPoints()
    back:SetColorTexture(0.08, 0.08, 0.08, 1)
    bar.more = bar:CreateTexture(nil, "ARTWORK", nil, 1)
    bar.more:SetColorTexture(0.30, 0.50, 0.75, 1)
    bar.have = bar:CreateTexture(nil, "ARTWORK", nil, 2)
    for _, part in ipairs({ bar.more, bar.have }) do
        part:SetPoint("TOPLEFT")
        part:SetPoint("BOTTOMLEFT")
    end
    local function Stroke(sub, r, g, b)
        local t = bar:CreateTexture(nil, "OVERLAY", nil, sub)
        t:SetColorTexture(r, g, b, 1)
        t:SetSize(STROKE_W, BAR_H + 6)
        return t
    end
    bar.nowStroke, bar.allStroke = Stroke(2, 1, 1, 1), Stroke(1, 0.65, 0.82, 1)
    parts.bar = bar
    parts.text = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    parts.text:SetJustifyH("LEFT")
    parts.text:SetWordWrap(true)
    parts.list = CreateFrame("Frame", nil, content)
    parts.scroll = Scroller(parts.list, DrawRows)
    parts.scroll.bar:SetPoint("TOPRIGHT")
    parts.scroll.bar:SetPoint("BOTTOMRIGHT")
end

-- fills the page; the list takes the height the rest leaves
function check.Draw()
    local content = parts.content
    field:OverrideText(PlaceName())
    local info = check.Look(check.place)
    local learned, known = info.now ~= nil, info.need ~= nil
    parts.now:SetText(learned and GREY .. L("Now") .. "|r " .. info.now or "")
    parts.all:SetText(learned and GREY .. L("With all your items") .. "|r " .. BLUE .. info.all .. "|r" or "")
    parts.need:SetText(known and GREY .. L("Needed") .. "|r " .. info.need or "")
    parts.bar:SetShown(known)
    local y = PLACE_H + (learned and NUMBER_H or 0)
    if known then
        local width = content:GetWidth()
        width = (type(width) == "number" and width > 0 and width or 300) - 2 * PAD
        local function Part(value) return math.max(1, width * math.min(1, math.max(0, value) / info.need)) end
        parts.bar.have:SetWidth(Part(info.now))
        parts.bar.more:SetWidth(Part(info.all))
        -- over the end: at the end; where both would lie on each other they stand side by side
        local allAt = math.min(width - STROKE_W, math.max(0, Part(info.all) - STROKE_W / 2))
        local nowAt = math.min(math.max(0, Part(info.now) - STROKE_W / 2), allAt - (info.all > info.now and STROKE_W + 1 or 0))
        parts.bar.nowStroke:SetPoint("LEFT", math.max(0, nowAt), 0)
        parts.bar.allStroke:SetPoint("LEFT", allAt, 0)
        parts.bar.allStroke:SetShown(info.all > info.now)
        local enough = info.now >= info.need
        parts.bar.have:SetColorTexture(enough and 0.20 or 0.80, enough and 0.60 or 0.60, enough and 0.20 or 0.15, 1)
        y = y + BAR_H + 7
    end
    parts.text:ClearAllPoints()
    parts.text:SetPoint("TOPLEFT", PAD, -y)
    parts.text:SetPoint("TOPRIGHT", -PAD, -y)
    parts.text:SetText(check.Words(info))
    y = y + parts.text:GetStringHeight() + 6
    parts.lines = {}
    for _, group in ipairs(learned and check.Groups(check.place) or {}) do
        parts.lines[#parts.lines + 1] = group
        for _, item in ipairs(group.items) do parts.lines[#parts.lines + 1] = item end
    end
    parts.fit = math.max(1, math.floor((content:GetHeight() - y) / ROW_H))
    parts.list:ClearAllPoints()
    parts.list:SetPoint("TOPLEFT", PAD, -y)
    parts.list:SetPoint("TOPRIGHT", -PAD, -y)
    parts.list:SetHeight(parts.fit * ROW_H)
    DrawRows()
end
