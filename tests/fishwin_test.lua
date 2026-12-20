-- Offline check of the fish window rows: BuffIcons.lua (UpdateBuffRow) and CatchList.lua (CatchLines)
local dir = arg[1]
local function Sub()
    local o = { vals = {} }
    local function Setter(k) return function(_, v) o.vals[k] = v end end
    o.SetTexture, o.SetDesaturated, o.SetAlpha, o.SetText = Setter("tex"), Setter("desat"), Setter("alpha"), Setter("text")
    return o
end
local function Row()
    local none = { }
    function none:SetShown(v) self.shown = v end
    return { icon = Sub(), time = Sub(), count = Sub(), none = none }
end
local function UseRow()
    local none, sweep = {}, { set = nil }
    function none:SetShown(v) self.shown = v end
    function sweep:SetCooldown(s, d) self.set = { s, d } end
    function sweep:Clear() self.set = nil end
    local shown = true
    return { icon = Sub(), count = Sub(), none = none, cooldown = sweep, SetShown = function(_, v) shown = v end, Show = function() shown = true end,
        IsShown = function() return shown end, IsShownNow = function() return shown end }
end
local bag = { [6529] = 3, [4594] = 2 }
C_Item = { GetItemIconByID = function(id) return "icon" .. id end }
local foodLeft, foodBonus, eating, pole = nil, nil, false, true
local walkLeft
local info = { [13758] = { "Raw Redgill", nil, 1, nil, nil, nil, nil, nil, nil, "rg" }, [6291] = { "Raw Brilliant Smallfish", nil, 1, nil, nil, nil, nil, nil, nil, "bs" } }
local ns = { boxes = { Is = function(id) return id == 5000 end },
    rod = { Held = function() return pole end }, supply = { RefreshLure = function() end, Eating = function() return eating end, Food = function() return bag[4594] > 0 and 4594 or nil end, FoodTimer = function() return foodLeft, foodBonus end, Lure = function() return 6529 end }, worth = { Of = function(id) return ({ [13758] = 12345, [6291] = 250, [4000] = 5 })[id] or 0 end },
    ItemCount = function(id) return bag[id] or 0 end,
    Duration = function(s) return math.floor(s) .. "s" end,
    GetItemInfo = function(id) local i = info[id]; if i then return unpack(i, 1, 10) end end,
    ItemLink = function() end,
    Shorten = function(s) return s end,
}
ns.db = {}
ns.ItemIcon = nil -- CatchList.lua defines it
local mini = { lure = Row(), food = Row(), walk = Row() }
mini.walk.itemID = 8827
local function Lit() local t = {}; function t:SetShown(v) self.shown = v end; return t end
local quick = { walk = UseRow(), mount = Row(), SetShown = function() end, SetWidth = function() end, IsShown = function() return true end } -- the strip on the cast bar
quick.walk.itemID, quick.walk.fallback = 8827, "fw"
quick.walk.active, quick.mount.active = Lit(), Lit()
ns.On = function() end
GetTime = GetTime or function() return 0 end
ns.OnLogin, ns.OnTick, ns.IsHidden = function() end, function() end, function() return false end
ns.supply.WaterWalk = function() return walkLeft end
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/CatchList.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/BuffIcons.lua"))("PylosFishing", ns)
local db = ns.db
InCombatLockdown = function() return false end
local function update() ns.UpdateBuffRow(mini) end
local lines = ns.CatchLines

