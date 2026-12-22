-- Slash commands: /pf and /pylosfishing.

local _, fm = ...
local L, LF = fm.L, fm.LF

local HELP = {
    "/pf opens or closes the fish window. With a word behind it:",
    "mode: start or stop fishing. config: all settings. journal: your sessions. immersion: nothing but water.",
    "key F (or SHIFT-F, BUTTON4, off): the key that casts and reels in.",
    "pad, padexit, padmount, padwalk: controller buttons to fish, give up a cast, mount, drink the water walking draught. Alone: press the button next; or a name like PAD1, or off.",
    "dbl: right mouse button. interact: reel in by key. loot: take catches without asking. sound: hear the splash.",
    "pole: pick the pole. reset: a new session.",
    "meter: cast timer on or off. meter reset: back to its place.",
    "minimap: the button on the minimap.",
    "pools: are you in a pool, and which ones are near. poolask: may the addon ask when it cannot tell.",
    "log: what is recorded, and what bit under which buff.",
    "news: what the last update brought.",
    "fx, fx catch, fx open, fx stack, fx card: see the effects. fx all: every one, one after the other.",
    "chart: the journal's column charts with or without how much was measured behind each column.",
    "wipe yes: erase every record.",
}

local function Toggle(field, label)
    local db = fm.db
    db[field] = not db[field]
    fm.Print(L(label) .. ": " .. L(db[field] and "on" or "off"))
    if fm.mode.on then fm.keys.Bind() end -- in a fight Bind waits for its end by itself
    if fm.tuning then fm.tuning.Reapply() end
    fm.Redraw()
end

-- Key and controller commands change protected bindings: not in combat.
local function OutOfCombat()
    if InCombatLockdown() then fm.Print(L("Keys cannot be changed during a fight.")) return false end
    return true
end

-- /pf pad and /pf padexit: no argument waits for a button press, "off" clears, a name assigns it.
local function PadCommand(field, rest, label)
    if rest == "" then
        fm.Print(L(label) .. ": " .. (fm.db[field] and fm.keys.Label(fm.db[field]) or L("not bound")) ..
            ". " .. L("Press the new one now, or type its name (PAD1) or off behind the command."))
        fm.pad.Catch(nil, field)
    elseif rest:lower() == "off" then
        fm.pad.Clear(field)
        fm.Print(LF("%s cleared.", L(label)))
    else
        local combo = rest:upper()
        local clash = fm.keys.Clash(nil, combo) -- a key of the keyboard ("F") is not a controller button of its own
        if not fm.keys.Valid(combo) then
            fm.Print(LF("The game knows no button called %s. Write it like PAD1 or PADLSTICK.", rest))
        elseif clash then
            fm.Print(LF("%s is the %s already.", combo, L(clash)))
        else
            fm.pad.Assign(field, combo)
        end
    end
    fm.Redraw()
end

local function KeyCommand(rest)
    local db = fm.db
    if rest == "" then
        fm.Print(LF("Your cast key: %s. Pick one with /pf key F.", db.castKey or L("none")))
        return
    end
    if rest:lower() == "off" then
        db.castKey = nil
        fm.Print("No cast key any more.")
    elseif not fm.keys.Valid(rest:upper()) then
        fm.Print(LF("The game knows no key called %s. Write it like F, SHIFT-F, BUTTON4 or NUMPAD0.", rest))
        return
    elseif fm.keys.Clash("castKey", rest:upper()) then
        fm.Print(LF("%s is the %s already.", rest:upper(), L(fm.keys.Clash("castKey", rest:upper()))))
        return
    else
        db.castKey = rest:upper()
        fm.Print(LF("%s fishes for you as long as fishing mode is on.", db.castKey))
        local replaced = fm.keys.Taken(db.castKey)
        if replaced then fm.Print(L("Meanwhile the key does not do its usual job:") .. " " .. L(replaced)) end
    end
    fm.keys.Bind()
    fm.Redraw()
end

