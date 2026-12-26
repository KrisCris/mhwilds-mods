---@diagnostic disable: undefined-global

-- Rare Resources 1.3.0
-- Author: _connlost
-- The idea comes from the mod "Rare And Big Resource Percent 100"

-- The game draws its rare gathering spots from tables it loads at the start: a chance, how many spots one draw gives and
-- a weight for every place. This script raises those numbers in memory and leaves the drawing to the game, so only spots
-- can appear that the game has for that region and season. A number that is 0 stays 0.
-- One box lifts that last limit: what the two boxes above it choose then comes in every season and at any time of day. For
-- that a place gets a weight in every season, and the gathering points of the region the player is in get all seasons.
-- Two more things hang on a single roll: whether a mushroom grows on a carcass, and whether something that breaks drops a
-- coin. If ticked, their chance is raised when a carcass enters a step and when such a thing breaks. Besides that the
-- script only looks every two seconds whether the game has loaded its tables again.

---------------------------------------------------------------------------------------------------------------------
-- the menu's own words: English, Traditional Chinese, Simplified Chinese. The {gaps} are filled with numbers and with
-- names from the game.

local LABELS = {
    big_title = { "Big rare spots", "大型稀有採集點", "大型稀有采集点" }, -- what a box is about, and what it does
    big_box = { "As often as possible (up to {n} at once)", "盡可能頻繁出現（最多同時{n}處）", "尽可能频繁出现（最多同时{n}处）" },
    ordinary_title = { "Ordinary spots", "一般採集點", "普通采集点" },
    ordinary_box = { "Always active (better or more items)", "一律活躍化（道具更多或更好）", "始终活跃化（道具更多或更好）" },
    both_title = { "Both", "以上兩者", "以上两者" },
    any_time_box = { "Ignore season and time of day", "不受時期和時段限制", "不受时期和时间段限制" },
    fungus_title = { "Remains of small monsters", "小型魔物的屍體", "小型怪物的尸体" },
    fungus_box = { "Always grow a {item}", "腐壞後必定長出{item}", "腐坏后必定长出{item}" },
    coins_box = { "Things that can drop it always do", "可能掉落它的物體必定掉落", "可能掉落它的物体必定掉落" },

    after_rest = { "starts after your next rest in a tent, or in about {n} minutes", "下次在帳篷休息後，或約{n}分鐘後生效",
        "下次在帐篷休息后，或约{n}分钟后生效" },
    bloom = { "{flower} blooms in every {season}, too", "{flower}也會在每次{season}綻放", "{flower}也会在每次{season}绽放" },
    bloom_always = { "{a} and {b} bloom, too", "{a}和{b}也會綻放", "{a}和{b}也会绽放" },
    during = { "only during {season}, starts within {n} minutes", "僅限{season}，{n}分鐘內生效", "仅限{season}，{n}分钟内生效" },
    during_in = { "{region}: during {a} or {b}", "{region}：{a}或{b}期間", "{region}：{a}或{b}期间" },
    within = { "starts within {n} minutes", "{n}分鐘內生效", "{n}分钟内生效" },
    fungus_note = { "only kinds that can, in place of a {bonepile}", "僅限原本可能長出的種類，會取代{bonepile}",
        "仅限原本可能长出的种类，会取代{bonepile}" },
    coins_note = { "such as {a}, {b} and {c}", "例如{a}、{b}、{c}", "例如{a}、{b}、{c}" },
    box_stopped = { "Switched off after an error:", "發生錯誤，已停用：", "发生错误，已停用：" },

    first = { "has priority", "優先出現", "优先出现" }, -- behind a star
    season = { "Season", "時期", "时期" },
    item = { "Item", "道具", "道具" },
    rarity = { "Rarity", "稀有度", "稀有度" },
    spot = { "Gathering point", "採集點", "采集点" },
    every = { "every season", "所有時期", "所有时期" },

    area = { "area {n}", "第{n}區", "区域{n}" },
    areas = { "areas {n}", "第{n}區", "区域{n}" },
    big = { "{spot}, {areas}", "{spot}，{areas}", "{spot}，{areas}" },
    active = { "{spot}, active", "{spot}（活躍化）", "{spot}（活跃化）" },
    fixed = { "{spot}, always in {areas}", "{spot}，固定在{areas}", "{spot}，固定在{areas}" },
    moon = { "{spot}, on nights with a full moon in {areas}", "{spot}，滿月的夜晚在{areas}", "{spot}，满月之夜在{areas}" },
    maybe = { "{spot}, sometimes in {areas}", "{spot}，有機會出現在{areas}", "{spot}，有几率出现在{areas}" },
    coin = { "one at a time in {areas}", "每次一枚，在{areas}", "每次一枚，在{areas}" },
    daily = { "one a day (real time)", "每天一枚（現實時間）", "每天一枚（现实时间）" },
    drops = { "also dropped by {list}", "也會從{list}掉落", "也会从{list}掉落" },
    list = { ", ", "、", "、" },
    last = { " or ", "或", "或" },

    loading = { "The game is still loading its data.", "遊戲仍在載入資料。", "游戏仍在加载数据。" },
    stopped = { "Switched off, everything is as in the game. This mod doesn't fit the game's present version:",
        "已停用，一切與原遊戲相同。此模組與目前的遊戲版本不相容：", "已停用，一切与原游戏相同。此模组与当前游戏版本不兼容：" },
}

---------------------------------------------------------------------------------------------------------------------
-- where the rest is that the menu lists

-- The big spots are in the game's loaded tables, the places of all others are not. So the menu has them from this list.
-- Nothing the script changes in the game depends on it, and what the game doesn't know isn't shown.
--   active: ordinary spots that have a better form
--   always: spots that are always there, with their areas in every season or by season; "14/17" is between those two
--   coin: the areas where an Ancient Wyvern Coin may lie, or "daily"
--   coin_from: what may drop one when it breaks
local SPOTS = {
    ST101 = {
        active = { "GM000_146_00", "GM000_149_00", "GM000_154_00", "GM000_157_00", "GM000_171_00", "GM000_178_00" },
        always = { { "GM000_153_00", "3 10" }, { "GM000_164_00", "16" }, { "GM000_179_00", "14" } },
        coin = "1 8 14 16",
        coin_from = { "GM001_000_00", "GM001_001_00", "GM001_009_00", "GM016_000_00", "GM016_001_00", "GM017_000_00" },
    },
    ST102 = {
        active = { "GM000_154_00", "GM000_158_00", "GM000_161_00", "GM000_171_00", "GM000_172_00" },
        always = { { "GM000_152_00", FERTILITY = "2/3 6 7 9/10 12" }, { "GM000_153_00", "14/17 18" } },
        coin = "2 6 8 12 15",
        coin_from = { "GM500_000_00", "GM502_000_00", "GM509_000_00" },
    },
    ST103 = {
        active = { "GM000_154_00", "GM000_165_00", "GM000_178_00" },
        always = { { "GM000_164_00", "15" }, { "GM000_174_00", RUIN = "2 8 10", ABNORMAL = "2 8 10", FERTILITY = "2" } },
        coin = "6 7 11",
        coin_from = { "GM550_000_00", "GM555_000_00" },
    },
    ST104 = {
        active = { "GM000_154_01", "GM000_168_00" },
        always = { { "GM000_164_01", "15" }, { "GM000_173_00", FERTILITY = "8 11 19" } },
        coin = "7 11 12 14 15 20",
        coin_from = { "GM408_000_00", "GM555_001_00" },
    },
    ST105 = {
        active = { "GM000_175_00", "GM000_178_00" },
        always = { { "GM000_164_00", "8" }, { "GM000_176_00", RUIN = "7 9", ABNORMAL = "7 9" }, { "GM000_177_00", "1 7 13 14 15" } },
        coin = "1 5 6",
    },
    ST502 = { coin = "daily" },
}

local FLOWER = "GM000_152_00"    -- the Queen Rafflesia, only during Plenty
local BLOSSOM = "GM000_153_00"   -- the Ephemeral Blossom, only at full moon
local COIN = "GM015_000_00"      -- the Ancient Wyvern Coin
local MUSHROOM = "GM035_000_00"  -- what grows on a carcass, and otherwise it becomes
local BONEPILE = "GM032_000_00"
local DROPPERS = { a = "GM001_000_00", b = "GM502_000_00", c = "GM555_001_00" } -- the note's examples of what drops coins

-- When ordinary spots have their better form is not in a table either but in the game's code: during Plenty, and in the
-- Ruins of Wyveria, whose seasons have names of their own, during the other two.
local RUINS = "ST105"
local function has_active(region, season) return (season == "FERTILITY") ~= (region == RUINS) end

-- the message with a region's name, if the function for region names doesn't know that region
local REGION_TEXT = { ST502 = "RefEnvironment_0001_0001" }

---------------------------------------------------------------------------------------------------------------------
-- settings

local FILE = "RareResources.json"
local settings = {
    Big = false,      -- the big rare spots that come and go on the map
    Ordinary = false, -- the better form of the ordinary spots: better items or more of them
    AnyTime = false,  -- what these two choose comes in every season and at any time of day
    Fungus = false,   -- the mushroom on carcasses of small monsters
    Coins = false,    -- the coin from things that break
    Stars = {},       -- ["region season"] = { [kind of spot] = true } for those that come first, false: none; only what the player chose
}
local old_ticks -- the same as versions before 1.3.0 have saved it, until the game's tables are there: { [kind of spot] = whether it is ticked }

do
    local saved = json.load_file(FILE)
    if type(saved) == "table" then
        for _, name in ipairs({ "Big", "Ordinary", "AnyTime", "Fungus", "Coins" }) do settings[name] = saved[name] == true end
        for key, kinds in pairs(type(saved.Stars) == "table" and saved.Stars or {}) do
            if type(kinds) == "table" or kinds == false then settings.Stars[key] = kinds end
        end
        for key, kinds in pairs(type(saved.First) == "table" and saved.First or {}) do
            old_ticks = old_ticks or {}
            if type(kinds) == "table" then old_ticks[key] = kinds end
        end
    end
