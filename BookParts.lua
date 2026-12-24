-- BookParts.lua: what several pages of the journal show the same way: names, icons and prices of items, the items of a
-- zone or a session in their groups.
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
-- Collector cards
--------------------------------------------------------------------

-- a line { cards = { { id, n, tier, name, icon, click, on = open, stem = tied to a panel under it }, ... } }: up to PER_ROW beside each other, the edge in the
-- colour of the tier, grey while locked; { icons = ... }: small ones without a name
local SIZES = { cards = { w = 126, h = 114, gap = 9, icon = 44, top = 10 }, icons = { w = 68, h = 62, gap = 6, icon = 34, top = 6 } }
list.HEIGHTS.icons = 68
local LOCKED = { 0.30, 0.30, 0.30 }
parts.PER_ROW = 6
parts.BESIDE = {} -- with the details at their right
for kind, per in pairs({ cards = 2, icons = 4 }) do parts.BESIDE[kind] = { per = per, width = per * (SIZES[kind].w + SIZES[kind].gap) - SIZES[kind].gap + list.BAR_ROOM } end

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

-- A gold card: faint rays behind its icon, two stars turning slowly against each other, that breathe. By the clock, so a page
-- drawn again does not disturb them, and on every card at another time.
local BREATH, FAINT, BRIGHT = 5, 0.12, 0.30 -- seconds from bright to bright, how bright
local STARS = { { size = 2.5, turn = 50 }, { size = 2.0, turn = -70 } } -- in icons; seconds for a turn
local function MakeRays(f, size)
    local mask = f:CreateMaskTexture() -- keeps them inside the edge
    mask:SetTexture("Interface/Buttons/WHITE8x8", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetPoint("TOPLEFT", 2, -2)
    mask:SetPoint("BOTTOMRIGHT", -2, 2)
    local rays = {}
    for i, star in ipairs(STARS) do
        local t = f:CreateTexture(nil, "BORDER") -- over the ground, under the icon
        t:SetTexture("Interface/Cooldown/star4")
        t:SetVertexColor(1, 0.80, 0.30)
        t:SetBlendMode("ADD")
        t:SetSize(size.icon * star.size, size.icon * star.size)
        t:SetPoint("CENTER", f.icon)
        t:AddMaskTexture(mask)
        rays[i] = t
    end
    return rays
end

local function Breathe(f)
    local now = GetTime() + f.card.id * 0.37
    local alpha = FAINT + (BRIGHT - FAINT) * (0.5 - 0.5 * math.cos(now / BREATH * 2 * math.pi))
    for i, t in ipairs(f.rays) do
        t:SetRotation(now / STARS[i].turn * 2 * math.pi)
        t:SetAlpha(alpha)
    end
end

local function MakeCard(row, size)
    local f = CreateFrame("Button", nil, row)
    f:SetSize(size.w, size.h)
    f.edge = list.Solid(f, "BACKGROUND", 0, 1, 1, 1)
    f.edge:SetAllPoints()
    f.back = list.Solid(f, "BACKGROUND", 1, 0.08, 0.08, 0.08, 0.95)
    f.back:SetPoint("TOPLEFT", 2, -2)
    f.back:SetPoint("BOTTOMRIGHT", -2, 2)
    f:SetHighlightTexture("Interface/Buttons/WHITE8x8", "ADD")
    local light = f:GetHighlightTexture()
    if light then light:SetVertexColor(1, 1, 1, 0.08) end
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(size.icon, size.icon)
    f.icon:SetPoint("TOP", 0, -size.top)
    f.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    f.count = list.Text(f, "GameFontHighlightSmall", "CENTER")
    f.count:SetPoint("BOTTOM", 0, size == SIZES.cards and 8 or 5)
    if size == SIZES.cards then
        f.name = list.Text(f, "GameFontHighlight", "CENTER")
        f.name:SetPoint("TOP", 0, -60)
        f.name:SetWidth(size.w - 10)
        f.tier = list.Text(f, "GameFontNormalSmall", "CENTER")
        f.tier:SetPoint("TOP", 0, -78)
        f.stem = list.Solid(f, "BACKGROUND", 0, 1, 1, 1) -- from the open one to what is open under it
        f.stem:SetPoint("TOP", f, "BOTTOM")
        f.stem:SetSize(24, size.gap)
    end
    f:SetScript("OnClick", function(self) self.card.click() end)
    f:SetScript("OnEnter", CardTip)
    f:SetScript("OnLeave", function() fm.HideTooltip() end)
    return f
end

for kind, size in pairs(SIZES) do
    list.MAKE[kind] = function(pane)
        local f = CreateFrame("Frame", nil, pane.canvas)
        f.cards = {}
        return f
    end

    list.DRAW[kind] = function(row, line)
        for i = 1, math.max(#line[kind], #row.cards) do
            local f, c = row.cards[i], line[kind][i]
            if not f then
                f = MakeCard(row, size)
                f:SetPoint("TOPLEFT", (i - 1) * (size.w + size.gap), 0)
                row.cards[i] = f
            end
            f:SetShown(c ~= nil)
            if c then
                local color = c.tier and c.tier.color or LOCKED
                f.card = c
                f.edge:SetColorTexture(color[1], color[2], color[3], 1)
                f.back:SetColorTexture(c.on and color[1] * 0.35 or 0.08, c.on and color[2] * 0.35 or 0.08, c.on and color[3] * 0.35 or 0.08, 0.95)
                local gold = c.tier ~= nil and c.tier.key == "gold"
                if gold and not f.rays then f.rays = MakeRays(f, size) end
                for _, t in ipairs(f.rays or {}) do t:SetShown(gold) end
                f:SetScript("OnUpdate", gold and Breathe or nil)
                if gold then Breathe(f) end
                f.icon:SetTexture(c.icon)
                f.icon:SetDesaturated(not c.tier)
                f.icon:SetAlpha(c.tier and 1 or 0.5)
                if f.name then
                    f.name:SetText(c.name)
                    f.tier:SetText(c.tier and L(c.tier.name) or L("Locked"))
                    f.tier:SetTextColor(color[1], color[2], color[3])
                    f.stem:SetShown(c.stem and true or false)
                    f.stem:SetColorTexture(color[1], color[2], color[3], 1)
                end
                if c.on and not c.stem then f.edge:SetColorTexture(1, 1, 1, 1) end
                local nextTier = f.name and fm.CardNext(c.n)
                f.count:SetText(not c.tier and "" or nextTier and ("%d/%d"):format(c.n, nextTier.n) or tostring(c.n))
            end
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
