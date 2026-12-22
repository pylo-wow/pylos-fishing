-- SkillCheck.lua: a page of the extra window (Extras.lua) that answers one question: is my fishing skill enough for this
-- water, and if not, what closes the gap? Enough: it says so, and that lure and food are not needed. Too little: how many
-- fish get away, and only the things from the bags that help, as buttons. What is worn and what buffs run is not listed:
-- the fish window shows that.
local _, fm = ...
local L, LF = fm.L, fm.LF
local check = {}
fm.check = check

local TOP, PAD, BUTTON_X = 28, 14, 14 -- the heading as on the page of the Extravaganza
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
function check.Look()
    local now, rank = fm.skill.Total()
    if not now then return { state = "unlearned" } end
    local base, need = fm.skill.ZoneNeeds((fm.Whereabouts()))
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
        return GREEN .. L("Skill is enough") .. "|r", number, L("Nothing gets away here, even without lure and food.")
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
    parts.head = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    parts.head:SetPoint("TOPLEFT", BUTTON_X, -4)
    parts.number = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    parts.number:SetPoint("TOPRIGHT", -PAD, -2)
    parts.text = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    parts.text:SetPoint("TOPLEFT", BUTTON_X, -TOP)
    parts.text:SetPoint("TOPRIGHT", -PAD, -TOP)
    parts.text:SetJustifyH("LEFT")
    parts.text:SetWordWrap(true)
end

-- returns the height of the page (drawn only out of combat, Extras.lua)
local function Draw(content)
    local info = check.Look()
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
