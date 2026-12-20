-- The list of caught items in the fish window: three columns of text (names with icon, value of one piece,
-- count). All rows are returned; the fish window scrolls.

local _, fm = ...


function fm.ItemIcon(id)
    return id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or nil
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
    for item, amount in pairs(items) do total = total + (fm.worth.Of(item) or 0) * amount end
    return total > 0 and total / n or nil
end

-- { { id, count }, ... } of a table { [itemID] = count }, in the order of the setting `catchSort`: "count" (most
-- first, the default), "name" (A to Z; names not loaded yet come last) or "price" (what one piece is worth, highest
-- first; a container is worth its average opening in this session, nothing before one was opened). Ties fall back
-- to count, then id.
local function Sorted(tbl, opened, openedN, copper)
    local mode = fm.db and fm.db.catchSort
    local list = {}
    for id, count in pairs(tbl) do
        local e = { id = id, count = count }
        if mode == "name" then
            local name = fm.GetItemInfo(id)
            e.key = name and name:lower() or nil
        elseif mode == "price" then
            e.key = (fm.boxes and fm.boxes.Is(id)) and (ChestValue(id, opened, openedN, copper) or 0) or (fm.worth.Of(id) or 0)
        end
        list[#list + 1] = e
    end
    table.sort(list, function(a, b)
        if mode == "name" and a.key ~= b.key then
            if not a.key or not b.key then return a.key ~= nil end
            return a.key < b.key
        elseif mode == "price" and a.key ~= b.key then
            return a.key > b.key
        end
        if a.count ~= b.count then return a.count > b.count end
        return a.id < b.id
    end)
    return list
end

-- items = { [itemID] = count}, sorted by the setting. A chest shows only its kind; once opened, what came out of it follows
-- indented (opened[chestID][itemID] = count, openedN[chestID] = openings counted); its value is the average of an opening, with a ~ before it. Returns names, counts, rows, values (each column one string) and
-- rowOf = { [itemID] = row of its first line } for Flight.lua.
function fm.CatchLines(items, opened, openedN, copper)
    local flat = {}
    for _, e in ipairs(Sorted(items, opened, openedN, copper)) do
        local chest = fm.boxes and fm.boxes.Is(e.id)
        flat[#flat + 1] = { id = e.id, count = e.count, chest = chest, average = chest and ChestValue(e.id, opened, openedN, copper) or nil }
        -- the coins that came out of this kind of container are a line among its contents,
        -- placed by the same sort setting (price: by the amount, name: as "Coins", count: first as they have no count)
        local coins = chest and copper and (copper[e.id] or 0) > 0 and copper[e.id] or nil
        local mode = fm.db and fm.db.catchSort
        for _, inner in ipairs(chest and opened and opened[e.id] and Sorted(opened[e.id]) or {}) do
            if coins then
                local name = fm.GetItemInfo(inner.id)
                if mode == "price" and coins >= (fm.worth.Of(inner.id) or 0)
                    or mode == "name" and (not name or "coins" < name:lower())
                    or mode ~= "price" and mode ~= "name" then
                    flat[#flat + 1] = { coins = coins, indent = true }
                    coins = nil
                end
            end
            flat[#flat + 1] = { id = inner.id, count = inner.count, indent = true }
        end
        if coins then flat[#flat + 1] = { coins = coins, indent = true } end
    end
    local names, values, counts, rowOf = {}, {}, {}, {}
    for i = 1, #flat do
        local e = flat[i]
        if e.coins then
            names[i] = "    |TInterface/Icons/INV_Misc_Coin_01:14:14:0:-2|t |cffffd100" .. fm.L("Coins") .. "|r"
            values[i], counts[i] = fm.ShortMoney(e.coins), ""
        else
            rowOf[e.id] = rowOf[e.id] or i
            local name, _, quality, _, _, _, _, _, _, icon = fm.GetItemInfo(e.id)
            if not name then fm.ItemLink(e.id) end -- asks the game to load it; the next tick shows the name
            local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
            icon = icon or fm.ItemIcon(e.id)
            names[i] = (e.indent and "    " or "") .. (icon and ("|T" .. icon .. ":14:14:0:-2|t ") or "") ..
                (color and color.hex or "|cffffffff") .. fm.Shorten(name or "...", e.indent and 19 or 23) .. "|r"
            values[i] = e.chest and (e.average and "~" .. fm.ShortMoney(e.average) or "") or fm.ShortMoney((fm.worth.Of(e.id)))
            counts[i] = e.count
        end
    end
    return table.concat(names, "\n"), table.concat(counts, "\n"), #names, table.concat(values, "\n"), rowOf
end
