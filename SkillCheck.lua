-- SkillCheck.lua: a page of the journal (Journal.lua) to plan with: what does the water of a zone ask for, what do I
-- wear and carry, and what is there that would be better? The zone is where you stand or one picked from a list with a
-- search box (check.place). Nothing here is used by a click: the cast key and the fish window do that.
local _, fm = ...
local L, LF = fm.L, fm.LF
local check = {}
fm.check = check

local SECRET_BAIT = 268880 -- "Secret" Bait: only listed when it is there
local PAD = 10
local HEAD_X, HEAD_Y = 30, 40 -- the catch chance and its texts: under the dropdown with the zone, as far in as the tabs
local PERCENT_W = 88 -- room of the big number
local ROW_H, SCROLL_W = 20, 14
local GREEN, ORANGE, GREY, GOLD = "|cff40ff40", "|cffff9933", "|cff999999", "|cffffd100"

local function FoodBonus(value) return value[1] end
local function LureBonus(value) return value end

-- The plan there as if no lure and no meal were on, also while those options are off. from, none: see supply.Plan.
local function PlanWith(place, gain, pole, from, none)
    return fm.supply.Plan({ place = place, fresh = true, extra = gain, all = true, noPole = not pole, from = from, none = none })
end

local function InBank(id) return fm.ItemCount(id) > 0 and 0 or fm.BankCount(id) > 0 and 1 or nil end
local BUY = 3 -- more trouble than two things from the bank; to go without weighs the same there, so the weakest pair wins over one strong item
local function InShop(id) return InBank(id) or id ~= SECRET_BAIT and not fm.data.FREE[id] and BUY or nil end

