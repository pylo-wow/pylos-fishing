-- Offline check of Boosts.lua: lures and fishing food in the bags with their state (active, not active, skill too low).
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
local H = dofile(dir .. "/tests/harness.lua")
local fm = H.newFm()
local mods = {}
fm.extras = { Add = function(m) mods[m.key] = m end }
local counts, rank = {}, 100
fm.data = { LURES = { [6529] = 25, [6532] = 75, [291005] = 60 }, LURE_MIN_SKILL = { [6532] = 100, [291005] = 50 },
    FOODS = { [4594] = { 12 }, [13930] = { 18 } } }
fm.ItemCount = function(id) return counts[id] or 0 end
fm.ItemName = function(id) return "Item" .. id end
fm.ItemIcon = function(id) return "icon" .. id end
fm.Duration = function(s) return s .. "s" end
fm.skill = { Rank = function() return rank end }
fm.supply = { lureID = nil, lureSeconds = nil, foodID = nil, FoodOn = function() return false end, FoodTimer = function() end }
assert(loadfile(dir .. "/Boosts.lua"))("PylosFishing", fm)
local function eq(a, b, m) assert(a == b, m .. ": got " .. tostring(a) .. ", wanted " .. tostring(b)) end
local module = mods.boosts
assert(module and module.visible(), "registered")
local content = Frame()
module.Build(content)

-- nothing in the bags: one line
eq(module.Draw(content), 4 + 34 + 6, "empty: one row")
-- lures and food: strongest first
counts[6529], counts[6532], counts[291005], counts[13930] = 3, 1, 1, 2
local list = fm.boostsPage.List()
eq(#list, 4, "four boosts in the bags")
eq(list[1].id, 6532, "the strongest first")
eq(list[1].bonus, 75, "75 first"); eq(list[2].bonus, 60, "then 60"); eq(list[3].bonus, 25, "25"); eq(list[4].bonus, 18, "the food last")
-- states
local function state(id) for _, e in ipairs(fm.boostsPage.List()) do if e.id == id then return e.state, e.detail end end end
eq(state(6529), "idle", "not on the pole: not active")
fm.supply.lureID, fm.supply.lureSeconds = 6529, 540
local s, d = state(6529); eq(s, "active", "on the pole: active"); eq(d, 540, "with its seconds")
fm.supply.lureSeconds = nil; eq(state(6529), "idle", "no lure time: not active")
rank = 80; s, d = state(6532); eq(s, "locked", "skill 80 for a lure that needs 100"); eq(d, 100, "needs 100")
rank = 100
counts[4594] = 1
fm.supply.FoodOn = function() return true end; fm.supply.FoodTimer = function() return 900 end; fm.supply.foodID = 13930
eq(state(13930), "active", "food eaten: active"); eq(state(4594), "idle", "bags only: not active")
fm.supply.foodID = 4594; eq(state(4594), "active", "the one eaten")
eq(module.Draw(content), 4 + 5 * 34 + 6, "five rows")
print("boosts tests ok")
