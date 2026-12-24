-- CatchDemo.lua: for looking at and listening to the catch display, not for a release: goes with its line in the toc,
-- fm.flight.Show (Flight.lua) and tests/catchdemo_test.lua.
-- /pf demo: every kind of catch, one after the other. /pf demo 4: only the fourth.
-- /pf demo zones: the usual catch of every zone and from how much a line of a catch is special there (worth.Marks).
-- Only shown, nothing is saved or counted. The values and qualities are made up: the usual catch is worth 1 silver, a container gives 20.
local _, fm = ...
local GAP = 5.5 -- seconds from one to the next: the longest stands 4.6
-- what the chat says, the items = { id, pieces, copper of one, quality }, box = the container they come out of
local SHOW = {
    { "a common fish, 4 copper: silent", { { 6291, 1, 4, 1 } } },
    { "8 times the usual catch (from 5)", { { 13758, 1, 850, 1 } } },
    { "75 times (from 20)", { { 13422, 1, 7500, 1 } } },
    { "1250 times (from 100)", { { 13888, 1, 125000, 1 } } },
    { "a green item of little worth: like 5 times", { { 5498, 1, 200, 2 } } },
    { "a blue item: like 20 times", { { 19979, 1, 300, 3 } } },
    { "an epic item: like 100 times", { { 19970, 1, 300, 4 } } },
    { "several at once: one sound, that of the best", { { 6291, 3, 4, 1 }, { 13758, 2, 850, 1 }, { 13422, 1, 7500, 1 } } },
    { "without a price: silent", { { 18365, 1, 0, 0 } } },
    { "a container: like a fish, by what one gives on average", { { 21228, 1, 8500, 1 } } },
    { "a container is opened, little in it: silent", { { 6522, 2, 40, 1 }, { 7974, 1, 60, 1 } }, box = 21150 },
    { "a container is opened, a treasure in it", { { 6522, 2, 40, 1 }, { 7080, 1, 32000, 2 }, { 13926, 1, 85000, 2 } }, box = 21228 },
}
local run = 0 -- a new demo ends the one before

local function Play(i)
    local items, made = {}, {}
    for k, item in ipairs(SHOW[i][2]) do
        items[k] = { id = item[1], qty = item[2] }
        made[item[1]] = item
    end
    fm.Print(i .. "/" .. #SHOW .. ": " .. SHOW[i][1])
    local worth, quality = fm.worth, fm.ItemQuality
    local of, per, marks = worth.Of, worth.PerOpening, worth.Marks
    local function Price(id) return made[id][3] end
    -- the display asks for them only while it is given the items
    worth.Of, worth.PerOpening, fm.ItemQuality = Price, Price, function(id) return made[id][4] end
    worth.Marks = function(_, box) return box and { 2000, 4000, 8000 } or { 500, 2000, 10000 } end
    local ok, err = pcall(fm.flight.Show, items, SHOW[i].box)
    worth.Of, worth.PerOpening, worth.Marks, fm.ItemQuality = of, per, marks, quality
    if not ok then error(err, 0) end
end

local function Zones()
    local list = {}
    for map, values in pairs(fm.db.catchValues) do
        local sorted = {}
        for i, value in ipairs(values) do sorted[i] = value end
        table.sort(sorted)
        local info = C_Map.GetMapInfo(map)
        list[#list + 1] = { map = map, name = info and info.name or "map " .. map, n = #sorted, usual = sorted[math.ceil(#sorted / 2)] }
    end
    table.sort(list, function(a, b) return a.usual > b.usual end)
    fm.Print("Usual catch of a zone (the median of its last 50), special from:" .. (#list == 0 and " no catch noted yet" or ""))
    for _, z in ipairs(list) do
        local marks = fm.worth.Marks(z.map)
        local from = marks[1] == math.huge and "too few catches yet, only the quality counts"
            or fm.Money(marks[1]) .. " / " .. fm.Money(marks[2]) .. " / " .. fm.Money(marks[3])
        fm.Print(("%s: %s (%d catches), %s"):format(z.name, fm.Money(z.usual), z.n, from))
    end
end

local function Demo(what)
    if what == "zones" then return Zones() end
    run = run + 1
    local mine, only = run, tonumber(what)
    if what ~= "" and not SHOW[only] then return fm.Print("/pf demo, or with a number from 1 to " .. #SHOW .. " behind it.") end
    if not fm.db.catchEffects then return fm.Print("The option \"Catch display and skill-up light\" is off.") end
    if only then return Play(only) end
    for i = 1, #SHOW do
        C_Timer.After((i - 1) * GAP, function() if mine == run then Play(i) end end)
    end
end

fm.OnLogin(function() -- Commands.lua is loaded later
    local command = SlashCmdList.PYLOSFISHING
    SlashCmdList.PYLOSFISHING = function(input)
        local word, what = (input or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
        if word == "demo" then Demo(what) else command(input) end
    end
end)