end

---------------------------------------------------------------------------------------------------------------------
-- what the script needs from the game, looked up by name at the start

local LAYOUT = "app.user_data.ExFieldParam_LayoutData"
local LOTTERY = "app.user_data.GimmickEnvironmentSetManagerSetting"
local BYTE, INT, FLOAT = "System.Byte", "System.Int32", "System.Single"

local FIELDS = { -- the type is only checked for numbers
    { "app.VariousDataManager", "_Setting" },
    { "app.user_data.VariousDataManagerSetting", "_ExFieldParam" },
    { "app.user_data.VariousDataManagerSetting", "_GimmickRewardSettingData" },
    { "app.user_data.ExFieldParam", "_FieldLayouts" },
    { "app.user_data.ExFieldParam", "_ForecastMinute", "System.UInt32" },
    { LAYOUT, "_RareTokusanLotParams" },
    { LAYOUT, "_RareTokusanPopNums" },
    { LAYOUT, "_RareTokusanParams" },
    { LAYOUT .. ".cLotByEnvStartParam", "_StartPopProbability", BYTE },
    { LAYOUT .. ".cLotByEnvStartParam", "_PopProbability", BYTE },
    { LAYOUT .. ".cRareTokusanPopNum", "_PopNum", BYTE },
    { LAYOUT .. ".cRareTokusanPopNum", "_Weight", BYTE },
    { LAYOUT .. ".cRareTokusanParam", "_ParamsByEnv" },
    { LAYOUT .. ".cRareTokusanParamByEnv", "_Probability", BYTE },
    { "app.GimmickManager", "_Setting" },
    { "app.user_data.GimmickManagerSetting", "_EnvironmentSetManagerSetting" },
    { LOTTERY, "_RareLotteryProbability", FLOAT },
    { LOTTERY, "_RareLotteryProbabilityEX", FLOAT },
    { LOTTERY, "_RareLotteryMaxNum", INT },
    { LOTTERY, "_RareLotteryTime", FLOAT },
    { LOTTERY, "_RafflesiaLotteryInfo" },
    { LOTTERY .. ".cRafflesiaLotteryInfo", "_Probability", FLOAT },
}

local METHODS = { -- called on an object, by name
    { LAYOUT, "get_Stage" },
    { LAYOUT .. ".cLotByEnvStartParam", "get_EnvType" },
    { LAYOUT .. ".cRareTokusanParamByEnv", "get_EnvType" },
    { LAYOUT .. ".cRareTokusanParam", "get_GimmickEvent" },
    { "app.user_data.GimmickRewardData", "getDataNum" },
    { "app.user_data.GimmickRewardData", "getDataByIndex" },
    { "app.user_data.GimmickRewardData.cData", "get_gimmickId" },
    { "app.user_data.GimmickRewardData.cData", "get_itemId" },
    { "app.user_data.GimmickRewardData.cData", "get_normalProbability" },
}

local FUNCTIONS = {
    gimmick = { "app.ExDef", "GimmickID(app.ExDef.GIMMICK_EVENT)" },
    rarity = { "app.ItemDef", "Rare(app.ItemDef.ID)" },
    item_name = { "app.ItemDef", "RawName(app.ItemDef.ID)" },
    region_name = { "app.GUIUtilApp.MapUtil", "getStageFullName(app.FieldDef.STAGE, System.Guid)" },
    season_name = { "app.MessageUtil", "getEnvironmentMsg(app.EnvironmentType.ENVIRONMENT, app.FieldDef.STAGE)" },
    text = { "via.gui.message", "get(System.Guid)" },
    text_in = { "via.gui.message", "get(System.Guid, via.Language)" },
    text_id = { "via.gui.message", "getGuidByName(System.String)" },
}

local ONLY_SHOWN = { -- if the game has no such function or it fails, the menu leaves out what it would say with it
    event_name = { "app.ExDef", "GimmickEventName(app.ExDef.GIMMICK_EVENT)" },
    spot_name = { "app.GimmickDef", "Name(app.GimmickDef.ID)" },
    active_chances = { "app.user_data.GimmickRewardData.cData", "get_rareProbability" },
    area = { LAYOUT .. ".cRareTokusanParam", "get_AreaNo" },
    language = { "via.gui.GUISystem", "get_MessageLanguage" },
}

local stopped -- why the script switched itself off
local views   -- the menu's texts, nil: to be written
local extras  -- the boxes that can fail alone: { [setting] = { problem = why, ... } }, without those the game has nothing for

local function on(name) return settings[name] and not stopped and extras[name] and not extras[name].problem end
local function beyond(name) return settings[name] and on("AnyTime") end -- season and time of day don't matter for that box

local function typedef(name)
    return sdk.find_type_definition(name) or error("type not found: " .. name)
end

local function method(type_name, name)
    return typedef(type_name):get_method(name) or error("function not found: " .. type_name .. "." .. name)
end

local function check_field(type_name, name, number)
    local field = typedef(type_name):get_field(name) or error("field not found: " .. type_name .. "." .. name)
    if number and field:get_type():get_full_name() ~= number then error("field has changed: " .. type_name .. "." .. name) end
end

local function enum(name) -- { [value] = name }
    local names = {}
    for _, f in ipairs(typedef(name):get_fields()) do
        if f:is_static() and f:is_literal() then names[f:get_data(nil)] = f:get_name() end
    end
    return names
end

local function value(names, wanted)
    for v, name in pairs(names) do
        if name == wanted then return v end
    end
end

local fn, stages, seasons, kinds, guid_type, ENGLISH = {}, nil, nil, nil, nil, nil

local function ask(name, ...) -- one of ONLY_SHOWN, nil without an answer
    local ok, answer = pcall(function(...) return fn[name]:call(...) end, ...)
    return ok and answer or nil
end

local spot_ids = {}
local function spot_id(name) -- nil if the game has no such gathering spot
    if spot_ids[name] == nil then
        local ids = sdk.find_type_definition("app.GimmickDef.ID")
        local id = ids and ids:get_field(name)
        spot_ids[name] = id and id:get_data(nil) or false
    end
    return spot_ids[name] or nil
end

---------------------------------------------------------------------------------------------------------------------
-- changing numbers and putting them back

