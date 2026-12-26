-- Pool places on the world map, the minimap and the journal's map: the known ones (PoolPlaces.lua), grey until you fished there, and the
-- saved spots. Schools share their places, so one icon stands for all pools there; its rim has the colour of the trunk they can hold.
-- Own frames on the map canvas: Blizzard's pin classes taint in Forever.

local _, fm = ...
local L, LF = fm.L, fm.LF

fm.poolMap = {}
local CLUSTER_YARDS = 15 -- spots of different pools this close are one icon: schools share their places
local GAP = 1 -- pixels between two icons
local BUNDLE = 16 -- pixels: the icon of several places is at least so big
local NUMBER_ROOM = 24    -- beside an icon
local layer, pins, hooked = nil, {}, false

local TRUNKS = { { 20708, 1, 1, 1 }, { 21113, 0.12, 1, 0 }, { 21150, 0.2, 0.55, 1 }, { 21228, 0.75, 0.35, 1 } } -- the trunk of a tier, its colour

-- in the order of the letters in fm.poolKinds (PoolPlaces.lua): name, a word of the German names (the first that fits counts), fish
local KINDS = { { "Oily Blackmouth School", "schwarzmaul", 6358 }, { "Firefin Snapper School", "feuerflossen", 6359 },
    { "Stonescale Eel Swarm", "steinschuppenaal", 13422 }, { "Sagefish School", "^weisenfisch", 21071 }, { "Greater Sagefish School", "weisenfisch", 21153 },
    { "School of Deviate Fish", "deviat", 6522 }, { "School of Tastyfish", "leckerfisch", 19807 }, { "Floating Wreckage", "wrack" },
    { "Floating Debris", "trümmer" }, { "Oil Spill", "lfleck", 6359 }, { "Patch of Elemental Water", "elementarwasser" },
    { "School of Whimsyfin", nil, 251524 } } -- new in Forever: only from what was fished
local TOURNAMENT = 19807 -- Speckled Tastyfish: its schools are there only during the fishing tournament

local TIER = {}
for tier, trunk in ipairs(TRUNKS) do TIER[trunk[1]] = tier end

