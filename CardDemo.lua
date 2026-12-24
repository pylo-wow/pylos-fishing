-- CardDemo.lua: for looking at the card levels, not for a release: goes with its line in the toc and tests/carddemo_test.lua.
-- /pf demo: the reveal of every metal, the lowest first, then the three stars. /pf demo mithril: only that one,
-- /pf demo star: only the three stars, /pf demo star 2: only the second, /pf demo star thorium: the three on a card of that metal.
-- The collection shows the caught fish spread over all levels, the most caught highest; /pf demo cards: the true ones, and back.
-- Only shown, nothing is saved or counted.
-- shortcut: only until the levels are decided.
local _, fm = ...
local real, on = fm.Cards, true

local function Spread(cards)
    local levels, caught = {}, {}
    for _, tier in ipairs(fm.CARD_TIERS) do
        for i = 3, 1, -1 do levels[#levels + 1] = tier.stars[i] end
        levels[#levels + 1] = tier.n
    end
    for i, c in ipairs(cards) do if c.tier then caught[#caught + 1] = c; c.order = i end end
    table.sort(caught, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.order < b.order end)
    local last, more
    for i = #caught, 1, -1 do
        local c, n = caught[i], levels[math.floor((i - 1) * #levels / #caught) + 1]
        more = n == last and more + 1 or 0 -- those of one level keep their order
        last, c.n = n, n + more
        c.tier = fm.CardTier(c.n)
    end
    return cards
end

function fm.Cards() return on and Spread(real()) or real() end

local function Demo(what)
    if what == "cards" then
        on = not on
        fm.Print("The collection shows " .. (on and "the levels as an example." or "your true levels."))
        return fm.book.Refresh()
    end
    local best = { n = 0, id = fm.data.FISH[1] }
    for _, c in ipairs(real()) do if c.n > best.n then best = c end end
    local found
    for i = #fm.CARD_TIERS, 1, -1 do
        local tier = fm.CARD_TIERS[i]
        if what == "" or what == tier.key then found = true; fm.RevealCard(best.id, tier, tier.n) end
    end
    local card = fm.CARD_TIERS[4]
    for _, tier in ipairs(fm.CARD_TIERS) do if what == "star " .. tier.key then card, what = tier, "star" end end
    for star = 1, 3 do
        if what == "" or what == "star" or what == "star " .. star then found = true; fm.RevealStar(best.id, card, star, card.stars[star]) end
    end
    if not found then fm.Print("/pf demo, or with bronze, silver, gold, mithril, thorium, arcanite, star, star 1 to star 3, star bronze to star arcanite or cards behind it.") end
end

fm.OnLogin(function() -- Commands.lua is loaded later
    local command = SlashCmdList.PYLOSFISHING
    SlashCmdList.PYLOSFISHING = function(input)
        local word, what = (input or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
        if word == "demo" then Demo(what) else command(input) end
    end
end)
