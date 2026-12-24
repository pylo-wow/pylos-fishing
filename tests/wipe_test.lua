-- Offline check: "Erase all records" (Commands.lua) empties every record and leaves the options. A new record in Defaults.lua is
-- checked by itself: every table there is one.
local dir = arg[1]
local H = dofile(dir .. "/tests/harness.lua")
local fm = H.newFm()
SlashCmdList = {}
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
local routeOver
fm.route = { Stop = function() routeOver = true end }
fm.Redraw, fm.NewSession = function() end, function() fm.session = { new = true } end
local ask
fm.Ask = function(spec) ask = spec end
assert(loadfile(dir .. "/Defaults.lua"))("PylosFishing", fm)
assert(loadfile(dir .. "/Commands.lua"))("PylosFishing", fm)

local records = { pace = true, poolLoot = true, poolQty = true, poolStats = true, biteTimes = true } -- made when first needed
local options, db = {}, fm.db
for key, value in pairs(fm.DEFAULTS.account) do
    if type(value) == "table" then records[key] = true
    elseif type(value) == "boolean" then options[key] = not value
    else options[key] = type(value) == "number" and value + 1 or value .. "x" end
end
options.castKey, options.serverOffset = "F", 3600
for key in pairs(records) do db[key] = { [1] = { casts = 3 } } end
for key, value in pairs(options) do db[key] = value end
fm.session = { casts = 5 }

fm.AskWipe()
assert(next(db.zoneStats) and fm.session.casts == 5, "only asked: nothing is gone yet")
ask.run()
local left = {}
for key in pairs(records) do if db[key] and next(db[key]) then left[#left + 1] = key end end
assert(#left == 0, "not erased: " .. table.concat(left, ", "))
for key, value in pairs(options) do H.eq(db[key], value, "option " .. key .. " stays") end
assert(fm.session.new and routeOver, "a new session, no route")
print("wipe tests ok")
