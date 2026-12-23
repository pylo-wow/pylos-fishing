-- Journal: every finished session is kept (db.journal) and the averages come from it. The window docks to the
-- fish window (right side, left when there is no room) and is as wide as it, as high as the list needs. It looks like
-- the game's Skills window, with side tabs on its left edge: Zones (one entry per zone, the last sessions), Collection (the fish cards, the containers), Skill check (SkillCheck.lua) and Pools.

local _, fm = ...

local MAX_ENTRIES = 500        -- the oldest sessions go first
local MIN_RATE_SECONDS = 300   -- session time in a zone before its gold per hour is shown
local SCROLL_W = 18           -- room right of a list for its scroll bar
local PAD = 12
local HEAD_TOP = 30           -- the title bar (no portrait)
local SEARCH_H = 26           -- the search line of the collection under it
local GREY, GOLD = "|cff999999", "|cffffcc00"
local L, LF = fm.L, fm.LF

local frame

--------------------------------------------------------------------
-- Saving sessions
--------------------------------------------------------------------

-- Name of a zone by its map id, for sessions that were started before they stored the name.
local function ZoneName(mapID)
    local info = mapID and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    return info and info.name or nil
end

-- The numbers of a session as a journal entry (a copy: the session goes on without it).
local function Entry(s)
    local items = {}
    for id, count in pairs(s.items or {}) do items[id] = count end -- a copy, Current() takes the parts off it
    local costs = {}
    for id, c in pairs(s.costs or {}) do costs[id] = { n = c.n, spent = c.spent } end
    return {
        costs = costs, cost = fm.worth and fm.worth.Spent(s) or 0,
        id = s.id, date = s.date, zone = s.zone or ZoneName(s.mapID), mapID = s.mapID, seconds = fm.FishingTime(s), real = fm.RealSeconds(s),
        casts = s.casts or 0, catches = s.catches or 0, escapes = s.escapes or 0,
        value = math.max(fm.worth and fm.worth.Session(s) or 0, s.savedValue or 0), items = items,
    }
end

-- a session over several zones is one line per zone. What was fished since the last zone
-- change = the session's numbers minus the parts already closed.
local SUMS = { "seconds", "real", "casts", "catches", "escapes", "value", "cost" }

local function Current(s)
    local e = Entry(s)
    for _, p in ipairs(s.parts or {}) do
        for _, k in ipairs(SUMS) do e[k] = e[k] - p[k] end
        for id, n in pairs(p.items) do
            e.items[id] = (e.items[id] or 0) - n
            if e.items[id] <= 0 then e.items[id] = nil end
        end
        for id, c in pairs(p.costs) do
            local mine = e.costs[id]
            if mine then
                mine.n, mine.spent = mine.n - c.n, mine.spent - c.spent
                if mine.n <= 0 then e.costs[id] = nil end
            end
        end
    end
    -- the total is priced now, the closed parts at their close; prices that fell since
    -- must not make this part worth less than nothing
    e.value = math.max(0, e.value)
    return e
end

