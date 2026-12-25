-- The rows of the caught list in the fish window. fm.CatchRows makes the rows (group heads, items, what came out of
-- opened containers) and fm.CatchCells the three texts of a row (name with icon, value, count). All rows are
-- returned; the fish window scrolls.

local _, fm = ...
local GROUPS = { { "fish", "Fish" }, { "box", "Containers" }, { "other", "Other" } }


function fm.ItemIcon(id)
    return id and C_Item.GetItemIconByID(id) or nil
end

-- Short money text: 12g 5s, 5s 3c. Empty for nothing unless showZero.
function fm.ShortMoney(copper, showZero)
    copper = math.floor((copper or 0) + 0.5)
    if copper <= 0 then return showZero and "0|cffeda55fc|r" or "" end
    local g, s, c = math.floor(copper / 10000), math.floor(copper % 10000 / 100), copper % 100
    if g > 0 then return ("%d|cffffd700g|r %d|cffc7c7cfs|r"):format(g, s) end
    if s > 0 then return ("%d|cffc7c7cfs|r %d|cffeda55fc|r"):format(s, c) end
    return ("%d|cffeda55fc|r"):format(c)
end

-- What one opening of container `id` was worth on average in this session: the value of everything that came out of it
-- (opened[id] = { [item] = amount }) divided by the openings counted (openedN[id]). nil before an opening was counted or
-- when no price is known.
local function ChestValue(id, opened, openedN, copper)
    local n, items = openedN and openedN[id], opened and opened[id]
    if not n or n == 0 or not items then return nil end
    local total = copper and copper[id] or 0 -- the coins that came out of it (money change while it was open)
    for item, amount in pairs(items) do total = total + (fm.worth.Each(item) or 0) * amount end
    return total > 0 and total / n or nil
end

-- `list` ordered by the setting `catchSort`: "price" (the value shown, highest first, the default),
-- "count" (most first), "name" (A to Z; names not loaded yet come last). Ties fall back to count, then id.
local function Sorted(list)
    local mode = fm.db and fm.db.catchSort
    if mode == "name" then
        for _, e in ipairs(list) do
            local name = e.coins and fm.L("Coins") or fm.GetItemInfo(e.id)
            e.key = name and name:lower() or nil
        end
    end
    table.sort(list, function(a, b)
        if mode == "name" and a.key ~= b.key then
            if not a.key or not b.key then return a.key ~= nil end
            return a.key < b.key
        elseif mode == "price" and a.shown ~= b.shown then
            return a.shown > b.shown
        end
        if a.count ~= b.count then return a.count > b.count end
        return (a.id or 0) < (b.id or 0)
    end)
    return list
end

