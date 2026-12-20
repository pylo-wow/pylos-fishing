-- Extravaganza.lua keeps one record per Stranglethorn Fishing Extravaganza (the Sunday tournament):
-- Speckled Tastyfish caught, when the 40th was in, whether and when the Master Angler quest was handed in, the rare fish.
-- The journal tab reads it (Journal.lua). Weeks from before this file are rebuilt once from the logs.
local _, fm = ...
local ex = {}
fm.extra = ex

local TASTY, MACE, NEEDED = 19807, 19808, 40
local WIN_QUEST, POLE = 8193, 19970
-- rare fish -> { its quest at the Fishbot 5000, what the quest gives }
ex.RARE = {
    { fish = 19803, quest = 8225, reward = 19969 }, -- Brownell's Blue Striped Racer: Nat Pagle's Extreme Anglin' Boots
    { fish = 19805, quest = 8221, reward = 19972 }, -- Keefer's Angelfish: Lucky Fishing Hat
    { fish = 19806, quest = 8224, reward = 19971 }, -- Dezian Queenfish: High Test Eternium Fishing Line
}
ex.TASTY, ex.MACE, ex.NEEDED = TASTY, MACE, NEEDED
local KEEP = 52

-- the day of time t on the server's calendar (the tournament is Sunday there; the PC's date splits a week when local
-- midnight falls into it); the PC's date while the server's offset is not known
local function Key(t)
    local offset = fm.db and fm.db.serverOffset
    if offset then return date("!%Y-%m-%d", t + offset) end
    return date("%Y-%m-%d", t)
end

