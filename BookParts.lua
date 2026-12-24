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

function parts.Tip(id)
    local price, n = fm.worth.PerOpening(id)
    if price then return { title = parts.Label(id), LF("Worth %s per opening on average, from all %d you ever opened", parts.Money(price), n), L("Shift-click: link in the chat.") } end
    price, n = fm.worth.Average(id)
    return { title = parts.Label(id), price and LF("Worth %s on average when caught, last 14 days (%d priced)", parts.Money(price), n)
        or L("None caught with a price in the last 14 days: the price now"), L("Shift-click: link in the chat.") }
end

-- a row of the item without cells
function parts.Item(id) return { name = parts.Label(id), icon = parts.Icon(id), link = id, tip = parts.Tip(id) } end

--------------------------------------------------------------------
-- The box with the details
--------------------------------------------------------------------

-- the small map: one made already (spots.DrawMap), or a zone with the waters and pools of this fish, `width` wide; without one, or if none are known for it (the trophy fish), with all of them
local small
local function SmallMap(map, id, width)
    if not small then
        small = CreateFrame("Frame", nil, fm.book.Frame())
        fm.spots.MakeMap(small, function() fm.book.OpenMap(small.map.id, small.map.item, small.map.session) end)
    end
    fm.spots.DrawMap(small, type(map) == "table" and map or fm.spots.MapOf(map, id and fm.spots.OnMap(map)[id] and id or nil), width)
    return { host = small, height = fm.spots.Height(width) }
end

-- what the edges, the space between the sides and the room of the scroll bars take of the box: in height, in width
local AROUND, BESIDE = 20, 50