-- One entry of the list with its value: a container is worth what came out of it (items and coins) plus the ones not
-- opened yet, so that all entries add up to the session value (Worth.lua). shown = what the list says: this value, or with
-- `single` the price of one (of an container what one opening brought on average, in this session, else in all).
local function Entry(id, count, opened, openedN, copper, single)
    local each = fm.worth.Each(id) or 0
    local e = { id = id, count = count, each = each, value = each * count }
    e.shown = single and each or e.value
    if not (fm.boxes and fm.boxes.Is(id)) then return e end
    e.chest = true
    e.opened = math.min(openedN and openedN[id] or 0, count)
    e.coins = copper and copper[id] or 0
    e.value = (count - e.opened) * each + e.coins
    e.average = ChestValue(id, opened, openedN, copper)
    e.inner = {}
    for item, amount in pairs(opened and opened[id] or {}) do
        local worth = fm.worth.Each(item) or 0
        e.inner[#e.inner + 1] = { id = item, count = amount, each = worth, value = worth * amount, shown = single and worth or worth * amount }
        e.value = e.value + worth * amount
    end
    if e.coins > 0 then e.inner[#e.inner + 1] = { coins = true, count = math.huge, value = e.coins, shown = e.coins } end
    e.shown = single and (e.average or each) or e.value
    Sorted(e.inner)
    return e
end

-- items = { [itemID] = count }, opened[chestID][itemID] = count and openedN[chestID] = openings counted, copper[chestID]
-- = coins. view = { groups = bool, each = bool (the price of one, not of the pile), collapsed = { ["g:fish"] = true, [chestID] = true } }: with groups the entries
-- stand under the heads Fish, Containers and Other; a collapsed head or container hides its lines. Returns rows,
-- rowOf = { [itemID] = index of its own row, else of the first under a container } for Flight.lua, the value of everything, and the biggest value shown
-- in an item row (for the bars). A row is { kind = "group" | "item" | "inner" | "coins", id, count, value, each, shown, ... }.
function fm.CatchRows(items, opened, openedN, copper, view)
    view = view or {}
    local collapsed = view.collapsed or {}
    local isFish = fm.data and fm.data.IS_FISH or {}
    local buckets, total, biggest = {}, 0, 0
    for id, count in pairs(items) do
        local e = Entry(id, count, opened, openedN, copper, view.each)
        local key = view.groups and (e.chest and "box" or isFish[id] and "fish" or "other") or "all"
        buckets[key] = buckets[key] or {}
        table.insert(buckets[key], e)
        total = total + e.value
        biggest = math.max(biggest, e.shown)
    end
    local rows, rowOf = {}, {}
    local function Add(row)
        rows[#rows + 1] = row
        if row.id and (row.kind == "item" or not rowOf[row.id]) then rowOf[row.id] = #rows end
    end
    local function Emit(list)
        for _, e in ipairs(Sorted(list)) do
            local row = { kind = "item", id = e.id, count = e.count, each = e.each, value = e.value, shown = e.shown, chest = e.chest,
                opened = e.opened, average = e.average }
            if e.chest and #e.inner > 0 then
                row.fold = collapsed[e.id] and "plus" or "minus"
                row.inner = #e.inner
            end
            Add(row)
            if row.fold == "minus" then
                for _, inner in ipairs(e.inner) do
                    Add({ kind = inner.coins and "coins" or "inner", id = inner.id, count = inner.count, each = inner.each, value = inner.value, shown = inner.shown })
                end
            end
        end
    end
    if not view.groups then
        Emit(buckets.all or {})
    else
        for _, group in ipairs(GROUPS) do
            local list = buckets[group[1]]
            if list then
                local count, value = 0, 0
                for _, e in ipairs(list) do count = count + e.count; value = value + e.value end
                local folded = collapsed["g:" .. group[1]] and true or false
                Add({ kind = "group", key = group[1], label = group[2], count = count, value = value, folded = folded })
                if not folded then Emit(list) end
            end
        end
    end
    return rows, rowOf, total, biggest
end

-- The three texts of a row: name (icon, colour, a +/- of a head or container), value (of the pile or of one, a head and coins always all), count.
function fm.CatchCells(row)
    if row.kind == "group" then
        return "|cffffd100" .. (row.folded and "+" or "-") .. "|r  |cffffe9a8" .. fm.L(row.label) .. "|r",
            fm.ShortMoney(row.value), "|cff999999" .. row.count .. "|r"
    elseif row.kind == "coins" then
        return "    |TInterface/Icons/INV_Misc_Coin_01:14:14:0:-4|t |cffffd100" .. fm.L("Coins") .. "|r", fm.ShortMoney(row.value), ""
    end
    local name, _, quality, _, _, _, _, _, _, icon = fm.GetItemInfo(row.id)
    if not name then fm.ItemLink(row.id) end -- asks the game to load it; the next tick shows the name
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
    icon = icon or fm.ItemIcon(row.id)
    local inner = row.kind == "inner"
    local text = (inner and "    " or "") .. (icon and ("|T" .. icon .. ":14:14:0:-4|t ") or "") ..
        (color and color.hex or "|cffffffff") .. fm.Shorten(name or "...", inner and 19 or row.fold and 20 or 23) .. "|r"
    if row.fold then text = text .. " |cffffd100" .. (row.fold == "plus" and "+" or "-") .. "|r" end
    local count = row.count
    if row.chest and (row.opened or 0) > 0 then count = row.opened .. "/" .. row.count end -- opened of caught
    return text, fm.ShortMoney(row.shown), count
end