local function Wipe(rest)
    if rest ~= "yes" then
        fm.Print("Every catch and session would be gone for good. If you mean it: /pf wipe yes")
        return
    end
    wipe(fm.db.zoneStats)
    fm.db.pace = {}
    fm.db.journal = {}
    fm.db.itemUses = {}
    wipe(fm.db.boxContents)
    fm.db.containerHits = {}
    fm.db.openLog = {}
    fm.db.catchHours = {}
    fm.db.zoneBites = {}
    fm.db.catchSpots = {}
    fm.db.catchPrices = {}
    fm.db.catchLog = {}
    fm.db.castLog, fm.db.outcomes, fm.db.skillLog, fm.db.auraCatches, fm.db.campFishing = {}, {}, {}, {}, {}
    fm.db.subFishing = {}
    fm.db.itemInfo, fm.db.priceLog, fm.db.poolSpots, fm.db.poolAnswers = {}, {}, {}, {}
    fm.db.poolLoot, fm.db.poolQty, fm.db.poolStats, fm.db.openFish = nil, nil, nil, {}
    fm.db.openTrace = {}
    fm.session = nil -- not into the journal: it was just emptied
    fm.NewSession()
    fm.Print("Everything erased, you start from zero.")
end

local COMMANDS = {
    [""] = function() fm.SwitchWindow() end,
    mode = function() fm.mode.Toggle() end,
    key = function(rest) if OutOfCombat() then KeyCommand(rest) end end,
    pad = function(rest) if OutOfCombat() then PadCommand("padCast", rest, "controller button") end end,
    padexit = function(rest) if OutOfCombat() then PadCommand("padStop", rest, "exit button") end end,
    padmount = function(rest) if OutOfCombat() then PadCommand("padMount", rest, "mount button") end end,
    padwalk = function(rest) if OutOfCombat() then PadCommand("padWalk", rest, "water walking button") end end,
    journal = function() fm.ToggleJournal() end,
    news = function() fm.news.Show() end,
    log = function() fm.PrintLogSummary() end,
    pools = function() fm.PrintPools() end,
    poolask = function() Toggle("poolAsk", "question about pools") end,
    immersion = function() fm.SwitchImmersion() end,
    dbl = function() Toggle("rightClickCast", "fishing with the right mouse button") end,
    sound = function() Toggle("loudSplash", "louder splash") end,
    interact = function() Toggle("keyReels", "reeling in by key") end,
    loot = function() Toggle("quickLoot", "catches go to the bags by themselves") end,
    config = function() fm.settings.Toggle() end,
    pole = function() fm.rod.Offer(true) end,
    reset = function() fm.NewSession(); fm.Print("A new session begins.") end,
    meter = function(rest) fm.castBar.Toggle(rest:lower()) end,
    fx = function(rest)
        rest = rest:lower()
        if rest == "card" and not fm.db.cardReveal or rest ~= "card" and not fm.db.catchEffects then
            fm.Print("These effects are switched off in the display options.")
            return
        end
        if rest == "all" then fm.PlayAll() elseif rest == "catch" then fm.PlayCatch() elseif rest == "open" then fm.PlayOpen() elseif rest == "stack" then fm.PlayStack() elseif rest == "card" then fm.PlayCards() else fm.PlayLight() end
    end,
    minimap = function()
        fm.db.minimapButton = not fm.db.minimapButton
        fm.mapButton.Refresh()
        fm.Print(L("minimap button") .. ": " .. L(fm.db.minimapButton and "on" or "off"))
    end,
    chart = function()
        fm.db.chartData = fm.db.chartData == false
        fm.Print(L("charts: how much was measured") .. ": " .. L(fm.db.chartData and "on" or "off")) -- the journal redraws every second
    end,
    wipe = Wipe,
}
COMMANDS.settings, COMMANDS.options, COMMANDS.o, COMMANDS.gear = COMMANDS.config, COMMANDS.config, COMMANDS.config, COMMANDS.pole

for index, word in ipairs({ "/pf", "/pylosfishing" }) do _G["SLASH_PYLOSFISHING" .. index] = word end

local function HandleCommand(input)
    local word, argument = string.match(input or "", "^%s*(%S*)%s*(.-)%s*$")
    local run = COMMANDS[(word or ""):lower()]
    if run then
        run(argument or "")
    else
        for _, line in ipairs(HELP) do fm.Print(line) end
    end
end
SlashCmdList["PYLOSFISHING"] = HandleCommand