update()
assert(mini.lure.icon.vals.tex == "icon6529" and mini.lure.icon.vals.desat == false, "auto on: icon in colour")
assert(not mini.lure.none.shown, "lure still in the bags: not crossed out")
assert(mini.lure.time.vals.text == "" and mini.lure.count.vals.text == 3 and mini.lure.info:find("No lure on the pole"), "no lure up: no time, count 3")
assert(quick.walk.icon.vals.desat == nil, "strip not updated yet")
ns.UpdateQuickBar(quick)
assert(quick.walk.icon.vals.desat == true and quick.walk.count.vals.text == "", "no draught: grey, no count")
assert(quick.walk.none.shown == true, "no draught: crossed out")
-- the gold rim: the draught works / the mount is on
walkLeft = 300; ns.UpdateQuickBar(quick); assert(quick.walk.active.shown == true, "effect running: rim")
assert(quick.walk.flashAt ~= nil, "the rim coming on flashes once"); quick.walk.flashAt = nil
ns.UpdateQuickBar(quick); assert(quick.walk.flashAt == nil, "no new flash while it stays on")
walkLeft = 0; ns.UpdateQuickBar(quick); assert(quick.walk.active.shown == false, "no effect: no rim")
IsMounted = function() return true end; ns.UpdateQuickBar(quick); assert(quick.mount.active.shown == true, "mounted: rim")
IsMounted = nil; ns.UpdateQuickBar(quick); assert(quick.mount.active.shown == false, "on foot: no rim"); walkLeft = nil
-- cooldown sweep: only a real wait counts; hidden values are ignored
GetItemCooldown = function() return 100, 30 end
ns.UpdateQuickBar(quick); assert(quick.walk.cooldown.set and quick.walk.cooldown.set[2] == 30, "draught on cooldown: the sweep runs")
GetItemCooldown = function() return 0, 0 end
ns.UpdateQuickBar(quick); assert(quick.walk.cooldown.set == nil, "ready: no sweep")
GetItemCooldown = nil
-- the draught as auto-use leaves the strip
db.autoWalk = true; ns.UpdateQuickBar(quick); assert(quick.walk.IsShownNow() == false, "auto on: the button is gone")
walkLeft = 0; ns.UpdateQuickBar(quick); assert(quick.walk.IsShownNow() == true, "auto on, no water walking at all: the button shows")
walkLeft = 20; ns.UpdateQuickBar(quick); assert(quick.walk.IsShownNow() == false, "auto on, still running: gone again"); walkLeft = nil
db.autoWalk = nil
ns.UpdateQuickBar(quick); assert(quick.walk.IsShownNow() == true, "auto off: the button is back")
-- the draught as an auto-use icon: off until switched on, time left, crossed out without draught
assert(mini.walk.icon.vals.desat == true and mini.walk.none.shown and mini.walk.info:find("No draught"), "off, none in the bags")
bag[8827] = 2; walkLeft = 0; db.autoWalk = true; update()
assert(mini.walk.icon.vals.desat == false and mini.walk.count.vals.text == 2 and mini.walk.info:find("No water walking"), "on, in the bags, no effect")
walkLeft = 300; update(); assert(mini.walk.time.vals.text == "300s" and mini.walk.info:find("Still works"), "effect running: time left")
bag[8827] = 0; walkLeft = nil; db.autoWalk = nil
ns.supply.lureSeconds = 200; foodLeft, foodBonus = 500, 8
update(); ns.UpdateQuickBar(quick)
assert(quick.mount.icon.vals.tex == "Interface/Icons/Ability_Mount_RidingHorse", "no mount chosen: the horse icon")
C_MountJournal = { GetMountInfoByID = function() return "Horse", 1, "mounticon" end }; db.mountChoice = 7; ns.UpdateQuickBar(quick)
assert(quick.mount.icon.vals.tex == "mounticon", "chosen mount: its icon"); db.mountChoice = nil; C_MountJournal = nil
-- a travel form as the mount: its icon, a secure macro on the mount buttons (left click only); a mount or none clears it
local attrs, btn = {}, {}
function btn:SetAttribute(k, v) attrs[k] = v end
ns.mountButtons = { btn }
UnitClassBase = function() return "SHAMAN" end; IsPlayerSpell = function(id) return id == 2645 end
C_Spell = { GetSpellName = function() return "Ghost Wolf" end, GetSpellTexture = function() return "wolficon" end }
db.mountChoice = "wolf"; ns.UpdateQuickBar(quick)
assert(quick.mount.icon.vals.tex == "wolficon", "form: its icon")
assert(attrs.type1 == "macro" and attrs.macrotext1:find("/cast [noform] Ghost Wolf", 1, true) and attrs.type == nil, "form: macro on the left click")
db.mountChoice = "travel"; ns.UpdateQuickBar(quick)
assert(attrs.type1 == nil and ns.MountForm() == nil, "a form of another class: nothing")
db.mountChoice = nil; ns.UpdateQuickBar(quick); assert(attrs.type1 == nil, "no choice: no macro")
UnitClassBase, IsPlayerSpell, C_Spell = nil, nil, nil
assert(mini.lure.time.vals.text == "200s", "lure time on the icon")
assert(mini.food.time.vals.text == "500s" and mini.food.count.vals.text == 2 and mini.food.info:find("%+8"), "food time, count, bonus")
db.autoLure, db.autoFood = false, false
update()
assert(mini.lure.icon.vals.desat == true and mini.food.icon.vals.desat == true, "auto off: icons grey")
assert(mini.lure.icon.vals.tex == "icon6529", "grey icon keeps the item")
bag[4594] = 0; foodLeft = nil
update()
assert(mini.food.none.shown, "no food in the bags: crossed out")
assert(mini.food.info:find("No food in the bags") and mini.food.count.vals.text == "", "no food at all")
pole, ns.supply.lureSeconds = false, nil
update()
assert(mini.lure.info:find("Pole not equipped"), "no pole")