-- What to get when the bags are not enough: { bank = { ids to get there }, lure, food = bonus of the one to buy }, or { line = true }
-- (the line from the bags is enough), or {} (nothing to get that helps enough). Not enough for 100 %: also bonus = lure and food together.
-- check.Look adds: percent = the chance with that, level = skill points still to gain for 100 %, when your character level allows that
-- many; without anything to get also cap = the next rank has to be learned for them, hard = most fish get away until then.
-- `best`: the piece planned for each slot, `gain`: see rod.Plan.
local function Way(place, best, gain, rank)
    local data, pole = fm.data, best[fm.MAIN_HAND]
    local line = pole and rank >= data.LINE.skill and data.LINE.bonus or 0
    if line > 0 and not pole.line and fm.ItemCount(data.LINE.id) > 0 and PlanWith(place, gain + line, pole).enough then return { line = true } end
    local function Found(plan, piece)
        local way = { bank = { piece } }
        for key, id in pairs({ lure = plan.newLure, food = plan.newFood }) do
            if fm.ItemCount(id) > 0 then -- it is there
            elseif fm.BankCount(id) > 0 then way.bank[#way.bank + 1] = id
            else way[key] = plan[key .. "Bonus"] end
        end
        table.sort(way.bank)
        return way
    end
    local plan = PlanWith(place, gain, pole, InBank)
    if plan.enough then return Found(plan) end
    -- one piece of gear from the bank, the smallest that is enough
    local piece, least
    local function Try(id, more)
        if more > 0 and fm.rod.Usable(id) and (not least or more < least) and fm.BankCount(id) > 0 then
            local with = PlanWith(place, gain + more, pole, InBank)
            if with.enough then piece, least, plan = id, more, with end
        end
    end
    for _, entry in ipairs(data.FISHING_GEAR) do
        local slot = entry[3]
        Try(entry[1], entry[2] - (best[slot] and best[slot].total or 0))
    end
    if pole and not pole.line and line > 0 then Try(data.LINE.id, line) end
    if piece then return Found(plan, piece) end
    plan = PlanWith(place, gain, pole, InShop, BUY)
    local way = Found(plan)
    if not plan.enough then way.bonus = plan.lureBonus + plan.foodBonus end
    return way
end

-- The most skill lure, food and gear could add to your best from the bags: the best pieces and the line you own, bank included, and the
-- strongest lure and meal you can use, wherever they come from.
local function Most(best, rank)
    local data, pole, more, gain = fm.data, best[fm.MAIN_HAND], {}, 0
    for _, entry in ipairs(data.FISHING_GEAR) do
        local id, slot = entry[1], entry[3]
        if fm.BankCount(id) > 0 and fm.rod.Usable(id) then more[slot] = math.max(more[slot] or 0, entry[2] - (best[slot] and best[slot].total or 0)) end
    end
    for _, bonus in pairs(more) do gain = gain + bonus end
    local line = data.LINE
    if not pole.line and rank >= line.skill and fm.ItemCount(line.id) + fm.BankCount(line.id) > 0 then gain = gain + line.bonus end
    local plan = PlanWith(nil, -1000, pole, InShop) -- so far from enough that it takes the strongest
    return gain + plan.lureBonus + plan.foodBonus
end

-- Fishing there with the best gear, lure and food from the bags (check.Auto). What is on right now does not count: this is
-- to plan with. { state, skill = rank + gear + lure + food, need, percent = of the fish hooked that are caught, poleID, lureID, foodID,
-- way = see Way, top = the skill with the most you could have (see Most; "part" with a pole only) }. `place`: { map, sub } of a chosen zone, nil = where you stand:
--   "unlearned", "unknown" (no numbers for this water), "plain" (enough without lure and food), "full" (enough with them),
--   "part" (some get away)
function check.Look(place)
    local now, rank, maxRank = fm.skill.Total()
    if not now then return { state = "unlearned" } end
    local lureIn, foodIn = fm.supply.Working()
    local best = {}
    for _, item in ipairs(fm.rod.FishingItems()) do
        local slot = item.slot
        if slot and (not best[slot] or item.total > best[slot].total) then best[slot] = item end
    end
    local gain = fm.rod.Plan()
    local gear = now - rank - lureIn - foodIn + gain
    local autoLure, autoFood = check.Auto(place)
    local lure, food = autoLure.bonus, autoFood.bonus
    local base, need
    if place then base, need = fm.skill.NeedsOf(place.map, place.sub)
    else base, need = fm.skill.ZoneNeeds((fm.Whereabouts())) end
    local pole = best[fm.MAIN_HAND]
    local info = { rank = rank, gear = gear, lure = lure, food = food, skill = rank + gear + lure + food, need = need, maxRank = maxRank, poleID = pole and pole.id,
        lureID = autoLure.id, foodID = autoFood.id }
    if not base then info.state = "unknown" return info end
    info.percent = fm.skill.Percent(need, info.skill)
    if rank + gear >= need then info.state = "plain"
    elseif info.skill >= need then info.state = "full"
    else
        info.state = "part"
        if pole then
            local way, points = Way(place, best, gain, rank), need - info.skill
            if way.bonus then
                way.percent = fm.skill.Percent(need, rank + gear + way.bonus)
                if way.percent < 50 or way.percent <= info.percent then way = {} -- most fish would still get away, or it is in the bags
                else points = need - rank - gear - way.bonus end
            end
            if rank + points <= fm.skill.Reach(maxRank) then way.level = points end
            way.cap, way.hard = rank == maxRank, info.percent < 50
            info.way, info.top = way, rank + gear + Most(best, rank)
        end
    end
    return info
end

-- The one thing to do next, and which list of the page helps (nil: none). The zone block says the same (Zone.lua).
function check.Hint(info)
    local s, lure, food, way = info.state, info.lure, info.food, info.way
    if s == "unlearned" then return L("A fishing trainer teaches you.") end
    if not info.poleID then
        for _, entry in ipairs(fm.data.FISHING_GEAR) do
            if entry[3] == fm.MAIN_HAND and fm.BankCount(entry[1]) > 0 and fm.rod.Usable(entry[1]) then return L("Get your fishing pole from the bank.") end
        end
    end
    if not info.poleID then return L("You need a fishing pole first."), L("See Gear below.") end
    if s == "unknown" then return L("No data for this water.") end
    if s == "plain" then
        return L(fm.supply.Luremaster() and "No lure and no food needed here. Use the weakest lure anyway for Luremaster."
            or "Your skill is enough. Save your lures and food.")
    end
    if s == "full" then
        if food == 0 then return LF("You need a lure (+%d) here, no food.", lure) end
        if lure == 0 then return LF("You need food (+%d) here, no lure.", food) end
        return LF("You need a lure (+%d) and food (+%d) here.", lure, food)
    end
    if way.line then return L("Put the fishing line on your pole for 100%.") end
    if not way.bank then -- nothing to buy: skill
        if way.level then
            return (way.cap and fm.skill.NextRank(info.rank, info.maxRank) or L(way.hard and "Level in an easier zone first." or "Just keep fishing."))
                .. " " .. LF("With %d more points nothing gets away.", way.level)
        end
        if way.cap and info.rank < 300 then return fm.skill.NextRank(info.rank, info.maxRank) end
        local reach = fm.skill.Reach(info.maxRank)
        if reach < 300 then return LF("Too hard for now. Above fishing skill %d you need character level %d.", reach, fm.data.NEXT_RANK[reach].level) end
        if info.rank < 300 then return L("Too hard for now. Raise your fishing skill first.") end
        return L("Lure and food are not enough. You need better gear."), L("See Gear below.")
    end
    -- buying comes before levelling, the bank before both
    local percent, names, text, see = way.percent or 100, {}, nil, nil
    for i, id in ipairs(way.bank) do names[i] = fm.ItemName(id) or "?" end
    names = table.concat(names, " + ")
    if way.lure and way.food then text, see = LF("Buy a lure (+%d) and food (+%d) for %d%%.", way.lure, way.food, percent), L("See the lists below.")
    elseif way.lure then
        text, see = names ~= "" and LF("Get %s from the bank and buy a lure (+%d) for %d%%.", names, way.lure, percent) or LF("Buy a lure (+%d) for %d%%.", way.lure, percent), L("See Lure below.")
    elseif way.food then
        text, see = names ~= "" and LF("Get %s from the bank and buy food (+%d) for %d%%.", names, way.food, percent) or LF("Buy food (+%d) for %d%%.", way.food, percent), L("See Food below.")
    else text = LF("Get %s from the bank for %d%%.", names, percent) end
    if percent < 100 then
        if way.level then text = text .. " " .. LF("With %d more points nothing gets away.", way.level)
        elseif info.rank == 300 then text = text .. " " .. L("For 100% you need better gear.") end
    elseif way.level and see then
        text = text .. " " .. LF(way.hard and "Or gain %d more skill points in an easier zone." or "Or gain %d more skill points.", way.level)
    end
    return text, see
end

-- the texts: the big number, what it means, and the hint under it
function check.Words(info)
    local s, hint, see = info.state, check.Hint(info)
    hint = hint .. (see and " " .. see or "")
    local next = info.maxRank and fm.skill.NextRank(info.rank, info.maxRank) -- the zone block has a row for it
    if next and not hint:find(next, 1, true) then hint = hint .. " " .. next end
    hint = GOLD .. hint .. "|r"
    if s == "unlearned" then return "", GREY .. L("You have not learned Fishing") .. ".|r", hint end
    if s == "unknown" then
        return GREY .. "?|r", GREY .. LF("Skill %d", info.skill) .. "|r", hint
    end
    local color = info.percent == 100 and GREEN or info.percent >= 50 and GOLD or ORANGE
    local text = s ~= "part" and "No fish gets away." or info.percent > 0 and "of the fish on the hook are yours." or "Every fish gets away here."
    local skill = s == "plain" and info.rank + info.gear or info.skill
    return color .. info.percent .. "%|r", L(text) .. "\n" .. GREY .. (skill > info.rank
        and LF("Skill %d + %d = %d, needed %d", info.rank, skill - info.rank, skill, info.need) or LF("Skill %d, needed %d", skill, info.need)) .. "|r", hint
end

-- The plan there (supply.Plan), for lure and food { id = item id, bonus, off = true when the option is off (it says what the
-- key would take if it were on), none = why it takes none }, with the gear from the bags on, as the key puts that on first.
function check.Auto(place)
    local db = fm.db
    local gain, pole = fm.rod.Plan()
    local plan = PlanWith(place, gain, pole)
    return { id = plan.lure, bonus = plan.lureBonus, none = plan.noLure, off = db.autoSupplies == false },
        { id = plan.food, bonus = plan.foodBonus, none = plan.noFood, off = db.autoSupplies == false }
end

-- The list: { { name, reach = what the sum at the top counts of it,
-- items = { { id, bonus, state = "on" | "bag" | "bank" | "missing", count = in the bags, bank = in
-- the bank, cost = of a minute, unknown = 1 without a price, auto = true for the one of the plan and those with the same bonus }, ... }, auto = the answer of
-- check.Auto (lure and food only) }, ... }, in a group the strongest first. Missing gear only when it beats what is there;
-- lures and food all but the "Secret" Bait.
function check.Groups(place)
    local data, supply = fm.data, fm.supply
    local groups = {}
    local function Group(name, items, reach)
        for _, item in ipairs(items) do
            item.bank = fm.BankCount(item.id)
            if item.state == "missing" and item.bank > 0 then item.state = "bank" end
        end
        table.sort(items, function(a, b)
            if a.order ~= b.order then return a.order < b.order end
            if a.bonus ~= b.bonus then return a.bonus > b.bonus end
            return supply.Rank(a.id) < supply.Rank(b.id)
        end)
        groups[#groups + 1] = { name = name, items = items, reach = reach }
    end

    -- pole, line and gear in one group, in this order
    local POLE, LINE, GEAR = 1, 2, 3
    local gear, best = {}, {}
    local held, anyLine
    local listed, tops, loose = {}, {}, 0 -- tops: the best piece for each slot, as rod.Plan takes them
    for _, item in ipairs(fm.rod.FishingItems()) do
        if item.kind == "pole" or item.bonus > 0 then
            gear[#gear + 1] = { order = item.kind == "pole" and POLE or GEAR, id = item.id, bonus = item.bonus, state = item.worn and "on" or "bag", count = item.worn and 0 or 1 }
            listed[item.id] = true
        end
        if item.slot then
            best[item.slot] = math.max(best[item.slot] or -1, item.bonus)
            if not tops[item.slot] or item.total > tops[item.slot].total then tops[item.slot] = item end
        elseif item.worn then loose = loose + item.bonus end -- a ring or trinket
        if item.worn and item.kind == "pole" then held = item end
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
            gear[#gear + 1] = { order = slot == fm.MAIN_HAND and POLE or GEAR, id = id, bonus = bonus, state = count > 0 and "bag" or "missing", count = count }
        end
    end
    local line, lineOn = data.LINE, held and held.line
    local lines = fm.ItemCount(line.id)
    gear[#gear + 1] = { order = LINE, id = line.id, bonus = line.bonus, count = lines, -- it stays on the pole once it is put on
        state = lineOn and "on" or (anyLine or lines > 0) and "bag" or "missing" }
    local worth = loose
    for slot = 1, 18 do
        local item = tops[slot]
        if item then worth = worth + item.total end
    end
    Group("Gear", gear, worth)

    -- lures and food: all there are. `auto`: what the cast key would take (check.Auto)
    local function Used(name, set, bonusOf, auto, reach)
        local items = {}
        for id, value in pairs(set) do
            local bonus, count = bonusOf(value), fm.ItemCount(id)
            if id ~= SECRET_BAIT or count > 0 or fm.BankCount(id) > 0 then
                local cost, unknown = supply.PerMinute(id)
                items[#items + 1] = { order = 1, cost = cost, unknown = unknown, id = id, bonus = bonus, count = count, state = count > 0 and "bag" or "missing",
                    auto = bonus == auto.bonus }
            end
        end
        Group(name, items, reach)
        groups[#groups].auto = auto
    end
    local lure, food = check.Auto(place)
    local info = check.Look(place)
    Used("Lure", data.LURES, LureBonus, lure, info.lure)
    Used("Food", data.FOODS, FoodBonus, food, info.food)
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
            for area in pairs(fm.data.SUBZONE_BASE[map] or {}) do
                local sub = C_Map.GetAreaInfo(area)
                if sub then Add(map, info.name .. ": " .. sub, sub) end
            end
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

local parts = { rows = {}, tabs = {}, fit = 0 } -- fit: the rows there is room for

-- the game's font a point bigger
local function Bigger(fs)
    local file, size, flags = fs:GetFont()
    if file then fs:SetFont(file, size + 1, flags) end
end

local COLORS = { on = { 0.25, 1, 0.25 }, bag = { 1, 1, 1 }, bank = { 1, 1, 1 }, missing = { 0.6, 0.6, 0.6 } }
-- Under the texts a tab for each group (db.checkSlot is the open one), and joined to it a framed panel with its list.
local TAB_H, TAB_X, TAB_GAP = 28, 20, 2 -- above the panel; TAB_X: beside the ornaments in the corners of the frame
local TAB_SCALE = 1.25 -- the art of the game is low for this window
local JOIN = 5 -- from the edge of the frame's art to its line, where the tabs end
local MORE_X, MORE_Y = 3.5, 7 -- the frame reaches this much further right and down: as near to the metal of the window as on the left
local PANEL_X, PANEL_Y = 12, 10 -- from the frame of the panel to the list
local ITEM_H, ICON = 30, 22 -- a row of the list
local BONUS_W = 37 -- room of the bonus at the left
local ICON_X = BONUS_W + 10
local COLUMNS, COLUMN_GAP, PRICE_GAP = { "price", "bank", "bags" }, 10, 20 -- right of the name, from the right; as wide as their texts
local TABS = { Gear = true, Lure = true, Food = true }

local function OpenTab() return TABS[fm.db.checkSlot] and fm.db.checkSlot or "Lure" end

local function Solid(frame, layer, sub, r, g, b, a)
    local t = frame:CreateTexture(nil, layer, nil, sub)
    t:SetColorTexture(r, g, b, a or 1)
    return t
end

local function Atlas(frame, name, layer, sub)
    local t = frame:CreateTexture(nil, layer, nil, sub)
    t:SetAtlas(name)
    return t
end

local function SetIcon(icon, id, grey)
    icon:SetTexture(fm.ItemIcon(id) or "Interface/Icons/INV_Misc_QuestionMark")
    icon:SetDesaturated(grey)
    icon:SetAlpha(grey and 0.6 or 1)
end

local function Worth(group) return "|cffffffff+" .. group.reach .. "|r" end -- what a group gives

local function Tab(i)
    local tab = CreateFrame("Button", nil, parts.panel, "PanelTopTabButtonTemplate") -- its own text stays empty: it colors and moves it
    tab.text = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tab.text:SetWordWrap(false)
    tab:SetScale(TAB_SCALE)
    tab:SetScript("OnClick", function()
        fm.db.checkSlot, parts.scroll.offset = tab.group, 0
        check.Draw()
    end)
    parts.tabs[i] = tab
    return tab
end

local function DrawTabs(groups, width)
    local w = (width - 2 * TAB_X - (#groups - 1) * TAB_GAP) / math.max(1, #groups) / TAB_SCALE
    parts.panel.minTabWidth, parts.panel.maxTabWidth = w, w -- the template sizes the tab by these on each show
    for i, group in ipairs(groups) do
        local tab, open = parts.tabs[i] or Tab(i), group.name == OpenTab()
        tab.group, tab.open = group.name, open
        tab:SetWidth(w)
        tab:SetPoint("BOTTOMLEFT", parts.panel, "TOPLEFT", TAB_X / TAB_SCALE + (i - 1) * (w + TAB_GAP / TAB_SCALE), -JOIN / TAB_SCALE)
        tab:SetFrameLevel(parts.border:GetFrameLevel() + (open and 1 or -1)) -- the open one covers the line of the frame
        if open then PanelTemplates_SelectTab(tab) else PanelTemplates_DeselectTab(tab) end
        tab.text:SetPoint("CENTER", 0, open and -3 or -5) -- the middle of what is seen of the art
        if open then tab.text:SetTextColor(1, 1, 1) else tab.text:SetTextColor(1, 0.82, 0) end
        tab.text:SetText(L(group.name) .. " " .. Worth(group))
    end
end

local function RowText(frame)
    local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetWordWrap(false)
    Bigger(fs)
    return fs
end

local function Row(i)
    local row = CreateFrame("Frame", nil, parts.list)
    row:SetHeight(ITEM_H)
    row.mark = Atlas(parts.list, "Options_List_Active", "BACKGROUND", 0) -- the strength the plan asks for; of the list, so it lies under all rows it spans
    row.mark:SetPoint("TOPLEFT", row, 0, -1)
    row.head = Atlas(row, "common-button-list-collapseExpand", "BACKGROUND", 0) -- the bar of the journal's heads
    row.head:SetPoint("TOPLEFT", 0, -2)
    row.head:SetPoint("BOTTOMRIGHT", 0, 2)
    row.line = Atlas(row, "UI-Character-Info-ScrollLine", "BACKGROUND", 1)
    row.line:SetHeight(7)
    row.line:SetPoint("LEFT", row, "BOTTOMLEFT", 4, 0)
    row.line:SetPoint("RIGHT", row, "BOTTOMRIGHT", -4, 0)
    row.line:SetAlpha(0.6)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ICON, ICON)
    row.icon:SetPoint("LEFT", ICON_X, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.ring = row:CreateTexture(nil, "OVERLAY")
    row.ring:SetSize(ITEM_H, ITEM_H)
    row.ring:SetPoint("CENTER", row.icon)
    for _, key in ipairs(COLUMNS) do row[key] = RowText(row) end
    row.bonus = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    Bigger(row.bonus) -- as big as the names
    row.name = RowText(row)
    row.name:SetJustifyH("LEFT")
    parts.rows[i] = row
    return row
end

-- a line is { item, price = true: with its price } or { note = text, head = true: the bar over a part, cols = true: with the titles of the columns }.
-- This gives the texts of its columns, by their key.
local function Cells(line)
    local item = line.item
    if not item then
        if not line.cols then return {} end
        return { bags = L("bag"), bank = L("bank"), price = L("price/min") }
    end
    local missing = item.state == "missing"
    local bags = item.state == "bag" and math.max(1, item.count) or item.count -- a line on a pole in the bags
    if not line.price then -- gear: where it is, not how many
        local where = {}
        if bags > 0 then where[1] = L("bag") end
        if item.bank > 0 then where[#where + 1] = L("bank") end
        return { bags = missing and "" or table.concat(where, ", ") }
    end
    local price = item.unknown == 1 and "" or item.cost > 0 and item.cost < 9.95 and ("%.1fc"):format(item.cost) or fm.ShortMoney(item.cost, true):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") -- without the colors of the coins
    local none = not missing and (bags > 0 or item.bank > 0) and "-" or "" -- only next to a number
    return {
        bags = not missing and bags > 0 and tostring(bags) or none,
        bank = not missing and item.bank > 0 and tostring(item.bank) or none,
        price = price:gsub(" (%d%a)", " 0%1"), -- "2s 05c": the coins stay below each other
    }
end

-- The right end of each column from the right edge of a row (parts.ends; name: that of the name), from the widest text of
-- all lines, so nothing moves while it scrolls.
local function Measure(lines)
    local wide, prices = {}, 0
    for _, line in ipairs(lines) do
        line.cells = Cells(line)
        for key, text in pairs(line.cells) do
            if text ~= "" then
                parts.ruler:SetText(text)
                wide[key] = math.max(wide[key] or 0, math.ceil(parts.ruler:GetStringWidth()))
                if key == "price" and line.item then prices = math.max(prices, math.ceil(parts.ruler:GetStringWidth())) end
            end
        end
    end
    local x = 8
    parts.ends, parts.wide = {}, wide
    parts.spare = ((wide.price or 0) - prices) / 2 -- the title of the prices is wider than they are: half of that right of them
    for _, key in ipairs(COLUMNS) do
        parts.ends[key] = -x
        if wide[key] then x = x + wide[key] + (key == "price" and PRICE_GAP or COLUMN_GAP) end
    end
    parts.ends.name = -x
end

-- `first`: the first row in sight, which shows its bonus also in the middle of a group
-- `span`: how many rows from this one on share its bonus and mark, 0 for a row that an earlier one covers
local function DrawRow(row, line, span)
    local item, more = line.item, math.max(span - 1, 0) * ITEM_H
    row.mark:SetShown(span > 0 and item.auto == true)
    row.mark:SetPoint("BOTTOMRIGHT", row, 0, 1 - more)
    row.bonus:SetPoint("RIGHT", row, "LEFT", BONUS_W, -more / 2)
    row.head:SetShown(line.head == true)
    row.line:SetShown(line.last == true and not item.auto)
    row.icon:SetShown(item ~= nil)
    row.ring:SetShown(item ~= nil)
    row.name:SetPoint("LEFT", item and ICON_X + ICON + 10 or line.cols and ICON_X or 10, 0)
    row.name:SetPoint("RIGHT", not item and not line.cols and -8 or parts.ends.name, 0) -- a note takes the whole line
    local c, missing = COLORS[item and item.state or "missing"], item ~= nil and item.state == "missing"
    if line.head then c = { 1, 0.82, 0 } end
    for _, part in ipairs({ row.name, row.price, row.bags, row.bank }) do part:SetTextColor(c[1], c[2], c[3]) end
    for _, key in ipairs(COLUMNS) do
        local middle = (line.price or line.cols) and parts.wide[key] -- lures and food: in the middle of the column
        row[key]:ClearAllPoints()
        if key == "price" and line.item then -- the coins below each other, the title over their middle
            row.price:SetPoint("RIGHT", parts.ends.price - parts.spare, 0)
        else
            row[key]:SetPoint(middle and "CENTER" or "RIGHT", row, "RIGHT", parts.ends[key] - (middle or 0) / 2, 0)
        end
        row[key]:SetText(line.cells[key] or "")
    end
    row.bonus:SetText(span > 0 and "+" .. item.bonus or "")
    if not item then
        row.name:SetText(line.note or "")
        return
    end
    SetIcon(row.icon, item.id, missing)
    row.ring:SetAtlas(item.auto and "UI-Character-Info-StatTab-Selected" or "UI-Character-Info-StatTab")
    row.ring:SetAlpha(missing and 0.6 or 1)
    if line.owned then row.bonus:SetTextColor(1, 0.82, 0) else row.bonus:SetTextColor(c[1], c[2], c[3]) end
    if not missing then row.price:SetTextColor(0.75, 0.75, 0.75) end
    row.name:SetText((fm.ItemName(item.id) or "...") .. (item.state == "on" and " (" .. L("in use") .. ")" or ""))
end

-- the open group: notes, then lures and food all by their bonus; of the gear what is there, then what is missing
local function Lines(groups)
    local lines = {}
    for _, group in ipairs(groups) do
        if group.name == OpenTab() then
            local auto, there, missing = group.auto or {}, {}, {}
            local why = { auto.off and L("off") or nil }
            if auto.none then why[#why + 1] = L(auto.none) end
            if #why > 0 then lines[1] = { note = L("Auto") .. ": " .. table.concat(why, ", ") } end
            for _, item in ipairs(group.items) do
                local into = not group.auto and item.state == "missing" and missing or there
                into[#into + 1] = { item = item, price = group.auto ~= nil }
            end
            if #there > 0 then lines[#lines + 1] = { note = L(group.auto and "Item" or "Owned"), head = true, cols = group.auto ~= nil } end
            for _, line in ipairs(there) do lines[#lines + 1] = line end
            if #missing > 0 then lines[#lines + 1] = { note = L("Not owned"), head = true } end
            for _, line in ipairs(missing) do lines[#lines + 1] = line end
        end
    end
    return lines
end

-- Lures or food with the same bonus below each other are a group: `first` and `last` of it, `owned` when one of them is there.
-- Gear is worn together, so each piece stands for itself.
local function Group(lines)
    local function Same(a, b) return a ~= nil and a.item ~= nil and a.price and a.item.bonus == b.item.bonus end
    local from = 1
    for i, line in ipairs(lines) do
        local before, after = lines[i - 1], lines[i + 1]
        if line.item then
            line.first = not Same(before, line)
            line.last = not Same(after, line)
            if line.first then from = i end
            if line.last then
                local owned = false
                for k = from, i do owned = owned or lines[k].item.state ~= "missing" end
                for k = from, i do lines[k].owned = owned end
            end
        end
    end
end

local function DrawRows()
    local lines = parts.lines
    parts.scroll.Fit(#lines, parts.fit)
    for i = 1, math.max(parts.fit, #parts.rows) do
        local line = i <= parts.fit and lines[i + parts.scroll.offset] or nil
        local row = parts.rows[i] or Row(i)
        local span = line and line.item and (i == 1 or line.first) and 1 or 0
        if span > 0 then
            local at = i + parts.scroll.offset
            while i + span <= parts.fit and lines[at + span] and lines[at + span].item and not lines[at + span].first do span = span + 1 end
        end
        if line then DrawRow(row, line, span) else row.mark:Hide() end
        row:SetPoint("TOPLEFT", 0, -(i - 1) * ITEM_H)
        row:SetPoint("TOPRIGHT", parts.scroll.last > 0 and -SCROLL_W or 0, -(i - 1) * ITEM_H) -- room for the scroll bar only while there is one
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
    local function Text(font)
        local fs = content:CreateFontString(nil, "OVERLAY", font)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        Bigger(fs)
        return fs
    end
    parts.percent = Text("GameFontNormalHuge4")
    parts.text, parts.hint = Text("GameFontHighlight"), Text("GameFontHighlight")
    parts.text:SetSpacing(4)
    parts.hint:SetSpacing(4)
    parts.panel = CreateFrame("Frame", nil, content)
    local back = Solid(parts.panel, "BACKGROUND", 0, 0.094, 0.09, 0.078) -- the color the open tab ends in
    back:SetPoint("TOPLEFT", JOIN, -JOIN)
    back:SetPoint("BOTTOMRIGHT", -JOIN, JOIN)
    parts.border = CreateFrame("Frame", nil, parts.panel) -- over the closed tabs, under the open one
    parts.border:SetAllPoints()
    parts.border:SetFrameLevel(parts.panel:GetFrameLevel() + 6)
    Atlas(parts.border, "common-insideframe", "BORDER", 0):SetAllPoints() -- the frame of the character window
    parts.list = CreateFrame("Frame", nil, parts.panel)
    parts.list:SetPoint("TOPLEFT", PANEL_X, -PANEL_Y)
    parts.list:SetPoint("BOTTOMRIGHT", -PANEL_X, PANEL_Y)
    parts.ruler = RowText(parts.list) -- never shown: measures the columns
    parts.ruler:Hide()
    parts.scroll = Scroller(parts.list, DrawRows)
    parts.scroll.bar:SetPoint("TOPRIGHT")
    parts.scroll.bar:SetPoint("BOTTOMRIGHT")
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
    parts.text:SetText(text)
    parts.hint:SetText(hint)
    local left, y = HEAD_X + (learned and PERCENT_W or 0), HEAD_Y
    for _, fs in ipairs({ parts.text, parts.hint }) do -- one column beside the number
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", left, -y)
        fs:SetPoint("TOPRIGHT", -HEAD_X, -y)
        y = y + fs:GetStringHeight() + 4
    end
    parts.percent:SetPoint("TOPLEFT", HEAD_X, -HEAD_Y - math.max(0, (y - 4 - HEAD_Y - parts.percent:GetStringHeight()) / 2)) -- in the middle of it
    y = y + 8
    local groups = learned and check.Groups(check.place) or {}
    y = y + TAB_H + 4
    parts.panel:SetShown(learned)
    parts.panel:ClearAllPoints()
    parts.panel:SetPoint("TOPLEFT", PAD, -y)
    parts.panel:SetPoint("BOTTOMRIGHT", MORE_X - PAD, -MORE_Y)
    DrawTabs(groups, width + MORE_X)
    parts.lines = Lines(groups)
    Group(parts.lines)
    Measure(parts.lines)
    parts.fit = math.max(1, math.floor((content:GetHeight() + MORE_Y - y - 2 * PANEL_Y) / ITEM_H))
    DrawRows()
end
