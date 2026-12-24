-- Offline check: CardDemo.lua (goes with it): every level is seen, in the order of the true counts; the command
local dir = arg[1]
local login, reveals, stars, said = {}, {}, {}, nil
local true_ = { 1027, 571, 563, 551, 342, 297, 250, 244, 225, 221, 217, 208, 204, 199, 167, 156, 145, 136, 103, 99, 95, 78, 59, 19, 10, 7, 5, 3, 2, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0 }
local ns = { db = { zoneStats = { a = { items = {} } } }, data = { FISH = {}, IS_FISH = {} }, Listen = function() end, OnLogin = function(fn) login[#login + 1] = fn end,
    Print = function(text) said = text end, RevealCard = function(id, tier, n) reveals[#reveals + 1] = id .. tier.key .. n end, RevealStar = function(_, _, n) stars[#stars + 1] = n end,
    book = { Refresh = function() end } }
for i, n in ipairs(true_) do ns.data.FISH[i], ns.data.IS_FISH[i], ns.db.zoneStats.a.items[i] = i, true, n end
for _, file in ipairs({ "Locale", "Cards", "CardDemo" }) do assert(loadfile(dir .. "/" .. file .. ".lua"))("PylosFishing", ns) end
local passed; SlashCmdList = { PYLOSFISHING = function(input) passed = input end }; login[1]()
local seen, levels, last = {}, 0, math.huge
for i, c in ipairs(ns.Cards()) do
    if true_[i] == 0 then assert(c.tier == nil, "not caught stays locked") else
        assert(c.n < last, "in order"); last = c.n
        local tier, n = ns.CardTier(c.n); local key = tier.key .. n
        assert(c.tier == tier); if not seen[key] then seen[key], levels = true, levels + 1 end
    end
end
assert(levels == 24, "every level: " .. levels); assert(ns.FishCaught(1) == 1027, "the true counts stay")
SlashCmdList.PYLOSFISHING("demo cards"); assert(ns.Cards()[1].n == 1027, "the true ones")
SlashCmdList.PYLOSFISHING("Demo"); assert(table.concat(reveals, " ") == "1bronze1 1silver100 1gold500 1mithril1000 1thorium2500 1arcanite5000" and table.concat(stars) == "123", "all: " .. table.concat(reveals, " "))
SlashCmdList.PYLOSFISHING("demo Mithril"); assert(#reveals == 7 and #stars == 3, "one"); SlashCmdList.PYLOSFISHING("demo star"); assert(table.concat(stars) == "123123" and #reveals == 7, "the stars"); SlashCmdList.PYLOSFISHING("demo star 2"); assert(table.concat(stars) == "1231232", "one of them")
SlashCmdList.PYLOSFISHING("demo star thorium"); assert(table.concat(stars) == "1231232123" and #reveals == 7, "on a card of a metal"); SlashCmdList.PYLOSFISHING("demo x"); assert(#reveals == 7 and said:find("/pf demo", 1, true), "help"); SlashCmdList.PYLOSFISHING("journal"); assert(passed == "journal", "the others as before")
print("carddemo tests ok")