local names, counts, rows, values = lines({ [13758] = 3, [6291] = 12, [999] = 1 })
local n, c = {}, {}
for l in (names .. "\n"):gmatch("(.-)\n") do n[#n + 1] = l end
for l in (counts .. "\n"):gmatch("(.-)\n") do c[#c + 1] = l end
assert(rows == 3 and #n == 3 and #c == 3, "three rows")
assert(n[1]:find("Brilliant") and c[1] == "12" and n[2]:find("Redgill") and c[2] == "3", "sorted by count, count beside name")
assert(n[3]:find("%.%.%."), "uncached item shows ...")
local many = {}
for i = 1, 20 do many[i] = i end
local _, _, r2 = lines(many)
assert(r2 == 20, "all rows: the window scrolls")

-- value of one piece beside the name
local v = {}
for l in (values .. "\n"):gmatch("(.-)\n") do v[#v + 1] = l end
assert(v[1]:find("2.-s") and v[1]:find("50") and v[2]:find("1.-g") and v[2]:find("23") and v[3] == "", "values: 2s 50c, 1g 23s, none")

-- a chest shows only its kind; opened: what came out follows indented with its values
info[5000] = { "Waterlogged Crate", nil, 1 }
info[4000] = { "Pearl", nil, 2 }
local n2, c2, r3, v2 = lines({ [5000] = 2, [6291] = 1 }, nil)
assert(r3 == 2, "unopened chest: one row")
n2, c2, r3, v2 = lines({ [5000] = 2, [6291] = 1 }, { [5000] = { [4000] = 3, [13758] = 1 } })
local nn, vv, cc = {}, {}, {}
for l in (n2 .. "\n"):gmatch("(.-)\n") do nn[#nn + 1] = l end
for l in (v2 .. "\n"):gmatch("(.-)\n") do vv[#vv + 1] = l end
for l in (c2 .. "\n"):gmatch("(.-)\n") do cc[#cc + 1] = l end
assert(r3 == 4 and #nn == 4 and #vv == 4 and #cc == 4, "chest, two indented items, fish")
assert(nn[1]:find("Crate") and vv[1] == "" and cc[1] == "2", "chest row: kind and count, no value")
assert(nn[2]:find("^    ") and nn[2]:find("Pearl") and cc[2] == "3" and vv[2] ~= "", "content indented with count and value")
assert(nn[4]:find("Brilliant") and not nn[4]:find("^    "), "fish after the chest block, not indented")
-- a chest that was opened in this session shows what an opening was worth on average, with a ~
local n3, _, _, v3 = lines({ [5000] = 4, [6291] = 1 }, { [5000] = { [4000] = 20, [13758] = 1 } }, { [5000] = 2 })
local vals = {}
for l in (v3 .. "\n"):gmatch("(.-)\n") do vals[#vals + 1] = l end
-- 20 x 5c + 12345c = 12445c over 2 openings = 6222.5c, shown rounded as 62s 23c
assert(vals[1]:find("^~") and vals[1]:find("62") and vals[1]:find("23"), "chest row: ~ and the average per opening: " .. vals[1])
assert(vals[2] ~= "" and not vals[2]:find("^~"), "items inside keep their own value")
-- price sort ranks the chest by that average: 24690 per opening beats Redgill (12345)
db.catchSort = "price"
local ranked = lines({ [5000] = 1, [6291] = 1, [13758] = 1 }, { [5000] = { [13758] = 2 } }, { [5000] = 1 })
local first = ranked:match("^(.-)\n")
assert(first:find("Crate"), "price sort: a chest worth 24690 on average ranks first: " .. tostring(first))
local ranked2 = lines({ [5000] = 1, [6291] = 1 }, nil, nil)
assert(not ranked2:match("^(.-)\n"):find("Crate"), "unopened chest ranks as nothing")
db.catchSort = nil
-- sort setting: name (A to Z, unknown names last), price (one piece, highest first), count
local function order(setting)
    db.catchSort = setting
    local nm = lines({ [13758] = 3, [6291] = 12, [4000] = 7, [999] = 1 })
    local out = {}
    for l in (nm .. "\n"):gmatch("(.-)\n") do out[#out + 1] = l:gsub("|T.-|t ", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
    return out
end
local byName = order("name")
assert(byName[1]:find("Pearl") and byName[2]:find("Brilliant") and byName[3]:find("Redgill") and byName[4]:find("%.%.%."), "name: A to Z, uncached last")
local byPrice = order("price")
assert(byPrice[1]:find("Redgill") and byPrice[2]:find("Brilliant") and byPrice[3]:find("Pearl"), "price: Redgill 12345, Brilliant 250, Pearl 5")
local byCount = order("count")
assert(byCount[1]:find("Brilliant") and byCount[2]:find("Pearl") and byCount[3]:find("Redgill"), "count")
db.catchSort = nil
-- coins out of containers: one row at the end with their sum
local n1, c1, rows1 = lines({ [6359] = 2, [5000] = 1 }, { [5000] = { [6359] = 1 } }, { [5000] = 1 }, nil)
local n2, c2, rows2, v2 = lines({ [6359] = 2, [5000] = 1 }, { [5000] = { [6359] = 1 } }, { [5000] = 1 }, { [5000] = 300, [21228] = 450 })
assert(rows2 == rows1 + 1 and n2:find("Coins") and v2:find("3|cffc7c7cfs|r"), "coins row under the container it came from: " .. v2)
print("fishwin tests ok")
