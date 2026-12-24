-- CatchDemo.lua: for looking at and listening to the catch display, not for a release: goes with its line in the toc,
-- fm.flight.Show (Flight.lua) and tests/catchdemo_test.lua.
-- /pf demo: every kind of catch, one after the other. /pf demo 4: only the fourth.
-- /pf demo sound: the sounds to choose from for the smallest catch. /pf demo sound 3: only the third.
-- Only shown, nothing is saved or counted. The values and qualities are made up.
local _, fm = ...
local GAP = 5.5 -- seconds from one to the next: the longest stands 4.6
-- what the chat says, the items = { id, pieces, copper of one, quality }, box = the container they come out of
local SHOW = {
    { "a common fish, 4 copper", { { 6291, 1, 4, 1 } } },
    { "from 5 silver", { { 13758, 1, 850, 1 } } },
    { "from 50 silver", { { 13422, 1, 7500, 1 } } },
    { "from 5 gold", { { 13888, 1, 125000, 1 } } },
    { "a green item of little worth: like 5 silver", { { 5498, 1, 200, 2 } } },
    { "a blue item: like 50 silver", { { 19979, 1, 25000, 3 } } },
    { "an epic item: like 5 gold", { { 19970, 1, 40000, 4 } } },
    { "several at once: one sound, that of the best", { { 6291, 3, 4, 1 }, { 13758, 2, 850, 1 }, { 13422, 1, 7500, 1 } } },
    { "without a price: silent", { { 18365, 1, 0, 0 } } },
    { "a container: what one gives on average, no sound", { { 21228, 1, 8500, 1 } } },
    { "a container is opened, little in it", { { 6522, 2, 40, 1 }, { 7974, 1, 60, 1 } }, box = 21150 },
    { "a container is opened, a treasure in it", { { 6522, 2, 40, 1 }, { 7080, 1, 32000, 2 }, { 13926, 1, 85000, 2 } }, box = 21228 },
}
-- for the smallest catch, the quietest first: { sound kit, what the game uses it for }
local SOUNDS = {
    { 31581, "a loot roll ends" }, { 1221, "gems picked up (the one now)" }, { 44299, "a page closes" }, { 170559, "a reagent put in" },
    { 1264, "an empty loot window" }, { 43937, "bags sorted" }, { 18019, "a friend comes online" }, { 115005, "azerite collected" },
    { 97598, "an orb hits" }, { 207763, "a talent chosen" },
}
local SOUND_GAP = 2.5
local run = 0 -- a new demo ends the one before

local function Play(i)
    local items, made = {}, {}
    for k, item in ipairs(SHOW[i][2]) do
        items[k] = { id = item[1], qty = item[2] }
        made[item[1]] = item
    end
    fm.Print(i .. "/" .. #SHOW .. ": " .. SHOW[i][1])
    local worth, quality = fm.worth, fm.ItemQuality
    local of, per = worth.Of, worth.PerOpening
    local function Price(id) return made[id][3] end
    -- the display asks for them only while it is given the items
    worth.Of, worth.PerOpening, fm.ItemQuality = Price, Price, function(id) return made[id][4] end
    local ok, err = pcall(fm.flight.Show, items, SHOW[i].box)
    worth.Of, worth.PerOpening, fm.ItemQuality = of, per, quality
    if not ok then error(err, 0) end
end

local function Hear(i)
    fm.Print("sound " .. i .. "/" .. #SOUNDS .. ": " .. SOUNDS[i][2] .. " (" .. SOUNDS[i][1] .. ")")
    PlaySound(SOUNDS[i][1])
end

-- all of `list`, one every `gap` seconds
local function All(list, gap, play)
    local mine = run
    for i = 1, #list do
        C_Timer.After((i - 1) * gap, function() if mine == run then play(i) end end)
    end
end

local function Demo(what)
    run = run + 1
    local sound = what:match("^sounds?%s*(%d*)$")
    if sound then
        if sound == "" then return All(SOUNDS, SOUND_GAP, Hear) end
        if SOUNDS[tonumber(sound)] then return Hear(tonumber(sound)) end
        return fm.Print("/pf demo sound, or with a number from 1 to " .. #SOUNDS .. " behind it.")
    end
    local only = tonumber(what)
    if what ~= "" and not SHOW[only] then return fm.Print("/pf demo, or with a number from 1 to " .. #SHOW .. " behind it.") end
    if not fm.db.catchEffects then return fm.Print("The option \"Catch display and skill-up light\" is off.") end
    if only then return Play(only) end
    All(SHOW, GAP, Play)
end

fm.OnLogin(function() -- Commands.lua is loaded later
    local command = SlashCmdList.PYLOSFISHING
    SlashCmdList.PYLOSFISHING = function(input)
        local word, what = (input or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
        if word == "demo" then Demo(what) else command(input) end
    end
end)