-- The session goes on in another zone: what was fished so far keeps the old one. The walk since the last cast
-- belongs to the new zone.
function fm.ClosePart(s)
    local e = Current(s)
    e.real = e.real - (fm.RealSeconds(s) - (s.realAtCast or 0))
    e.seconds = e.seconds - math.max(0, fm.FishingTime(s) - (s.fishAtCast or fm.FishingTime(s))) -- the gap belongs to the new zone
    s.parts = s.parts or {}
    s.parts[#s.parts + 1] = e
end

local function Fished(e) return e.casts > 0 or e.catches > 0 end

-- Called when a session ends. A session without a cast or catch is not worth a line.
function fm.ArchiveSession(s)
    if type(s) ~= "table" or type(s.items) ~= "table" then return end
    if (s.casts or 0) == 0 and (s.catches or 0) == 0 then return end
    local list = fm.db.journal
    if not list then list = {}; fm.db.journal = list end
    for _, p in ipairs(s.parts or {}) do list[#list + 1] = p end
    local e = Current(s)
    if Fished(e) then list[#list + 1] = e end
    while #list > MAX_ENTRIES do table.remove(list, 1) end
end

-- All sessions, newest first; the running one (if any) on top.
local function AllEntries()
    local list, saved = {}, fm.db.journal or {}
    local s = fm.session
    if s and ((s.casts or 0) > 0 or (s.catches or 0) > 0) then
        local e = Current(s)
        if Fished(e) then e.running = true; list[1] = e end
        for i = #(s.parts or {}), 1, -1 do list[#list + 1] = s.parts[i] end
    end
    for i = #saved, 1, -1 do list[#list + 1] = saved[i] end
    return list
end

--------------------------------------------------------------------
-- Averages
--------------------------------------------------------------------

-- gold per hour is per real time; entries from before it was measured only count for
-- the rate per fishing time (and stand in while there is nothing else).
local function AddReal(t, e)
    if e.real then t.real, t.realValue = (t.real or 0) + e.real, (t.realValue or 0) + e.value end
end

local function GoldRates(t)
    t.fishGoldPerHour = t.value / t.seconds * 3600
    -- a few minutes of real time (a session just begun) must not replace hours of history
    t.goldPerHour = (t.real or 0) >= MIN_RATE_SECONDS and t.realValue / t.real * 3600 or t.fishGoldPerHour
end

-- Sums of all entries and the rates per hour.
function fm.JournalTotals()
    local t = { n = 0, seconds = 0, casts = 0, catches = 0, value = 0 }
    for _, e in ipairs(AllEntries()) do
        t.n, t.seconds, t.casts, t.catches, t.value = t.n + 1, t.seconds + e.seconds, t.casts + e.casts,
            t.catches + e.catches, t.value + e.value
        AddReal(t, e)
    end
    if t.seconds > 0 then
        GoldRates(t)
        t.catchesPerHour = t.catches / t.seconds * 3600
    end
    return t
end

--------------------------------------------------------------------
-- Zones: one entry for each zone there is data from
--------------------------------------------------------------------

-- { { name, mapID, n, seconds, casts, catches, value, goldPerHour, catchesPerHour }, ... }, the zone
-- fished longest first.
function fm.JournalZones()
    local by, list = {}, {}
    for _, e in ipairs(AllEntries()) do -- newest first: the newest name wins
        local key = e.mapID or e.zone or "?"
        local z = by[key]
        if not z then
            z = { key = key, mapID = e.mapID, name = e.zone or "?", n = 0, seconds = 0, casts = 0, catches = 0, value = 0 }
            by[key] = z
            list[#list + 1] = z
        end
        if e.zone and not z.named then z.name, z.named = e.zone, true end
        z.n, z.seconds, z.casts, z.catches, z.value = z.n + 1, z.seconds + e.seconds, z.casts + e.casts,
            z.catches + e.catches, z.value + e.value
        AddReal(z, e)
    end
    for _, z in ipairs(list) do
        if z.seconds > 0 then
            GoldRates(z)
            z.catchesPerHour = z.catches / z.seconds * 3600
        end
    end
    table.sort(list, function(a, b)
        if a.seconds ~= b.seconds then return a.seconds > b.seconds end
        return a.name < b.name
    end)
    return list
end

-- When item `id` was caught, as columns of a chart: { hours = 24 of the server clock, months = 12 or nil (only one
-- month recorded so far) }, a column = { label, tick, n = catches of it, total = all catches then }. nil before a
-- catch was recorded.
function fm.CatchTimes(id)
    local hours = fm.db.catchHours
    local mine, all = hours and hours[id], hours and hours[0]
    if not mine or not all then return nil end
    local out, months = {}, 0
    if next(mine.server or {}) then
        out.hours = {}
        for hour = 0, 23 do
            out.hours[hour + 1] = { label = ("%02d-%02d h"):format(hour, hour + 1), tick = hour % 6 == 0 and tostring(hour) or nil,
                n = mine.server[hour] or 0, total = (all.server or {})[hour] or 0 }
        end
    end
    for _ in pairs(all.months or {}) do months = months + 1 end
    if months > 1 then
        out.months = {}
        for month = 1, 12 do
            out.months[month] = { label = L("Month") .. " " .. month, tick = tostring(month), n = (mine.months or {})[month] or 0,
                total = all.months[month] or 0 }
        end
    end
    return out
end

-- What came out of container `cid` so far: { opens, list = { { id, text }, ... } }, the likeliest first. The chance is
-- the share of the openings the item was in (counted since the journal exists); containers opened before have only
-- the average amount per opening.
function fm.ContainerContents(cid)
    local hits = fm.db.containerHits and fm.db.containerHits[cid]
    local loot = fm.db.boxContents and fm.db.boxContents[cid]
    local opens = hits and hits.opens or 0
    local out, seen = { opens = opens, list = {} }, {}
    if loot and (loot.copper or 0) > 0 and (loot.opened or 0) > 0 then out.copper = loot.copper / loot.opened end -- coins per opening
    local function Add(id)
        if seen[id] then return end
        seen[id] = true
        local chance = opens > 0 and hits[id] and hits[id] / opens or nil
        local average = loot and loot[id] and (loot.opened or 0) > 0 and loot[id] / loot.opened or nil
        local text, key
        if chance then
            text, key = ("%.0f%%"):format(chance * 100), chance
            if average and average > chance + 0.05 then text = text .. LF(", about %.1f each time", average) end
        elseif average then
            text, key = LF("%.1f per opening", average), average
        end
        if text then out.list[#out.list + 1] = { id = id, text = text, key = key, exact = chance ~= nil } end
    end
    for id in pairs(hits or {}) do if type(id) == "number" then Add(id) end end
    for id in pairs(loot or {}) do if type(id) == "number" then Add(id) end end
    table.sort(out.list, function(a, b) -- the ones with a counted chance first, then those with only an average
        if a.exact ~= b.exact then return a.exact end
        if a.key ~= b.key then return a.key > b.key end
        return a.id < b.id
    end)
    return out
end

-- Every container with data (opened by the addon or seen in the catches): { id, opens, list }, most opened first.
function fm.JournalContainers()
    local ids, out = {}, {}
    for id in pairs(fm.db.containerHits or {}) do if fm.boxes.Is(id) then ids[id] = true end end
    for id in pairs(fm.db.boxContents or {}) do if fm.boxes.Is(id) then ids[id] = true end end
    for _, zone in pairs(fm.db.zoneStats or {}) do -- one caught but not opened yet has its card too
        for id in pairs(zone.items or {}) do if fm.boxes and fm.boxes.Is and fm.boxes.Is(id) then ids[id] = true end end
    end
    for id in pairs(ids) do
        local inside = fm.ContainerContents(id)
        local loot = fm.db.boxContents and fm.db.boxContents[id]
        out[#out + 1] = { id = id, opens = math.max(inside.opens, loot and loot.opened or 0), list = inside.list, copper = inside.copper }
    end
    table.sort(out, function(a, b)
        if a.opens ~= b.opens then return a.opens > b.opens end
        return a.id < b.id
    end)
    return out
end

-- Every pool with data: { name, catches, zones = { { name, n } }, loot = { { id, n, pct } }, total }, most caught first.
-- Catches and zones come from the saved spots (a spot carries the pool name and how often it was fished), the loot
-- from what answered and trusted pool catches gave (db.poolLoot).
function fm.JournalPools()
    local byName = {}
    local function Pool(name)
        local p = byName[name]
        if not p then p = { name = name, catches = 0, loot = {}, total = 0, visits = 0, visited = 0 }; byName[name] = p end
        return p
    end
    for _, spots in pairs(fm.db.poolSpots or {}) do
        for _, spot in ipairs(spots) do
            if spot.name and fm.IsPoolName(spot.name) then -- older spots may carry "Fishing Bobber"
                local p = Pool(spot.name)
                p.catches = p.catches + spot.n
                if (spot.visits or 0) > 0 then p.visits, p.visited = p.visits + spot.visits, p.visited + spot.n end -- spots from before visits were counted have none
            end
        end
    end
    for name, items in pairs(fm.db.poolLoot or {}) do
        local p = Pool(name)
        local amounts = fm.db.poolQty and fm.db.poolQty[name] or {}
        for id, n in pairs(items) do
            -- n catches had the item; amount items in all (older data has no amount: one per catch)
            p.loot[#p.loot + 1] = { id = id, n = n, amount = math.max(amounts[id] or 0, n) }
            p.total = p.total + n
        end
    end
    local out = {}
    for _, p in pairs(byName) do
        if p.visits > 0 then p.perPool = p.visited / p.visits end -- catches one pool gives on average
        local s = fm.db.poolStats and fm.db.poolStats[p.name]
        if s and s.secs >= MIN_RATE_SECONDS then p.perHour, p.goldPerHour = s.n / s.secs * 3600, s.value / s.secs * 3600 end
        for _, l in ipairs(p.loot) do l.pct = l.n / p.total * 100 end
        table.sort(p.loot, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
        out[#out + 1] = p
    end
    table.sort(out, function(a, b)
        if a.catches ~= b.catches then return a.catches > b.catches end
        return a.name < b.name
    end)
    local open = fm.db.poolStats and fm.db.poolStats["~open"] -- the same numbers for open water, to compare with
    if open and open.secs >= MIN_RATE_SECONDS then out.open = { perHour = open.n / open.secs * 3600, goldPerHour = open.value / open.secs * 3600 } end
    return out
end

--------------------------------------------------------------------
-- Camping buffs: what was fished while "Uncommon Fishing" (Fishing Rack) or "Rare
-- Fishing" (Fishing Hut) was on, per zone. db.campFishing[buff][mapID] = { casts, catches, items = { [id] = n } };
-- a cast with both buffs counts for both.
--------------------------------------------------------------------

local CAMP_BUFFS = { { 1280341, "Uncommon Fishing" }, { 1280342, "Rare Fishing" } }
local CAMP_IDS = { [1280341] = true, [1280342] = true }

-- One cast: its map, buff spell ids, whether it caught something, and { { id, qty }, ... }.
function fm.CountCamp(mapID, buffs, caught, items)
    local all = fm.db.campFishing
    if not (all and mapID) then return end
    for _, buff in ipairs(buffs or {}) do
        if CAMP_IDS[buff] then
            all[buff] = all[buff] or {}
            local z = all[buff][mapID] or { casts = 0, catches = 0, items = {} }
            all[buff][mapID] = z
            z.casts = z.casts + 1
            if caught then z.catches = z.catches + 1 end
            for _, drop in ipairs(items) do z.items[drop.id] = (z.items[drop.id] or 0) + drop.qty end
        end
    end
end

-- casts per sub-zone for the zones tab: db.subFishing[mapID][sub-zone] =
-- { casts, catches, escapes, early, missed, items = { [id] = n } }.
local RESULT_FIELD = { catch = "catches", escape = "escapes", early = "early", missed = "missed" }

function fm.CountSubZone(mapID, sub, result, items)
    local all = fm.db.subFishing
    if not (all and mapID) then return end
    all[mapID] = all[mapID] or {}
    local z = all[mapID][sub or ""] or { casts = 0, catches = 0, escapes = 0, early = 0, missed = 0, items = {} }
    all[mapID][sub or ""] = z
    z.casts = z.casts + 1
    local field = RESULT_FIELD[result]
    if field then z[field] = z[field] + 1 end
    for _, drop in ipairs(items) do z.items[drop.id] = (z.items[drop.id] or 0) + drop.qty end
end

--------------------------------------------------------------------
-- The window
--------------------------------------------------------------------

-- tabs on the outer edge (left when the journal is docked left, right when it is docked right), the game's own side tabs
local TABS = {
    { key = "collection", name = "Collection", icon = "Interface/Icons/INV_Misc_Note_02" },
    { key = "zones", name = "Zones", icon = "Interface/Icons/INV_Misc_Map_01" },
    { key = "skill", name = "Skill check", icon = "Interface/Icons/INV_Misc_Food_26" }, -- draws itself (SkillCheck.lua)
    { key = "pools", name = "Pools", icon = "Interface/Icons/INV_Fishingpole_02" },
    { key = "extravaganza", name = "STV Fishing Extravaganza", icon = "Interface/Icons/Trade_Fishing", item = 19970 }, -- the icon of the Arcanite Fishing Pole
}

local VIEWS_BY_KEY = { zones = true, collection = true, skill = true, pools = true, extravaganza = true }

-- the collection shows only fish whose name holds this (lower case, not saved)
local query = ""

local function View() return VIEWS_BY_KEY[fm.db.journalView] and fm.db.journalView or "collection" end

local function Money(copper) return fm.ShortMoney(math.floor(copper or 0), true) end

--------------------------------------------------------------------
-- What the tabs show.
--   model = { top = tiles or nil, head = { name, bar heading } or nil, empty = text, entries = { entry, ... } }
--   entry = { key, name, icon, text = in the bar, fill = 0..1, header = a heading like the reputation window's,
--             detail = function() return rows end, children = { entry, ... }, startOpen = open until closed }
--   model.more = { head, entries }: a second list under the first, with its own head
--   a row of a detail: { tiles = { { value, label }, ... } }, { note = text }, { head = { name, bar heading } }
--             or { name, icon, text, fill, tip }; without text it is a plain line
--------------------------------------------------------------------

local function ItemLabel(id) return fm.ItemName(id) or (L("item") .. " " .. id) end
local function ItemIconOf(id) return fm.ItemIcon(id) or "Interface/Icons/INV_Misc_QuestionMark" end
local function Percent(part, whole) return ("%.0f%%"):format(whole > 0 and part / whole * 100 or 0) end
local function Rate(n) return ("%.1f"):format(n) end
-- a section line: its name and, in grey, what it holds ("All items (576)")
local function Counted(name, what) return name .. " " .. GREY .. "(" .. what .. ")|r" end

-- The average price of an item when it was caught, nil before one was recorded (pieces caught with a price).
local function AveragePrice(id)
    local e = fm.db.catchPrices and fm.db.catchPrices[id]
    if e and e.n > 0 then return e.sum / e.n, e.n end
end

-- the price when caught
local function ItemTip(id)
    local price, n = AveragePrice(id)
    local tip = { title = ItemLabel(id), price and LF("Worth %s on average when caught (%d priced)", Money(price), n)
        or L("No price recorded when caught yet") }
    return tip
end

-- The section "Time of day" of a zone (db.zoneBites, Stats.lua): one line per fish and clam caught here (not the
-- trophy or tournament fish, data.TIME_FISH) that opens to a column chart of the catch chance per cast in each hour of
-- the server day. No fixed hours or seasons of the classic timed fish anywhere in the addon: one was caught outside
-- them in Forever, so only what was measured is shown. No chart for any fish: from the safe skill on nearly every cast
-- catches something, so it only showed the hours fished.
local function BiteColumns(casts, caught)
    local cols = {}
    for h = 0, 23 do
        local total = casts[h] or 0 -- a cast with two fish counts once: never more than 100%
        cols[h + 1] = { label = ("%02d-%02d h"):format(h, h + 1), tick = h % 6 == 0 and tostring(h) or nil,
            n = math.min(caught(h), total), total = total, unit = "casts" }
    end
    return cols
end

local function Sum(counts)
    local n = 0
    for _, c in pairs(counts or {}) do n = n + c end
    return n
end

local function TimeSection(key, mapID)
    local zb = mapID and fm.db.zoneBites and fm.db.zoneBites[mapID]
    if not (zb and zb.casts and zb.fish) then return nil end
    local all = Sum(zb.casts)
    local data = fm.data or {}
    local list = {}
    for id, hours in pairs(zb.fish) do
        local n = Sum(hours)
        if n > 0 and ((data.TIME_FISH or {})[id] or (data.CLAMS or {})[id]) then list[#list + 1] = { id = id, n = n } end
    end
    if all == 0 or #list == 0 then return nil end
    table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
    -- one line per fish under a head, the most caught first, no bar (what it could say is in the chart); opened it
    -- shows its chart
    local fish = {}
    for i, f in ipairs(list) do
        fish[i] = { key = key .. "#" .. f.id, name = ItemLabel(f.id), icon = ItemIconOf(f.id), tip = ItemTip(f.id),
            detail = function() return { { chart = BiteColumns(zb.casts, function(h) return zb.fish[f.id][h] or 0 end) } } end }
    end
    -- the casts this counter saw (it started later than the zone's own count)
    return { key = key, name = Counted(L("Time of day"), LF("%d casts counted", all)), children = fish, detail = function()
        return { { head = { "Fish", "" } } }
    end }
end

-- The head an item stands under, as in the fish window (CatchList.lua): fish, containers, the rest, and grey junk (a
-- cast below the skill of the water). The extra catches of a camp buff show in Containers and Other, not mixed with
-- junk. What came out of containers is not listed: the containers are, and their gold per hour counts what was inside
-- (worth.Session).
local ITEM_GROUPS = { { "fish", "Fish" }, { "box", "Containers" }, { "other", "Other" }, { "junk", "Junk" } }

local function ItemGroup(id)
    if fm.data and fm.data.IS_FISH and fm.data.IS_FISH[id] then return "fish" end
    if fm.boxes and fm.boxes.Is(id) then return "box" end
    local quality = fm.ItemQuality(id)
    if quality ~= nil and not fm.IsHidden(quality) and quality == 0 then return "junk" end
    return "other"
end

-- { [group key] = { list = { { id, n }, ... }, total } }, and whether there is anything
local function GroupItems(items)
    local groups, any = {}, false
    local function Put(key, id, n)
        groups[key] = groups[key] or { list = {}, total = 0 }
        table.insert(groups[key].list, { id = id, n = n })
        groups[key].total = groups[key].total + n
        any = true
    end
    for id, n in pairs(items or {}) do Put(ItemGroup(id), id, n) end
    return groups, any
end

-- the items of one group, the most first, the share within the group
local function GroupRows(rows, g)
    local list = g.list
    table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
    for _, item in ipairs(list) do
        rows[#rows + 1] = { name = ItemLabel(item.id), icon = ItemIconOf(item.id), tip = ItemTip(item.id),
            text = ("%d (%s)"):format(item.n, Percent(item.n, g.total)), fill = item.n / list[1].n }
    end
    return rows
end

-- all groups one under the other, each under its head (a sub-zone, a session)
local function ItemRows(rows, items)
    local groups, any = GroupItems(items)
    if not any then return rows end
    for _, def in ipairs(ITEM_GROUPS) do
        local g = groups[def[1]]
        if g then
            rows[#rows + 1] = { head = { def[2], "Count (share)" } }
            GroupRows(rows, g)
        end
    end
    return rows
end


-- The bars of a list of entries are filled against its largest weight.
local function Fill(entries)
    local most = 0
    for _, e in ipairs(entries) do most = math.max(most, e.weight or 0) end
    for _, e in ipairs(entries) do e.fill = e.fill or (most > 0 and (e.weight or 0) / most or 0) end
end

local VIEWS = {}

local RECENT = 5

-- The last sessions, newest first; a running one is green.
local function RecentSessions()
    local all, seen, keys, out = AllEntries(), {}, {}, {}
    for i = #all, 1, -1 do -- a session can have two parts in one zone: numbered, oldest first, so a key stays
        local base = (all[i].id or 0) .. "/" .. tostring(all[i].mapID)
        seen[base] = (seen[base] or 0) + 1
        keys[i] = base .. "/" .. seen[base]
    end
    for i = 1, math.min(RECENT, #all) do
        local e = all[i]
        local seconds = e.real or e.seconds -- real time where measured
        local perHour = Money(seconds > 0 and e.value / math.max(60, seconds) * 3600 or 0)
        local name = (e.date or "?") .. "  " .. (e.zone or "?")
        out[i] = { key = keys[i],
            name = e.running and ("|cff33ff33" .. name .. "|r") or name,
            text = perHour, weight = seconds > 0 and e.value / math.max(60, seconds) or 0,
            detail = function()
                local rows = {
                    { tiles = { { perHour, "per hour" }, { tostring(e.catches), "catches" },
                        { fm.Duration(seconds), e.real and "total" or "fishing" } } },
                    { note = LF("Worth %s, %d casts, %d got away", Money(e.value), e.casts, e.escapes or 0) },
                }
                if (e.cost or 0) > 0 then -- lures, food and potions used up
                    local left = e.value - e.cost -- a loss shows as one, not as 0 left
                    rows[#rows + 1] = { note = LF("Used up %s, %s left", Money(e.cost),
                        left >= 0 and Money(left) or ("|cffff4040-|r" .. Money(-left))) }
                    for id, c in pairs(e.costs or {}) do rows[#rows + 1] = { note = ("  %d x %s"):format(c.n, ItemLabel(id)) } end
                end
                return ItemRows(rows, e.items)
            end }
    end
    Fill(out)
    return out
end

-- Zones. The list: one heading per zone with its gold per hour. An opened zone shows on top what decides a trip (time
-- fished, catches, the skill the water asks for, what got away, what it gives most), the rest in sections that open.
-- A zone counts everything since the start (db.zoneStats, times from the journal); a sub-zone what db.subFishing knows.
local TOP_ITEMS = 3
local RED, ORANGE, GREEN = "|cffff4040", "|cffff9933", "|cff40ff40" -- as the loss, "Not biting now" and "Bites now"
local DOUBT_ESCAPES = 3 -- getaways at or above the safe skill before it is doubted (one could be a stray count)

-- Whether hooked fish got away here at the safe skill or more (db.outcomes, Stats.lua): then the classic "no getaways
-- from base + 95" does not hold for this water (seen in Deadwind Pass). A sub-zone with a base of its own
-- (data.SUBZONE_BASE) is measured against its own safe skill.
local function GotAwayAbove(mapID, sub, safe)
    local escapes = 0
    for name, bySkill in pairs(mapID and fm.db.outcomes and fm.db.outcomes[mapID] or {}) do
        if sub == nil or sub == name then
            local _, own = fm.skill.NeedsOf(mapID, name)
            for skill, o in pairs(bySkill) do
                if type(skill) == "number" and skill >= (own or safe) and type(o) == "table" then escapes = escapes + (o[2] or 0) end
            end
        end
    end
    return escapes >= DOUBT_ESCAPES
end

-- The tile of the fishing skill a water asks for: "130 / 225" (to catch / no getaways; data.ZONE_BASE, base + 95; a
-- base under 1 is 1), "225?" when a fish got away above it here. Its colour is your skill with pole and gear (not lure
-- or food: they run out): red under the base, orange while fish can get away, green from there.
local SKILL_LABEL = "skill: catch / safe"

local function SkillTile(mapID, sub)
    local base, safe
    if mapID and fm.skill and fm.skill.NeedsOf then base, safe = fm.skill.NeedsOf(mapID, sub) end
    if not base then return { "-", SKILL_LABEL } end
    local doubt = GotAwayAbove(mapID, sub, safe)
    local text = ("%d / %d%s"):format(math.max(1, base), safe, doubt and "?" or "")
    local rank = fm.skill.Rank and fm.skill.Rank()
    local color
    if rank then
        local mine = rank + (fm.rod and fm.rod.bonus or 0)
        color = mine < base and RED or (mine < safe or doubt) and ORANGE or GREEN
    end
    return { text, SKILL_LABEL, color }
end

-- "7 got away (1% of the fish hooked)", nil while none did
local function Getaways(z)
    local escapes = z.escapes or 0
    if escapes > 0 then
        return { note = LF("%d got away (%s of the fish hooked)", escapes, Percent(escapes, (z.catches or 0) + escapes)) }
    end
end

-- Under it the skill of each cast a fish got away at, with how many got away then ("at skill: 425 (3), 431 (1)"), all
-- sub-zones together (db.outcomes, kept since later than the zone's count). Several lines, so it is not cut off.
local SKILLS_PER_LINE = 7
local function GetawaySkills(rows, mapID)
    local by, skills = {}, {}
    for _, bySkill in pairs(mapID and fm.db.outcomes and fm.db.outcomes[mapID] or {}) do
        for skill, o in pairs(bySkill) do
            if type(skill) == "number" and type(o) == "table" and (o[2] or 0) > 0 then
                if not by[skill] then by[skill] = 0; skills[#skills + 1] = skill end
                by[skill] = by[skill] + o[2]
            end
        end
    end
    table.sort(skills)
    for i = 1, #skills, SKILLS_PER_LINE do
        local parts = {}
        for k = i, math.min(i + SKILLS_PER_LINE - 1, #skills) do parts[#parts + 1] = ("%d (%d)"):format(skills[k], by[skills[k] ]) end
        rows[#rows + 1] = { note = (i == 1 and LF("at skill: %s", table.concat(parts, ", ")) or "    " .. table.concat(parts, ", ")) }
    end
end

-- the section of the items caught most here (no junk), the share among all items caught; open from the start. nil
-- without such an item.
local function TopSection(key, items)
    local list, total = {}, 0
    for id, n in pairs(items or {}) do
        total = total + n
        if ItemGroup(id) ~= "junk" then list[#list + 1] = { id = id, n = n } end
    end
    if #list == 0 then return nil end
    table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
    return { key = key, name = L("Most caught"), startOpen = true, detail = function()
        local rows = { { head = { "Item", "Count (share)" } } }
        for i = 1, math.min(TOP_ITEMS, #list) do
        local item = list[i]
        rows[#rows + 1] = { name = ItemLabel(item.id), icon = ItemIconOf(item.id), tip = ItemTip(item.id),
            text = ("%d (%s)"):format(item.n, Percent(item.n, total)), fill = item.n / list[1].n }
        end
        return rows
    end }
end

local function ZoneRows(z, journal, mapID)
    local rows = { { tiles = {
        journal and { fm.Duration(journal.seconds), "fishing" } or { tostring(z.casts), "casts" },
        journal and { Rate(journal.catchesPerHour or 0), "catches / h" } or { Percent(z.catches, z.casts), "catch rate" },
        SkillTile(mapID) } } }
    rows[#rows + 1] = Getaways(z)
    GetawaySkills(rows, mapID)
    return rows
end

-- a flat list of items under one head, the share among them
local function Grouped(items)
    local g = { list = {}, total = 0 }
    for id, n in pairs(items or {}) do g.list[#g.list + 1] = { id = id, n = n }; g.total = g.total + n end
    return g
end

local function MostCasts(a, b)
    if a.casts ~= b.casts then return a.casts > b.casts end
    return a.name < b.name
end

-- zones: the most gold per hour first (a zone without measured time counts 0), then the most casts
local function MostGold(a, b)
    local ga, gb = a.journal and a.journal.goldPerHour or 0, b.journal and b.journal.goldPerHour or 0
    if ga ~= gb then return ga > gb end
    return MostCasts(a, b)
end

local function SubEntry(mapID, name, s)
    local casts, catches = s.casts or 0, s.catches or 0
    return { key = mapID .. "/" .. name, name = name ~= "" and name or L("(no sub-zone)"), casts = casts,
        text = tostring(casts), -- the bar against the sub-zone of the most casts (ZoneSections)
        detail = function()
            local rows = { { tiles = { { tostring(casts), "casts" }, { Percent(catches, casts), "catch rate" },
                SkillTile(tonumber(mapID), name) } } }
            rows[#rows + 1] = Getaways(s)
            return ItemRows(rows, s.items)
        end }
end

-- what was caught in each water of the zone, and a button for the map of them (CatchMap.lua, the large window); nil
-- without shapes for this zone
local function WaterSection(key, mapID)
    if not fm.water.Of(mapID) then return nil end
    local fished = fm.water.Fished(mapID)
    return { key = key, name = Counted(L("Waters"), LF("%d fished", #fished)), detail = function()
        local rows = { { button = "Open map", click = function() fm.spots.SwitchLarge({ id = mapID }) end } }
        for _, c in ipairs(fished) do
            rows[#rows + 1] = { name = c.one.name, text = tostring(c.n), fill = c.n / fished[1].n, water = { c.one, mapID } }
        end
        return rows
    end }
end

-- The sections of an opened zone, each a line that opens, only with data: the items caught most, the waters, all
-- items, the time of day, the camp buffs, the pools and the sub-zones. A section line has no bar (it would fill nothing): what it
-- holds stands in grey behind its name. Inside, a head names the columns of the lines under it.
local function ZoneSections(z)
    local key, mapID = tostring(z.mapID), tonumber(z.mapID)
    local out, count = { TopSection(key .. "#top", z.items) }, 0 -- the items caught
    out[#out + 1] = WaterSection(key .. "#waters", mapID)
    for _, n in pairs(z.items) do count = count + n end
    if count > 0 then
        out[#out + 1] = { key = key .. "#items", name = Counted(L("All items"), tostring(count)),
            detail = function() return ItemRows({}, z.items) end }
    end
    out[#out + 1] = TimeSection(key .. "#time", mapID)
    local camps = {} -- what the camp buffs gave here, both in one section
    for _, buff in ipairs(CAMP_BUFFS) do
        local c = mapID and ((fm.db.campFishing or {})[buff[1] ] or {})[mapID]
        if c and (c.casts or 0) > 0 then camps[#camps + 1] = { name = buff[2], c = c } end
    end
    if #camps > 0 then
        out[#out + 1] = { key = key .. "#camp", name = Counted(L("Camp buffs"), tostring(#camps)), detail = function()
            local rows = {}
            for _, camp in ipairs(camps) do
                rows[#rows + 1] = { head = { camp.name, next(camp.c.items or {}) and "Count (share)" or "" } }
                rows[#rows + 1] = { note = LF("%d casts, %s caught", camp.c.casts, Percent(camp.c.catches or 0, camp.c.casts)) }
                GroupRows(rows, Grouped(camp.c.items))
            end
            return rows
        end }
    end
    local pools, names = {}, {} -- catches per pool name (Pools.lua saves the spots by zone)
    for _, spot in ipairs(mapID and (fm.db.poolSpots or {})[mapID] or {}) do
        if spot.name and fm.IsPoolName and fm.IsPoolName(spot.name) then -- older spots may carry "Fishing Bobber"
            if not pools[spot.name] then pools[spot.name] = 0; names[#names + 1] = spot.name end
            pools[spot.name] = pools[spot.name] + (spot.n or 0)
        end
    end
    if #names > 0 then
        table.sort(names, function(a, b) if pools[a] ~= pools[b] then return pools[a] > pools[b] end return a < b end)
        out[#out + 1] = { key = key .. "#pools", name = Counted(L("Pools"), tostring(#names)), detail = function()
            local rows = { { head = { "Pool", "Catches" } } }
            for _, n in ipairs(names) do
                rows[#rows + 1] = { name = n, text = tostring(pools[n]), fill = pools[names[1] ] > 0 and pools[n] / pools[names[1] ] or 0 }
            end
            return rows
        end }
    end
    local subs = {}
    for name, s in pairs((fm.db.subFishing or {})[z.mapID] or {}) do subs[#subs + 1] = SubEntry(z.mapID, name, s) end
    if #subs > 1 then -- one alone repeats the zone
        table.sort(subs, MostCasts)
        for _, sub in ipairs(subs) do sub.fill = subs[1].casts > 0 and sub.casts / subs[1].casts or 0 end
        out[#out + 1] = { key = key .. "#subs", name = Counted(L("Sub-zones"), tostring(#subs)), children = subs,
            detail = function() return { { head = { "Sub-zone", "Casts" } } } end }
    end
    return out
end

function VIEWS.zones()
    local by, list = {}, {}
    local function Zone(mapID, name)
        local z = by[mapID]
        if not z then z = { mapID = mapID, casts = 0, catches = 0, items = {} }; by[mapID] = z; list[#list + 1] = z end
        z.name = z.name or name
        return z
    end
    for key, c in pairs(fm.db.zoneStats or {}) do
        local z = Zone(c.mapID or tonumber(key) or key, c.name)
        z.casts, z.catches, z.escapes, z.items = c.casts or 0, c.catches or 0, c.escapes, c.items or {}
    end
    for _, j in ipairs(fm.JournalZones()) do
        if j.mapID then Zone(j.mapID, j.name).journal = j end
    end
    for _, z in ipairs(list) do z.name = z.name or ZoneName(z.mapID) or (L("map") .. " " .. tostring(z.mapID)) end
    table.sort(list, MostGold)
    local best = 0
    for _, z in ipairs(list) do best = math.max(best, z.journal and z.journal.goldPerHour or 0) end
    local model = { head = { "Zone", "Gold per hour" }, entries = {}, empty = "No zone has data yet." }
    local t = fm.JournalTotals()
    if t.n > 0 then
        model.top = { { Money(t.goldPerHour), "per hour" }, { Rate(t.catchesPerHour or 0), "catches / h" }, { tostring(t.n), "sessions" } }
    end
    for i, z in ipairs(list) do
        local j = z.journal
        -- the bar shows what its text says: gold per hour against the best zone; without measured time "-/h" and no bar
        model.entries[i] = { key = tostring(z.mapID), name = z.name, header = true,
            text = j and (Money(j.goldPerHour) .. "/h") or "-/h", fill = j and best > 0 and (j.goldPerHour or 0) / best or 0,
            detail = function() return ZoneRows(z, j, tonumber(z.mapID)) end,
            children = function() return ZoneSections(z) end } -- built only for an opened zone (the view is built every second)
    end
    local recent = RecentSessions()
    if #recent > 0 then model.more = { head = { "Recent sessions", "Gold per hour" }, entries = recent } end
    return model
end

function VIEWS.pools()
    local model = { head = { "Pool", "Catches" }, entries = {}, empty = "No pool fished yet (pools are found by hovering them)." }
    local pools = fm.JournalPools()
    for i, p in ipairs(pools) do
        local perPool = p.perPool and Rate(p.perPool) or "-"
        model.entries[i] = { key = p.name, name = p.name, text = tostring(p.catches), weight = p.catches,
            detail = function()
                local rows = { { tiles = { { tostring(p.catches), "catches" }, { perPool, "per pool" },
                    { p.goldPerHour and Money(p.goldPerHour) or "-", "per hour" } } } }
                if pools.open and p.perHour then
                    rows[2] = { note = LF("%s catches/h, open water %s/h", Rate(p.perHour), Money(pools.open.goldPerHour)) }
                end
                if #p.loot > 0 then
                    rows[#rows + 1] = { head = { "Loot", "Items (share)" } }
                    for _, l in ipairs(p.loot) do
                        rows[#rows + 1] = { name = ItemLabel(l.id), icon = ItemIconOf(l.id), tip = ItemTip(l.id),
                            text = ("%d (%.0f%%)"):format(l.amount, l.pct), fill = l.pct / 100 }
                    end
                end
                return rows
            end }
    end
    Fill(model.entries)
    return model
end

-- the STV Fishing Extravaganza (Extravaganza.lua): the three rare fish as an icon strip on top, then one entry per day
local GREEN_TEXT, GOLD_TEXT = "|cff33ff33", "|cffffd100"

local function WeekName(w) return date("%a %d %b %Y", w.time or 0) end

-- what a week says in its bar: the win with its time, else how far the 40 fish got
local function WeekResult(w, ex)
    local to40, toWin = ex.Spans(w)
    if w.won then return GREEN_TEXT .. (toWin and LF("Won in %s", fm.Duration(toWin)) or L("Won")) .. "|r" end
    local win = fm.extraWindow
    local _, sod = win and win.ServerNow()
    if sod and w.day == date("%Y-%m-%d", time()) and sod < win.END then -- today's event is still on: how far it is; not handed in by 4 pm means no win
        if w.at40 then return GOLD_TEXT .. (to40 and LF("40 fish in %s", fm.Duration(to40)) or L("40 fish")) .. "|r" end
        return LF("%d/%d fish", w.fish, ex.NEEDED)
    end
    return L("No win")
end

local function WeekEntry(w, ex)
    return { key = w.day, name = WeekName(w), text = WeekResult(w, ex), fill = w.won and 1 or math.min(1, w.fish / ex.NEEDED),
        detail = function()
            local to40, toWin = ex.Spans(w)
            local rows = { { tiles = { { tostring(w.fish), "Tastyfish" }, { to40 and fm.Duration(to40) or "-", "to 40 fish" },
                { toWin and fm.Duration(toWin) or "-", "to the win" } } } }
            local any = false
            for _, r in ipairs(ex.RARE) do
                local n = w.rares[r.fish] or 0
                if n > 0 then
                    if not any then rows[#rows + 1] = { head = { "Rare fish", "Caught" } }; any = true end
                    rows[#rows + 1] = { name = ItemLabel(r.fish), icon = ItemIconOf(r.fish), tip = ItemTip(r.fish), text = tostring(n), fill = 1 }
                end
            end
            if w.bought and next(w.bought) then -- what the coin of the win was spent on
                rows[#rows + 1] = { head = { "Reward", "" } }
                for id, n in pairs(w.bought) do
                    rows[#rows + 1] = { name = ItemLabel(id) .. (n > 1 and (" x" .. n) or ""), icon = ItemIconOf(id), tip = { item = id } }
                end
            end
            if (w.mace or 0) > 0 then
                rows[#rows + 1] = { name = ItemLabel(ex.MACE), icon = ItemIconOf(ex.MACE), tip = ItemTip(ex.MACE), text = tostring(w.mace), fill = 1 }
            end
            return rows
        end }
end

function VIEWS.extravaganza()
    local ex = fm.extra
    local model = { entries = {},
        empty = "No STV Fishing Extravaganza fished yet. It starts every Sunday at 2 pm server time in Stranglethorn Vale." }
    local rares = ex.Rares() -- shown as the icon strip on top
    local weeks, wins, fastest = {}, 0, nil
    for _, w in ipairs(ex.Weeks()) do -- attended: a Speckled Tastyfish was caught that day (or the win was handed in)
        if w.fish > 0 or w.won then weeks[#weeks + 1] = w end
    end
    local children = {}
    for i, w in ipairs(weeks) do
        local _, toWin = ex.Spans(w)
        if w.won then wins = wins + 1 end
        if toWin and (not fastest or toWin < fastest) then fastest = toWin end
        children[i] = WeekEntry(w, ex)
    end
    model.entries = children -- the days one under the other, no heading
    model.prizes = {}
    for i, r in ipairs(rares) do
        model.prizes[i] = { id = r.fish, reward = r.reward, name = ItemLabel(r.fish), icon = ItemIconOf(r.fish), got = r.caught > 0 or r.bag > 0 or r.done }
    end
    model.top = { { tostring(#weeks), "attended" }, { tostring(wins), "won" }, { fastest and fm.Duration(fastest) or "-", "fastest win" } }
    return model
end

-- the collector cards (Cards.lua), drawn as a grid; a card's detail: count, tier, price, zones, hours of the day
local QUESTION = "Interface/Icons/INV_Misc_QuestionMark"

local function CardDetail(c)
    if not c.tier then return { { note = L("Catch this fish once to unlock its card.") } } end
    local nextTier = fm.CardNext(c.n)
    local rows = { { tiles = { { tostring(c.n), "caught" }, { L(c.tier.name), "card" },
        { nextTier and tostring(nextTier.n - c.n) or "-", nextTier and (L("to") .. " " .. L(nextTier.name)) or "complete" } } } }
    local zones = {}
    for _, zone in pairs(fm.db.zoneStats or {}) do
        local n = zone.items and zone.items[c.id]
        if n and n > 0 then zones[#zones + 1] = { name = zone.name or "?", n = n } end
    end
    table.sort(zones, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
    local price = AveragePrice(c.id)
    if price then rows[#rows + 1] = { note = LF("Worth %s on average when caught", Money(price)) } end
    for _, row in ipairs(fm.spots.Rows(c.id)) do rows[#rows + 1] = row end -- where it was caught, with a map
    if zones[1] then rows[#rows + 1] = { head = { "Zone", "Caught" } } end
    for _, z in ipairs(zones) do rows[#rows + 1] = { name = z.name, text = tostring(z.n), fill = z.n / zones[1].n } end
    local times = fm.CatchTimes(c.id) or {}
    if times.hours then
        rows[#rows + 1] = { head = { "Share of all catches", "server clock" } }
        rows[#rows + 1] = { chart = times.hours }
    end
    if times.months then
        rows[#rows + 1] = { head = { "Share of all catches", "month" } }
        rows[#rows + 1] = { chart = times.months }
    end
    return rows
end

-- the containers as cards like the fish: the count is how many were caught (fm.FishCaught), what was inside comes
-- under the card detail. Only containers with data are here (fm.JournalContainers).
local function ContainerCards()
    local out = {}
    for _, c in ipairs(fm.JournalContainers()) do
        local n = fm.FishCaught(c.id)
        local card = { id = c.id, n = n, tier = fm.CardTier(n) }
        out[#out + 1] = { key = tostring(c.id), card = card, opens = c.opens, name = card.tier and ItemLabel(c.id) or "???",
            icon = card.tier and ItemIconOf(c.id) or QUESTION,
            detail = function()
                local rows = CardDetail(card)
                if #c.list > 0 then rows[#rows + 1] = { head = { "Inside", "Chance" } } end
                for _, item in ipairs(c.list) do
                    rows[#rows + 1] = { name = ItemLabel(item.id), icon = ItemIconOf(item.id), text = item.text,
                        fill = item.exact and item.key or 0, tip = { title = ItemLabel(item.id), item.text } }
                end
                return rows
            end }
    end
    return out
end

function VIEWS.collection()
    local cards = fm.Cards()
    local model = { cards = true, entries = {}, empty = "No fish to collect." }
    local got, silver, gold, diamond = 0, 0, 0, 0
    for i, c in ipairs(cards) do
        c.order = i
        if c.tier then got = got + 1 end
        if c.n >= 100 then silver = silver + 1 end
        if c.n >= 1000 then gold = gold + 1 end
        if c.n >= 5000 then diamond = diamond + 1 end
        model.entries[i] = { key = tostring(c.id), card = c, name = c.tier and ItemLabel(c.id) or "???",
            icon = c.tier and ItemIconOf(c.id) or QUESTION, detail = function() return CardDetail(c) end }
    end
    for _, e in ipairs(ContainerCards()) do -- the containers in the same grid
        model.entries[#model.entries + 1] = e
        e.card.order = #model.entries
    end
    table.sort(model.entries, function(a, b) -- the most caught first; the same count stays in the order of the data
        if a.card.n ~= b.card.n then return a.card.n > b.card.n end
        return a.card.order < b.card.order
    end)
    if query ~= "" then -- the search: a card not caught yet has no name to find
        local found = {}
        for _, e in ipairs(model.entries) do
            if e.card.tier and e.name:lower():find(query, 1, true) then found[#found + 1] = e end
        end
        model.entries = found
        model.empty = "Nothing found."
    end
    model.top = { { ("%d/%d"):format(got, #cards), "collected" }, { tostring(silver), "silver or better" },
        { tostring(gold), "gold or better" }, { tostring(diamond), "diamond" } }
    return model
end

--------------------------------------------------------------------
-- Drawing: one list of lines per pane
--------------------------------------------------------------------

local open, selected = {}, {} -- per view and entry key; not saved

local function Add(lines, row, indent)
    if row.chart then
        lines[#lines + 1] = { kind = "chart", cols = row.chart, indent = indent }
    elseif row.map then
        lines[#lines + 1] = { kind = "map", map = row.map, indent = indent }
    elseif row.button then
        lines[#lines + 1] = { kind = "button", name = L(row.button), click = row.click, indent = indent }
    elseif row.zones then
        lines[#lines + 1] = { kind = "zones", zones = row.zones, zone = row.zone, item = row.item, indent = indent }
    elseif row.tiles then
        local tiles = {}
        for i, tile in ipairs(row.tiles) do tiles[i] = { tile[1], L(tile[2]), tile[3] } end -- [3]: colour of the value
        lines[#lines + 1] = { kind = "values", tiles = tiles, indent = indent }
        lines[#lines + 1] = { kind = "labels", tiles = tiles, indent = indent }
    elseif row.note then
        lines[#lines + 1] = { kind = "note", name = row.note, indent = indent }
    elseif row.head then
        lines[#lines + 1] = { kind = "head", name = L(row.head[1]), text = L(row.head[2]), indent = indent }
    else
        lines[#lines + 1] = { kind = "item", name = row.name, icon = row.icon, text = row.text, fill = row.fill, tip = row.tip,
            water = row.water, indent = indent }
    end
end

-- a thin line under what an entry opened, so the next one is seen; one is enough where
-- several end at the same place.
local function Separate(lines, indent)
    if lines[#lines].kind == "sep" then lines[#lines] = nil end
    lines[#lines + 1] = { kind = "sep", indent = indent }
end

-- cards side by side, `perRow` to a line; a click opens the detail of one right under its line.
local function CardLines(lines, view, model, perRow)
    for i = 1, #model.entries, perRow do
        local line = { kind = "cards", cards = {}, clicks = {}, pick = selected[view], indent = 0 }
        local picked
        for k = i, math.min(i + perRow - 1, #model.entries) do
            local e = model.entries[k]
            line.cards[#line.cards + 1] = e
            line.clicks[#line.clicks + 1] = function()
                if selected[view] == e.key then selected[view] = nil else selected[view] = e.key end
            end
            if e.key == selected[view] then picked = e end
        end
        lines[#lines + 1] = line
        if picked then
            for _, row in ipairs(picked.detail()) do Add(lines, row, 20) end
            Separate(lines, 0)
        end
    end
end

-- Every entry is a row; opened it shows its detail and its children right under it. Cards: fish and containers
-- in one grid.
local function TableLines(view, model, perRow)
    local lines = {}
    if model.top then Add(lines, { tiles = model.top }, 0) end
    if model.prizes then lines[#lines + 1] = { kind = "prizes", items = model.prizes, indent = 0 } end
    local function Put(e, indent)
        local key = view .. ":" .. e.key
        local isOpen = open[key]
        if isOpen == nil then isOpen = e.startOpen or false end -- false once closed by a click
        lines[#lines + 1] = { kind = "entry", header = e.header, name = e.name, icon = e.icon, text = e.text, fill = e.fill,
            tip = e.tip, indent = indent, open = isOpen,
            click = function() open[key] = not isOpen end }
        if not isOpen then return end
        for _, row in ipairs(e.detail()) do Add(lines, row, indent + 20) end
        local children = e.children
        if type(children) == "function" then children = children() end -- built only when opened
        for _, child in ipairs(children or {}) do Put(child, indent + 20) end
        Separate(lines, indent)
    end
    local function List(entries, head)
        if head and #entries > 0 then Add(lines, { head = head }, 0) end
        for _, e in ipairs(entries) do Put(e, 0) end
    end
    if model.cards then
        CardLines(lines, view, model, perRow)
    else
        List(model.entries, model.head)
        if model.more then List(model.more.entries, model.more.head) end
    end
    return lines
end

-- the look of the game's Skills window, with its own templates and art: portrait frame,
-- category bars, rows with the blue bar, side tabs and the slim scroll bar. The templates' clicks act on your skills,
-- so every click is replaced here.
-- `sized`: in the art's own size (useAtlasSize in Blizzard's XML). A texture anchored at one point needs it, else its
-- missing side comes out huge.
local function Atlas(parent, atlas, layer, sub, sized)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t:SetAtlas(atlas, sized)
    return t
end

local TEMPLATES = { head = "SkillsHeaderTemplate", sub = "SkillsSubHeaderTemplate", entry = "SkillsEntryTemplate",
    button = "UIPanelButtonTemplate" }
local CARD_W, CARD_H, CARD_GAP = 76, 108, 6
local PRIZE_H = 84 -- an icon of 44 and its name under it
local HEIGHTS = { head = 28, sub = 30, entry = 30, text = 20, sep = 10, chart = 92, cards = CARD_H, prizes = PRIZE_H,
    zones = 32, button = 24, map = 0 } -- map: by the width of the window (Refresh)

local Refresh

-- the full texts of a row that are cut off
local function CutTexts(row)
    local out = {}
    local function Check(fs)
        if fs and fs.IsTruncated and fs:IsShown() and fs:IsTruncated() then out[#out + 1] = fs:GetText() end
    end
    Check(row.name); Check(row.value)
    for _, cell in ipairs(row.cells or {}) do Check(cell) end
    return out
end

local function LineTip(row)
    if row.water then
        fm.water.Point(row.water[1])
        return fm.water.Tip(row, "ANCHOR_LEFT", unpack(row.water))
    end
    local tip, cut = row.tip, CutTexts(row)
    if not tip and #cut == 0 then return end
    local GameTooltip = fm.Tooltip()
    GameTooltip:SetOwner(row, "ANCHOR_LEFT")
    if tip and tip.item then -- the game's own tooltip of an item
        GameTooltip:SetHyperlink("item:" .. tip.item)
        GameTooltip:Show()
        return
    end
    if tip then GameTooltip:SetText(tip.title, 1, 1, 1) end
    for _, line in ipairs(cut) do
        if not tip or line ~= tip.title then GameTooltip:AddLine(line, 1, 1, 1, true) end
    end
    for _, line in ipairs(tip or {}) do GameTooltip:AddLine(line, 0.8, 0.8, 0.8, true) end
    GameTooltip:Show()
end

local function Click(row)
    if row.click then row.click(); Refresh() end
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

local function DrawChart(row, cols, w)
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
            col.tick:SetText(c.tick and (GREY .. c.tick .. "|r") or "")
            col.tick:Show()
        elseif col then
            col.bar:Hide(); col.back:Hide(); col.hit:Hide(); col.tick:Hide()
        end
    end
end

-- one row of collector cards; the edge in the colour of the tier, grey while locked
local LOCKED = { 0.30, 0.30, 0.30 }

local function CardTip(card)
    local c = card.entry and card.entry.card
    if not c then return end
    local GameTooltip = fm.Tooltip()
    GameTooltip:SetOwner(card, "ANCHOR_RIGHT")
    if not c.tier then
        GameTooltip:SetText("???", 1, 1, 1)
        GameTooltip:AddLine(L("Still swimming around"), 0.8, 0.8, 0.8)
    else
        GameTooltip:SetText(card.entry.name, 1, 1, 1)
        local nextTier = fm.CardNext(c.n)
        GameTooltip:AddLine(LF("%s card, %d caught", L(c.tier.name), c.n), 0.8, 0.8, 0.8)
        GameTooltip:AddLine(nextTier and LF("%s at %d", L(nextTier.name), nextTier.n) or L("Complete"), 0.8, 0.8, 0.8)
        local head, cook
        if fm.CookLines then head, cook = fm.CookLines(c.id) end -- (an "and" would keep only the first value)
        if head then -- what cooking it would bring
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(head, 1, 0.82, 0)
            for _, row in ipairs(cook) do GameTooltip:AddDoubleLine(row[1], row[2], 1, 1, 1, 1, 1, 1) end
        end
    end
    GameTooltip:Show()
end

local function MakeCard(row)
    local card = CreateFrame("Button", nil, row)
    card:SetSize(CARD_W, CARD_H)
    card.edge = card:CreateTexture(nil, "BACKGROUND", nil, 0)
    card.edge:SetAllPoints()
    card.bg = card:CreateTexture(nil, "BACKGROUND", nil, 1)
    card.bg:SetPoint("TOPLEFT", 2, -2)
    card.bg:SetPoint("BOTTOMRIGHT", -2, 2)
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(40, 40)
    card.icon:SetPoint("TOP", 0, -8)
    card.tier = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    card.tier:SetPoint("TOP", 0, -51)
    card.name = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.name:SetPoint("TOP", 0, -64)
    card.name:SetSize(CARD_W - 8, 24)
    card.name:SetWordWrap(true)
    card.name:SetMaxLines(2)
    card.count = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.count:SetPoint("BOTTOM", 0, 6)
    card:SetScript("OnClick", function(self) if self.click then self.click(); Refresh() end end)
    card:SetScript("OnEnter", CardTip)
    card:SetScript("OnLeave", function() fm.HideTooltip() end)
    return card
end

local function DrawCards(row, line)
    for i = 1, math.max(#line.cards, #row.cards) do
        local card, e = row.cards[i], line.cards[i]
        if e and not card then card = MakeCard(row); row.cards[i] = card end
        if e then
            local c = e.card
            local color = c.tier and c.tier.color or LOCKED
            card.entry, card.click = e, line.clicks[i]
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", row, "TOPLEFT", (i - 1) * (CARD_W + CARD_GAP), 0)
            card.edge:SetColorTexture(color[1], color[2], color[3], 1)
            local light = e.key == line.pick and 0.22 or 0.08 -- the picked one is lighter
            card.bg:SetColorTexture(light, light, light, 0.95)
            card.icon:SetTexture(e.icon)
            card.icon:SetDesaturated(not c.tier)
            card.icon:SetAlpha(c.tier and 1 or 0.5)
            local hex = ("|cff%02x%02x%02x"):format(color[1] * 255, color[2] * 255, color[3] * 255)
            card.tier:SetText(hex .. (c.tier and L(c.tier.name) or L("Locked")) .. "|r")
            card.name:SetText(c.tier and e.name or (GREY .. e.name .. "|r"))
            local nextTier = fm.CardNext(c.n)
            card.count:SetText(not c.tier and "" or nextTier and ("%d/%d"):format(c.n, nextTier.n) or (GOLD .. c.n .. "|r"))
            card:Show()
        elseif card then
            card:Hide()
        end
    end
end

-- a strip of item icons, grey until the item is had (the rare fish of the extravaganza), one third of the width each
local function MakePrize(row)
    local b = CreateFrame("Button", nil, row)
    b:SetSize(44, 44)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetPoint("TOPLEFT", -2, 2); b.border:SetPoint("BOTTOMRIGHT", 2, -2)
    b.border:SetColorTexture(0.95, 0.72, 0.12, 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.name:SetPoint("TOP", b, "BOTTOM", 0, -6)
    b.name:SetWordWrap(true)
    b.name:SetMaxLines(2)
    b:SetScript("OnEnter", function(self) fm.extra.ShowRareTip(self, self.id, self.reward) end)
    b:SetScript("OnLeave", function() fm.extra.HideRareTip() end)
    return b
end

local function DrawPrizes(row, line, w)
    local third = w / #line.items
    for i = 1, math.max(#line.items, #row.prizes) do
        local b, p = row.prizes[i], line.items[i]
        if p and not b then b = MakePrize(row); row.prizes[i] = b end
        if p then
            b.id, b.reward = p.id, p.reward
            b:ClearAllPoints()
            b:SetPoint("TOP", row, "TOPLEFT", (i - 0.5) * third, -6)
            b.icon:SetTexture(p.icon)
            b.icon:SetDesaturated(not p.got)
            b.icon:SetAlpha(p.got and 1 or 0.5)
            b.border:SetShown(p.got)
            b.name:SetWidth(third - 8)
            b.name:SetText(p.got and p.name or (GREY .. p.name .. "|r"))
            b:Show()
        elseif b then
            b:Hide()
        end
    end
end

local function MakeLine(pane, class)
    local template = TEMPLATES[class]
    local row = CreateFrame(template and "Button" or "Frame", nil, pane, template)
    row:SetHeight(HEIGHTS[class])
    row.class = class
    if class == "cards" then
        row.cards = {}
        return row
    end
    if class == "prizes" then
        row.prizes = {}
        return row
    end
    if class == "map" then
        fm.spots.MakeMap(row)
        return row
    end
    if class == "zones" then -- the zone of the map, in the game's dropdown
        row.zones = {}
        row.drop = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
        row.drop:SetPoint("LEFT")
        row.drop:SetupMenu(function(_, root)
            for _, z in ipairs(row.zones) do
                root:CreateRadio(z.text, function() return z.key == row.zone.key end, -- by the id: the tables are new with every draw
                    function() z.pick(); Refresh() end, z.key)
            end
        end)
        return row
    end
    if class == "chart" then
        row.columns = {}
        row.top = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.top:SetPoint("TOPLEFT", 0, -10)
        return row
    end
    if class == "sep" then -- the fading line of the character window
        row.line = Atlas(row, "UI-Character-Info-ScrollLine", "ARTWORK", 0, true)
        row.line:SetPoint("CENTER")
        return row
    end
    local function Text(parent, font)
        local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
        fs:SetWordWrap(false)
        return fs
    end
    if class == "text" then
        row:EnableMouse(true)
        row.name = Text(row)
        row.cells = { Text(row), Text(row), Text(row) } -- the tiles
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.line = Atlas(row, "UI-Character-Info-ScrollLine", "ARTWORK", 0, true)
        row.line:SetPoint("BOTTOM", 0, -3)
        row:SetScript("OnEnter", LineTip)
        row:SetScript("OnLeave", function() fm.HideTooltip() end)
        return row
    end
    row:SetScript("OnClick", Click)
    if class == "button" then return row end
    if class == "head" then
        row.name = row.Name
        row.value = Text(row, "GameFontNormal")
        row.value:SetPoint("RIGHT", -10, 0)
        row.StateIcon:Hide() -- the categories here do not fold
        fm.StretchArt(row, row.value)
    else
        row.name, row.bar = row.Content.Name, row.Content.SkillsBar
        row.icon = row.Content:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(20, 20)
        row.IsSelected = function(self) return self.marked end -- the template's highlight asks for this
        if class == "sub" then row.ToggleCollapseButton:SetScript("OnClick", function() Click(row) end) end
    end
    row:HookScript("OnEnter", LineTip)
    row:HookScript("OnLeave", function()
        if row.water then fm.water.Point(nil) end
        fm.HideTooltip()
    end)
    return row
end

local function Cell(fs, x, width, justify, text)
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", x, 0)
    fs:SetWidth(width)
    fs:SetJustifyH(justify)
    fs:SetText(text or "")
    fs:Show()
end

-- Which kind of row a line needs.
local function Class(line)
    if line.kind == "head" then return "head" end
    if line.kind == "sep" or line.kind == "chart" or line.kind == "cards" or line.kind == "prizes"
        or line.kind == "map" or line.kind == "zones" or line.kind == "button" then return line.kind end
    if line.kind == "entry" or line.kind == "item" then return line.open ~= nil and "sub" or "entry" end
    return "text"
end

local function DrawText(row, line, w)
    local kind = line.kind
    row.name:Hide()
    row.bg:Hide()
    row.line:Hide()
    for _, cell in ipairs(row.cells) do cell:Hide() end
    if kind == "values" or kind == "labels" then -- a strip of three tiles over two lines
        local third = w / 3
        for i, cell in ipairs(row.cells) do
            local tile = line.tiles[i]
            if tile then
                Cell(cell, (i - 1) * third + 2, third - 4, "CENTER",
                    kind == "values" and ((tile[3] or GOLD) .. tile[1] .. "|r") or (GREY .. tile[2] .. "|r"))
            end
        end
        if kind == "values" then
            row.bg:ClearAllPoints()
            row.bg:SetPoint("TOPLEFT", 0, -1)
            row.bg:SetSize(w, 2 * HEIGHTS.text - 2)
            row.bg:SetColorTexture(1, 1, 1, 0.06)
            row.bg:Show()
        end
    else
        Cell(row.name, 2, w - 4, "LEFT", GREY .. (line.name or "") .. "|r")
    end
end

local function DrawZones(row, line, w)
    row.zones, row.zone = line.zones, line.zone
    row.drop:SetWidth(w)
    local shown = { line.item, line.zone.key } -- the item too: a pick is kept for the one the menu was made for
    for _, z in ipairs(line.zones) do shown[#shown + 1] = z.text end
    shown = table.concat(shown, "|")
    if shown ~= row.menu then row.menu = shown; row.drop:GenerateMenu() end -- not every second: it may be open
end

local function DrawLine(row, line, width)
    local w = width - line.indent
    row.click, row.tip, row.open, row.water = line.click, line.tip, line.open, line.water
    row.marked = line.water and fm.water.IsPointed(line.water[1])
    if row.class == "text" then return DrawText(row, line, w) end
    if row.class == "sep" then row.line:SetWidth(w) return end
    if row.class == "chart" then return DrawChart(row, line.cols, w) end
    if row.class == "button" then
        row:SetWidth(140)
        row:SetText(line.name)
        return
    end
    if row.class == "map" then return fm.spots.DrawMap(row, line.map, w) end
    if row.class == "zones" then return DrawZones(row, line, w) end
    if row.class == "cards" then return DrawCards(row, line) end
    if row.class == "prizes" then return DrawPrizes(row, line, w) end
    if row.class == "head" then
        row.value:SetText(line.text or "")
        row.value:Show()
        Cell(row.name, 10, math.max(20, w - 100), "LEFT", line.name)
        return
    end
    local x, right = 2, 6
    if row.class == "sub" then
        local button = row.ToggleCollapseButton
        button:SetNormalAtlas(line.open and "campaign_headericon_open" or "campaign_headericon_closed")
        button:SetPushedAtlas(line.open and "campaign_headericon_openpressed" or "campaign_headericon_closedpressed")
        x = 26
    end
    local barWidth = math.min(160, math.floor(w * 0.45))
    if line.text then
        local part = math.min(1, math.max(0, line.fill or 0))
        row.bar:Show()
        row.bar:SetWidth(barWidth)
        -- from the known width, not SetFillPercent: a bar just created may not report its width yet
        row.bar.Fill:SetShown(part > 0) -- a width of 0 would draw the whole art
        if part > 0 then
            row.bar:SetFillWidth(part * (barWidth - 12))
            row.bar.Fill:SetTexCoord(0, part, 1, 0)
        end
        row.bar:SetText(line.text)
        right = barWidth + 13
    else
        row.bar:Hide()
    end
    if line.icon then
        row.icon:ClearAllPoints()
        row.icon:SetPoint("LEFT", x, 0)
        row.icon:SetTexture(line.icon)
        row.icon:Show()
        x = x + 24
    else
        row.icon:Hide()
    end
    Cell(row.name, x, math.max(20, w - right - x), "LEFT", line.name)
    row:RefreshHighlightVisuals()
end

local function Height(line)
    return HEIGHTS[Class(line)]
end

local function Gap(line)
    return Class(line) == "text" and 0 or 3
end

-- pane.offset: how far the list is scrolled, in pixels. It moves line by line; `fine`: by FINE pixels (under an open card
-- lies the tall map, a step of whole lines would jump over it).
local FINE, LINES = 40, 3 -- per turn of the wheel

local function DrawPane(pane, lines, width, height, fine)
    local tops, total = {}, 0
    for i, line in ipairs(lines) do
        tops[i] = total
        total = total + Height(line) + Gap(line)
    end
    if fine then
        pane.max = math.max(0, total - height)
    else -- the furthest the list scrolls: the last lines that still fit together
        local last, used = #lines, 0
        while last > 0 and used + Height(lines[last]) <= height do
            used = used + Height(lines[last]) + Gap(lines[last])
            last = last - 1
        end
        pane.max = last > 0 and (tops[last + 1] or tops[last]) or 0
    end
    pane.offset = math.max(0, math.min(pane.offset, pane.max))
    pane.rows, pane.tops, pane.fine = {}, tops, fine
    local taken = {}
    for i, line in ipairs(lines) do
        local y = tops[i] - pane.offset
        if y >= height then break end -- a line that only reaches in is cut by the pane, so no empty strip is left under the cards
        if y + Height(line) > 0 then
            local class = Class(line)
            local pool = pane.pool[class]
            taken[class] = (taken[class] or 0) + 1
            local row = pool[taken[class]]
            if not row then row = MakeLine(pane, class); pool[taken[class]] = row end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", pane, "TOPLEFT", line.indent, -y)
            row:SetWidth(width - line.indent)
            DrawLine(row, line, width)
            row:Show()
            pane.rows[#pane.rows + 1] = row
        end
    end
    -- only the rows not used now are hidden: hiding the one under the mouse would blink its tooltip every second
    for class, pool in pairs(pane.pool) do
        for i = (taken[class] or 0) + 1, #pool do pool[i]:Hide() end
    end
    local bar = pane.scroll
    bar:SetShown(pane.max > 0)
    if pane.max > 0 and bar.SetVisibleExtentPercentage then
        pane.syncing = true -- setting the bar reports a scroll of its own
        bar:SetVisibleExtentPercentage(height / total)
        bar:SetPanExtentPercentage(math.min(1, FINE / pane.max))
        bar:SetScrollPercentage(pane.offset / pane.max)
        pane.syncing = false
    end
end

-- The number of the line whose top is nearest to this offset.
local function TopLine(pane, offset)
    for i, top in ipairs(pane.tops or {}) do
        if (pane.tops[i + 1] or math.huge) - offset > (offset - top) then return i end
    end
    return 1
end

local function ScrollLines(pane, line)
    local tops = pane.tops or {}
    pane.offset = tops[math.max(1, math.min(line, #tops))] or 0
end

Refresh = function()
    if not frame or not frame:IsShown() then return end
    local view = View()
    for _, def in ipairs(TABS) do
        if def.key == view then frame:SetTitle(L("Journal") .. " - " .. L(def.name)) end
    end
    local pane, page = frame.panes[1], frame.skill
    -- the same fixed height as the settings window; more than fits scrolls
    local height = fm.SideHeight(frame:GetParent())
    frame:SetHeight(height)
    page:SetShown(view == "skill")
    pane:SetShown(view ~= "skill")
    if view == "skill" then
        pane.scroll:Hide()
        frame.search:Hide()
        frame.empty:Hide()
        page:SetSize(frame.width, height - HEAD_TOP - PAD)
        fm.check.Draw()
        frame.PlaceTabs()
        return
    end
    local model = VIEWS[view]()
    local width = frame.width - 2 * PAD - SCROLL_W
    local perRow = math.max(1, math.floor((width + CARD_GAP) / (CARD_W + CARD_GAP)))
    HEIGHTS.map = fm.spots.Height(width - 20) -- 20: the indent of a card's detail
    local lines = TableLines(view, model, perRow)
    local top = HEAD_TOP + (view == "collection" and SEARCH_H or 0)
    local avail = height - top - PAD
    pane:ClearAllPoints()
    pane:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -top)
    pane:SetSize(width, avail)
    frame.search:SetShown(view == "collection")
    frame.empty:ClearAllPoints()
    frame.empty:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -top)
    DrawPane(pane, lines, width, avail, view == "collection" and selected[view] ~= nil)
    frame.empty:SetText(GREY .. L(model.empty) .. "|r")
    frame.empty:SetShown(#model.entries == 0)
    frame.PlaceTabs()
end

-- the water under the mouse on the map: its line in the list lights up
fm.water.onPoint = function()
    for _, row in ipairs(frame and frame.panes[1].rows or {}) do
        if row.water then
            row.marked = fm.water.IsPointed(row.water[1])
            row:RefreshHighlightVisuals()
        end
    end
end

local function MakePane(x)
    local pane = CreateFrame("Frame", nil, frame)
    pane:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -HEAD_TOP)
    pane.rows, pane.offset = {}, 0
    pane.pool = { head = {}, sub = {}, entry = {}, text = {}, sep = {}, chart = {}, cards = {}, prizes = {}, map = {}, button = {}, zones = {} }
    if pane.SetClipsChildren then pane:SetClipsChildren(true) end
    local bar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar") -- not in the pane: it would be cut with the lines
    bar:SetPoint("TOPLEFT", pane, "TOPRIGHT", 5, -2)
    bar:SetPoint("BOTTOMLEFT", pane, "BOTTOMRIGHT", 5, 4)
    if ScrollBarMixin then
        bar:RegisterCallback(ScrollBarMixin.Event.OnScroll, function(_, percent)
            if pane.syncing then return end
            pane.offset = math.floor(percent * (pane.max or 0) + 0.5)
            if not pane.fine then ScrollLines(pane, TopLine(pane, pane.offset)) end
            Refresh()
        end, pane)
    end
    pane.scroll = bar
    pane:EnableMouseWheel(true)
    pane:SetScript("OnMouseWheel", function(self, delta)
        if self.fine then self.offset = self.offset - delta * FINE else ScrollLines(self, TopLine(self, self.offset) - delta * LINES) end
        Refresh()
    end)
    return pane
end

local function ScrollToTop()
    for _, pane in ipairs(frame.panes) do pane.offset = 0 end
end

local function Build(panel)
    local tabs = {}
    for _, def in ipairs(TABS) do
        tabs[#tabs + 1] = { key = def.key, name = L(def.name), icon = def.item and fm.ItemIcon(def.item) or def.icon }
    end
    frame = fm.flyout.Create({
        name = "PylosFishingJournal", title = L("Journal"), panel = panel, tabs = tabs,
        selected = View,
        onTab = function(key)
            fm.db.journalView = key
            ScrollToTop()
            Refresh()
        end,
        onShow = function() Refresh() end,
    })
    frame.empty = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.empty:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -HEAD_TOP)
    local search = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    search:SetHeight(20)
    search:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD + 6, -(HEAD_TOP + 3))
    search:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(PAD + SCROLL_W), -(HEAD_TOP + 3))
    search:SetAutoFocus(false)
    search:SetMaxLetters(40)
    local hint = search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", search, "LEFT", 2, 0)
    hint:SetText(L("Search"))
    search:SetScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        hint:SetShown(text == "")
        local new = text:lower():match("^%s*(.-)%s*$")
        if new == query then return end -- also reported when nothing changed: the list stays where it is
        query = new
        ScrollToTop()
        Refresh()
    end)
    search:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    frame.search = search
    frame.panes = { MakePane(PAD) }
    frame.skill = CreateFrame("Frame", nil, frame)
    frame.skill:SetPoint("TOPLEFT", 0, -HEAD_TOP)
    frame.skill:Hide()
    fm.check.Build(frame.skill)
    panel:HookScript("OnSizeChanged", Refresh) -- grows and shrinks with the fish window
    local since = 0
    frame:SetScript("OnUpdate", function(_, elapsed) -- the running session changes every second
        since = since + elapsed
        if since >= 1 then since = 0; Refresh() end
    end)
end

function fm.ToggleJournal()
    if not fm.PanelFrame or not fm.PanelFrame() then return end
    if not frame then Build(fm.PanelFrame()) end
    if not frame:IsShown() then fm.db.journalView = "collection"; ScrollToTop() end -- it opens on the collection
    frame:SetShown(not frame:IsShown())
end

-- The skill check of the water you stand at; a second time closes it (the zone block, Zone.lua).
function fm.OpenSkillCheck()
    if not frame then Build(fm.PanelFrame()) end
    local open = frame:IsShown()
    if open and View() == "skill" and not fm.check.place then frame:Hide() return end
    fm.db.journalView, fm.check.place = "skill", nil
    ScrollToTop()
    if open then Refresh() else frame:Show() end
end

-- What is open in the journal, to have it again after a reload (Flyout.lua); nil while it is closed.
function fm.JournalState()
    if not (frame and frame:IsShown()) then return nil end
    return { view = View(), offset = frame.panes[1].offset, open = open, selected = selected, search = frame.search:GetText(),
        place = fm.check.place, spot = fm.flyout.Spot(frame) }
end

function fm.ReopenJournal(state)
    if not frame then Build(fm.PanelFrame()) end
    fm.db.journalView, fm.check.place = state.view, state.place
    open, selected = state.open or {}, state.selected or {}
    if (state.search or "") ~= "" then frame.search:SetText(state.search) end
    frame.panes[1].offset = state.offset or 0
    fm.flyout.SetSpot(frame, state.spot)
    frame:Show()
end

function fm.JournalFrame() return frame end