-- The two sides of a box this high: lines at the left; at the right tiles (nil: none) and under them the map of a zone, as large as the
-- room is high. Second value: how wide the left side is. Without tiles and map there is only one side.
function parts.Sides(high, lines, tiles, map, item)
    high = high - AROUND - (tiles and list.HEIGHTS.tiles or 0)
    local width, right = math.floor(high * 1.5), {}
    if tiles then right[1] = { tiles = tiles } end
    if map then right[#right + 1] = SmallMap(map, item, width) end
    return { lines, #right > 0 and right or nil }, fm.book.WIDTH - BESIDE - width
end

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
local unfolded = {} -- [container] = true, the same

-- what an opened container ({ n, copper, items } of a journal entry) gave: its lines, and what it is worth
local function Contents(cid, o)
    local lines, value = {}, o.copper
    local function Line(id, row, n, worth)
        row.id, row.indent = cid .. ":" .. id, 24
        row.cells = { { text = n, width = 44 }, { text = "", width = 44 }, { text = worth and parts.Money(worth) or "-", width = 76 } }
        lines[#lines + 1] = row
    end
    if o.copper > 0 then Line("coins", { name = L("Coins"), icon = "Interface/Icons/INV_Misc_Coin_01" }, "", o.copper) end
    for _, item in ipairs(parts.Sorted(o.items)) do
        local price = fm.worth.Usual(item.id)
        value = value + (price or 0) * item.n
        Line(item.id, parts.Item(item.id), tostring(item.n), price and price * item.n)
    end
    return lines, value
end

-- All items under the heads of their groups, each group with its sums; a click on a head folds it. narrow: without the bars
-- and the price of one, which is in the tooltip too. opened: of a journal entry (Journal.lua), what came out of its containers is
-- under them; the opened ones are worth that, as in the value of the session (Worth.lua).
function parts.Loot(items, narrow, opened)
    local all, groups = 0, {}
    for _, item in ipairs(parts.Sorted(items)) do
        local key = parts.Group(item.id)
        groups[key] = groups[key] or { n = 0, value = 0 }
        local g = groups[key]
        g[#g + 1] = item
        item.price = fm.worth.Usual(item.id)
        item.total = item.price and item.price * item.n
        local o = opened and opened[item.id]
        if o then
            local inside
            item.inside, inside = Contents(item.id, o)
            item.total = (item.price or 0) * math.max(0, item.n - o.n) + inside
        end
        g.n, g.value, all = g.n + item.n, g.value + (item.total or 0), all + item.n
    end
    local function Cells(first, ...)
        local out = { first, ... }
        if narrow then table.remove(out, #out - 1); if first.bar then table.remove(out, 1) end end
        return out
    end
    if all == 0 and not next(opened or {}) then return { { note = L("Nothing caught yet.") } } end
    local lines = {}
    local most = 0
    for _, g in pairs(groups) do most = math.max(most, g[1].n) end
    for _, def in ipairs(GROUPS) do
        local key, g = def[1], groups[def[1]]
        if g then
            local first = #lines == 0 -- the titles of the columns stand in the first head only
            if first then
                lines[1] = { head = "", cells = Cells({ text = L("Count"), width = 44, color = list.GREY }, { text = L("Share"), width = 44, color = list.GREY },
                    { text = L("Each"), width = 66, color = list.GREY }, { text = L("Total"), width = 76, color = list.GREY }) }
            end
            lines[#lines + 1] = { head = L(def[2]), count = #g, arrow = folded[key] and "closed" or "open",
                click = function() folded[key] = not folded[key] or nil; fm.book.Refresh() end,
                cells = Cells({ text = tostring(g.n), width = 44 }, { text = parts.Percent(g.n, all), width = 44 }, { text = "", width = 66 },
                    { text = parts.Money(g.value), width = 76 }) }
            if not folded[key] then
                for _, item in ipairs(g) do
                    local row = parts.Item(item.id)
                    row.cells = function()
                        return Cells({ width = 70, bar = item.n / most }, { text = tostring(item.n), width = 44 },
                            { text = parts.Percent(item.n, all), width = 44, color = list.GREY },
                            { text = item.price and parts.Money(item.price) or "-", width = 66 },
                            { text = item.total and parts.Money(item.total) or "-", width = 76 })
                    end
                    lines[#lines + 1] = row
                    if item.inside then
                        row.name = parts.Counted(row.name, LF("%d opened", opened[item.id].n))
                        row.id, row.arrow = item.id, unfolded[item.id] and "open" or "closed"
                        row.click = function() unfolded[item.id] = not unfolded[item.id] or nil; fm.book.Refresh() end
                        for _, line in ipairs(unfolded[item.id] and item.inside or {}) do lines[#lines + 1] = line end
                    end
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
    table.insert(rows, 1, { head = L("Most caught"), count = total > 0 and total or nil, click = kinds > 0 and all or nil,
        cells = kinds > 0 and { { text = LF("all %d", kinds), width = 70, arrow = true, color = list.GREY } } or nil })
    if kinds == 0 then rows[2] = { note = L("Nothing caught yet.") } end
    return rows
end

--------------------------------------------------------------------
-- Collector cards
--------------------------------------------------------------------

-- a line { cards = { { id, n, tier, stars, name, icon, click, on = open }, ... } }: up to PER_ROW beside each other, the edge in the
-- colour of the tier, grey while locked, the open one tied to the box under it
local CARD_W, CARD_H, CARD_GAP, CARD_ICON = 126, 126, 9, 44
local STAR = 12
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
        local nextTier, at = fm.CardNext(c.n, c.id)
        GameTooltip:AddLine(LF("%s card, %d caught", L(c.tier.name), c.n), 0.8, 0.8, 0.8)
        local goal = fm.CardGoal(c.n, c.id)
        if goal and not (nextTier and goal == at) then GameTooltip:AddLine(LF("Next star at %d", goal), 0.8, 0.8, 0.8) end
        if nextTier or not goal then GameTooltip:AddLine(nextTier and LF("%s at %d", L(nextTier.name), at) or L("Complete"), 0.8, 0.8, 0.8) end
        GameTooltip:AddLine(L("Shift-click: link in the chat."), 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

-- From gold up: faint rays in the colour of the tier behind the icon, two stars turning slowly against each other, that breathe, the
-- higher the tier the brighter. By the clock, so a page drawn again does not disturb them, and on every card at another time.
local BREATH, FAINT, BRIGHT = 5, 0.12, 0.30 -- seconds from bright to bright, how bright
local STARS = { { size = 2.5, turn = 50 }, { size = 2.0, turn = -70 } } -- in icons; seconds for a turn
local function MakeRays(f)
    local mask = f:CreateMaskTexture() -- keeps them inside the edge
    mask:SetTexture("Interface/Buttons/WHITE8x8", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetPoint("TOPLEFT", 2, -2)
    mask:SetPoint("BOTTOMRIGHT", -2, 2)
    local rays = {}
    for i, star in ipairs(STARS) do
        local t = f:CreateTexture(nil, "BORDER") -- over the ground, under the icon
        t:SetTexture("Interface/Cooldown/star4")
        t:SetBlendMode("ADD")
        t:SetSize(CARD_ICON * star.size, CARD_ICON * star.size)
        t:SetPoint("CENTER", f.icon)
        t:AddMaskTexture(mask)
        rays[i] = t
    end
    return rays
end

local function Breathe(f)
    local now = GetTime() + f.card.id * 0.37
    local alpha = (FAINT + (BRIGHT - FAINT) * (0.5 - 0.5 * math.cos(now / BREATH * 2 * math.pi))) * f.card.tier.rays
    for i, t in ipairs(f.rays) do
        t:SetRotation(now / STARS[i].turn * 2 * math.pi)
        t:SetAlpha(alpha)
    end
end

-- the stars of a tier: `on` of three are reached
function parts.Star(t, on) t:SetAtlas(on and "auctionhouse-icon-favorite" or "auctionhouse-icon-favorite-off") end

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
    f.icon:SetSize(CARD_ICON, CARD_ICON)
    f.icon:SetPoint("TOP", 0, -10)
    f.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    f.name = list.Text(f, "GameFontHighlight", "CENTER")
    f.name:SetPoint("TOP", 0, -60)
    f.name:SetWidth(CARD_W - 10)
    f.tier = list.Text(f, "GameFontNormalSmall", "CENTER")
    f.tier:SetPoint("TOP", 0, -77)
    f.stars, f.holes = {}, {} -- holes: dark ground of the empty ones, else they are lost on the lit card
    for i = 1, 3 do
        f.holes[i] = f:CreateTexture(nil, "ARTWORK", nil, 1)
        f.stars[i] = f:CreateTexture(nil, "ARTWORK", nil, 2)
        parts.Star(f.holes[i], true)
        f.holes[i]:SetVertexColor(0, 0, 0, 0.7)
        f.holes[i]:SetAllPoints(f.stars[i])
        f.stars[i]:SetSize(STAR, STAR * 0.9) -- as wide as its picture
        f.stars[i]:SetPoint("TOP", (i - 2) * (STAR + 2), -91)
    end
    f.count = list.Text(f, "GameFontHighlightSmall", "CENTER")
    f.count:SetPoint("BOTTOM", 0, 8)
    f.stem = list.Solid(f, "BACKGROUND", 0, 1, 1, 1) -- from the open one to what is open under it
    f.stem:SetPoint("TOP", f, "BOTTOM")
    f.stem:SetSize(24, CARD_GAP)
    f:SetScript("OnClick", function(self) if not (self.card.tier and fm.ClickLink(self.card.id)) then self.card.click() end end) -- "???" has no name to tell
    f:SetScript("OnEnter", CardTip)
    f:SetScript("OnLeave", function() fm.HideTooltip() end)
    return f
end

list.HEIGHTS.cards = CARD_H + CARD_GAP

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
            f.back:SetColorTexture(c.on and color[1] * 0.35 or 0.08, c.on and color[2] * 0.35 or 0.08, c.on and color[3] * 0.35 or 0.08, 0.95)
            local shines = c.tier ~= nil and c.tier.rays ~= nil
            if shines and not f.rays then f.rays = MakeRays(f) end
            for _, t in ipairs(f.rays or {}) do
                t:SetShown(shines)
                t:SetVertexColor(color[1], color[2], color[3])
            end
            f:SetScript("OnUpdate", shines and Breathe or nil)
            if shines then Breathe(f) end
            f.icon:SetTexture(c.icon)
            f.icon:SetDesaturated(not c.tier)
            f.icon:SetAlpha(c.tier and 1 or 0.5)
            f.name:SetText(c.name)
            f.tier:SetText(c.tier and L(c.tier.name) or L("Locked"))
            f.tier:SetTextColor(color[1], color[2], color[3])
            local stars = c.tier ~= nil and not fm.data.RARE[c.id]
            for k, t in ipairs(f.stars) do
                t:SetShown(stars)
                parts.Star(t, k <= (c.stars or 0))
                f.holes[k]:SetShown(stars and k > (c.stars or 0))
            end
            f.stem:SetShown(c.on and true or false)
            f.stem:SetColorTexture(color[1], color[2], color[3], 1)
            local goal = fm.CardGoal(c.n, c.id)
            f.count:SetText(not c.tier and "" or goal and ("%d/%d"):format(c.n, goal) or tostring(c.n))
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
