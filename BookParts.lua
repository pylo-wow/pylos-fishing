-- BookParts.lua: what several pages of the journal show the same way: names, icons and prices of items, the items of a
-- zone or a session in their groups, column charts.
local _, fm = ...
local L, LF = fm.L, fm.LF
local parts = {}
fm.parts = parts

local list = fm.list
parts.QUESTION = "Interface/Icons/INV_Misc_QuestionMark"
parts.ZONE_ICON = "Interface/Icons/INV_Misc_Map_01"

function parts.Money(copper) return fm.ShortMoney(math.floor(copper or 0), true) end
function parts.Rate(n) return ("%.1f"):format(n) end
function parts.Percent(part, whole)
    local share = whole > 0 and part / whole * 100 or 0
    if part > 0 and share < 0.5 then return "<1%" end
    return ("%.0f%%"):format(share)
end
function parts.Label(id) return fm.ItemName(id) or (L("item") .. " " .. id) end
function parts.Icon(id) return fm.ItemIcon(id) or parts.QUESTION end
-- a name and, in grey, what it holds: "All items (576)"
function parts.Counted(name, what) return name .. " |cff999999(" .. what .. ")|r" end

function parts.Sum(counts)
    local n = 0
    for _, c in pairs(counts or {}) do n = n + c end
    return n
end