-- the record of the week of time t, made when asked for
function ex.Week(t, look)
    local all = fm.db.extravaganza
    local key = Key(t)
    local w = all[key]
    if not w and look then return nil end -- only looking: no record made
    if not w then
        w = { day = key, time = t, fish = 0, rares = {}, mace = 0 }
        all[key] = w
        local keys = {}
        for k in pairs(all) do keys[#keys + 1] = k end
        table.sort(keys)
        while #keys > KEEP do all[table.remove(keys, 1)] = nil end
    end
    return w
end

-- weeks, newest first
function ex.Weeks()
    local list = {}
    for _, w in pairs(fm.db.extravaganza or {}) do list[#list + 1] = w end
    table.sort(list, function(a, b) return a.day > b.day end)
    return list
end

-- The server's offset from UTC in seconds, measured from its calendar (whole minutes: rounded to a quarter hour) and kept;
-- daylight saving is not followed, so a past week can be an hour off.
function ex.MeasureOffset()
    local get = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime
    local cal = get and get()
    if not (cal and fm.db) then return end
    local now = GetServerTime and GetServerTime() or time()
    local diff = (cal.hour * 3600 + cal.minute * 60 - now % 86400 + 43200) % 86400 - 43200
    fm.db.serverOffset = math.floor(diff / 900 + 0.5) * 900
end

-- 2 pm server time of the day of time t, nil while the offset is not known
function ex.StartOf(t)
    local offset = fm.db.serverOffset
    if not (offset and t) then return nil end
    return math.floor((t + offset) / 86400) * 86400 - offset + 14 * 3600
end

-- when counting starts: 2 pm server time of the day, else the first tournament fish
function ex.Base(w) return ex.StartOf(w.first or w.time) or w.first end

-- seconds from the start to the 40th fish and to the hand-in, nil where not known
function ex.Spans(w)
    local base = ex.Base(w)
    if not base then return nil, nil end
    return w.at40 and math.max(0, w.at40 - base) or nil, w.wonAt and math.max(0, w.wonAt - base) or nil
end

local function Count(w, id, qty, t)
    if id == TASTY then
        w.fish = w.fish + qty
        w.first = w.first or t
        w.last = t
        if w.fish >= NEEDED and not w.at40 then w.at40 = t end
    elseif id == MACE then
        w.mace = w.mace + qty
    else
        for _, r in ipairs(ex.RARE) do
            if r.fish == id then w.rares[id] = (w.rares[id] or 0) + qty end
        end
    end
end

local function Relevant(id)
    if id == TASTY or id == MACE then return true end
    for _, r in ipairs(ex.RARE) do if r.fish == id then return true end end
end

local function Caught(drops)
    if not fm.db.extravaganza then return end
    local t = time()
    for _, drop in ipairs(drops or {}) do
        if Relevant(drop.id) then Count(ex.Week(t), drop.id, drop.qty or 1, t) end
    end
end

fm.Listen("CATCH", Caught)
fm.Listen("CATCH_MORE", Caught)

fm.On("CHAT_MSG_MONSTER_YELL", function(text)
    if type(text) ~= "string" or fm.IsHidden(text) or not fm.db.extravaganza then return end
    local low = text:lower()
    if low:find("fishing tournament", 1, true) and low:find("begin", 1, true) then
        local w = ex.Week(time())
        w.started = w.started or time()
    end
end)

fm.On("QUEST_TURNED_IN", function(questID)
    if not fm.db.extravaganza then return end
    if questID == WIN_QUEST then
        local w = ex.Week(time())
        w.wonAt, w.won = time(), true
        return
    end
    for _, r in ipairs(ex.RARE) do
        if r.quest == questID and not fm.db.extraDone[r.fish] then -- only the first hand-in counts: more of the same reward bring nothing
            fm.db.extraDone[r.fish] = true
            ex.Bought(r.reward, 1)
        end
    end
end)

-- The rewards of an event (w.bought = { [item] = amount }): what the winners' coin was spent on (a purchase that costs the
-- Extravagant Extravaganza Coin) and what a rare fish was first handed in for. Noted for the latest event within a week,
-- else for today.
local COIN = 274026
local function ItemOf(link) return link and tonumber(link:match("item:(%d+)")) end

function ex.Bought(item, qty)
    local now = time()
    local w
    for _, week in ipairs(ex.Weeks()) do
        if (week.fish > 0 or week.won) and now - (week.time or 0) < 7 * 86400 then w = week break end
    end
    w = w or ex.Week(now)
    w.bought = w.bought or {}
    w.bought[item] = (w.bought[item] or 0) + (qty or 1)
end

-- the shop slot `index` of the open merchant, bought `qty` times (hooked below)
function ex.Purchase(index, qty)
    if not (GetMerchantItemCostInfo and GetMerchantItemCostItem and GetMerchantItemLink) then return end
    for i = 1, GetMerchantItemCostInfo(index) or 0 do
        local _, _, link = GetMerchantItemCostItem(index, i)
        if ItemOf(link) == COIN or (link and link:find("Extravaganza Coin", 1, true)) then
            local item = ItemOf(GetMerchantItemLink(index))
            if item then ex.Bought(item, qty or 1) end
            return
        end
    end
end

if hooksecurefunc then pcall(hooksecurefunc, "BuyMerchantItem", function(index, qty) ex.Purchase(index, qty) end) end

-- Everything the rare fish rows need: { { fish, reward, caught, done } ... }
function ex.Rares()
    local out = {}
    for i, r in ipairs(ex.RARE) do
        local caught = 0
        for _, w in pairs(fm.db.extravaganza or {}) do caught = caught + (w.rares[r.fish] or 0) end
        out[i] = { fish = r.fish, reward = r.reward, caught = caught, bag = fm.ItemCount(r.fish),
            done = (fm.db.extraDone and fm.db.extraDone[r.fish]) or fm.ItemCount(r.reward) > 0 }
    end
    return out
end

-- The tooltip of a rare fish with the one of its reward under it, both from one left edge; right of `owner`, moved left only
-- as far as the wider of the two needs to stay on the screen. Used by the window and the journal.
local rewardTip
function ex.ShowRareTip(owner, fish, reward)
    local tip = fm.Tooltip()
    tip:SetOwner(owner, "ANCHOR_NONE")
    tip:SetHyperlink("item:" .. fish)
    tip:Show()
    local width = tip:GetWidth()
    if reward then
        if not rewardTip then
            rewardTip = CreateFrame("GameTooltip", "PylosFishingRewardTooltip", fm.Root(), "GameTooltipTemplate")
            rewardTip:SetFrameStrata("TOOLTIP")
        end
        rewardTip:SetOwner(tip, "ANCHOR_NONE")
        rewardTip:SetHyperlink("item:" .. reward)
        rewardTip:ClearAllPoints()
        rewardTip:SetPoint("TOPLEFT", tip, "BOTTOMLEFT", 0, -2)
        rewardTip:Show()
        width = math.max(width, rewardTip:GetWidth())
    end
    local k = tip:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local room = UIParent:GetRight() - owner:GetRight() * owner:GetEffectiveScale() / UIParent:GetEffectiveScale()
    tip:ClearAllPoints()
    tip:SetPoint("TOPLEFT", owner, "TOPRIGHT", math.min(0, room - width * k) / k, 0)
end

function ex.HideRareTip()
    fm.HideTooltip()
    if rewardTip then rewardTip:Hide() end
end

local function Split(line)
    local t = {}
    for v in (line .. "|"):gmatch("(.-)|") do t[#t + 1] = v end
    return t
end

-- Weeks from before the records existed, from the catch log (item 17, amount 18) and the cast log (pole 18): the week
-- the Arcanite Fishing Pole first stood in the cast log is the week it was won, its time only about.
function ex.Backfill()
    local db = fm.db
    if not db or db.extraBackfilled or not db.extravaganza then return end
    db.extraBackfilled = true
    local fresh = {}
    for _, line in ipairs(db.catchLog or {}) do
        local f = Split(line)
        local t, id, qty = tonumber(f[1]), tonumber(f[17]), tonumber(f[18]) or 1
        if t and id and Relevant(id) then
            local key = Key(t)
            if not db.extravaganza[key] or fresh[key] then
                fresh[key] = true
                Count(ex.Week(t), id, qty, t)
            end
        end
    end
    for _, line in ipairs(db.castLog or {}) do
        local f = Split(line)
        local t = tonumber(f[1])
        if t and tonumber(f[18]) == POLE then
            local key = Key(t)
            local w = db.extravaganza[key]
            if w and fresh[key] and not w.won then w.won, w.wonAt, w.wonAbout = true, t, true end
            break
        end
    end
end

fm.OnLogin(function() ex.MeasureOffset(); ex.Backfill() end)