-- Once: the trunks of the catch log (up to 1.2.0 one line per item: 8 map, 12 and 13 place of the bobber, 17 item, 55 pool name), each to
-- the spot of its pool.
local FULL, SAME = 56, 10 -- fields of a line that knows its pool; yards
fm.OnLogin(function()
    local db = fm.db
    if db.trunksFromLog then return end
    db.trunksFromLog = true
    for _, line in ipairs(db.catchLog or {}) do
        local f = {}
        for piece in (line .. "|"):gmatch("([^|]*)|") do f[#f + 1] = piece end
        local mapID, x, y, id = tonumber(f[8]), tonumber(f[12]), tonumber(f[13]), tonumber(f[17])
        if #f == FULL and mapID and x and y and TIER[id] then
            local w, h = fm.MapYards(mapID)
            local best, near = nil, SAME * SAME
            for _, spot in ipairs(db.poolSpots[mapID] or {}) do
                local dx, dy = (spot.x - x / 1000) * (w or 1000), (spot.y - y / 1000) * (h or 1000)
                if spot.name == f[FULL - 1] and dx * dx + dy * dy <= near then best, near = spot, dx * dx + dy * dy end
            end
            if best then
                best.trunks = best.trunks or {}
                best.trunks[id] = (best.trunks[id] or 0) + 1
            end
        end
    end
end)

-- the pool fished most first
local function SortNames(c)
    table.sort(c.names, function(p, q)
        if c.pools[p].n ~= c.pools[q].n then return c.pools[p].n > c.pools[q].n end
        return p < q
    end)
end

-- { x, y, pools = { [name] = { n = catches, visits } }, names = sorted, none: not fished yet, kinds = letters of the pools that can appear
-- there, tier = the trunk in its pools, 1 to 4 }
local function Clusters(mapID)
    local w, h = nil, nil
    if fm.MapYards then w, h = fm.MapYards(mapID) end -- map size in yards; unknown: 1000
    if not w then w, h = 1000, 1000 end
    local out, shown, known = {}, {}, fm.poolPlaces[mapID] or {}
    for i = 1, #known, 2 do out[#out + 1] = { x = known[i] / 1e5, y = known[i + 1] / 1e5, pools = {}, names = {} } end
    local tiers = fm.poolTiers[mapID]
    for i, c in ipairs(out) do c.tier = tiers and tonumber(tiers:sub(i, i)) or 0 end
    local n = 0
    for letters in (fm.poolKinds[mapID] or ""):gmatch("%S+") do n = n + 1; out[n].kinds = letters end
    local count = #out
    for _, spot in ipairs(fm.db.poolSpots and fm.db.poolSpots[mapID] or {}) do
        if spot.name and fm.IsPoolName and fm.IsPoolName(spot.name) then
            local c, best = nil, CLUSTER_YARDS * CLUSTER_YARDS
            for _, other in ipairs(out) do
                local dx, dy = (other.x - spot.x) * w, (other.y - spot.y) * h
                if dx * dx + dy * dy <= best then c, best = other, dx * dx + dy * dy end
            end
            if not c then c = { x = spot.x, y = spot.y, pools = {}, names = {} }
                local near = math.huge
                for i = 1, count do -- a new place in a known zone: as the next one that has a trunk
                    local dx, dy = (out[i].x - c.x) * w, (out[i].y - c.y) * h
                    if out[i].tier > 0 and dx * dx + dy * dy < near then near, c.tier = dx * dx + dy * dy, out[i].tier end
                end
                out[#out + 1] = c
            end
            for id, n in pairs(spot.trunks or {}) do -- what came out of it is surer than any list
                c.caught = c.caught or {}
                c.caught[id] = (c.caught[id] or 0) + n
            end
            local p = c.pools[spot.name]
            if not p then p = { n = 0, visits = 0 }; c.pools[spot.name] = p; c.names[#c.names + 1] = spot.name end
            p.n, p.visits = p.n + (spot.n or 0), p.visits + (spot.visits or 0)
        end
    end
    for _, c in ipairs(out) do
        local most = 0
        for id, n in pairs(c.caught or {}) do
            if n > most or n == most and TIER[id] > c.tier then c.tier, most = TIER[id], n end
        end
        if c.names[1] or fm.db.poolKnown then shown[#shown + 1] = c end
        SortNames(c)
    end
    return shown
end
fm.poolMap.Clusters = Clusters

local kindsOf = {} -- [letters] = the answer
local function KindsOf(letters)
    local out = kindsOf[letters or ""]
    if out then return out end
    out = {}
    for letter in (letters or ""):gmatch("%a") do out[#out + 1] = KINDS[letter:byte() - 96] end
    kindsOf[letters or ""] = out
    return out
end

local function KindOf(name)
    local low, found = name:lower(), nil
    for _, kind in ipairs(KINDS) do if name == kind[1] then found = kind end end
    for _, kind in ipairs(KINDS) do found = found or kind[2] and low:find(kind[2]) and kind end
    return found
end

function fm.poolMap.Tournament(name)
    local kind = KindOf(name)
    return kind ~= nil and kind[3] == TOURNAMENT
end

-- { [kind] = true }
local function Fished(c)
    local out = {}
    for name in pairs(c.pools) do
        local found = KindOf(name)
        if found then out[found] = true end
    end
    return out
end

-- the fish and trunks out of the pools of a place: out[id] = true
local function Held(c, out)
    if TRUNKS[c.tier] then out[TRUNKS[c.tier][1]] = true end
    for id in pairs(c.caught or {}) do out[id] = true end
    for _, kind in ipairs(KindsOf(c.kinds)) do if kind[3] then out[kind[3]] = true end end
    for kind in pairs(Fished(c)) do if kind[3] then out[kind[3]] = true end end
    return out
end

-- the same for all places a map shows
function fm.poolMap.Held(mapID, out)
    if not fm.db.poolMap then return end
    for _, c in ipairs(Clusters(mapID)) do Held(c, out) end
end

-- the place nearest to the middle, so not on land
local function Middle(g, width, height)
    local x, y, near = 0, 0, math.huge
    for _, c in ipairs(g) do x, y = x + c.x * width / #g, y + c.y * height / #g end
    for _, c in ipairs(g) do
        local dx, dy = c.x * width - x, c.y * height - y
        if dx * dx + dy * dy < near then near, g.x, g.y = dx * dx + dy * dy, c.x, c.y end
    end
end

-- Places whose icons would come closer than GAP pixels in one group, until none do; one place has an icon of `size`, several one of `big`.
local function Groups(clusters, width, height, size, big)
    local groups = {}
    for i, c in ipairs(clusters) do groups[i] = { c, x = c.x, y = c.y } end
    local merged
    repeat
        merged = false
        for i = #groups, 1, -1 do
            local g, to, best = groups[i], nil, 1
            for _, other in ipairs(groups) do
                if other ~= g then
                    local dx, dy = (g.x - other.x) * width, (g.y - other.y) * height
                    local reach = ((g[2] and big or size) + (other[2] and big or size)) / 2 + GAP
                    local far = (dx * dx + dy * dy) / (reach * reach)
                    if far < best then to, best = other, far end
                end
            end
            if to then
                for _, c in ipairs(g) do to[#to + 1] = c end
                Middle(to, width, height)
                table.remove(groups, i)
                merged = true
            end
        end
    until not merged
    return groups
end

-- As Clusters, with count = how many places, new = how many not fished yet, tiers = the trunks there; tier only when there is but one.
local function Bundles(clusters, width, height, size, big)
    local out = {}
    for i, g in ipairs(Groups(clusters, width, height, size, big)) do
        if #g == 1 then
            out[i] = g[1]
        else
            local b = { x = g.x, y = g.y, pools = {}, names = {}, kinds = "", count = #g, new = 0, tiers = {} }
            local seen = {}
            for _, c in ipairs(g) do
                if not c.names[1] then b.new = b.new + 1 end
                for _, name in ipairs(c.names) do
                    local p = b.pools[name]
                    if not p then p = { n = 0, visits = 0 }; b.pools[name] = p; b.names[#b.names + 1] = name end
                    p.n, p.visits = p.n + c.pools[name].n, p.visits + c.pools[name].visits
                end
                for letter in (c.kinds or ""):gmatch("%a") do
                    if not b.kinds:find(letter, 1, true) then b.kinds = b.kinds .. letter end
                end
                if TRUNKS[c.tier] and not seen[c.tier] then seen[c.tier] = true; b.tiers[#b.tiers + 1] = c.tier end
            end
            table.sort(b.tiers)
            SortNames(b)
            b.tier = #b.tiers == 1 and b.tiers[1] or 0
            out[i] = b
        end
    end
    return out
end

-- The places of a session: { x, y, casts, count = how many when several, open, pools, items }.
local function Fishings(places, width, height, big)
    local out = {}
    local function Add(to, items) for id, n in pairs(items or {}) do to[id] = (to[id] or 0) + n end end
    for i, g in ipairs(Groups(places, width, height, big, big)) do
        local b = { x = g.x, y = g.y, casts = 0, count = g[2] and #g or nil, open = {}, pools = {}, items = {} }
        for _, p in ipairs(g) do
            b.casts = b.casts + p.casts
            Add(b.open, p.open)
            Add(b.items, p.items)
            for name, items in pairs(p.pools or {}) do
                b.pools[name] = b.pools[name] or {}
                Add(b.pools[name], items)
            end
        end
        out[i] = b
    end
    return out
end

-- Where a session was attacked: { x, y, attacks = how often }, each beside the icons already there, as one is mostly attacked where one fishes.
local function Attacks(list, icons, width, height, size, big)
    local out = {}
    for i, g in ipairs(Groups(list, width, height, size, size)) do
        local x, y, reach, n = g.x * width, g.y * height, (size + big) / 2 + GAP, 0
        for _, a in ipairs(g) do n = n + a.n end
        local function Hit(px, py)
            for _, c in ipairs(icons) do
                local dx, dy = px - c.x * width, py - c.y * height
                if dx * dx + dy * dy < (reach - 0.5) ^ 2 then return c, dx, dy end
            end
        end
        local under, dx, dy = Hit(x, y)
        if under then
            local from = dx == 0 and dy == 0 and -math.pi / 4 or math.atan2(dy, dx) -- without a side of its own: top right
            for turn = 0, 7 do
                local angle = from + turn * math.pi / 4
                local px, py = under.x * width + math.cos(angle) * reach, under.y * height + math.sin(angle) * reach
                if turn == 0 then x, y = px, py end
                if not Hit(px, py) then x, y = px, py break end
            end
        end
        out[i] = { x = x / width, y = y / height, attacks = n }
        icons[#icons + 1] = out[i]
    end
    return icons
end

-- [fish] = at how many places its pools can appear. Second value true: a zone without known places, only those fished so far.
local fishOf = {} -- [the kinds of a zone] = the answer
function fm.poolMap.Fish(mapID)
    local all = fm.poolKinds[mapID]
    if fishOf[all] then return fishOf[all], false end
    local out = {}
    local function Add(kinds)
        local seen = {}
        for _, kind in ipairs(kinds) do
            local fish = kind[3]
            if fish and not seen[fish] then seen[fish], out[fish] = true, (out[fish] or 0) + 1 end
        end
    end
    if all then
        for letters in all:gmatch("%S+") do Add(KindsOf(letters)) end
        fishOf[all] = out
        return out, false
    end
    for _, c in ipairs(Clusters(mapID)) do
        local kinds = {}
        for kind in pairs(Fished(c)) do kinds[#kinds + 1] = kind end
        Add(kinds)
    end
    return out, true
end

local function FishingTip(tip, c)
    tip:SetText(c.casts == 1 and L("1 cast") or LF("%d casts", c.casts), 1, 0.82, 0)
    if c.count then tip:AddLine(LF("%d places", c.count), 0.6, 0.6, 0.6) end
    local any = false
    local function Items(head, items)
        local ids = {}
        for id in pairs(items) do ids[#ids + 1] = id end
        if not ids[1] then return end
        any = true
        table.sort(ids, function(a, b) if items[a] ~= items[b] then return items[a] > items[b] end return a < b end)
        tip:AddLine(head, 1, 0.82, 0)
        for _, id in ipairs(ids) do tip:AddDoubleLine(fm.water.Item(id), tostring(items[id]), 1, 1, 1, 1, 1, 1) end
    end
    Items(L("Open water"), c.open)
    local names = {}
    for name in pairs(c.pools) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do Items(name, c.pools[name]) end
    Items(L("Not known if from a pool"), c.items)
    if not any then tip:AddLine(L("Nothing caught"), 0.6, 0.6, 0.6) end
    tip:Show()
end

local PICTURES = "Interface/AddOns/PylosFishing/Media/"
local function Picture(pin, name)
    if pin.picture == name then return end
    pin.picture = name
    for _, texture in ipairs({ pin.icon, pin.glow }) do texture:SetTexture(PICTURES .. name .. ".blp", nil, nil, "TRILINEAR") end
end

local function Pin(parent)
    local pin = CreateFrame("Button", nil, parent)
    pin.ground = parent
    -- a picture of its own (tools/make_pool_icon.lua), readable down to 8 px
    pin.icon = pin:CreateTexture(nil, "ARTWORK")
    pin.icon:SetAllPoints()
    pin.rim = pin:CreateTexture(nil, "OVERLAY", nil, -1) -- in the colour of the trunk
    pin.rim:SetAllPoints()
    pin.rim:SetTexture(PICTURES .. "poolrim.blp", nil, nil, "TRILINEAR")
    pin.glow = pin:CreateTexture(nil, "OVERLAY") -- the same disc, added on top while the mouse is over it
    pin.glow:SetAllPoints()
    pin.glow:SetBlendMode("ADD")
    pin.glow:SetAlpha(0.35)
    pin.glow:Hide()
    function pin.Tip(tip) -- tip: one that stays open, placed by who asks for it
        local c = pin.cluster
        if not c then return end
        local GameTooltip = tip or fm.Tooltip()
        GameTooltip:SetOwner(tip and pin.ground or pin, tip and "ANCHOR_NONE" or "ANCHOR_RIGHT")
        if c.casts then return FishingTip(GameTooltip, c) end
        if c.attacks then
            GameTooltip:SetText(c.attacks == 1 and L("Attacked here") or LF("Attacked here %d times", c.attacks), 1, 0.82, 0)
            return GameTooltip:Show()
        end
        GameTooltip:SetText(c.count and LF("%d fishing pools", c.count) or L("Fishing pool"), 1, 0.82, 0)
        for _, tier in ipairs(c.tiers or TRUNKS[c.tier] and { c.tier } or {}) do
            local trunk = TRUNKS[tier]
            GameTooltip:AddLine(fm.water.Item(trunk[1]), trunk[2], trunk[3], trunk[4])
        end
        if not c.names[1] then GameTooltip:AddLine(L("Not fished yet"), 0.6, 0.6, 0.6)
        elseif c.count and c.new > 0 then GameTooltip:AddLine(LF("%d not fished yet", c.new), 0.6, 0.6, 0.6) end
        for _, name in ipairs(c.names) do
            local p = c.pools[name]
            GameTooltip:AddLine(LF("%s: %d catches, fished %d times", name, p.n, p.visits), 1, 1, 1)
        end
        local more, fished = {}, Fished(c) -- what was fished here stands above
        for _, kind in ipairs(KindsOf(c.kinds)) do
            local name = L(kind[1])
            if not fished[kind] then more[#more + 1] = kind[3] == TOURNAMENT and LF("%s (tournament)", name) or name end
        end
        if more[1] then GameTooltip:AddLine(L(c.names[1] and "Can also appear here:" or "Can appear here:"), 1, 0.82, 0) end
        for _, name in ipairs(more) do GameTooltip:AddLine(name, 1, 1, 1) end
        GameTooltip:Show()
    end
    pin:SetScript("OnEnter", function() pin.glow:Show(); pin.Tip() end)
    pin:SetScript("OnLeave", function(self) self.glow:Hide(); fm.HideTooltip() end)
    pin:SetScript("OnHide", function(self) self.glow:Hide() end)
    return pin
end

local function Fill(pin, c) -- grey where you have not fished, the others lie over them
    if pin.cluster == c then return end
    local fished = c.casts ~= nil or c.attacks ~= nil or c.names[1] ~= nil
    pin.cluster = c
    -- a session: the hook for open water, the fish for pools, half and half for both
    Picture(pin, c.attacks and "fight" or not c.casts and "pool" or not next(c.pools) and "openwater" or next(c.open) and "poolopen" or "pool")
    pin.icon:SetDesaturated(not fished)
    pin.glow:SetDesaturated(not fished)
    local trunk = TRUNKS[c.tier]
    pin.rim:SetShown(trunk ~= nil)
    if trunk then pin.rim:SetVertexColor(trunk[2], trunk[3], trunk[4]) end
    pin:SetFrameLevel(pin.ground:GetFrameLevel() + (fished and 6 or 5)) -- asked anew: a raised window moves up
end

local function Update()
    local map = WorldMapFrame
    local canvas = map and map.ScrollContainer and map.ScrollContainer.Child
    if not (canvas and map:IsShown() and fm.db) then return end
    if not layer then
        layer = CreateFrame("Frame", nil, canvas)
        layer:SetAllPoints(canvas)
        layer:SetFrameLevel(canvas:GetFrameLevel() + 200)
        layer:SetFrameStrata("DIALOG") -- above the map's own overlays and pins (a frame level only ranks inside its strata)
        pcall(layer.SetIgnoreParentAlpha, layer, true) -- the map fades its own layers: the pins stay solid
    end
    local size = fm.db.poolMapSize
    local mapID = map:GetMapID() or 0
    local clusters = fm.db.poolMap and Clusters(mapID) or {}
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    local k = 1 / math.max(canvas:GetScale() or 1, 0.05) -- the canvas scale is divided out: zooming keeps the size
    local used = 0
    for _, c in ipairs(clusters) do
        used = used + 1
        local pin = pins[used] or Pin(layer)
        pins[used] = pin
        Fill(pin, c)
        pin:SetSize(size, size)
        pin:SetAlpha(fm.db.poolMapOpacity / 100)
        pin:ClearAllPoints()
        pin:SetScale(k)
        pin:SetPoint("CENTER", layer, "TOPLEFT", c.x * w / k, -c.y * h / k)
        pin:Show()
    end
    for i = used + 1, #pins do pins[i]:Hide() end
end

-- the sliders of the settings in the lower left corner of the journal's map, while it shows pools
local function Controls(row)
    local box = CreateFrame("Frame", nil, row.box)
    box:SetSize(270, 56)
    box:SetScale(0.75)
    box:SetPoint("BOTTOMLEFT", 5, 5)
    box:SetFrameLevel(row.box:GetFrameLevel() + 10) -- over the icons
    box:EnableMouse(true) -- the map under it is not dragged
    local ground = box:CreateTexture(nil, "BACKGROUND")
    ground:SetAllPoints()
    ground:SetColorTexture(0, 0, 0, 0.7)
    local refresh = {}
    local function changed() fm.poolMap.Refresh(); fm.book.Refresh() end
    for i, label in ipairs({ "Icon size", "Opacity" }) do
        local option = setmetatable({ label = label, narrow = true, changed = changed }, { __index = fm.settings.POOL_ICONS[i + 1] })
        local line = CreateFrame("Frame", nil, box)
        line:SetSize(270, 26)
        line:SetPoint("TOPLEFT", 0, -2 - (i - 1) * 26)
        refresh[i] = fm.settings.builders[option.kind](option, line)
    end
    function box.Refresh() for _, fn in ipairs(refresh) do fn() end end
    return box
end

-- the icon under the mouse and the one whose tooltip is open
function fm.LightPools(row)
    for _, pin in ipairs(row.poolPins or {}) do pin.glow:SetShown(pin == row.poolOver or pin.cluster ~= nil and pin.cluster == fm.water.Picked()) end
end

-- On a row of CatchMap.lua, its canvas is `width` x `height`. item: only the places with this fish or trunk. places: those of a session,
-- instead of the pools; attacks: with them.
function fm.DrawPoolPins(row, mapID, width, height, item, places, attacks)
    local spots = fm.db.poolSpots and fm.db.poolSpots[mapID] or {}
    local count, named = 0, 0 -- new catches change the tooltip, a spot gets its name later
    for _, spot in ipairs(spots) do
        count = count + (spot.n or 0) + (spot.visits or 0)
        if spot.name then named = named + 1 end
    end
    local shows = table.concat({ mapID, width, item or 0, #spots, count, named, fm.poolRev or 0, fm.db.poolMapSize, fm.db.poolMapOpacity, tostring(fm.db.poolKnown), tostring(fm.db.poolMap) }, ":")
    if places then
        shows = { "session", mapID, width, fm.db.poolMapSize, fm.db.poolMapOpacity }
        for _, p in ipairs(places) do
            local function Sum(items) local n = 0 for _, k in pairs(items or {}) do n = n + k end shows[#shows + 1] = n end
            shows[#shows + 1] = p.x .. "," .. p.y .. "," .. p.casts
            Sum(p.open) Sum(p.items)
            for name, items in pairs(p.pools or {}) do shows[#shows + 1] = name; Sum(items) end
        end
        for _, a in ipairs(attacks or {}) do shows[#shows + 1] = a.x .. "," .. a.y .. "!" .. a.n end
        shows = table.concat(shows, ":")
    end
    if row.poolShows == shows then return end
    row.poolShows, row.poolPins = shows, row.poolPins or {}
    local all, clusters = places or Clusters(mapID), {}
    for _, c in ipairs(not places and fm.db.poolMap and all or {}) do
        if not item or Held(c, {})[item] then clusters[#clusters + 1] = c end
    end
    -- close ones are one icon with their number, closer in fewer are
    local size = fm.db.poolMapSize * (row.open and 2 / 3 or 1) -- the small map
    local big = math.max(BUNDLE, size * 1.2)
    clusters = places and Fishings(places, width, height, big) or Bundles(clusters, width, height, size, big)
    if places and attacks then clusters = Attacks(attacks, clusters, width, height, size, big) end
    fm.water.Keep(row, clusters)
    for i, c in ipairs(clusters) do
        local pin = row.poolPins[i]
        if not pin then
            pin = Pin(row.canvas)
            -- a click counts for the map under it
            for _, press in ipairs({ "OnMouseDown", "OnMouseUp" }) do
                pin:SetScript(press, function(_, button) row.box:GetScript(press)(row.box, button) end)
            end
            pin:SetScript("OnEnter", function(self) row.poolOver = self; fm.LightPools(row) end)
            local function Leave(self) if row.poolOver == self then row.poolOver = nil end; fm.LightPools(row) end
            pin:SetScript("OnLeave", Leave)
            pin:SetScript("OnHide", Leave)
            row.poolPins[i] = pin
        end
        Fill(pin, c)
        local number = c.casts or c.count or (c.attacks or 0) > 1 and c.attacks or nil
        local wide = number and not c.attacks and big or size
        pin:SetSize(wide, wide)
        if number and not pin.number then pin.number = pin:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall") end
        if pin.number then -- beside the icon, at the right edge of the map left of it
            local left = c.x * width + wide / 2 + NUMBER_ROOM > width
            pin.number:ClearAllPoints()
            pin.number:SetPoint(left and "RIGHT" or "LEFT", pin, left and "LEFT" or "RIGHT", left and -1 or 1, 0)
            pin.number:SetText(number or "")
        end
        pin:SetAlpha(fm.db.poolMapOpacity / 100)
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", row.canvas, "TOPLEFT", c.x * width, -c.y * height)
        pin:Show()
    end
    for i = #clusters + 1, #row.poolPins do row.poolPins[i].cluster = nil; row.poolPins[i]:Hide() end
    fm.LightPools(row)
    if all[1] and not row.poolControls and not row.open then row.poolControls = Controls(row) end
    if row.poolControls then
        row.poolControls:SetShown(all[1] ~= nil and (places ~= nil or fm.db.poolMap))
        row.poolControls.Refresh()
    end
end

---------------- The minimap

local MINI_STEP = 0.05  -- seconds between two placings ...
local MINI_REST = 0.5   -- ... and while none is in sight
local MINI_READ = 10    -- seconds between two readings of the spots, for new numbers in the tooltip
local MINI_EDGE = 0.9   -- of the radius: further out an icon would lie on the frame
local MINI_GONE, MINI_FULL = 25, 40 -- yards: an icon fades on the way to its place, there you see the pool itself
local mini, near = nil, {}
local places, placesOf, placesCount, placesAt = {}, nil, 0, 0 -- the icons of the zone: map, saved spots, when read

local function MiniPlaces(mapID)
    local spots = fm.db.poolSpots and fm.db.poolSpots[mapID]
    local count, now = spots and #spots or 0, GetTime()
    if mapID ~= placesOf or count ~= placesCount or now - placesAt > MINI_READ then
        places, placesOf, placesCount, placesAt = Clusters(mapID), mapID, count, now
    end
    return places
end

-- nil: no position in instances, or turned without a facing
local view = {}
local function View(mapID)
    local x, y = fm.MapPosition(mapID)
    local w, h = fm.MapYards(mapID)
    local radius = C_Minimap and C_Minimap.GetViewRadius and C_Minimap.GetViewRadius()
    local facing = 0
    if fm.GetCVar("rotateMinimap") == "1" then facing = fm.Facing() end
    if not (x and y and w and radius and radius > 0 and facing) then return nil end
    view.x, view.y, view.w, view.h, view.radius = x, y, w, h, radius
    view.square = GetMinimapShape and GetMinimapShape() == "SQUARE" -- set by addons that change the minimap
    view.sin, view.cos = math.sin(facing), math.cos(facing)
    view.halfW, view.halfH = Minimap:GetWidth() / 2, Minimap:GetHeight() / 2
    return view
end

local function ToMini(v, x, y) -- right and up of you, 1 is the radius of the minimap
    local east, north = (x - v.x) * v.w, (v.y - y) * v.h
    return (east * v.cos + north * v.sin) / v.radius, (north * v.cos - east * v.sin) / v.radius
end

local VIEW = { "x", "y", "radius", "square", "sin", "cos", "halfW" }
local drawn = {} -- the view the icons stand for
local function UpdateMini() -- true while an icon is in sight
    local mapID = fm.Whereabouts()
    local list = mapID and MiniPlaces(mapID) or {}
    local v = #list > 0 and View(mapID)
    if not v then list = {} end
    local same = v and drawn.list == list
    for _, key in ipairs(VIEW) do
        same = same and drawn[key] == v[key]
        drawn[key] = v and v[key]
    end
    drawn.list = list
    if same then return drawn.any end -- you stand still
    local any = false
    local size, alpha = fm.db.poolMiniSize, fm.db.poolMiniOpacity / 100
    for i = 1, math.max(#list, #near) do -- an icon keeps its place while it is in sight, so its tooltip stays
        local c, pin = list[i], near[i]
        local right, up, inside, solid = 0, 0, false, 0
        if c then
            right, up = ToMini(v, c.x, c.y)
            local far = math.sqrt(right * right + up * up)
            inside = (v.square and math.max(math.abs(right), math.abs(up)) or far) <= MINI_EDGE
            solid = inside and (fm.db.poolMiniFade == false and 1 or math.min(1, (far * v.radius - MINI_GONE) / (MINI_FULL - MINI_GONE))) or 0
        end
        if solid > 0 then
            if not pin then
                pin = Pin(mini)
                if pin.SetMouseClickEnabled then pin:SetMouseClickEnabled(false) end -- a click still pings the minimap
            end
            Fill(pin, c)
            pin:SetSize(size, size)
            pin:SetAlpha(alpha * solid)
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", Minimap, "CENTER", right * v.halfW, up * v.halfH)
        end
        if pin then pin:SetShown(solid > 0) end
        near[i] = pin or false
        any = any or inside
    end
    drawn.any = any
    return any
end

-- the options of the group "Pools"
function fm.poolMap.Refresh()
    if not mini then
        if not Minimap then return end
        mini = CreateFrame("Frame", nil, Minimap)
        mini:SetAllPoints(Minimap)
        mini:SetFrameLevel(Minimap:GetFrameLevel() + 1)
        local since, step = 0, MINI_STEP
        mini:SetScript("OnUpdate", function(_, elapsed)
            since = since + elapsed
            if since < step then return end
            since = 0
            step = UpdateMini() and MINI_STEP or MINI_REST
        end)
    end
    placesOf = nil -- read again
    mini:SetShown(fm.db.poolMinimap ~= false)
    Update()
end

local function Hook()
    if hooked or not WorldMapFrame then return end
    hooked = true
    pcall(hooksecurefunc, WorldMapFrame, "OnMapChanged", Update)
    pcall(hooksecurefunc, WorldMapFrame, "OnCanvasScaleChanged", Update) -- zoom: keep the pins the same size
    WorldMapFrame:HookScript("OnShow", Update)
end

fm.OnLogin(Hook)
fm.OnLogin(fm.poolMap.Refresh)
fm.On("ADDON_LOADED", function(name) if name == "Blizzard_WorldMap" then Hook() end end) -- load on demand