-- { { id, n }, ... } of { [id] = n }, the most first
function parts.Sorted(items)
    local out = {}
    for id, n in pairs(items or {}) do out[#out + 1] = { id = id, n = n } end
    table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
    return out
end

-- The average price of an item when it was caught and of how many, nil before one was recorded (pieces caught with a price).
function parts.AveragePrice(id)
    local e = fm.db.catchPrices and fm.db.catchPrices[id]
    if e and e.n > 0 then return e.sum / e.n, e.n end
end

-- what one is worth: the average when it was caught, else the price now; nil without one
function parts.Price(id)
    local price = parts.AveragePrice(id) or fm.worth and fm.worth.Of and fm.worth.Of(id)
    return price and price > 0 and price or nil
end

function parts.Tip(id)
    local price, n = parts.AveragePrice(id)
    return { title = parts.Label(id), price and LF("Worth %s on average when caught (%d priced)", parts.Money(price), n)
        or L("No price recorded when caught yet") }
end

-- a row of the item without cells
function parts.Item(id) return { name = parts.Label(id), icon = parts.Icon(id), tip = parts.Tip(id) } end

--------------------------------------------------------------------
-- Items in groups
--------------------------------------------------------------------

-- The head an item stands under, as in the fish window (CatchList.lua): fish, containers, the rest, and grey junk (a
-- cast below the skill of the water). What came out of containers is not listed: the containers are.
local GROUPS = { { "fish", "Fish" }, { "box", "Containers" }, { "other", "Other" }, { "junk", "Junk" } }
parts.GROUPS = GROUPS

function parts.Group(id)
    if fm.data and fm.data.IS_FISH and fm.data.IS_FISH[id] then return "fish" end
    if fm.boxes and fm.boxes.Is(id) then return "box" end
    local quality = fm.ItemQuality(id)
    if quality ~= nil and not fm.IsHidden(quality) and quality == 0 then return "junk" end
    return "other"
end

local folded = {} -- [group] = true, for all pages, not saved

-- All items under the heads of their groups, each group with its sums; a click on a head folds it.
function parts.Loot(items, empty)
    local all, groups = 0, {}
    for _, item in ipairs(parts.Sorted(items)) do
        local key = parts.Group(item.id)
        groups[key] = groups[key] or { n = 0, value = 0 }
        local g = groups[key]
        g[#g + 1] = item
        item.price = parts.Price(item.id)
        g.n, g.value, all = g.n + item.n, g.value + (item.price or 0) * item.n, all + item.n
    end
    if all == 0 then return { { note = L(empty or "Nothing caught yet.") } } end
    local lines = {}
    local most = 0
    for _, g in pairs(groups) do most = math.max(most, g[1].n) end
    for _, def in ipairs(GROUPS) do
        local key, g = def[1], groups[def[1]]
        if g then
            local first = #lines == 0 -- the titles of the columns stand in the first head only
            if first then
                lines[1] = { head = "", cells = { { text = L("Count"), width = 44, color = list.GREY }, { text = L("Share"), width = 44, color = list.GREY },
                    { text = L("Each"), width = 66, color = list.GREY }, { text = L("Total"), width = 76, color = list.GREY } } }
            end
            lines[#lines + 1] = { head = L(def[2]), count = #g, arrow = folded[key] and "closed" or "open",
                click = function() folded[key] = not folded[key] or nil; fm.book.Refresh() end,
                cells = { { text = tostring(g.n), width = 44 }, { text = parts.Percent(g.n, all), width = 44 }, { text = "", width = 66 },
                    { text = parts.Money(g.value), width = 76 } } }
            if not folded[key] then
                for _, item in ipairs(g) do
                    local row = parts.Item(item.id)
                    row.cells = function()
                        return { { width = 70, bar = item.n / most }, { text = tostring(item.n), width = 44 },
                            { text = parts.Percent(item.n, all), width = 44, color = list.GREY },
                            { text = item.price and parts.Money(item.price) or "-", width = 66 },
                            { text = item.price and parts.Money(item.price * item.n) or "-", width = 76 } }
                    end
                    lines[#lines + 1] = row
                end
            end
        end
    end
    return lines
end

-- The items caught most (no junk), at most `count`; the head leads to all of them (`all`: what a click does).
function parts.Most(items, count, all)
    local rows, kinds, total = {}, 0, parts.Sum(items)
    for _, item in ipairs(parts.Sorted(items)) do
        kinds = kinds + 1
        if #rows < count and parts.Group(item.id) ~= "junk" then
            local row = parts.Item(item.id)
            row.cells = { { text = tostring(item.n), width = 40 }, { text = parts.Percent(item.n, total), width = 36, color = list.GREY } }
            rows[#rows + 1] = row
        end
    end
    table.insert(rows, 1, { head = L("Most caught"), click = kinds > 0 and all or nil,
        cells = kinds > 0 and { { text = LF("all %d", kinds), width = 70, arrow = true, color = list.GREY } } or nil })
    if kinds == 0 then rows[2] = { note = L("Nothing caught yet.") } end
    return rows
end

--------------------------------------------------------------------
-- Column charts
--------------------------------------------------------------------

-- The chance per cast to catch something in each hour of the server day: casts, caught(hour). No fixed hours or seasons
-- of the classic timed fish anywhere in the addon: one was caught outside them in Forever, so only what was measured is
-- shown.
function parts.Hours(casts, caught)
    local cols = {}
    for h = 0, 23 do
        local total = casts[h] or 0 -- a cast with two fish counts once: never more than 100%
        cols[h + 1] = { label = ("%02d-%02d h"):format(h, h + 1), tick = h % 6 == 0 and tostring(h) or nil,
            n = math.min(caught(h), total), total = total, unit = "casts" }
    end
    return cols
end

-- a column chart: the share of a fish among all catches per hour or month (a card), or the catches per cast in each
-- hour (a zone, unit "casts"). A column under MIN_SAMPLE has no bar (one of one would be 100%), one under SURE_SAMPLE a pale one.
local CHART_H, CHART_LEFT, MIN_SAMPLE = 64, 34, 10
-- /pf chart switches how a column shows its data (fm.db.chartData, default on): on, a grey column behind it says how
-- much was measured (the more, the clearer; without data only a thin line on the ground, so the day stays whole) and
-- the bar goes against 100 % (the column behind); off: no column behind, the scale is the highest bar.
local SURE_SAMPLE = 30
local function BackAlpha(total) return total >= SURE_SAMPLE and 0.25 or total >= MIN_SAMPLE and 0.15 or 0.07 end

local function ColumnTip(hit)
    local c = hit.col
    local GameTooltip = fm.Tooltip()
    GameTooltip:SetOwner(hit, "ANCHOR_TOP")
    GameTooltip:SetText(c.label, 1, 1, 1)
    local text = L("Nothing caught then")
    if c.unit == "casts" and c.total == 0 then
        text = L("No casts then")
    elseif c.total > 0 and c.total < MIN_SAMPLE then -- no bar, and no rate to read
        text = LF(c.unit == "casts" and "Catches: %d, casts: %d. Too few for a rate." or "%d of %d catches. Too few for a rate.", c.n, c.total)
    elseif c.unit == "casts" and c.n == 0 then -- rare, not never: the rule of three (95 %)
        text = LF("0 in %d casts: under %s per cast", c.total, ("%.0f%%"):format(300 / c.total))
    elseif c.unit == "casts" then -- a column of a zone: catches of all casts then
        text = LF("%d catches in %d casts (%.0f%%)", c.n, c.total, c.n / c.total * 100)
    elseif c.total > 0 then
        text = LF("%d of %d catches (%.0f%%)", c.n, c.total, c.n / c.total * 100)
    end
    GameTooltip:AddLine(text, 0.8, 0.8, 0.8)
    GameTooltip:Show()
end

local function Share(c) return c.total >= MIN_SAMPLE and c.n / c.total or 0 end

list.MAKE.chart = function(pane)
    local f = CreateFrame("Frame", nil, pane.canvas)
    f.columns = {}
    f.top = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.top:SetPoint("TOPLEFT", 0, -10)
    return f
end

list.DRAW.chart = function(row, line, w)
    local cols = line.chart
    local most = 0
    for _, c in ipairs(cols) do most = math.max(most, Share(c)) end
    local data = fm.db.chartData ~= false
    if data or most == 0 then most = 1 end -- the grey column is all casts: the blue part of it is the share, 100 % at the top
    row.top:SetText(("%.0f%%"):format(most * 100)) -- white (the font's own): the full height, to compare charts by
    local step = (w - CHART_LEFT) / #cols
    for i = 1, math.max(#cols, #row.columns) do
        local col, c = row.columns[i], cols[i]
        if c and not col then
            col = { bar = row:CreateTexture(nil, "ARTWORK"), back = row:CreateTexture(nil, "BACKGROUND"),
                hit = CreateFrame("Frame", nil, row),
                tick = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") }
            col.hit:EnableMouse(true)
            col.hit:SetScript("OnEnter", ColumnTip)
            col.hit:SetScript("OnLeave", function() fm.HideTooltip() end)
            row.columns[i] = col
        end
        if c then
            local x = CHART_LEFT + (i - 1) * step
            local share = Share(c)
            col.hit.col = c
            col.hit:ClearAllPoints()
            col.hit:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", x, 16)
            col.hit:SetSize(step, CHART_H)
            col.hit:Show()
            col.bar:ClearAllPoints()
            col.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", x + 1, 16)
            col.bar:SetSize(math.max(1, step - 2), share > 0 and math.max(2, math.min(1, share / most) * CHART_H) or 1)
            col.bar:SetColorTexture(0.15, 0.45, 0.85, share == 0 and 0.15 or c.total < SURE_SAMPLE and 0.45 or 1)
            if data then
                col.bar:SetShown(share > 0)
                col.back:ClearAllPoints()
                col.back:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", x + 1, 16)
                col.back:SetSize(math.max(1, step - 2), c.total > 0 and CHART_H or 1)
                col.back:SetColorTexture(0.6, 0.6, 0.6, c.total > 0 and BackAlpha(c.total) or 0.4)
                col.back:Show()
            else
                col.bar:Show()
                col.back:Hide()
            end
            col.tick:ClearAllPoints()
            col.tick:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", x, 2)
            col.tick:SetText(c.tick and ("|cff999999" .. c.tick .. "|r") or "")
            col.tick:Show()
        elseif col then
            col.bar:Hide(); col.back:Hide(); col.hit:Hide(); col.tick:Hide()
        end
    end
end

--------------------------------------------------------------------
-- Collector cards
--------------------------------------------------------------------

-- a line { cards = { { id, n, tier, name, icon, click }, ... } }: up to PER_ROW beside each other, the edge in the colour
-- of the tier, grey while locked
local CARD_W, CARD_H, CARD_GAP = 126, 114, 9
local LOCKED = { 0.30, 0.30, 0.30 }
parts.PER_ROW = 6

local function CardTip(frame)
    local c = frame.card
    local GameTooltip = fm.Tooltip()
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    if not c.tier then
        GameTooltip:SetText("???", 1, 1, 1)
        GameTooltip:AddLine(L("Still swimming around"), 0.8, 0.8, 0.8)
    else
        GameTooltip:SetText(c.name, 1, 1, 1)
        local nextTier = fm.CardNext(c.n)
        GameTooltip:AddLine(LF("%s card, %d caught", L(c.tier.name), c.n), 0.8, 0.8, 0.8)
        GameTooltip:AddLine(nextTier and LF("%s at %d", L(nextTier.name), nextTier.n) or L("Complete"), 0.8, 0.8, 0.8)
    end
    GameTooltip:Show()
end

local function MakeCard(row)
    local f = CreateFrame("Button", nil, row)
    f:SetSize(CARD_W, CARD_H)
    f.edge = list.Solid(f, "BACKGROUND", 0, 1, 1, 1)
    f.edge:SetAllPoints()
    f.back = list.Solid(f, "BACKGROUND", 1, 0.08, 0.08, 0.08, 0.95)
    f.back:SetPoint("TOPLEFT", 2, -2)
    f.back:SetPoint("BOTTOMRIGHT", -2, 2)
    f:SetHighlightTexture("Interface/Buttons/WHITE8x8", "ADD")
    local light = f:GetHighlightTexture()
    if light then light:SetVertexColor(1, 1, 1, 0.08) end
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(44, 44)
    f.icon:SetPoint("TOP", 0, -10)
    f.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    f.name = list.Text(f, "GameFontHighlight", "CENTER")
    f.name:SetPoint("TOP", 0, -60)
    f.name:SetWidth(CARD_W - 10)
    f.tier = list.Text(f, "GameFontNormalSmall", "CENTER")
    f.tier:SetPoint("TOP", 0, -78)
    f.count = list.Text(f, "GameFontHighlightSmall", "CENTER")
    f.count:SetPoint("BOTTOM", 0, 8)
    f:SetScript("OnClick", function(self) self.card.click() end)
    f:SetScript("OnEnter", CardTip)
    f:SetScript("OnLeave", function() fm.HideTooltip() end)
    return f
end

list.MAKE.cards = function(pane)
    local f = CreateFrame("Frame", nil, pane.canvas)
    f.cards = {}
    return f
end

list.DRAW.cards = function(row, line)
    for i = 1, math.max(#line.cards, #row.cards) do
        local f, c = row.cards[i], line.cards[i]
        if not f then
            f = MakeCard(row)
            f:SetPoint("TOPLEFT", (i - 1) * (CARD_W + CARD_GAP), 0)
            row.cards[i] = f
        end
        f:SetShown(c ~= nil)
        if c then
            local color = c.tier and c.tier.color or LOCKED
            f.card = c
            f.edge:SetColorTexture(color[1], color[2], color[3], 1)
            f.icon:SetTexture(c.icon)
            f.icon:SetDesaturated(not c.tier)
            f.icon:SetAlpha(c.tier and 1 or 0.5)
            f.name:SetText(c.name)
            f.tier:SetText(c.tier and L(c.tier.name) or L("Locked"))
            f.tier:SetTextColor(color[1], color[2], color[3])
            local nextTier = fm.CardNext(c.n)
            f.count:SetText(not c.tier and "" or nextTier and ("%d/%d"):format(c.n, nextTier.n) or tostring(c.n))
        end
    end
end

--------------------------------------------------------------------
-- The skill check (SkillCheck.lua): { check = the big number, text = beside it }
--------------------------------------------------------------------

list.MAKE.check = function(pane)
    local f = CreateFrame("Frame", nil, pane.canvas)
    f.percent = list.Text(f, "GameFontNormalHuge4")
    f.percent:SetPoint("LEFT", 4, 3)
    f.text = list.Text(f, "GameFontHighlight")
    f.text:SetWordWrap(true)
    f.text:SetSpacing(4)
    return f
end

list.DRAW.check = function(f, line, w)
    local x = line.check ~= "" and 104 or 2
    f.percent:SetText(line.check)
    f.text:SetPoint("LEFT", x, 3)
    f.text:SetWidth(w - x)
    f.text:SetText(line.text)
end