local changes = {} -- { object, field, the game's number, ours }
local rolling = {} -- [address] = { what the coins' chance is read from, the game's number }, while the game rolls

local function set(object, field, value)
    local before = object:get_field(field)
    if before == value then return end
    changes[#changes + 1] = { object, field, before, value }
    object:set_field(field, value)
    if object:get_field(field) ~= value then error("could not change " .. field) end
end

local function raise(object, field, value) -- what the game never does stays that way
    if object:get_field(field) > 0 then set(object, field, value) end
end

local function put_back(object, field, before, ours) -- if something else has changed the number since, that one stays
    if object:get_field(field) == ours then object:set_field(field, before) end
end

local CERTAIN = 100.0
local COIN_CHANCE = "_CoinSetProbability"

local function coin_back(address)
    local roll = rolling[address]
    if roll then put_back(roll[1], COIN_CHANCE, roll[2], CERTAIN) end
    rolling[address] = nil
end

local undo -- the same for the gathering points, see there

local function restore()
    local list = changes
    changes = {}
    for i = #list, 1, -1 do pcall(put_back, table.unpack(list[i])) end
    for address in pairs(rolling) do pcall(coin_back, address) end
end

local function reason(problem) return (tostring(problem):gsub("^.-%.lua:%d+: ", "")) end

local function guard(fn)
    return function(...)
        if stopped then return end
        local ok, problem = pcall(fn, ...)
        if not ok then
            stopped, views = reason(problem), nil
            log.error("[Rare Resources] " .. tostring(problem))
            restore()
            undo()
        end
    end
end

---------------------------------------------------------------------------------------------------------------------
-- reading the game's tables

local function each(array) -- every element of a game array, none if there is no array
    local i, n = -1, array and array:get_size() or 0
    return function()
        i = i + 1
        while i < n do
            local element = array:get_element(i)
            if element then return element end
            i = i + 1
        end
    end
end

local function plain(boxed) -- a number out of an array of numbers or enums
    if type(boxed) == "number" then return boxed end
    local td = boxed:get_type_definition()
    local field = td:get_field("value__") or td:get_field("m_value") or error("number not readable: " .. td:get_full_name())
    return field:get_data(boxed)
end

local regions, lottery, forecast -- what was read
local spots -- the big ones: { [kind] = { name =, item =, rarity = } }
local finds -- { [gathering spot] = { normal = { item =, rarity = }, active = { item =, rarity = } } }, the rarest of each

local function rarest(row, chances, best)
    local items = row:call("get_itemId")
    for n = 0, math.min(items:get_size(), chances:get_size()) - 1 do
        if plain(chances:get_element(n)) > 0 then
            local item = plain(items:get_element(n))
            local rarity = fn.rarity:call(nil, item)
            if not best.rarity or rarity > best.rarity then best.item, best.rarity = item, rarity end
        end
    end
end

local function read_items(rewards)
    finds = {}
    local function want(id) if id then finds[id] = { normal = {}, active = {} } end end
    want(spot_id(COIN))
    want(spot_id(MUSHROOM))
    for _, list in pairs(SPOTS) do
        for _, name in ipairs(list.active or {}) do want(spot_id(name)) end
        for _, spot in ipairs(list.always or {}) do want(spot_id(spot[1])) end
    end
    for kind in pairs(spots) do want(fn.gimmick:call(nil, kind)) end
    for i = 0, rewards:call("getDataNum") - 1 do
        local row = rewards:call("getDataByIndex", i)
        local found = row and finds[row:call("get_gimmickId")]
        if found then
            rarest(row, row:call("get_normalProbability"), found.normal)
            local chances = ask("active_chances", row)
            if chances then rarest(row, chances, found.active) end
        end
    end
    for kind, spot in pairs(spots) do
        local found = finds[fn.gimmick:call(nil, kind)].normal
        spot.item, spot.rarity = found.item, found.rarity
    end
end

local NO_AREA = 255 -- what the game says for an area it doesn't know

local function new_group(key) return { key = key, draws = {}, kinds = {}, places = {}, areas = {} } end -- what is drawn together

local function add_place(group, kind, area, param)
    if not group.places[kind] then
        group.places[kind], group.areas[kind] = {}, {}
        table.insert(group.kinds, kind)
    end
    table.insert(group.places[kind], param)
    if area and area ~= NO_AREA then group.areas[kind][area] = true end
end

-- seasons: a group for each. every: all of them in one, for when the season doesn't matter. missing: { place in a season
-- in which it never comes, its highest weight in the others }
local function new_region(stage, key)
    local region = { stage = stage, key = key, numbers = {}, seasons = {}, every = new_group(key), missing = {} }
    region.every.seasons = region.seasons
    return region
end

local function read_region(layout)
    local stage = layout:call("get_Stage")
    local region = new_region(stage, stages[stage] or tostring(stage))
    for number in each(layout:get_field("_RareTokusanPopNums")) do table.insert(region.numbers, number) end
    for place in each(layout:get_field("_RareTokusanParams")) do
        local kind, by_season, area = place:call("get_GimmickEvent"), place:get_field("_ParamsByEnv"), ask("area", place)
        local params, highest = {}, 0
        for param in each(by_season and by_season:get_field("_EnvParams")) do
            params[#params + 1], highest = param, math.max(highest, param:get_field("_Probability"))
        end
        for _, param in ipairs(highest > 0 and params or {}) do
            spots[kind] = spots[kind] or { name = kinds[kind] or tostring(kind) }
            add_place(region.every, kind, area, param)
            if param:get_field("_Probability") > 0 then
                local env = param:call("get_EnvType")
                region.seasons[env] = region.seasons[env] or new_group(region.key .. " " .. (seasons[env] or tostring(env)))
                add_place(region.seasons[env], kind, area, param)
            else
                table.insert(region.missing, { param, highest })
            end
        end
    end
    local draws = layout:get_field("_RareTokusanLotParams")
    for draw in each(draws and draws:get_field("_EnvParams")) do
        local season = region.seasons[draw:call("get_EnvType")]
        if season then table.insert(season.draws, draw) end
        table.insert(region.every.draws, draw)
    end
    return region
end

local function rarest_kinds(group) -- all, if the rarity of one isn't known
    local best, result = 0, {}
    for _, kind in ipairs(group.kinds) do best = math.max(best, spots[kind].rarity or math.huge) end
    for _, kind in ipairs(group.kinds) do
        if best == math.huge or spots[kind].rarity == best then result[kind] = true end
    end
    return result
end

local first

-- Which kinds of a group have a star. Unless the player chose otherwise it is the rarest of a season, and with all seasons in
-- one every kind that comes first in one of them. If that is all of them, none has one.
local function stars(group)
    local chosen, result, count = settings.Stars[group.key], {}, 0
    if chosen ~= nil then
        for _, kind in ipairs(group.kinds) do result[kind] = chosen and chosen[spots[kind].name] == true or nil end
        return result
    end
    if not group.seasons then result = rarest_kinds(group) end
    for _, season in pairs(group.seasons or {}) do
        for kind in pairs(first(season)) do result[kind] = true end
    end
    for _ in pairs(result) do count = count + 1 end
    return count < #group.kinds and result or {}
end

function first(group) -- those that come first: the ones with a star, or all if there is none
    local result = stars(group)
    if next(result) then return result end
    for _, kind in ipairs(group.kinds) do result[kind] = true end
    return result
end

local function old_first(group) -- what was ticked before there were stars
    local chosen = old_ticks[group.key] or {}
    local result = group.seasons and {} or rarest_kinds(group)
    for _, season in pairs(group.seasons or {}) do
        for kind in pairs(old_first(season)) do result[kind] = true end
    end
    for _, kind in ipairs(group.kinds) do
        local choice = chosen[spots[kind].name]
        if type(choice) == "boolean" then result[kind] = choice or nil end
    end
    return result
end

local function take_over(group) -- the old ticks become stars: none if all or none were ticked
    local ticked, now, names, count, same = old_first(group), first(group), {}, 0, true
    for _, kind in ipairs(group.kinds) do
        same = same and ticked[kind] == now[kind]
        if ticked[kind] then names[spots[kind].name], count = true, count + 1 end
    end
    if old_ticks[group.key] or not same then settings.Stars[group.key] = count > 0 and count < #group.kinds and names or false end
end

local function take_over_all()
    for _, region in ipairs(old_ticks and regions or {}) do
        for _, season in pairs(region.seasons) do take_over(season) end
        take_over(region.every) -- the last, it depends on the others
    end
    old_ticks = nil
end

local function most(region) -- as many big spots at once as the game has for one draw
    local n = 0
    for _, number in ipairs(region.numbers) do
        if number:get_field("_Weight") > 0 then n = math.max(n, number:get_field("_PopNum")) end
    end
    return n
end

local function apply_region(region)
    if not next(region.seasons) then return end
    local groups = region.seasons
    if beyond("Big") then
        groups = { region.every }
        for _, place in ipairs(region.missing) do set(place[1], "_Probability", place[2]) end
    end
    for _, group in pairs(groups) do
        for _, draw in ipairs(group.draws) do
            raise(draw, "_StartPopProbability", 100)
            raise(draw, "_PopProbability", 100)
        end
        local ones, count = first(group), 0
        for _ in pairs(ones) do count = count + 1 end
        if count < #group.kinds then
            for kind, params in pairs(group.places) do
                for _, param in ipairs(params) do raise(param, "_Probability", ones[kind] and 255 or 1) end
            end
        end
    end
    local at_once = most(region)
    for _, number in ipairs(region.numbers) do
        if number:get_field("_PopNum") < at_once then set(number, "_Weight", 0) end
    end
end

local function apply()
    restore()
    if settings.Big then
        for _, region in ipairs(regions) do apply_region(region) end
        for info in each(lottery:get_field("_RafflesiaLotteryInfo")) do raise(info, "_Probability", 100.0) end
    end
    if settings.Ordinary then
        raise(lottery, "_RareLotteryProbability", 100.0)
        raise(lottery, "_RareLotteryProbabilityEX", 100.0)
        raise(lottery, "_RareLotteryMaxNum", 9999)
    end
end

local function add_listed_regions() -- those without big spots, for the menu
    local known = {}
    for _, region in ipairs(regions) do known[region.key] = true end
    for key in pairs(SPOTS) do
        local stage = value(stages, key)
        if stage and not known[key] then table.insert(regions, new_region(stage, key)) end
    end
    table.sort(regions, function(a, b) return a.stage < b.stage end)
end

-- The tables are there soon after the game starts. Looks every two seconds whether they are (still) the ones read.
local seen, next_look = nil, 0

local function look()
    local data, gimmicks = sdk.get_managed_singleton("app.VariousDataManager"), sdk.get_managed_singleton("app.GimmickManager")
    local setting, other = data and data:get_field("_Setting"), gimmicks and gimmicks:get_field("_Setting")
    local field, rewards = setting and setting:get_field("_ExFieldParam"), setting and setting:get_field("_GimmickRewardSettingData")
    local layouts, draws = field and field:get_field("_FieldLayouts"), other and other:get_field("_EnvironmentSetManagerSetting")
    if not (layouts and draws and rewards) then return end
    local now = { tostring(draws:get_address()) }
    for layout in each(layouts) do now[#now + 1] = tostring(layout:get_address()) end
    now = table.concat(now, " ")
    if now == seen then return end

    restore()
    regions, spots, lottery, forecast = {}, {}, draws, field:get_field("_ForecastMinute")
    for layout in each(layouts) do table.insert(regions, read_region(layout)) end
    if not next(spots) then error("the tables of the rare spots look different from what this version knows") end
    read_items(rewards)
    add_listed_regions()
    take_over_all()
    apply()
    seen, views = now, nil
end

---------------------------------------------------------------------------------------------------------------------
-- the points of the region the player is in, for the box about season and time of day

-- The tables are only half of it: each placed point has seasons of its own, and in the others the game hides it. Those that
-- one of the ticked boxes chooses get all seasons here, and the game does the rest as it does in the right season. It makes
-- all points anew when a region loads, so the script looks every two seconds, from the game's own thread.
local SETS, HOLDER, CONDITION = "app.cGimmickEnvironmentSetManager", "app.cGimmickContextHolder", "app.cContextInstantiateConditionGimmick"
local LIST, GET_LIST = "System.Collections.Generic.List`1<app.cGimmickContextHolder>", "getGimmickList(app.GimmickDef.FIND_CONTEXT_TYPE)"
local GET_ITEM, GET_TIME, GET_CLOCK = "get_Item(System.Int32)", "getTimeZone(System.UInt32)", "getTimeData(System.UInt32)"
local SET_FLAGS, SET_SHOWN = "set_AdaptedEnvironmentFlags(System.UInt32)", "set_IsAdaptedEnvironment(System.Boolean)"
local CHANGE_STATE = "changeState(ace.GimmickDef.BASE_STATE)"
local FLAGS = { FERTILITY = 1, RUIN = 2, ABNORMAL = 4 } -- the seasons of a point
local ALL = 15    -- all of them. With 7, the game's own number for it, the game would forget to take a point off its list
local NOW = 0x88  -- the options with which the game asks for the present time of day
local DAY = 2400  -- the game's clock goes up to this and begins again
local BIG, ORDINARY = 1, 2 -- the first two boxes, to be added up
local codes = {}  -- numbers of the game, by name
local points = {} -- [address] = { condition =, flags = the game's, event = whether it is a big spot }: those that have all seasons
local visit = {}  -- the region the player is in: { boxes =, stage =, first =, at =, count =, sorted =, season =, ... }
local nights, night, clock, opened = 0, false, 0, {} -- how many have begun, whether it is night, [stage] = the last one that opened its blossoms
local bloomed = false -- whether the box has opened a flower

-- nil while the game is loading. season: the last one for which the game has turned the points on and off; nil if there was none
-- since the title screen, because a season's points come up to 100 seconds after it has begun
local function present()
    local gimmicks, sky = sdk.get_managed_singleton("app.GimmickManager"), sdk.get_managed_singleton("app.EnvironmentManager")
    local field = sdk.get_managed_singleton("app.MasterFieldManager")
    local sets, finder = gimmicks and gimmicks:get_field("_EnvironmentSetManager"), gimmicks and gimmicks:get_field("_FindGimmickContext")
    if not (sets and finder and sky and field) then return nil end
    local season = seasons[sets:get_field("_OverCheckEnvironment")]
    return { sets = sets, finder = finder, sky = sky, stage = field:call("get_CurrentStage"), season = FLAGS[season] and season or nil }
end

local function has_big_spots(stage)
    for _, region in ipairs(regions) do
        if region.stage == stage then return next(region.seasons) ~= nil end
    end
end

local function new_point(holder) -- nil if no ticked box chooses it or it needs no help
    local condition = holder:call("get_InstantiateConditionGimmick")
    local flags = condition:call("get_AdaptedEnvironmentFlags")
    if flags & 7 == 7 or flags & 7 == 0 then return nil end -- always or never there
    local class = holder:call("get_Gimmick"):call("get_PopType")
    if not (settings.Big and class == codes.SPECIAL_LARGE or settings.Ordinary and class == codes.SPECIAL) then return nil end
    if condition:call("get_IsEnableEnvironmentRepop") then return nil end -- always there, its season only fills it up again
    return { condition = condition, flags = flags, event = condition:call("get_ExEvent") & 0xFFFFFFFF ~= 0xFFFFFFFF }
end

local function sort_points(list)
    local sorted = {}
    for i = 0, visit.count - 1 do
        local holder = list:call(GET_ITEM, i)
        local address = holder:call("get_InstantiateConditionGimmick"):get_address()
        sorted[address] = points[address] or new_point(holder)
    end
    points = sorted -- not before, so that none is forgotten after an error
end

-- A big spot is only shown while it is there, all others at once. A point that was just fading out is hidden by the game a
-- little later, so this looks again every time.
local function open(point)
    local condition = point.condition
    if condition:call("get_AdaptedEnvironmentFlags") ~= ALL then
        condition:call(SET_FLAGS, ALL)
        if condition:call("get_AdaptedEnvironmentFlags") ~= ALL then error("could not change the seasons of a gathering point") end
    end
    if (not point.event or condition:call("get_IsAdaptedEx")) and not condition:call("get_IsAdaptedEnvironment") then
        condition:call(SET_SHOWN, true)
    end
end

local function close(point, season)
    local condition = point.condition
    if condition:call("get_AdaptedEnvironmentFlags") ~= ALL then return end -- something else has changed it since
    condition:call(SET_FLAGS, point.flags)
    if season and point.flags & FLAGS[season] == 0 then condition:call(SET_SHOWN, false) end
end

local function turn(list, open_them) -- flowers, as the game itself does it
    for i = 0, list:call("get_Count") - 1 do
        local flower = list:call(GET_ITEM, i)
        local state = flower:call("get_Gimmick"):call("get_BaseParam"):call("get_BaseState")
        if (state == codes.ENABLE or state == codes.TO_ENABLE) ~= open_them then
            flower:call(CHANGE_STATE, open_them and codes.TO_ENABLE or codes.TO_DISABLE)
        end
    end
end

local function full_moon(game) -- a Nullable: whether there is a value, then the value
    return game.sets:read_byte(codes.moon) ~= 0 and game.sets:read_byte(codes.moon + 1) ~= 0
end

local function count_nights(game)
    local time, data, before = game.sky:call(GET_TIME, NOW), game.sky:call(GET_CLOCK, NOW), night
    local now = data and data:call("get_Count") or clock
    local passed = (now - clock) % DAY
    night, clock = time == codes.NIGHT or time == codes.MIDNIGHT, now
    -- After a rest it can be the next night already. A clock that was only set back a little has gone on for nearly a day.
    if night and (not before or passed > DAY / 2 and passed < DAY - 5) then nights = nights + 1 end
end

-- The Queen Rafflesia opens when the player comes and as each season begins, as the game itself has it in Plenty. The
-- Ephemeral Blossom opens once a night, by day if the player comes later, and again when the game closes it after a full moon.
local function open_flowers(game)
    local moon = full_moon(game)
    if game.season ~= visit.season or not visit.GM000_152 then visit.GM000_152 = 0 end
    if opened[game.stage] ~= nights or visit.moon and not moon then visit.GM000_153 = 0 end
    visit.season, visit.moon, opened[game.stage] = game.season, moon, nights
    for _, kind in ipairs({ "GM000_152", "GM000_153" }) do -- visit[kind]: how many have been opened, nil if it isn't their turn
        local list = visit[kind] and game.finder:call(GET_LIST, codes[kind])
        local count = list and list:call("get_Count")
        if count ~= visit[kind] then
            bloomed = true
            turn(list, true)
        end
        visit[kind] = count
    end
end

local function close_flowers(game)
    if game.season ~= "FERTILITY" then turn(game.finder:call(GET_LIST, codes.GM000_152), false) end
    if not full_moon(game) then turn(game.finder:call(GET_LIST, codes.GM000_153), false) end
end

function undo(boxes) -- everything as the game has it in the present season. boxes: those that are still ticked
    local all, _, game = points, pcall(present)
    points, boxes = {}, boxes or 0
    game = type(game) == "table" and game or {}
    for _, point in pairs(all) do pcall(close, point, game.season) end
    if boxes & BIG == 0 then
        if bloomed then pcall(close_flowers, game) end -- those of the region that is there
        visit.GM000_152, opened, bloomed = nil, {}, false
    end
    visit.boxes, visit.sorted = boxes, false -- their points are back in the same look
end

local function draw_better_forms(game) -- as often as the game does it in the right season
    local since = game.sets:get_field("_Timer") - game.sets:get_field("_RareRotteryTime")
    if since < 0 or since >= lottery:get_field("_RareLotteryTime") then game.sets:call("executeRareLottery") end
end

local function look_after_points()
    local boxes = on("AnyTime") and (settings.Big and BIG or 0) + (settings.Ordinary and ORDINARY or 0) or 0
    if visit.boxes and visit.boxes ~= boxes then undo(boxes) end
    local game = boxes ~= 0 and present()
    if not game then return end
    count_nights(game)
    local list = has_big_spots(game.stage) and game.finder:call(GET_LIST, codes.ENV_OR_EX)
    local count = list and list:call("get_Count") or 0
    local first_one = count > 0 and list:call(GET_ITEM, 0) or nil
    local at = first_one and first_one:get_address()
    if game.stage ~= visit.stage or at ~= visit.at then
        -- the points are kept until the next list is there: in the passage between two regions there is none, but the last region still is
        visit = { boxes = boxes, stage = game.stage, first = first_one, at = at } -- as long as it is held here, no other gets its address
    end
    local loading = count ~= visit.count
    visit.count, visit.sorted = count, visit.sorted and not loading
    if loading or count == 0 then return end
    if settings.Big then open_flowers(game) end
    if not visit.sorted then sort_points(list) end
    for _, point in pairs(points) do open(point) end
    if settings.Ordinary then
        if visit.sorted then draw_better_forms(game) else game.sets:call("executeRareLottery") end
    end
    visit.sorted = true
end

---------------------------------------------------------------------------------------------------------------------
-- the two single rolls

local CARCASS, BREAKABLE = "app.cEmModuleEraseDie", "app.mcGimmickSetCoin"
local MUSHROOM_CHANCE = "_CreateTochukasouTracePer"

-- A carcass enters its next step. When the time of one of the steps is up, the game rolls with the carcass's own copy of
-- the chance. The number it was copied from is shared by all of that kind and stays as it is.
local function before_step(args)
    local carcass = sdk.to_managed_object(args[2])
    local kind = carcass:get_field("_EmParamEraseDie")
    local chance = kind and kind:get_field(MUSHROOM_CHANCE) or 0
    if chance <= 0 then return end
    local wanted = on("Fungus") and CERTAIN or chance
    if carcass:get_field(MUSHROOM_CHANCE) ~= wanted then carcass:set_field(MUSHROOM_CHANCE, wanted) end
end

-- The coin's chance is read from settings that all things of a kind share, and two threads may roll with them at once. So
-- the first one that comes notes the game's number, and the first one that is done puts it back.
local function before_roll(args)
    if not on("Coins") then return end
    local shared = sdk.to_managed_object(args[2]):call("get__Param")
    local chance = shared and shared:get_field(COIN_CHANCE) or 0
    if chance <= 0 then return end
    local address = shared:get_address()
    thread.get_hook_storage().address = address
    if chance ~= CERTAIN then
        rolling[address] = { shared, chance }
        shared:set_field(COIN_CHANCE, CERTAIN)
    end
end

local function after_roll()
    local address = thread.get_hook_storage().address
    if address then coin_back(address) end
end

---------------------------------------------------------------------------------------------------------------------
-- Each of these three boxes looks up by itself what it needs. Without it only this box is missing, and after an error only
-- this box switches itself off.

extras = { -- look_up: what else to look up; target, before, after: a function of the game's and what happens around it
    AnyTime = {
        fields = { { "app.GimmickManager", "_EnvironmentSetManager" }, { "app.GimmickManager", "_FindGimmickContext" }, { SETS, "_Timer", FLOAT },
            { SETS, "_RareRotteryTime", INT }, { SETS, "_OverCheckEnvironment" }, { SETS, "_IsFullMoon", "System.Nullable`1<System.Boolean>" } },
        methods = { { SETS, "executeRareLottery" }, { "app.cFindGimmickContext", GET_LIST }, { LIST, "get_Count" }, { LIST, GET_ITEM },
            { "app.MasterFieldManager", "get_CurrentStage" }, { "app.EnvironmentManager", GET_TIME }, { "app.EnvironmentManager", GET_CLOCK },
            { "app.cGameCountData_Base", "get_Count" }, { HOLDER, CHANGE_STATE }, { HOLDER, "get_Gimmick" },
            { HOLDER, "get_InstantiateConditionGimmick" }, { "app.cGimmickContext", "get_PopType" }, { "app.cGimmickContext", "get_BaseParam" },
            { "ace.cGimmickBaseParam", "get_BaseState" }, { CONDITION, "get_AdaptedEnvironmentFlags" }, { CONDITION, SET_FLAGS },
            { CONDITION, "get_IsAdaptedEnvironment" }, { CONDITION, SET_SHOWN }, { CONDITION, "get_IsAdaptedEx" }, { CONDITION, "get_ExEvent" },
            { CONDITION, "get_IsEnableEnvironmentRepop" } },
        look_up = function()
            for list, wanted in pairs({ ["app.GimmickDef.FIND_CONTEXT_TYPE"] = { "ENV_OR_EX", "GM000_152", "GM000_153" },
                ["app.GimmickDef.POP_TYPE"] = { "SPECIAL", "SPECIAL_LARGE" }, ["ace.GimmickDef.BASE_STATE"] = { "ENABLE", "TO_ENABLE", "TO_DISABLE" },
                ["app.EnvironmentManager.TIME_ZONE"] = { "NIGHT", "MIDNIGHT" } }) do
                local names = enum(list)
                for _, name in ipairs(wanted) do codes[name] = value(names, name) or error("not found: " .. list .. "." .. name) end
            end
            codes.moon = typedef(SETS):get_field("_IsFullMoon"):get_offset_from_base()
        end,
    },
    Fungus = {
        fields = { { CARCASS, "_EmParamEraseDie" }, { CARCASS, MUSHROOM_CHANCE, FLOAT }, { "app.user_data.EmParamEraseDie", MUSHROOM_CHANCE, FLOAT } },
        methods = {},
        target = { CARCASS, "changeState(app.cEmModuleEraseDie.STATE, System.Boolean)" },
        before = before_step,
    },
    Coins = {
        fields = { { "app.user_data.GimmickMcParamSetCoin", COIN_CHANCE, FLOAT } },
        methods = { { BREAKABLE, "get__Param" } },
        target = { BREAKABLE, "requestSetCoin(System.Nullable`1<via.vec3>, System.Nullable`1<via.Quaternion>)" },
        before = before_roll,
        after = after_roll,
    },
}

local function look_up_extras()
    for name, extra in pairs(extras) do
        local ok, problem = pcall(function()
            for _, f in ipairs(extra.fields) do check_field(f[1], f[2], f[3]) end
            for _, m in ipairs(extra.methods) do method(m[1], m[2]) end
            if extra.look_up then extra.look_up() end
            if extra.target then extra.method = method(extra.target[1], extra.target[2]) end
        end)
        if not ok then
            extras[name] = nil
            log.warn("[Rare Resources] " .. name .. " left out: " .. tostring(problem))
        end
    end
end

local function fail(name, problem)
    extras[name].problem, views = reason(problem), nil
    log.error("[Rare Resources] " .. name .. ": " .. tostring(problem))
end

local function watched(name, call)
    return function(args)
        local ok, problem = pcall(call, args)
        if ok or extras[name].problem then return end
        fail(name, problem)
        pcall(call, args) -- once more, now that the box is off: this puts the number of this one back
        for address in pairs(rolling) do pcall(coin_back, address) end
    end
end

local function set_hooks() -- a box that was never ticked has none
    for name, extra in pairs(extras) do
        if extra.method and settings[name] and not extra.hooked then
            local before, after = watched(name, extra.before), watched(name, extra.after or function() end)
            local ok, problem = pcall(sdk.hook, extra.method, before, function(result)
                after()
                return result
            end)
            extra.hooked = ok
            if not ok then fail(name, problem) end
        end
    end
end

---------------------------------------------------------------------------------------------------------------------
-- the start

guard(function()
    for name, m in pairs(ONLY_SHOWN) do -- first, so that an error is said in the game's language
        local found, f = pcall(method, m[1], m[2])
        fn[name] = found and f or nil
    end
    for _, f in ipairs(FIELDS) do check_field(f[1], f[2], f[3]) end
    for _, m in ipairs(METHODS) do method(m[1], m[2]) end
    for name, m in pairs(FUNCTIONS) do fn[name] = method(m[1], m[2]) end
    stages, seasons, kinds = enum("app.FieldDef.STAGE"), enum("app.EnvironmentType.ENVIRONMENT"), enum("app.ExDef.GIMMICK_EVENT")
    guid_type = typedef("System.Guid")
    ENGLISH = value(enum("via.Language"), "English") or error("via.Language has no English")
    look_up_extras()
    set_hooks()

    re.on_frame(guard(function()
        local now = os.clock()
        if now < next_look then return end
        next_look = now + 2
        look()
    end))
    local next_turn = 0
    re.on_pre_application_entry("UpdateBehavior", function()
        local now = os.clock()
        if stopped or not (seen and extras.AnyTime) or now < next_turn then return end
        next_turn = now + 2
        local ok, problem = pcall(look_after_points)
        if ok then return end
        fail("AnyTime", problem)
        undo()
        guard(apply)()
    end)
    re.on_script_reset(function()
        stopped = "scripts reset" -- a roll in another thread can still reach the hooks before they are gone
        restore()
        undo()
    end)
end)()

---------------------------------------------------------------------------------------------------------------------
-- words and names

local spoken = {} -- what the menu is being written in: column = the one of LABELS, language = the names' (nil: the game's own),
                   -- names = whether the game had one
local letters     -- every letter in it that a font may lack, for the game's own language

local function use(s)
    if spoken.language then return s end
    for _, code in utf8.codes(s) do
        if code > 0xFF then letters[code] = true end
    end
    return s
end

local function label(key, values) -- nil if there is nothing to fill a gap with
    local complete = true
    local s = LABELS[key][spoken.column]:gsub("{(%w+)}", function(gap)
        local filling = values and values[gap]
        complete = complete and filling ~= nil
        return filling
    end)
    return complete and use(s) or nil
end

local function text(guid, depth) -- nil if the game has none
    local s
    if spoken.language then s = fn.text_in:call(nil, guid, spoken.language) else s = fn.text:call(nil, guid) end
    if type(s) ~= "string" or s == "" or s:find("#Rejected#", 1, true) then return nil end
    s = s:gsub("<REF ([^>]+)>", function(name)
        return (depth or 0) < 3 and text(fn.text_id:call(nil, name), (depth or 0) + 1) or ""
    end)
    s = s:gsub("<[^>]*>", ""):gsub("%s+", " ")
    if s == "" then return nil end
    spoken.names = true
    return use(s)
end

local function item_text(item) return item and text(fn.item_name:call(nil, item)) end

local function season_text(region, season)
    local stage, env = value(stages, region), value(seasons, season)
    return stage and env and text(fn.season_name:call(nil, env, stage)) or nil
end

local function region_text(region)
    local guid, stage = ValueType.new(guid_type), value(stages, region)
    local name = stage and fn.region_name:call(nil, stage, guid) and text(guid)
    return name or REGION_TEXT[region] and text(fn.text_id:call(nil, REGION_TEXT[region])) or nil
end

local function event_text(kind) -- what the map and the forecast call a kind of big spot
    local guid = ask("event_name", nil, kind)
    return guid and text(guid)
end

local function spot_text(name)
    local id = spot_id(name)
    local guid = id and ask("spot_name", nil, id)
    return guid and text(guid)
end

local function found(name) -- what a gathering spot gives
    return finds[spot_id(name)] or { normal = {}, active = {} }
end

local function join(list, last) -- last: what stands before the last one instead of a comma
    if not last or #list < 2 then return table.concat(list, label("list")) end
    return table.concat(list, label("list"), 1, #list - 1) .. last .. list[#list]
end

local function areas(numbers, last)
    return label(#numbers == 1 and "area" or "areas", { n = join(numbers, last) })
end

local function split_areas(s)
    local numbers = {}
    for number in s:gmatch("%S+") do numbers[#numbers + 1] = number end
    return numbers
end

---------------------------------------------------------------------------------------------------------------------
-- what the menu says

local GREY = 0xFFA0A0A0

local function some(...) -- a list of those that aren't nil
    local list = {}
    for i = 1, select("#", ...) do list[#list + 1] = (select(i, ...)) end
    return list
end

-- The lines at the top: { name = the setting, title = what it is about, label = what the box does, notes =, failed = }. The one
-- without a title belongs to the two before it.
local function write_boxes()
    local plenty, minutes = season_text("ST101", "FERTILITY"), math.ceil(lottery:get_field("_RareLotteryTime") / 60)
    local bloom = beyond("Big") and label("bloom_always", { a = spot_text(FLOWER), b = spot_text(BLOSSOM) })
        or not beyond("Big") and label("bloom", { flower = spot_text(FLOWER), season = plenty }) or nil
    local active = beyond("Ordinary") and { label("within", { n = minutes }) }
        or some(label("during", { season = plenty, n = minutes }), label("during_in",
            { region = region_text(RUINS), a = season_text(RUINS, "RUIN"), b = season_text(RUINS, "ABNORMAL") }))
    local at_once = 0
    for _, region in ipairs(regions) do at_once = math.max(at_once, next(region.seasons) and most(region) or 0) end
    local boxes = {
        { name = "Big", title = label("big_title"), label = label("big_box", { n = at_once }), notes = some(label("after_rest", { n = forecast }), bloom) },
        { name = "Ordinary", title = label("ordinary_title"), label = label("ordinary_box"), notes = active },
    }
    if extras.AnyTime then
        table.insert(boxes, { name = "AnyTime", title = label("both_title"), label = label("any_time_box"), notes = {}, idle = not (settings.Big or settings.Ordinary) })
    end
    if extras.Fungus then
        table.insert(boxes, { name = "Fungus", title = label("fungus_title"),
            label = label("fungus_box", { item = item_text(found(MUSHROOM).normal.item) or MUSHROOM }),
            notes = some(label("fungus_note", { bonepile = spot_text(BONEPILE) })) })
    end
    if extras.Coins then
        local examples = {}
        for gap, name in pairs(DROPPERS) do examples[gap] = spot_text(name) end
        table.insert(boxes, { name = "Coins", title = item_text(found(COIN).normal.item) or COIN, label = label("coins_box"),
            notes = some(label("coins_note", examples)) })
    end
    for _, box in ipairs(boxes) do
        local problem = extras[box.name] and extras[box.name].problem
        if problem then box.failed = label("box_stopped") .. " " .. problem end
    end
    return boxes
end

-- One row of a region's list. The groups come in this order, in each of them the rarest first.
-- sign: the box that has to do with it, works: whether that box changes something for it now
local BIG, ACTIVE, ALWAYS, THE_COIN, DROPS = 1, 2, 3, 4, 5

local function add_row(rows, group, item, rarity, where, sign, works, kind)
    if not (where and item) then return end
    rows[#rows + 1] = { group = group, order = #rows, item = item, rarity = rarity and tostring(rarity + 1) or "", -- as the game shows it
        where = where, sign = sign, works = works, kind = kind }
end

local function sorted(rows)
    table.sort(rows, function(a, b)
        if a.group ~= b.group then return a.group < b.group end
        local x, y = tonumber(a.rarity) or 0, tonumber(b.rarity) or 0
        if x ~= y then return x > y end
        return a.order < b.order
    end)
    return rows
end

local function big_where(group, kind)
    local name, numbers = event_text(kind), {}
    for number in pairs(group.areas[kind]) do numbers[#numbers + 1] = number end
    table.sort(numbers)
    local where = #numbers > 0 and areas(numbers) or nil
    return label("big", { spot = name, areas = where }) or name or where or ""
end

local function add_big(rows, group)
    for _, kind in ipairs(group and group.kinds or {}) do
        local spot = spots[kind]
        add_row(rows, BIG, item_text(spot.item) or spot.name, spot.rarity, big_where(group, kind), "Big", settings.Big, kind)
    end
end

local function add_active(rows, list)
    for _, spot in ipairs(list.active or {}) do
        local it = found(spot).active
        add_row(rows, ACTIVE, item_text(it.item), it.rarity, label("active", { spot = spot_text(spot) }), "Ordinary", settings.Ordinary)
    end
end

local function areas_of(spot, season) -- in that season or, without one, in every season; none if it isn't there
    if not beyond("Big") then return split_areas(spot[season or 2] or "") end
    local numbers, known = {}, {}
    for key, s in pairs(season and {} or spot) do
        for _, number in ipairs(key ~= 1 and split_areas(s) or {}) do
            if not known[number] then numbers[#numbers + 1], known[number] = number, true end
        end
    end
    table.sort(numbers, function(a, b) return tonumber(a:match("%d+")) < tonumber(b:match("%d+")) end)
    return numbers
end

local function add_always(rows, list, season)
    for _, spot in ipairs(list.always or {}) do
        local name, numbers, it, key = spot[1], areas_of(spot, season), found(spot[1]).normal, "fixed"
        if name == BLOSSOM and not beyond("Big") then key = "moon" end
        if name == FLOWER and not settings.Big then key = "maybe" end
        if #numbers > 0 then
            local blooms = name == FLOWER and settings.Big or name == BLOSSOM and beyond("Big")
            add_row(rows, ALWAYS, item_text(it.item), it.rarity, label(key, { spot = spot_text(name), areas = areas(numbers) }),
                (name == FLOWER or name == BLOSSOM) and "Big" or nil, blooms)
        end
    end
end

local function season_rows(region, env)
    local rows, list = {}, SPOTS[region.key] or {}
    if not beyond("Big") then add_big(rows, region.seasons[env]) end
    if not beyond("Ordinary") and has_active(region.key, seasons[env]) then add_active(rows, list) end
    add_always(rows, list, seasons[env])
    return sorted(rows)
end

local function every_season_rows(region)
    local rows, list = {}, SPOTS[region.key] or {}
    if beyond("Big") then add_big(rows, region.every) end
    if beyond("Ordinary") then add_active(rows, list) end
    add_always(rows, list)
    local it = found(COIN).normal
    if list.coin then
        local where = list.coin == "daily" and label("daily") or label("coin", { areas = areas(split_areas(list.coin), label("last")) })
        add_row(rows, THE_COIN, item_text(it.item), it.rarity, where)
    end
    local droppers = {}
    for _, name in ipairs(list.coin_from or {}) do droppers[#droppers + 1] = spot_text(name) end
    if #droppers > 0 then
        add_row(rows, DROPS, item_text(it.item), it.rarity, label("drops", { list = join(droppers) }), "Coins", on("Coins"))
    end
    return sorted(rows)
end

local function envs_of(region) -- the three seasons and any other in which the region has big spots, in the game's order
    local envs = {}
    for env in pairs(region.seasons) do envs[#envs + 1] = env end
    for _, name in ipairs({ "RUIN", "ABNORMAL", "FERTILITY" }) do
        local env = value(seasons, name)
        if env and not region.seasons[env] then envs[#envs + 1] = env end
    end
    table.sort(envs)
    return envs
end

-- Seasons with the same rows and the same stars share a block: { names =, seasons =, choice =, rows = }
local function write_blocks(region)
    local blocks, by_rows = {}, {}
    for _, env in ipairs(envs_of(region)) do
        local rows, season, same = season_rows(region, env), region.seasons[env], {}
        local choice = season and #season.kinds > 1 and not beyond("Big")
        local ones = choice and stars(season) or {}
        for i, row in ipairs(rows) do same[i] = table.concat({ row.item, row.where, tostring(row.kind), tostring(ones[row.kind]) }, "\t") end
        same = table.concat(same, "\n")
        if not by_rows[same] then
            by_rows[same] = { seasons = {}, names = {}, choice = choice, rows = rows }
            if #rows > 0 then table.insert(blocks, by_rows[same]) end
        end
        table.insert(by_rows[same].seasons, season)
        table.insert(by_rows[same].names, season_text(region.key, seasons[env]) or seasons[env] or tostring(env))
    end
    table.insert(blocks, { seasons = { region.every }, names = { label("every") }, rows = every_season_rows(region),
        choice = beyond("Big") and #region.every.kinds > 1 })
    for _, block in ipairs(blocks) do
        for i = 1, #block.names - 1 do block.names[i] = block.names[i] .. label("list") end
    end
    return blocks
end

local function write_regions()
    local list = {}
    for _, region in ipairs(regions) do
        if next(region.seasons) or SPOTS[region.key] then
            local lines = { key = region.key, title = region_text(region.key) or region.key, blocks = write_blocks(region) }
            for _, block in ipairs(lines.blocks) do
                if block.choice then lines.first = label("first") end
            end
            list[#list + 1] = lines
        end
    end
    return list
end

local function write_view()
    if stopped then return { message = { label("stopped"), stopped } } end
    if not seen then return { message = { label("loading") }, color = GREY } end
    spoken.names = nil
    local view = { boxes = write_boxes(), regions = write_regions(), after_rest = label("after_rest", { n = forecast }),
        headings = { season = label("season"), item = label("item"), rarity = label("rarity"), spot = label("spot") } }
    if spoken.names then return view end -- else the game has no texts yet
    return { message = { label("loading") }, color = GREY, again = os.clock() + 1 }
end

local function labels_column()
    local code = ask("language", nil)
    return code == 12 and 2 or code == 13 and 3 or 1
end

local function write_views() -- 1: in the game's language, 2: in English, if no font has the letters for the first
    letters, views = {}, {}
    spoken = { column = labels_column() }
    views[1] = write_view()
    spoken = { column = 1, language = ENGLISH or 1 }
    views[2] = write_view()
end

---------------------------------------------------------------------------------------------------------------------
-- a font that has the letters

-- The one in use, else one of the usual files in reframework/fonts, else none and the menu is in English. A letter that
-- is missing is drawn as a stand-in, so it is as wide as one that no font has.
local FONTS = { false, "NotoSansSC-Regular.otf", "NotoSansSC-Medium.ttf", "NotoSansSC-Bold.otf", "NotoSansTC-Regular.otf",
    "NotoSansJP-Regular.otf", "NotoSansKR-Regular.otf", "NotoSansKR-Bold.otf" }
local RANGES = { 0x20, 0xFF, 0x100, 0x17F, 0x370, 0x3FF, 0x400, 0x4FF, 0x2000, 0x206F, 0x3000, 0x30FF, 0x4E00, 0x9FFF,
    0xAC00, 0xD7A3, 0xFF00, 0xFFEF, 0 }
local font = { index = 1 } -- index: which one of the list, nil once all have failed; good: it has all letters

local function width(s) return imgui.calc_text_size(s).x end

local function all_readable()
    local missing, half = width("\u{10FFFD}"), width("\u{FF71}")
    for code in pairs(letters) do
        if width(utf8.char(code)) == missing then
            -- in a Chinese or Japanese font the stand-in may be as wide as its characters, but not as a narrow one
            local wide = code >= 0x3000 and code <= 0x9FFF or code >= 0xFF00 and code <= 0xFFEF
            if not wide or half == missing then return false end
        end
    end
    return true
end

local unfinished = {} -- how to end what has begun in the menu, so that an error leaves nothing open

local function begun(how, n) unfinished[#unfinished + 1] = { how, n } end

local function finish()
    local how, n = table.unpack(table.remove(unfinished))
    if n then how(n) else how() end
end

local function with_font(draw)
    if font.id then
        imgui.push_font(font.id)
        begun(imgui.pop_font)
    end
    draw()
    if font.id then finish() end
end

-- Tries one font per frame, because a font that was just loaded may not be ready yet. Returns which view can be read.
local function readable_view()
    if font.good then return 1 end
    if not font.index then return 2 end
    with_font(function() font.good = all_readable() end)
    if font.good then return 1 end
    font.index, font.id = font.index + 1, nil
    if FONTS[font.index] then
        font.id = imgui.load_font(FONTS[font.index], imgui.get_default_font_size and imgui.get_default_font_size() or 18, RANGES)
    else
        font.index = nil
    end
    return 2
end

---------------------------------------------------------------------------------------------------------------------
-- the menu

local clicked -- what a click does, once the menu is drawn

-- REFramework has no line breaks of its own: a message that is wider than the window goes on in the next line. A line may
-- end at a space or next to a Chinese letter, best after a mark. A longer word, such as a function's name, is cut.
local MARKS = { [0x2C] = true, [0x3002] = true, [0xFF0C] = true, [0xFF1A] = true } -- ,。，：
local CHINESE = 0x2E80 -- the first of the Chinese letters

local function may_end(before, after)
    if before == 0x20 then return true end
    return (before >= CHINESE or after >= CHINESE) and not MARKS[after]
end

local function split(s, room)
    if width(s) <= room then return { s } end
    local parts, from, stop, mark = {}, 1, 1, 1 -- where the line begins, the last places where it may end and where it had better
    local before, last = 0x20, nil -- the letter before and the last one that is no space
    for at, code in utf8.codes(s) do
        if may_end(before, code) then
            stop = at
            if MARKS[last] then mark = at end
        end
        before, last = code, code ~= 0x20 and code or last
        while at > from and code ~= 0x20 and width(s:sub(from, utf8.offset(s, 2, at) - 1)) > room do
            local to = stop > from and stop or at
            if mark > from and width(s:sub(from, mark - 1)) > room / 2 then to = mark end
            parts[#parts + 1], from = s:sub(from, to - 1), to
        end
    end
    parts[#parts + 1] = s:sub(from)
    return parts
end

local function write(s, color)
    local room = imgui.get_window_size().x - imgui.get_cursor_pos().x - 30 -- the edge and the scroll bar
    for _, part in ipairs(split(s, room)) do
        if color then imgui.text_colored(part, color) else imgui.text(part) end
    end
end

local function save()
    json.dump_file(FILE, settings)
    set_hooks()
    apply()
end

local function tick(name, ticked)
    settings[name], views = ticked, nil
    if extras[name] then extras[name].problem = nil end -- ticked again after an error: another try
    save()
end

local function choose(of_seasons, kind, on)
    for _, season in ipairs(of_seasons) do
        local names = {}
        for k in pairs(stars(season)) do names[spots[k].name] = true end
        names[spots[kind].name] = on or nil
        settings.Stars[season.key] = next(names) and names or false -- false, because an empty table isn't saved
    end
    save()
end

-- At the top a line for each thing the script does: a sign, what it is about, a box. Below that the regions with what is rare
-- there. A row has the sign of the box that changes something for it, in colour while it does. A star is for what comes first.
local draw_view = (function()
    local WHITE, PALE, LINE, HOLE = 0xFFFFFFFF, 0xFF6E6A6A, 0x28FFFFFF, 0xFF1C1A19 -- 0xAABBGGRR
    local COLOUR = { Big = 0xFF5CC8F8, Ordinary = 0xFFFFBE6A, Fungus = 0xFFE8A6D2, Coins = 0xFFA6D48C } -- gold, blue, lilac, green
    local FRAME, TICK = 7, 18 -- the numbers of imgui's colours for a box and its tick
    local FOR_TOOLTIP = 4096 -- imgui's way to ask whether the mouse rests on something
    local SEASON, SPOT, LITTLE = 9, 14, 8 -- in letters: how wide seasons may be, the room gathering points need beside them, and at all

    local letter, padding, high, gap, line -- in pixels: a letter, the edge of a box, a box, what is between it and its text, a line
    local sign_wide
    local left, right, y -- where a line begins and ends, and where the next one goes
    local canvas, to_x, to_y -- what signs and lines are drawn on, and what makes a place in the window one on the screen
    -- how wide a text is, and what is left of one that doesn't fit, with the room it had: the same as long as the letters are,
    -- which means as long as one text has this width in this font
    local widths, cut, letters_wide, letters_of = {}, {}, 0, nil

    local function point(x, up) return Vector2f.new(x, up) end
    local function width(s)
        widths[s] = widths[s] or imgui.calc_text_size(s).x
        return widths[s]
    end
    local function hint(s) if s ~= "" and imgui.is_item_hovered(FOR_TOOLTIP) then imgui.set_tooltip(s) end end

    -- What fits, and whether that is less than everything
    local ENDS = {}
    for _, c in utf8.codes(" ,.:;(\u{3001}\u{3002}\u{FF0C}\u{FF1A}\u{FF1B}\u{FF08}") do ENDS[c] = true end
    local function fit(s, room)
        if width(s) <= room then return s, false end
        local short = cut[s]
        if not short or short.room ~= room then
            short = { room = room, text = s }
            repeat
                short.text = short.text:sub(1, (utf8.offset(short.text, -1) or 1) - 1)
            until short.text == ""
                or width(short.text .. "\u{2026}") <= room and not ENDS[utf8.codepoint(short.text, utf8.offset(short.text, -1))]
            cut[s] = short
        end
        return short.text .. "\u{2026}", true
    end

    -- Text up to a place, and what the mouse shows there: all of it if it was cut, and more
    local function draw_text(s, x, colour, up_to, more)
        local part, short = fit(s, (up_to or right) - x)
        imgui.set_cursor_pos(point(x, y + padding))
        imgui.text_colored(part, colour)
        hint((short and s or "") .. (short and more and "\n" or "") .. (more or ""))
    end

    -- A star with that many points, or a sparkle: every point is a triangle that reaches into the middle
    local function draw_points(x, up, n, r, inner, colour)
        local function corner(i, far)
            local turn = (i / n - 0.5) * math.pi
            return x + math.cos(turn) * far, up + math.sin(turn) * far
        end
        for i = 0, 2 * n - 2, 2 do
            local tip_x, tip_y = corner(i, r)
            local function side(k)
                local a, b = corner(k, inner)
                return point(tip_x + (a - tip_x) * 1.4, tip_y + (b - tip_y) * 1.4)
            end
            canvas:add_triangle_filled(point(tip_x, tip_y), side(i - 1), side(i + 1), colour)
        end
        canvas:add_circle_filled(point(x, up), inner * 0.9, colour, 12)
    end

    local function draw_star(x, up, filled, colour) -- x and up: its middle
        x, up = x + to_x, up + to_y + letter * 0.03
        local r = letter * 0.46
        if filled then return draw_points(x, up, 5, r, r * 0.45, colour) end
        r = r * 0.92
        local corners = {}
        for i = 0, 10 do
            local turn, far = (i / 5 - 0.5) * math.pi, i % 2 == 0 and r or r * 0.45
            corners[i] = point(x + math.cos(turn) * far, up + math.sin(turn) * far)
        end
        for i = 1, 10 do canvas:add_line(corners[i - 1], corners[i], colour, math.max(1.0, letter * 0.06)) end
    end

    local SIGNS = { -- at: makes a place in letters one on the screen
        Big = function(at, colour) -- a cut gem
            local a, b, c, d = at(0.2, 0.17), at(0.62, 0.17), at(0.82, 0.43), at(0.0, 0.43)
            for _, part in ipairs({ { a, b, c }, { a, c, d }, { a, b, d }, { b, c, d }, { at(0.0, 0.41), at(0.82, 0.41), at(0.41, 0.93) } }) do
                canvas:add_triangle_filled(part[1], part[2], part[3], colour)
            end
            local thin = math.max(1.0, letter * 0.05)
            canvas:add_line(at(0.0, 0.43), at(0.82, 0.43), HOLE, thin)
            if letter < 22 then return end -- too small for more
            canvas:add_line(at(0.27, 0.43), at(0.41, 0.93), HOLE, thin)
            canvas:add_line(at(0.55, 0.43), at(0.41, 0.93), HOLE, thin)
        end,
        Ordinary = function(at, colour) -- a sparkle with a small one beside it
            local big, small = at(0.35, 0.58), at(0.68, 0.26)
            draw_points(big.x, big.y, 4, letter * 0.4, letter * 0.14, colour)
            draw_points(small.x, small.y, 4, letter * 0.18, letter * 0.07, colour)
        end,
        Fungus = function(at, colour) -- a mushroom: a disc, half of it hidden, and a stem
            canvas:add_circle_filled(at(0.41, 0.5), letter * 0.38, colour, 24)
            canvas:add_line(at(0.0, 0.73), at(0.82, 0.73), HOLE, letter * 0.4)
            canvas:add_line(at(0.41, 0.5), at(0.41, 0.86), colour, letter * 0.22)
            canvas:add_circle_filled(at(0.41, 0.84), letter * 0.11, colour, 12)
        end,
        Coins = function(at, colour) -- a coin: a disc in a ring
            canvas:add_circle_filled(at(0.41, 0.54), letter * 0.37, colour, 24)
            canvas:add_circle_filled(at(0.41, 0.54), letter * 0.28, HOLE, 24)
            canvas:add_circle_filled(at(0.41, 0.54), letter * 0.2, colour, 20)
        end,
    }

    local function draw_sign(name, x, colour)
        local from, top = x + to_x, y + to_y + padding
        SIGNS[name](function(a, b) return point(from + a * letter, top + b * letter) end, colour)
    end

    -- colours: { number, colour, ... }. The changed value, nil without a click
    local function draw_check(s, key, x, on, enabled, colours)
        imgui.set_cursor_pos(point(x, y))
        imgui.begin_disabled(not enabled)
        begun(imgui.end_disabled)
        for i = 1, #colours, 2 do imgui.push_style_color(colours[i], colours[i + 1]) end
        begun(imgui.pop_style_color, #colours // 2)
        local changed, now = imgui.checkbox(s .. "###" .. key, on)
        finish()
        finish()
        if changed then return now end
    end

    local function draw_top(boxes)
        local titles, labels = 0, 0
        for _, box in ipairs(boxes) do titles, labels = math.max(titles, width(box.title or "")), math.max(labels, width(box.label)) end
        local first_x = left + sign_wide + gap
        local x = first_x + titles + letter
        local two = x + high + gap + labels > right -- then what it is about has a line of its own
        if two then x = first_x + letter * 0.1 // 1 end
        local note_x = x + high + gap + labels + letter
        local tied = {} -- the heights of the boxes that belong together
        for _, box in ipairs(boxes) do
            local notes = table.concat(box.notes, "\n")
            if box.title then
                if SIGNS[box.name] then draw_sign(box.name, left, COLOUR[box.name]) end
                draw_text(box.title, first_x, COLOUR[box.name] or box.idle and PALE or WHITE, two and right or x - gap, notes ~= "" and notes or nil)
                if two then y = y + line end
            end
            local on = settings[box.name] and not box.failed
            local s, short = fit(box.label, right - x - high - gap)
            local now = draw_check(s, box.name, x, on, not box.idle, { TICK, COLOUR[box.name] or WHITE })
            hint((short and box.label or "") .. (short and notes ~= "" and "\n" or "") .. notes)
            if now ~= nil then clicked = function() tick(box.name, now) end end
            if box.notes[1] and note_x + letter * LITTLE <= right then
                -- the dots also say that there are more notes
                local note = fit(box.notes[1] .. (box.notes[2] and "\u{2026}" or ""), right - note_x)
                draw_text(note, note_x, GREY, right, note ~= box.notes[1] and notes or nil)
            end
            if box.name == "Big" or box.name == "Ordinary" then
                tied[#tied + 1] = y + to_y + high / 2
            elseif box.name == "AnyTime" then
                local colour, edge, at = on and not box.idle and GREY or PALE, x + to_x - letter * 0.35 // 1, y + to_y + high / 2
                for _, up in ipairs({ tied[1], tied[2], at }) do canvas:add_line(point(edge, up), point(x + to_x, up), colour, 2.0) end
                canvas:add_line(point(edge, tied[1] - 1), point(edge, at + 1), colour, 2.0)
            end
            y = y + line
            if box.failed then
                draw_text(box.failed, x, WHITE)
                y = y + line
            end
        end
        y = y + gap
    end

    local function season_lines(block) -- the names of its seasons, in as many lines as they need
        local lines = { "" }
        for _, name in ipairs(block.names) do
            if lines[#lines] ~= "" and width(lines[#lines] .. name) > letter * SEASON then lines[#lines + 1] = "" end
            lines[#lines] = lines[#lines] .. name
        end
        return lines
    end

    -- Where the columns are, the same for all regions. Without the room for it each season stands above its rows, and in a
    -- narrow window only the mouse shows where something is.
    local function place_columns(view, outside)
        local head = view.headings
        local season, name, rarity, title, starred = width(head.season), width(head.item), width("10"), 0, false
        for _, region in ipairs(view.regions) do
            title, starred = math.max(title, width(region.title)), starred or region.first ~= nil
            for _, block in ipairs(region.blocks) do
                for _, s in ipairs(season_lines(block)) do season = math.max(season, math.min(width(s), letter * SEASON)) end
                for _, row in ipairs(block.rows) do name = math.max(name, width(row.item)) end
            end
        end
        -- behind the longest name of a region, which has a small triangle before it, begins what the stars mean
        local at = { first = (outside + letter + (padding + 2) * 2 + title + letter * 0.8) // 1 }
        local function place(from)
            at.star = left + from
            at.sign = at.star + (starred and high + gap or 0)
            at.name = at.sign + sign_wide + gap
            at.rarity = at.name + name + letter * 0.8 // 1
            at.spot = at.rarity + math.max(rarity, width(head.rarity)) + letter * 0.8 // 1
            return right - at.spot
        end
        at.beside, at.heads = place(math.max(season + letter * 0.8 // 1, at.first - left)) >= letter * SPOT, true
        if not at.beside and place(0) < letter * LITTLE then
            at.spot, at.heads = nil, at.rarity + width(head.rarity) <= right
            if not at.heads then at.rarity = math.min(at.rarity, right - rarity) end
        end
        at.first = math.max(at.first, at.star)
        return at
    end

    local function draw_row(block, row, at, view, ones, region)
        if block.choice and row.kind then
            local on = ones[row.kind] == true
            local now = draw_check("", block.seasons[1].key .. " " .. row.kind, at.star, on, settings.Big, { FRAME, 0, TICK, 0 })
            hint(region.first .. "\n" .. view.after_rest)
            draw_star(at.star + high / 2, y + high / 2, on, not settings.Big and PALE or on and COLOUR.Big or GREY)
            if now ~= nil then clicked = function() choose(block.seasons, row.kind, now) end end
        end
        if row.sign then draw_sign(row.sign, at.sign, row.works and COLOUR[row.sign] or PALE) end
        local rarity = view.headings.rarity .. " " .. row.rarity
        draw_text(row.item, at.name, WHITE, at.rarity - gap, not at.spot and rarity .. "\n" .. row.where or nil)
        draw_text(row.rarity, at.rarity, GREY)
        if at.spot then draw_text(row.where, at.spot, GREY) end
        y = y + line
    end

    local function draw_block(block, at, view, region)
        local function draw_line(from) canvas:add_line(point(from + to_x, y + to_y - 2), point(right + to_x, y + to_y - 2), LINE, 1.0) end
        local name, lines, ones = table.concat(block.names), season_lines(block), block.choice and stars(block.seasons[1]) or {}
        draw_line(left)
        if not at.beside then
            draw_text(name, left, GREY)
            y = y + line
        end
        for i, row in ipairs(block.rows) do
            if i > 1 or not at.beside then draw_line(at.star) end
            if at.beside and lines[i] then
                local s = i == #block.rows and table.concat(lines, "", i) or lines[i]
                draw_text(s, left, WHITE, at.star - gap, #s < #name and name or nil)
            end
            draw_row(block, row, at, view, ones, region)
        end
    end

    local function draw_legend(region, at, title_y) -- what a star means: beside the title of the region, else below it
        local below, x = y, at.first
        local beside = x + high + gap + width(region.first) <= right
        if beside then y = title_y - padding else x = at.star end
        draw_star(x + high / 2, y + high / 2, true, settings.Big and COLOUR.Big or PALE)
        draw_text(region.first, x + high + gap, GREY)
        y = beside and below or y + line
    end

    local function draw_region(region, view)
        local outside, title_y = left, y
        imgui.set_cursor_pos(point(left, y))
        local title = fit(region.title, right - left - letter * 1.5)
        local opened = imgui.tree_node(title .. "###" .. region.key) -- three: it stays open when its title is cut in another place
        if not opened then
            y = imgui.get_cursor_pos().y
            return
        end
        begun(imgui.tree_pop)
        left, y = imgui.get_cursor_pos().x, imgui.get_cursor_pos().y
        local at = place_columns(view, outside)
        if region.first then draw_legend(region, at, title_y) end
        if at.heads then
            local head = view.headings
            if at.beside then draw_text(head.season, left, GREY) end
            draw_text(head.item, at.name, GREY)
            draw_text(head.rarity, at.rarity, GREY)
            if at.spot then draw_text(head.spot, at.spot, GREY) end
            y = y + line
        end
        for _, block in ipairs(region.blocks) do draw_block(block, at, view, region) end
        finish()
        left = outside
    end

    return function(view)
        for _, s in ipairs(view.message or {}) do write(s, view.color) end
        if view.message then return end
        local size = imgui.calc_text_size("Rare Resources 100%")
        letter = size.y
        if letters_wide ~= size.x or letters_of ~= font.id then -- REFramework's font can change at any time
            widths, cut, letters_wide, letters_of = {}, {}, size.x, font.id
        end
        padding = letter * 0.12 // 1
        high, gap = letter + padding * 2, letter * 0.25 // 1
        line, sign_wide = high + 4, letter * 1.05 // 1
        local corner, screen = imgui.get_cursor_pos(), imgui.get_cursor_screen_pos()
        canvas, to_x, to_y = imgui.get_window_draw_list(), screen.x - corner.x, screen.y - corner.y
        left, y, right = corner.x, corner.y, imgui.get_window_size().x - 30 -- 30: the scroll bar and the edge
        imgui.push_style_var(imgui.ImGuiStyleVar.FramePadding, point(padding + 2, padding))
        begun(imgui.pop_style_var, 1)
        imgui.push_style_var(imgui.ImGuiStyleVar.ItemInnerSpacing, point(gap, gap))
        begun(imgui.pop_style_var, 1)
        draw_top(view.boxes)
        for _, region in ipairs(view.regions) do draw_region(region, view) end
        imgui.set_cursor_pos(point(left, y))
        imgui.spacing()
        finish()
        finish()
    end
end)()

local last_drawn = 0

local function draw_menu()
    if os.clock() - last_drawn > 1 then -- just opened: the game's language may be another one by now
        views, font = nil, { index = 1 }
    end
    last_drawn = os.clock()
    if not views or views[1].again and os.clock() >= views[1].again then
        write_views()
        font.good = false
    end
    local view = views[readable_view()]
    with_font(function() draw_view(view) end)
    local act = clicked
    clicked = nil
    if act then act() end
end

local function draw_whole_menu()
    local ok, problem = pcall(draw_menu)
    while unfinished[1] do finish() end
    if not ok then error(problem, 0) end
end

re.on_draw_ui(function()
    if not imgui.tree_node("Rare Resources") then return end
    guard(draw_whole_menu)()
    if stopped then pcall(draw_whole_menu) end
    imgui.tree_pop()
end)
