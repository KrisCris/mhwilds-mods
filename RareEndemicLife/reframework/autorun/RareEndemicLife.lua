---@diagnostic disable: undefined-global

-- Rare Endemic Life 1.6.2
-- Author: _connlost
-- Credit to "Rare endemic life 100 percent chance" for the idea

-- The game draws up to three things for a place where creatures appear: whether anything comes, how many, and for each
-- one of a group which creature it is. Every draw follows a table of the region with chances by season and time of day.
--  * Whether and how many: this script takes the chance of "nothing" out of the loaded tables and gives it to the
--    results the game has there anyway. The old chances come back when nobody wants them raised or the script is reset.
--  * Which one: the tables stay as they are. While a group fills up, one of each chosen creature is put into it if the
--    game could have drawn that creature there and then. The rest of the group is what the game draws.
--  * The Gold Hercudrome has no table. Its own code draws once a night, and this script raises the chances it reads.
-- Season and time of day count as in the game unless the player wants them at any time. Then a line of a table in which
-- nothing comes takes the list of a line in which something does, and a group gets its chosen creatures from the whole table.
-- A place gets its creatures only while the player is about as high as the place, so a bird on the vines never comes while the
-- player stands under it. At the places of a chosen rare creature this script lets the player be anywhere below or above.
-- Three creatures have more rules in their own code: Nu Yaya hatch only in Plenty and leave after it, the Gold Hercudrome
-- leaves by day, and the script gets around both. The Hymstrigian of the Windward Plains stays tied to Plenty (TIED).
-- Story, places, the number at once and the wait after a catch stay the game's; only Nu Yaya then also come without the
-- Tempered Nu Udra. Apart from those three, what comes follows from what the game has loaded. The list of creatures below
-- (BUILT_IN) is there so that the menu can show every creature, and the map its icons, before the player has been there.
-- The icons on the game's map have nothing to do with all that, and there are some for the other creatures, too. Every
-- creature gets a marker there when the game makes it, but this marker is dropped at once if the game's list of creatures
-- hides its kind from the map, as it does with most of them. The script changes this entry for the chosen kinds, gives those
-- that are already there a marker or takes it away again, and shows each creature's own picture. Most creatures are only made
-- when the player is near, so the script puts marks of its own on the rest of the region: at every place where a chosen kind
-- can be in this season at this time of day. Where the player is close and nothing has come, the mark goes. All the rest is the
-- game's: name, filter, highlight and waypoint. Of the few words the map shows beside an icon the game has some only for the
-- kinds it marks itself, so the others get those it has for the first one that is caught.
-- Suja and the Grand Hub (BASES) are left alone: the birds there can't be caught.

local M32 = 0xFFFFFFFF
local BASES = { "ST404", "ST502" }
-- What stays tied to its season. This bird stays hidden unless a pair of ordinary ones sings beside it, and those come in
-- Plenty alone.
local TIED = { ST101 = { EM5203_09_0 = "EM5203_00_0" }, ST103 = {} }
local HERCUDROMES = { EM5208_00_0 = true, EM5208_10_0 = true } -- the ordinary and the gold one, which have their own code
-- What the game itself marks on its map. Cactuar and Morbol Seedlings are part of the traps there, so there is nothing to
-- choose. Quatreflies get their marker when the player is near, so the choice is only about the others.
local MARKED = { EM5010_00_0 = "always", EM5011_00_0 = "always", EM5209_00_0 = "near" }

---------------------------------------------------------------------------------------------------------------------
-- what the menu says: English, Traditional Chinese, Simplified Chinese

local LABELS = {
    sure = { "Always appears", "必定出現", "必定出现" },
    icon = { "Map icon", "地圖圖示", "地图图示" },
    rare = { "Rare endemic life", "稀有環境生物", "稀有环境生物" },
    common = { "Common endemic life", "常見環境生物", "常见环境生物" },
    off = { "Off", "關閉", "关闭" },
    all = { "All", "全部", "全部" },
    own = { "Custom", "自訂", "自定义" },
    kinds = { "{on} of {all}", "{on} / {all} 種", "{on} / {all} 种" },
    any_time = { "In any season, weather and time of day", "時期、天氣、時段不對時也出現", "时期、天气、时间段不对时也出现" },
    as_it_is = { "not changed, they appear often anyway", "不更動，原本就常出現", "不更改，原本就常出现" },
    pick_rare = { "Rare endemic life, one by one", "個別選擇稀有環境生物", "逐个选择稀有环境生物" },
    pick_common = { "Common endemic life, one by one", "個別選擇常見環境生物", "逐个选择常见环境生物" },
    -- where and when a creature is there: "Region: only during season (times) or season", "Region (not during season), region"
    everywhere = { "All regions", "所有地區", "所有地区" },
    colon = { "{place}: {when}", "{place}：{when}", "{place}：{when}" },
    in_brackets = { "{place} ({when})", "{place}（{when}）", "{place}（{when}）" },
    only = { "only during {when}", "只在{when}", "只在{when}" },
    but = { "not during {when}", "{when}除外", "{when}除外" },
    within = { "{seasons} ({times})", "{seasons}的{times}", "{seasons}的{times}" },
    both = { " and ", "和", "和" },
    either = { " or ", "，或", "，或" },
    after = { "once a {monster} has appeared", "{monster}出現過後", "{monster}出现过后" },
    comma = { ", ", "，", "，" },
    list = { ", ", "、", "、" },
    still = { "still {when}", "仍{when}", "仍{when}" },
    shared = { "chosen with {names}", "與{names}一起選擇", "与{names}一起选择" },
    -- in place of a box: what the game does by itself
    comes = { "anyway", "原本就會", "原本就会" },
    marked = { "always shown", "一直顯示", "一直显示" },
    -- behind the round boxes if there is room. The first is under the mouse, too.
    soon = { "Takes full effect when you next enter a region.", "下次進入地區時完全生效。", "下次进入地区时完全生效。" },
    here = { "Works at once, only for the region you are in.", "立即生效，只標示目前所在的地區。", "立即生效，只标示当前所在的地区。" },
    -- shown under the mouse
    comes_why = { "Always appears when the conditions are met, even without this mod.", "只要條件符合就必定出現，沒有本模組也一樣。",
        "只要条件符合就必定出现，没有本模组也一样。" },
    marked_why = { "The game's own icon, which this mod can't remove.\nOn the map: {filter} > {traps}",
        "遊戲本身的圖示，本模組無法移除。\n在地圖的「{filter}」中，屬於「{traps}」。",
        "游戏本身的图示，本模组无法移除。\n在地图的“{filter}”中，属于“{traps}”。" },
    near_marked = { "Those near you have an icon anyway.", "附近的原本就有圖示。", "附近的原本就有图示。" },
    together = { "Can only be chosen together: {names}", "只能一起選擇：{names}", "只能一起选择：{names}" },
    except = { "Exception: {name}, {place}", "例外：{name}，{place}", "例外：{name}，{place}" },
    because = { "It only shows itself beside the {bird}, which is there at that time only.",
        "牠只在{bird}旁邊現身，而那裡的{bird}只在這時出現。", "它只在{bird}旁边现身，而那里的{bird}只在这时出现。" },
    in_game = { "In the game without this mod:\n{text}", "原遊戲中：\n{text}", "原游戏中：\n{text}" },
    where = { "An icon at every place in your current region where they can be now.\nOn the map: {filter} > {animals}",
        "在目前所在地區中，牠們現在可能出現的每個地點都會有圖示。\n在地圖的「{filter}」中，屬於「{animals}」。",
        "在当前所在地区中，它们现在可能出现的每个地点都会有图示。\n在地图的“{filter}”中，属于“{animals}”。" },
    near = { "Some have an icon across the region, most only when you are near.\nOn the map: {filter} > {animals}",
        "部分在整個地區都有圖示，多數要靠近後才有。\n在地圖的「{filter}」中，屬於「{animals}」。",
        "部分在整个地区都有图示，多数要靠近后才有。\n在地图的“{filter}”中，属于“{animals}”。" }, -- without the script's own marks
    filter = { "Filter Icons", "圖示篩選", "图示筛选" }, -- these three only if the game has no such text
    animals = { "Endemic Life", "環境生物", "环境生物" },
    traps = { "Traps/Environmental", "陷阱、環境利用", "陷阱／环境利用" },
    stopped = { "Switched off, everything is as in the game. Error:", "已停用，一切與原遊戲相同。錯誤：",
        "已停用，一切与原游戏相同。错误：" },
    not_found = { "not found in the game: {name}", "遊戲中找不到：{name}", "游戏中找不到：{name}" },
    changed = { "changed in the game: {name}", "遊戲中已變更：{name}", "游戏中已更改：{name}" },
}

-- view: { column = <of LABELS> }
local function say(view, key, values)
    return (LABELS[key][view.column]:gsub("{(%w+)}", values or {}))
end

---------------------------------------------------------------------------------------------------------------------
-- What the menu lists of a region before the first visit, in the same form as Known in the settings. After: the monster
-- (the name of its text) that has to appear first. Then this creature comes without any luck, so there is nothing to choose
-- for its season. This is what 1.43 has; a script writes it from the game's tables.

-- BUILT_IN begins
local ALL_DAY = { "MIDNIGHT", "DAWN", "MORNING", "DAYTIME", "EVENING", "NIGHT" }
local LIGHT = { "DAWN", "MORNING", "DAYTIME", "EVENING" }
local TWILIGHT = { "DAWN", "EVENING" }
local DARK = { "MIDNIGHT", "DAWN", "EVENING", "NIGHT" }
local NIGHTS = { "MIDNIGHT", "NIGHT" }
local LATE = { "MIDNIGHT" }
local BUILT_IN = {
    ST101 = {
        { Creatures = { "EM5010_00_0", "EM5011_00_0" } }, -- Cactuar, Morbol Seedling
        { Creatures = { "EM5200_09_0" } }, -- Black Windrustler
        { Creatures = { "EM5203_09_0" }, When = { FERTILITY = ALL_DAY } }, -- Hymstrigian
        { Creatures = { "EM5216_09_0" } }, -- Curioshell Crab
        { Creatures = { "EM5219_00_0" }, When = { RUIN = NIGHTS, FERTILITY = NIGHTS } }, -- Sandstar
        { Creatures = { "EM5318_00_0" } }, -- Gravid Bowfin
    },
    ST102 = {
        { Creatures = { "EM5011_00_0" } }, -- Morbol Seedling
        { Creatures = { "EM5203_09_0" } }, -- Hymstrigian
        { Creatures = { "EM5208_10_0" }, When = { RUIN = NIGHTS, ABNORMAL = NIGHTS, FERTILITY = NIGHTS } }, -- Gold Hercudrome
        { Creatures = { "EM5211_09_0" } }, -- Regal Jewel Scarab
        { Creatures = { "EM5216_09_0" } }, -- Curioshell Crab
        { Creatures = { "EM5218_09_0" }, When = { FERTILITY = ALL_DAY } }, -- Dazzlewing
        { Creatures = { "EM5304_00_0" }, When = { ABNORMAL = ALL_DAY, FERTILITY = TWILIGHT } }, -- Gastronome Tuna
        { Creatures = { "EM5305_00_0" } }, -- Gajau
        { Creatures = { "EM5312_00_0" }, When = { RUIN = TWILIGHT, ABNORMAL = ALL_DAY } }, -- Speartuna
        { Creatures = { "EM5313_00_0" }, When = { RUIN = DARK, ABNORMAL = ALL_DAY, FERTILITY = DARK } }, -- Petricanths
        { Creatures = { "EM5315_00_0" }, When = { RUIN = NIGHTS, ABNORMAL = ALL_DAY, FERTILITY = NIGHTS } }, -- Goliath Squid
        { Creatures = { "EM5316_00_0" }, When = { RUIN = LIGHT, ABNORMAL = ALL_DAY, FERTILITY = LIGHT } }, -- Great Trevally
        { Creatures = { "EM5317_00_0" } }, -- Escunite
        { Creatures = { "EM5317_09_0" } }, -- Grand Escunite
        { Creatures = { "EM5318_00_0" } }, -- Gravid Bowfin
    },
    ST103 = {
        { Creatures = { "EM5204_19_0" } }, -- Azure Rufflizard
        { Creatures = { "EM5216_09_0" } }, -- Curioshell Crab
        { Creatures = { "EM5221_09_0" }, When = { FERTILITY = ALL_DAY } }, -- Peony Sparklerjelly
        { Creatures = { "EM5222_00_0" }, When = { FERTILITY = ALL_DAY }, After = "EnemyText_LEGENDARY_NAME_EM0158_00_0" }, -- Nu Yaya
        { Creatures = { "EM5313_00_0" }, When = { RUIN = DARK, ABNORMAL = ALL_DAY, FERTILITY = DARK } }, -- Petricanths
        { Creatures = { "EM5318_00_0" } }, -- Gravid Bowfin
    },
    ST104 = {
        { Creatures = { "EM5011_00_0" } }, -- Morbol Seedling
        { Creatures = { "EM5216_09_0" } }, -- Curioshell Crab
        { Creatures = { "EM5226_00_0" }, When = { RUIN = ALL_DAY, ABNORMAL = ALL_DAY } }, -- Downy Crake
        { Creatures = { "EM5318_00_0" } }, -- Gravid Bowfin
    },
    ST105 = {
        { Creatures = { "EM5011_00_0" } }, -- Morbol Seedling
        { Creatures = { "EM5208_20_0" }, When = { RUIN = LATE, ABNORMAL = LATE, FERTILITY = LATE } }, -- Prism Hercudrome
        { Creatures = { "EM5216_09_0" } }, -- Curioshell Crab
        { Creatures = { "EM5224_09_0" } }, -- Gillopod
        { Creatures = { "EM5318_00_0" } }, -- Gravid Bowfin
    },
}
local BUILT_IN_ORDINARY = {
    ST101 = {
        { Creatures = { "EM5200_00_0" } }, -- Windrustler
        { Creatures = { "EM5201_00_0" }, When = { RUIN = ALL_DAY, FERTILITY = ALL_DAY } }, -- Nothpecker
        { Creatures = { "EM5202_00_0" } }, -- Landlight Shrimp
        { Creatures = { "EM5203_00_0" }, When = { FERTILITY = ALL_DAY } }, -- Amstrigian
        { Creatures = { "EM5204_00_0" } }, -- Rufflizard
        { Creatures = { "EM5205_00_0" } }, -- Pallbug
        { Creatures = { "EM5206_00_0" } }, -- Tracktail Lizard
        { Creatures = { "EM5207_00_0" } }, -- Emperor Hopper
        { Creatures = { "EM5209_00_0" } }, -- Quatreflies
        { Creatures = { "EM5217_00_0" } }, -- Smokeshroud Gekko
        { Creatures = { "EM5301_00_0" } }, -- Virid Bowfin
        { Creatures = { "EM5302_00_0" } }, -- Whetfish
        { Creatures = { "EM5303_00_0" } }, -- Sushifish
        { Creatures = { "EM5307_00_0" } }, -- Goldenfish
        { Creatures = { "EM5308_00_0" } }, -- Platinumfish
    },
    ST102 = {
        { Creatures = { "EM5203_00_0" } }, -- Amstrigian
        { Creatures = { "EM5207_00_0" } }, -- Emperor Hopper
        { Creatures = { "EM5208_00_0" }, When = { RUIN = NIGHTS, ABNORMAL = NIGHTS, FERTILITY = NIGHTS } }, -- Hercudrome
        { Creatures = { "EM5209_00_0" } }, -- Quatreflies
        { Creatures = { "EM5210_00_0", "EM5210_10_0" }, When = { RUIN = ALL_DAY, FERTILITY = ALL_DAY } }, -- Myriads
        { Creatures = { "EM5211_00_0" } }, -- Jewel Scarab
        { Creatures = { "EM5212_00_0" } }, -- Vaporonid
        { Creatures = { "EM5213_00_0" }, When = { RUIN = ALL_DAY, FERTILITY = ALL_DAY } }, -- Omenfly
        { Creatures = { "EM5214_00_0" } }, -- Mimiphyta
        { Creatures = { "EM5215_00_0" } }, -- Scarlet Joyperch
        { Creatures = { "EM5216_00_0" } }, -- Florashell Crab
        { Creatures = { "EM5217_00_0" } }, -- Smokeshroud Gekko
        { Creatures = { "EM5218_00_0" } }, -- Dapperwing
        { Creatures = { "EM5220_00_0" }, When = { RUIN = NIGHTS, FERTILITY = NIGHTS } }, -- Scalebat
        { Creatures = { "EM5300_00_0", "EM5300_10_0" } }, -- Starduster
        { Creatures = { "EM5301_00_0" } }, -- Virid Bowfin
        { Creatures = { "EM5302_00_0" } }, -- Whetfish
        { Creatures = { "EM5303_00_0" } }, -- Sushifish
        { Creatures = { "EM5306_00_0" } }, -- Goldenfry
        { Creatures = { "EM5307_00_0" } }, -- Goldenfish
        { Creatures = { "EM5308_00_0" } }, -- Platinumfish
        { Creatures = { "EM5309_00_0" } }, -- Burst Arowana
        { Creatures = { "EM5310_00_0" } }, -- Bomb Arowana
        { Creatures = { "EM5311_00_0" } }, -- Gunpowderfish
    },
    ST103 = {
        { Creatures = { "EM5202_10_0" } }, -- Pink Landlight Shrimp
        { Creatures = { "EM5204_10_0" } }, -- Ember Rufflizard
        { Creatures = { "EM5205_00_0" } }, -- Pallbug
        { Creatures = { "EM5209_00_0" } }, -- Quatreflies
        { Creatures = { "EM5215_10_0" }, When = { RUIN = ALL_DAY, FERTILITY = ALL_DAY } }, -- Blink Angler
        { Creatures = { "EM5216_10_0" } }, -- Crudeshell Crab
        { Creatures = { "EM5217_10_0" }, When = { RUIN = ALL_DAY, FERTILITY = ALL_DAY } }, -- Gloom Gekko
        { Creatures = { "EM5220_00_0" } }, -- Scalebat
        { Creatures = { "EM5221_00_0" }, When = { ABNORMAL = ALL_DAY, FERTILITY = ALL_DAY } }, -- Sparklerjelly
        { Creatures = { "EM5224_00_0" } }, -- Pillopod
        { Creatures = { "EM5302_00_0" } }, -- Whetfish
        { Creatures = { "EM5307_00_0" } }, -- Goldenfish
        { Creatures = { "EM5308_00_0" } }, -- Platinumfish
        { Creatures = { "EM5309_00_0" } }, -- Burst Arowana
        { Creatures = { "EM5310_00_0" } }, -- Bomb Arowana
    },
    ST104 = {
        { Creatures = { "EM5205_00_0" } }, -- Pallbug
        { Creatures = { "EM5209_00_0" } }, -- Quatreflies
        { Creatures = { "EM5212_00_0" } }, -- Vaporonid
        { Creatures = { "EM5214_10_0" } }, -- Gawkie
        { Creatures = { "EM5217_10_0" } }, -- Gloom Gekko
        { Creatures = { "EM5223_00_0" }, When = { RUIN = ALL_DAY, FERTILITY = ALL_DAY } }, -- Solanaria
        { Creatures = { "EM5224_00_0" } }, -- Pillopod
        { Creatures = { "EM5306_00_0" } }, -- Goldenfry
        { Creatures = { "EM5311_00_0" } }, -- Gunpowderfish
        { Creatures = { "EM5314_00_0" } }, -- Glass Parexus
        { Creatures = { "EM5319_00_0" } }, -- Blind Perch
    },
    ST105 = {
        { Creatures = { "EM5205_00_0" } }, -- Pallbug
        { Creatures = { "EM5207_10_0" } }, -- Tyrant Hopper
        { Creatures = { "EM5209_00_0" } }, -- Quatreflies
        { Creatures = { "EM5212_00_0" } }, -- Vaporonid
        { Creatures = { "EM5213_00_0" } }, -- Omenfly
        { Creatures = { "EM5214_10_0" } }, -- Gawkie
        { Creatures = { "EM5222_10_0" }, When = { FERTILITY = ALL_DAY } }, -- Xu Yo
        { Creatures = { "EM5223_00_0" } }, -- Solanaria
        { Creatures = { "EM5224_00_0" } }, -- Pillopod
        { Creatures = { "EM5225_00_0" } }, -- Petalfly
        { Creatures = { "EM5306_00_0" } }, -- Goldenfry
        { Creatures = { "EM5311_00_0" } }, -- Gunpowderfish
        { Creatures = { "EM5314_00_0" } }, -- Glass Parexus
        { Creatures = { "EM5319_00_0" } }, -- Blind Perch
    },
}
-- BUILT_IN ends

-- Where the script's own marks go at the places whose creatures come elsewhere than at the place itself: { x, y, z, crop, then
-- x, y, z of a point amid those they come to, kind }. crop: which group of points the place has, as there can be several places
-- on one spot. kind: a creature that can't come to any of the points. Without a second point nothing ever comes there. A script
-- writes this, too.
-- SPOTS begins
local SPOTS = {
    ST101 = {
        { -1000, 67, 726, 1, -993, 68, 730 }, { -938, -5, 801, 15, -938, -2, 803 },
        { -932, 0, 914, 16, -931, 11, 914 }, { -930, 13, 809, 14, -933, 15, 807 },
        { -920, 20, 836, 5, -919, 28, 836 }, { -874, 3, 1295, 0, -871, -3, 1217 },
        { -720, 16, 860, 4, -719, 25, 857 }, { -650, 3, 936, 5, -649, 3, 937, "EM5200_00_0" }, { -648, 3, 919, 25 },
        { -637, 6, 857, 0, -638, 6, 857, "EM5200_00_0" }, { -619, 5, 862, 20, -618, 9, 862 },
        { -614, 3, 867, 0, -614, 9, 867 }, { -591, 1, 884, 2, -590, 1, 882, "EM5200_00_0" },
        { -569, 0, 955, 4, -570, 0, 954, "EM5200_00_0" }, { -512, 2, 903, 27 },
        { -495, 1, 917, 1, -495, 2, 917, "EM5200_00_0" }, { -452, 7, 766, 3, -453, 7, 766, "EM5200_00_0" },
        { -443, 9, 771, 26, -444, 18, 772 }, { -443, 15, 659, 0, -443, 20, 659 }, { -443, 15, 659, 1, -443, 20, 659 },
        { -443, 15, 659, 10, -443, 20, 659 }, { -443, 15, 659, 11, -443, 20, 659 },
        { -443, 15, 659, 12, -443, 20, 659 }, { -443, 15, 659, 13, -443, 20, 659 },
        { -443, 15, 659, 14, -443, 20, 659 }, { -443, 15, 659, 15, -443, 20, 659 },
    },
    ST102 = {
        { -186, 49, 97, 8, -185, 57, 97 }, { -154, 36, 253, 3, -154, 41, 253 }, { -147, 34, 240, 1, -134, 34, 241 },
        { -138, 34, 222, 1, -134, 34, 241 }, { -128, 36, 279, 2, -128, 42, 279 }, { -109, 63, 191, 4, -112, 66, 190 },
        { -109, 63, 191, 5, -109, 69, 191 }, { -100, 34, 312, 1, -90, 34, 326 },
        { -96, 103, -624, 9, -96, 106, -624 }, { -92, 37, 198, 7, -93, 43, 196 },
        { -90, 101, -596, 2, -97, 103, -596 }, { -89, 36, 370, 6, -89, 44, 371 }, { -88, 34, 211, 1, -71, 34, 207 },
        { -74, 48, 320, 1, -100, 45, 338 }, { -72, 34, 278, 1, -64, 34, 280 }, { -72, 83, -511, 20, -76, 87, -524 },
        { -70, 34, 224, 1, -71, 34, 207 }, { -62, 45, 122, 12, -41, 42, 130 }, { -57, 35, 268, 1, -57, 41, 268 },
        { -56, 223, -569, 30, -74, 227, -566 }, { -36, 37, 320, 4, -35, 41, 319 }, { -26, 66, 307, 0, -40, 43, 352 },
        { -25, 36, 334, 2, -26, 39, 335 }, { -19, 41, 137, 11, -33, 42, 132 }, { -18, 64, 78, 3, -21, 62, 71 },
        { -11, 66, -126, 9, -9, 72, -128 }, { 7, 37, 343, 5, 7, 39, 343 }, { 23, 40, 203, 8, 22, 44, 202 },
        { 30, 110, 115, 19 }, { 31, 53, 76, 9, 24, 59, 56 }, { 32, 35, 316, 0, 32, 39, 316 },
        { 35, 68, -97, 10, 36, 72, -97 }, { 36, 108, 118, 15 }, { 39, 83, -459, 21, 35, 86, -459 },
        { 40, 34, 352, 11, 38, 41, 354 }, { 49, 93, -61, 17, 53, 106, -24 }, { 62, 40, 133, 3, 59, 42, 130 },
        { 62, 203, -553, 31, 53, 203, -535 }, { 66, 39, 162, 1, 74, 40, 166 }, { 68, 46, 286, 3, 80, 43, 299 },
        { 84, 41, 208, 50, 86, 48, 208 }, { 87, 111, 117, 18 }, { 95, 58, 251, 2, 63, 43, 268 },
        { 95, 58, 251, 55, 84, 48, 209 }, { 97, 57, 71, 4, 97, 59, 72 }, { 102, 37, 163, 0, 111, 39, 163 },
        { 107, 35, 212, 16, 108, 40, 211 }, { 109, 42, 119, 4, 106, 43, 129 }, { 126, 203, -499, 32, 164, 203, -526 },
        { 130, 36, 140, 2, 118, 39, 135 }, { 135, 130, -313, 15, 110, 133, -304 },
        { 142, 157, -405, 16, 132, 164, -397 }, { 143, 128, -338, 14, 170, 133, -312 },
        { 145, 35, 266, 1, 144, 38, 268 }, { 146, 65, 31, 1, 153, 66, 36 }, { 157, 85, -241, 15, 157, 87, -241 },
        { 161, 34, 291, 7, 164, 38, 297 }, { 175, 77, -95, 13, 175, 81, -95 }, { 178, 132, 118, 8, 129, 56, 99 },
        { 178, 132, 118, 10, 152, 132, 120 }, { 185, 82, -77, 12, 175, 79, -109 }, { 185, 82, -77, 13, 226, 82, -86 },
        { 200, 91, -44, 13, 190, 77, -38 }, { 203, 84, -115, 14, 193, 81, -114 }, { 215, 57, -185, 0, 248, 60, -172 },
        { 226, 77, 11, 16, 224, 82, 9 }, { 228, 77, -144, 12, 225, 86, -143 }, { 239, 80, -83, 13, 239, 88, -88 },
        { 242, 77, -21, 22, 241, 86, -20 }, { 250, 56, -213, 0, 248, 60, -172 }, { 265, 75, -85, 14, 251, 76, -78 },
        { 274, 76, -37, 12, 274, 79, -36 }, { 290, 69, -6, 14, 288, 74, -5 }, { 297, 95, 24, 11, 299, 107, 26 },
        { 321, 53, -354, 0, 321, 61, -354 }, { 329, 53, -362, 0, 321, 61, -354 }, { 345, 15, 21, 3, 336, 19, 19 },
        { 381, 16, -38, 4, 379, 19, -37 }, { 389, 19, -99, 5, 390, 22, -98 }, { 399, 22, -147, 1, 413, 22, -147 },
        { 404, 19, -144, 1, 396, 21, -144 }, { 419, 18, -25, 3, 420, 21, -26 }, { 425, 18, -17, 6, 424, 24, -17 },
        { 467, 18, -21, 7, 467, 24, -21 },
    },
    ST103 = {
        { 848, -185, 48, 8, 846, -178, 48 }, { 848, -185, 48, 9, 848, -182, 46 },
        { 848, -185, 48, 10, 850, -182, 46 }, { 917, -177, 18, 0, 910, -179, 46 },
        { 917, -177, 18, 1, 923, -175, 33 }, { 940, -173, -51, 6, 940, -171, -50 },
        { 947, -203, 172, 0, 944, -200, 165 }, { 1007, -89, -6, 0, 1009, -86, -5 },
        { 1007, -89, -6, 1, 1004, -86, -5 },
    },
    ST104 = {
        { -960, 25, 285, 0, -959, 28, 284 }, { -953, 57, 133, 1, -952, 60, 132 }, { -913, 23, 267, 1, -927, 30, 256 },
        { -883, 2, 357, 0, -871, 6, 364 }, { -860, 13, 300, 1, -864, 18, 292 }, { -858, 21, 199, 2, -855, 24, 197 },
        { -828, 18, 245, 0, -826, 21, 245 },
    },
    ST105 = {
        { -122, -98, 25, 2, -120, -95, 25 }, { -111, -176, 18, 2, -115, -169, 20 },
        { -110, -176, 18, 7, -114, -171, 16 }, { -102, -43, -37, 5, -101, -36, -34 },
        { -46, -187, 75, 3, -46, -185, 75 }, { -34, -254, 18, 16, -37, -251, 15 },
        { -13, -250, -12, 17, -17, -248, -13 }, { 9, -99, 147, 1, 10, -96, 147 },
        { 13, -150, -120, 6, 16, -147, -120 }, { 65, -217, -11, 4, 67, -213, -9 }, { 70, -95, 86, 0, 70, -93, 86 },
    },
}
-- SPOTS ends

---------------------------------------------------------------------------------------------------------------------
-- settings: Always is whether rare creatures come for certain, AnyTime whether season and time of day don't matter to them, Map
-- and MapOrdinary whether the rare and the other ones have icons on the map. Own is whether the player's own choice counts for
-- one of these three, otherwise it is for all of them; it has nothing for one that never had a choice. That choice is every
-- creature that isn't in Skip (for Always) or in Hide (for the map). Known and Ordinary are what the script has found in each
-- region the player was in.

local FILE = "RareEndemicLife.json"
local settings = { Always = false, AnyTime = false, Map = false, MapOrdinary = false,
    Own = {}, Skip = {}, Hide = {}, Known = {}, Ordinary = {} }
local LEFT_OUT = { Always = "Skip", Map = "Hide", MapOrdinary = "Hide" }

-- The rare creatures, and the others, which only have to do with the map.
local LISTS = { { found = "Known", built_in = BUILT_IN, box = "Map" },
    { found = "Ordinary", built_in = BUILT_IN_ORDINARY, box = "MapOrdinary" } }

local function save()
    json.dump_file(FILE, settings)
end

-- What one of LISTS has for a region: what was found there, then what the built-in list has besides. A creature that was found
-- for the other list belongs only there: an update of the game may rate it otherwise than the built-in lists do.
local function entries_of(one, key)
    local entries, elsewhere = {}, {}
    for _, any in ipairs(LISTS) do
        for _, entry in ipairs(settings[any.found][key] or {}) do
            if any == one then entries[#entries + 1] = entry end
            for _, creature in ipairs(any ~= one and entry.Creatures or {}) do elsewhere[creature] = true end
        end
    end
    for _, entry in ipairs(one.built_in[key] or {}) do
        local creatures = {}
        for _, creature in ipairs(entry.Creatures) do
            if not elsewhere[creature] then creatures[#creatures + 1] = creature end
        end
        entries[#entries + 1] = { Creatures = creatures, When = entry.When, After = entry.After }
    end
    return entries
end

do
    local saved = json.load_file(FILE)
    if type(saved) == "table" then
        for _, box in ipairs({ "Always", "AnyTime", "Map", "MapOrdinary" }) do settings[box] = saved[box] == true end
        for _, one in ipairs(LISTS) do
            for region, list in pairs(type(saved[one.found]) == "table" and saved[one.found] or {}) do
                local lines = {}
                for _, line in ipairs(type(list) == "table" and list or {}) do
                    if type(line) == "table" and type(line.Creatures) == "table" and line.Creatures[1] then
                        lines[#lines + 1] = { Creatures = line.Creatures, When = type(line.When) == "table" and line.When or nil }
                    end
                end
                settings[one.found][region] = lines
            end
        end
        local own = type(saved.Own) == "table" and saved.Own
        for box, off in pairs(LEFT_OUT) do
            if own and type(own[box]) == "boolean" then settings.Own[box] = own[box] end
            for creature, out in pairs(own and type(saved[off]) == "table" and saved[off] or {}) do
                if out == true then settings[off][creature] = true end
            end
        end
        -- Before 1.5.0 every region had its own choice, one for everything: what was left out in one of them is left out now.
        local before, out = not own and type(saved.Skip) == "table" and saved.Skip or {}, {}
        for region in pairs(BUILT_IN) do
            for creature, yes in pairs(type(before[region]) == "table" and before[region] or {}) do
                if yes == true then out[creature] = true end
            end
        end
        for _, one in ipairs(next(out) and LISTS or {}) do
            for region in pairs(BUILT_IN) do
                for _, entry in ipairs(entries_of(one, region)) do
                    local any = false
                    for _, creature in ipairs(entry.Creatures) do any = any or out[creature] end
                    for box, off in pairs(any and LEFT_OUT or {}) do
                        if (box == "MapOrdinary") == (one.box == "MapOrdinary") then
                            settings.Own[box] = true
                            for _, creature in ipairs(entry.Creatures) do settings[off][creature] = true end -- they go together
                        end
                    end
                end
            end
        end
    end
end

---------------------------------------------------------------------------------------------------------------------
-- game access. Everything goes by name, and a name the game does not have is an error: then the script stops.

local stopped -- why: as an error below, or the text of one that nobody expected

local function not_found(name) error({ key = "not_found", name = name }, 0) end
local function has_changed(name) error({ key = "changed", name = name }, 0) end

local function reason(view, problem)
    return type(problem) == "table" and say(view, problem.key, problem) or tostring(problem)
end

local function typedef(name)
    return sdk.find_type_definition(name) or not_found(name)
end

local function method(type_name, name)
    return typedef(type_name):get_method(name) or not_found(type_name .. "." .. name)
end

local function expect(types) -- { [type] = { field } }
    for name, fields in pairs(types) do
        for _, field in ipairs(fields) do
            if not typedef(name):get_field(field) then not_found(name .. "." .. field) end
        end
    end
end

local checked = {}
local function offset(obj, field)
    local td = obj:get_type_definition()
    local key = td:get_full_name() .. "." .. field
    if not checked[key] then
        local f = td:get_field(field) or not_found(key)
        checked[key] = f:get_offset_from_base()
    end
    return checked[key]
end

local function get(obj, field)
    offset(obj, field)
    return obj:get_field(field)
end

local function flag(obj, field)
    local value = get(obj, field)
    if type(value) ~= "boolean" then has_changed(field) end
    return value
end

local function reader(type_name, field) -- a quicker way, for what is read all the time
    local f = typedef(type_name):get_field(field) or not_found(type_name .. "." .. field)
    return function(obj) return f:get_data(obj) end
end

local function prop(name) return "<" .. name .. ">k__BackingField" end

local function enum(name)
    local values, names = {}, {}
    for _, f in ipairs(typedef(name):get_fields()) do
        if f:is_static() then
            local value = f:get_data(nil) & M32
            values[f:get_name()], names[value] = value, f:get_name()
        end
    end
    return values, names
end

local function constant(type_name, name)
    return enum(type_name)[name] or not_found(type_name .. "." .. name)
end

local function by_fixed(name) -- { stored value = value while running }
    local now, map = enum(name), {}
    for key, fixed in pairs(enum(name .. "_Fixed")) do
        if key ~= "INVALID" and key ~= "MAX" then map[fixed] = now[key] end
    end
    return map
end

local function count(map)
    local n = 0
    for _ in pairs(map) do n = n + 1 end
    return n
end

local ids, id_names, id_values, stages, stage_names, stage_values, seasons, season_names, times, time_names
local SEASONS, TIMES, NOWHERE -- NOWHERE: the number the game has for no region
local rank_of, RARE, ANIMAL
local GOLD, YAYA -- the Gold Hercudrome and Nu Yaya
local home = {}  -- the regions of these two, without the one whose own code is not as expected

-- How many seasons or times of day there are. They have to be numbered from 0 on and all have a stored value.
local function steps(name, names, fixed)
    local n, known = count(fixed), {}
    for _, value in pairs(fixed) do known[value] = true end
    for i = 0, n - 1 do
        if not known[i] then n = -1 end
    end
    if names[n] ~= nil and names[n] ~= "MAX" or n < 1 then has_changed(name) end
    return n
end

local function singleton(name) return sdk.get_managed_singleton(name) end

local function animal_part(name)
    local manager = singleton("app.AnimalManager")
    return manager and manager:call("get_" .. name)
end

-- What the game itself rates as rare. The rating is loaded with the region; until then the answer is nil.
local ranks, waiting = {}, false -- waiting: something was asked that has no rating yet
local function rare(id)
    local rank = ranks[id]
    if not rank then
        rank = rank_of:call(nil, id)
        if rank == 0 then
            waiting = true
            return nil
        end
        ranks[id] = rank
    end
    return rank >= RARE
end

---------------------------------------------------------------------------------------------------------------------
-- the tables of the loaded regions

local tables = {} -- by address: { rows, users = { [region] = { [key] = place } } }
local places = {} -- by region: { [key] = place }, a place is { id = <group's table>, em = <its only creature>, num, single }
local here        -- the region the player is in

local function cell(t, season, time)
    return (t.by_season and season or 0) * (t.by_time and TIMES or 1) + (t.by_time and time or 0) + 1
end

local NO_ROW = { some = 0 }

local function row_at(t, season, time)
    local row = t.rows[cell(t, season, time)]
    return row and row.other and t.rows[row.other] or row or NO_ROW
end

-- What it takes to have them at any time: a row of the table in which something comes, whether that is ever a matter of luck, and
-- each result that any row has, once.
local function sum_up(t)
    t.all = {}
    local known = {}
    for season = 0, SEASONS - 1 do
        for time = 0, TIMES - 1 do
            local row = row_at(t, season, time)
            if row.some > 0 then
                t.full, t.luck = t.full or row, t.luck or row.some < 100
            end
            for _, i in ipairs(row) do
                if i.chance > 0 and i.value and not known[i.value] then
                    known[i.value], t.all[#t.all + 1] = true, i
                end
            end
        end
    end
end

-- kind: the field that holds a table's result ("_EmId", "_PopNum"), nil if the result is only that something comes
local function read_table(data, kind)
    local key = data:get_address()
    if tables[key] then return tables[key] end
    local body = get(data, "_LotteryTable")
    local list = get(body, "_LotteryTables")
    local t = { data = data, kind = kind, rows = {}, users = {},
        by_season = flag(body, "_IsConfigureEachEnvironment"), by_time = flag(body, "_IsConfigureEachTimeZone") }
    for i = 0, list:get_size() - 1 do
        local r = list:get_element(i)
        local season = seasons[get(get(r, "_EnvironmentType"), "_Value") & M32]
        local time = times[get(r, "_TimeZoneType") & M32]
        -- the game finds a row by its place in the list, not by what is written in it
        if t.by_season and not season or t.by_time and not time or cell(t, season, time) ~= i + 1 then
            has_changed("_LotteryTables")
        end
        local infos = get(r, "_Infos")
        -- list: the one it has now, some: how likely it is, in per cent, that something comes
        local row = { object = r, own = infos, list = infos, some = 0 }
        for n = 0, infos:get_size() - 1 do
            local info = infos:get_element(n)
            local chance = get(info, "_Probability")
            if math.type(chance) ~= "integer" then has_changed("_Probability") end
            local value = kind and get(info, kind)
            if kind == "_EmId" then value = ids[value & M32] end
            row[n + 1] = { info = info, chance = chance, now = chance, value = value }
            if value ~= 0 then row.some = row.some + chance end
        end
        -- a row may point to another one instead: to another time of the same season, or to another season
        local at = offset(r, "_OtherTableReferenceFixedId")
        if r:read_byte(at) ~= 0 then
            local fixed = r:read_dword(at + 4) & M32
            if t.by_time then
                row.other = times[fixed] and cell(t, season, times[fixed])
            elseif t.by_season then
                row.other = seasons[fixed] and cell(t, seasons[fixed])
            end
        end
        t.rows[i + 1] = row
    end
    sum_up(t)
    tables[key] = t
    return t
end

-- Whether the player's own choice for one of the three things (a key of LEFT_OUT) counts and doesn't have this creature.
local function left_out(box, id)
    return settings.Own[box] and settings[LEFT_OUT[box]][id_names[id]] == true
end

local function picked(id) return settings.Always and not left_out("Always", id) end

-- Whether a creature is to come at any time.
local function free(region, id)
    local tied = TIED[stage_names[region]]
    return settings.AnyTime and not (tied and tied[id_names[id]])
end

-- What a group's table can give: in this season at this time, or at all.
local function group_list(t, season, time)
    return settings.AnyTime and t.all or row_at(t, season, time)
end

-- Whether something chosen can come to this place in this season at this time. Out of season that is only what the menu
-- lists: no ordinary creature that the game always has there in another season.
local function wanted(t, place, region, season, time)
    if not place.id then
        return picked(place.em) and (row_at(t, season, time).some > 0
            or free(region, place.em) and (t.luck or rare(place.em)))
    end
    for _, i in ipairs(group_list(place.id, season, time)) do
        if i.chance > 0 and i.value and picked(i.value) and rare(i.value) then return true end
    end
    return false
end

-- Writes a row: as the game has it, or with the chance of "nothing" given to its other results in proportion.
local function write(row, always)
    always = always and row.some > 0
    local left = 100
    for _, i in ipairs(row) do
        i.want = i.chance
        if always then i.want = i.value ~= 0 and i.chance * 100 // row.some or 0 end
        left = left - i.want
    end
    for _, i in ipairs(row) do
        if always and left > 0 and i.want > 0 then i.want, left = i.want + 1, left - 1 end
        if i.want ~= i.now then
            i.info:set_field("_Probability", i.want)
            i.now = i.want
        end
    end
end

-- Gives a row the list of another one, or its own again. The game reads the list anew for every draw.
local function lend(row, from)
    local list = (from or row).own
    if list ~= row.list then
        row.object:set_field("_Infos", list)
        row.list, row.lent = list, from or nil
    end
end

-- Regions share some tables. The region that is just being set up decides, otherwise the one the player is in.
local function apply(t, region)
    if t.kind == "_EmId" then return end
    local used = region
    if not t.users[used] then used = next(t.users) end
    local always = {}
    for season = 0, SEASONS - 1 do
        for time = 0, TIMES - 1 do
            local row = row_at(t, season, time)
            for _, place in pairs(t.users[used] or {}) do
                if always[row] then break end
                always[row] = wanted(t, place, used, season, time)
            end
        end
    end
    for _, row in pairs(t.rows) do
        write(row, always[row])
        lend(row, settings.AnyTime and always[row] and row.some == 0 and t.full)
    end
end

-- The chances of the Hercudromes' own code, by address of the list. How many Jewel Scarabs were near a tree by day decides
-- which one counts there. The lists of the ordinary Hercudrome are kept too, but empty.
local nights = {}

local function apply_nights(always)
    for _, list in pairs(nights) do
        for _, i in ipairs(list) do
            local want = always and i.chance > 0 and 100 or i.chance
            if want ~= i.now then
                i.info:set_field("_Possibility", want)
                i.now = want
            end
        end
    end
end

-- Creatures that their own code would send away when their season or their night is over: { object, at = <its address>, id },
-- the latest last. The game does so only once for each, so the script marks it as done, and as not done when they may go
-- again. Those of a region left behind stay in the list: in the passages between two regions both are still there.
local held = {}

local function stays(id)
    return home[id] and not stopped and picked(id) and free(home[id], id)
end

local function hold(object, id)
    if flag(object, "_IsExitRequested") then return end
    object:set_field("_IsExitRequested", true)
    local at = object:get_address()
    for i = #held, 1, -1 do
        if held[i].at == at then table.remove(held, i) end
    end
    if #held >= 100 then table.remove(held, 1) end -- long gone, there are never so many at a time
    held[#held + 1] = { object = object, at = at, id = id }
end

local function let_go()
    for i = #held, 1, -1 do
        if not stays(held[i].id) then table.remove(held, i).object:set_field("_IsExitRequested", false) end
    end
end

-- The game fills a place only while the player is about as high as the place, mostly from 5 metres below it to 10 above, however
-- near that is otherwise. Many places are on vines and rocks the player walks under. At the places of a chosen rare creature the
-- player may be anywhere below or above. It is as likely as before and comes to the same point. Places of several kinds stay as
-- they are, or too many creatures would come at once.
local REACH = 80.0 -- metres: beyond that no creature is drawn
local reaches = {} -- by address: { data, at = <offset>, low, length = <the game's own>, id, luck = <not always there>, wide }
local BY_PLAYER    -- the places that wait for the player and not for a monster. nil: the game isn't as expected, so leave it alone
local no_reaches

local function with_reaches(fn, ...)
    if not BY_PLAYER then return end
    local ok, problem = pcall(fn, ...)
    if not ok then no_reaches(problem or "?") end
end

local function widen(one, wide)
    if wide == one.wide then return end
    local low, high = math.min(one.low, -REACH), math.max(one.low + one.length, REACH)
    one.data:write_float(one.at, wide and low or one.low)
    one.data:write_float(one.at + 4, wide and high - low or one.length)
    one.wide = wide
end

local function set_reach(key, one)
    if one.luck or rare(one.id) then
        -- chosen for certain, where there is a choice, or for the map, so that what the map shows is there
        widen(one, picked(one.id) and (one.luck or settings.AnyTime) or settings.Map and not left_out("Map", one.id))
    elseif ranks[one.id] then
        reaches[key] = nil -- an ordinary creature, whose places are left alone
    end
end

local function set_reaches()
    for key, one in pairs(reaches) do set_reach(key, one) end
end

local function put_reaches_back()
    for _, one in pairs(reaches) do widen(one, false) end
end

local function add_reach(area, place)
    if not place.em then return end
    local data, target = get(area, prop("PointData")), get(get(area, prop("PointSharedData")), "_TargetInfo")
    if not target or get(target, "_Category") & M32 ~= BY_PLAYER then return end
    local key = data:get_address()
    if not reaches[key] then -- otherwise it may be wide already
        local at = offset(data, "_DetectionRangeY")
        local one = { data = data, at = at, low = data:read_float(at), length = data:read_float(at + 4), wide = false }
        if not (one.length > 0 and one.length < 1000 and math.abs(one.low) < 1000) then has_changed("_DetectionRangeY") end
        reaches[key] = one
    end
    local one = reaches[key]
    one.id, one.luck = place.em, place.num and place.num.luck
    set_reach(key, one)
end

local function apply_all()
    waiting = false
    for _, t in pairs(tables) do apply(t, here) end
    if home[GOLD] then apply_nights(picked(GOLD)) end
    let_go()
    with_reaches(set_reaches)
end

local function restore()
    pcall(put_reaches_back)
    for _, t in pairs(tables) do
        for _, row in pairs(t.rows) do
            write(row, false)
            lend(row)
        end
    end
    apply_nights(false)
    let_go()
end

---------------------------------------------------------------------------------------------------------------------
-- where creatures appear. A region brings its places along when it is loaded.

local fresh, changed_at = {}, 0 -- regions with places the menu does not know yet, and when the last one was found

local function add_place(region, place, ...)
    local key = place.em or 0
    for _, t in ipairs({ ... }) do key = key .. "/" .. t.data:get_address() end
    places[region] = places[region] or {}
    places[region][key] = place
    fresh[region], changed_at = true, os.clock()
    for _, t in ipairs({ ... }) do
        t.users[region] = t.users[region] or {}
        t.users[region][key] = place
    end
end

-- What can come to one of the game's places, nil if that is nothing the script knows. The game fills them only while a player is
-- near, each player's game for itself.
local function place_of(area)
    if not stage_names[get(area, "_StageId")] then return end
    local shared, pop = get(area, prop("PointSharedData")), get(get(area, prop("PointData")), "_PopInfo")
    local group, number = get(shared, "_PopIdLotteryTable"), pop and get(pop, "_PopNumLotteryTable")
    local place = { num = number and read_table(number, "_PopNum") }
    if group then
        place.id = read_table(group, "_EmId")
    else
        place.em = ids[get(shared, "_EmId") & M32]
        if not place.em then return end
    end
    return place
end

local grouped = {} -- the creatures that come to such places: { [id] = true }

local function add_area(area)
    local region, place = get(area, "_StageId"), place_of(area)
    if not place then return end
    add_place(region, place, place.num or place.id, place.num and place.id)
    if place.num then apply(place.num, region) end
    with_reaches(add_reach, area, place)
    for _, i in ipairs(place.id and place.id.all or { { value = place.em } }) do grouped[i.value] = true end
end

-- A single creature that has its own place in the region. For all but the Prism Hercudrome this place is the same for everybody
-- who plays together.
local function add_single(holder)
    local ctx = get(holder, "_Em")
    local data = ctx and get(ctx, "PopLotteryTable")
    if not data then return end
    local basic = get(ctx, "Basic")
    local tag = get(basic, "LayoutTag")
    local field = tag and get(tag, "_FieldID")
    local region = field and stages[get(field, "_Value") & M32] or here
    if not stage_names[region] then return end
    local t = read_table(data)
    add_place(region, { em = get(basic, "EmID"), single = t }, t)
    apply(t, region)
end

local function is_gold(hercudrome)
    local ctx = get(get(hercudrome, "_Context"), "_Em")
    return ctx ~= nil and get(get(ctx, "Basic"), "EmID") == GOLD
end

-- Before each step of a Hercudrome's own code: by day it would send a gold one away.
local beetles = {} -- by address, only while they are to come at any time: { the Hercudrome, is it gold }

local function keep_by_day(hercudrome)
    if not stays(GOLD) then return end
    local key = hercudrome:get_address()
    beetles[key] = beetles[key] or { hercudrome, is_gold(hercudrome) }
    if beetles[key][2] then hold(hercudrome, GOLD) end
end

-- After each step of a Hercudrome's own code. The chances come with the creature, once a player is near.
local function add_nights(hercudrome)
    local param = get(hercudrome, "_ParamUnique")
    if not param or nights[param:get_address()] then return end
    local entries = { param = param }
    nights[param:get_address()] = entries
    if not is_gold(hercudrome) then return end
    local list = get(param, "_PossibilityWith5211")
    for i = 0, list:get_size() - 1 do
        local info = list:get_element(i)
        local chance = get(info, "_Possibility")
        if math.type(chance) ~= "integer" then has_changed("_Possibility") end
        entries[i + 1] = { info = info, chance = chance, now = chance }
    end
    if picked(GOLD) then
        apply_nights(true)
        hercudrome:set_field("_IsAppearanceChecked", false) -- this one may just have drawn with the old chances
    end
end

local function player_stage()
    local field = singleton("app.MasterFieldManager")
    local stage = field and field:call("get_CurrentStage")
    return stage and stage & M32
end

-- What is there of a category, such as ANIMAL: the game's list, and how many.
local function creatures(category)
    local enemies = singleton("app.EnemyManager")
    local lists = enemies and get(enemies, "_EnemyListByCategory")
    if not lists or category >= lists:get_size() then return nil, 0 end
    local list = lists:get_element(category)
    return get(list, "_Array"), get(list, "_Count")
end

-- Finds everything that is already there, after the script was started in the middle of the game or when the tables
-- of regions left long ago have piled up.
local function scan()
    restore()
    tables, places, fresh, nights, reaches = {}, {}, {}, {}, {}
    local areas = animal_part("PopAreaManager")
    local entries = areas and get(get(areas, "_PointDataAndPopAreaDictionary"), "_entries")
    for i = 0, (entries and entries:get_size() or 0) - 1 do
        local area = entries:get_element(i):get_field("value")
        if area then add_area(area) end
    end
    local array, n = creatures(ANIMAL)
    for i = 0, n - 1 do
        local info = array:get_element(i)
        local holder = info and get(info, prop("Context"))
        if holder then add_single(holder) end
    end
end

---------------------------------------------------------------------------------------------------------------------
-- which creature: the draw for one more in a group

local area_at, group_at -- the area and the group in it, while the game fills a group
local tries = {}         -- by group: the last answer, and since when the group has waited for a chosen creature
local PATIENCE = 60      -- seconds. If a chosen creature finds no room for so long, the game's own draw goes on.

-- The chosen creatures that could be drawn there now and are not in the group yet
local function missing(area, instances, season, time)
    local region, data = get(area, "_StageId"), get(get(area, prop("PointSharedData")), "_PopIdLotteryTable")
    local list, there = {}, nil
    if not data or not stage_names[region] then return list end
    for _, i in ipairs(group_list(read_table(data, "_EmId"), season, time)) do
        if i.chance > 0 and i.value and picked(i.value) and rare(i.value) then
            if not there then
                there = {}
                local array = get(instances, "_Array")
                for n = 0, get(instances, "_Count") - 1 do
                    local one = array:get_element(n)
                    if one then there[get(one, prop("EmId"))] = true end
                end
            end
            if not there[i.value] then
                -- the game keeps a limited number of each creature; one that was caught is missing for a while
                local pool = animal_part("PoolManager"):call("getPool", i.value)
                if pool and get(pool, "_CooledPopInstanceQueue"):call("get_Count") > 0 then list[#list + 1] = i.value end
            end
        end
    end
    return list
end

local function choose()
    local group = sdk.to_managed_object(group_at)
    local instances, schedule = get(group, "_PopInstances"), animal_part("ScheduleManager")
    local n, key, now = get(instances, "_Count"), group:get_address(), os.clock()
    local season, time = schedule:call("get_CurrentEnvironmentType"), schedule:call("get_CurrentTimeZoneType")
    if season < 0 or season >= SEASONS or time < 0 or time >= TIMES then return end
    local try = tries[key]
    -- the game asks again in every picture while a place is not free, so an answer holds for a moment
    if try and try.n == n and try.season == season and try.time == time and now < try.again then return try.id end
    if not try or try.n ~= n or now > try.again + 5 then
        try = { since = now }
        tries[key] = try
    end
    try.n, try.season, try.time, try.again, try.id = n, season, time, now + 0.25, nil
    local list = missing(sdk.to_managed_object(area_at), instances, season, time)
    if list[1] and now - try.since <= PATIENCE then try.id = list[math.random(#list)] end
    return try.id
end

---------------------------------------------------------------------------------------------------------------------
-- the game's map

local map                     -- what this needs of the game, nil without it
local shown_kinds = {}        -- the entries of the game's list that are changed, by creature
local kinds, listed           -- of the round: { [id] = { [region] = <gets a marker>, somewhere = <in any region>, by_game } },
                              -- the regions with a list
local round, round_stage = 0  -- the rounds that are over, and where the player was at the start of this one
local turn, turn_place        -- how far it is: first through the creatures, then through the places
local marked, clean = nil, (settings.Map or settings.MapOrdinary) and 0 or 2 -- whether there may be markers of the script, the
                              -- last rounds without any
local next_step = 0

local function map_on(box) -- box: "Map" or "MapOrdinary", nil for any of the two
    if not map or stopped then return false end
    if box then return settings[box] end
    return settings.Map or settings.MapOrdinary
end

-- The entry of the game's list for a kind that belongs to the endemic life on the map, and whether the game itself shows it
-- there. Traps and the like are left alone.
local function entry_of(id)
    local entry = map.entry:call(nil, id)
    if not entry or ids[map.stored_id(entry) & M32] ~= id then return nil end
    local kind = map.stored_type(entry) & M32
    if kind == map.HIDDEN_STORED or kind == map.SHOWN_STORED then return entry, kind == map.SHOWN_STORED end
end

-- The entry decides for every creature that is made from now on. It stays changed until the game is closed, so it is put back
-- when it isn't wanted any more.
local function set_entry(id, yes)
    local entry, by_game = entry_of(id)
    if not entry or by_game then return entry ~= nil, by_game end
    local want = yes and map.SHOWN or map.HIDDEN
    shown_kinds[id] = yes and entry or nil
    if map.get_type:call(entry) & M32 ~= want then map.set_type:call(entry, want) end
    if map.words then map.words(id, entry, yes) end
    if map.pictures and not map.pictures[id] then
        local picture = map.get_picture:call(entry) & M32
        map.pictures[id] = picture ~= M32 and picture or nil -- the game's INVALID
    end
    return true
end

local function hide_kinds()
    for _, entry in pairs(shown_kinds) do map.set_type:call(entry, map.HIDDEN) end
    if map.old_words then map.old_words() end
end

-- Hercudromes come at night. By day one gets a body for a moment as soon as the player comes near its tree, only to fly off.
local function hercudrome_time(id)
    if not home[GOLD] then return false end -- their own code is not as expected
    local schedule = animal_part("ScheduleManager")
    local time = schedule and time_names[schedule:call("get_CurrentTimeZoneType")]
    return time == "NIGHT" or time == "MIDNIGHT" or id == GOLD and stays(GOLD)
end

-- Whether a kind gets markers in a region. In one without a list, a passage between two regions, those of all others count.
local function wants(id, region)
    local at = kinds[id]
    if not at then return false end
    if listed[region] then return at[region] end
    return stage_names[region] ~= nil and at.somewhere
end

-- The game makes its markers from this list, one step later. As long as something is in it, a creature may only seem to have
-- none.
local function all_made(manager)
    local waiting = get(manager, "_AddEMBeaconDataList")
    waiting = waiting and waiting:call("get_Count")
    if math.type(waiting) ~= "integer" then has_changed("_AddEMBeaconDataList") end
    return waiting == 0
end

local function kind_of(holder)
    local em = map.em(holder)
    local basic = em and map.basic(em)
    return basic and map.id(basic) & M32, em
end

---------------------------------------------------------------------------------------------------------------------
-- The script's own marks. The game makes most creatures only when the player is near, and their markers with them. For the
-- rest of the region every place gets one mark for each kind that can be there now. For the map it is a creature like any
-- other, but nowhere else: it has no body, and no list of the game's creatures knows it. While a real one is there the mark
-- goes with it, so it is never beside it, and a destination set on the mark stays. Close to the player only real ones count.

local maker                    -- what this needs of the game, nil without it
local spots, leaving = {}, {}  -- below. leaving: marks that are still to be taken off the map
local drop, take_away, sweep, follow, visit_some, set_stray

local function forget() -- where something was or was not, once that may be different
    for _, spot in pairs(spots) do spot.came, spot.since = {}, nil end
end

do
    local FIRST, LAST = 0x0E000000, 0x0FFFFFFF -- the numbers of these creatures. The game's own ones end far below them.
    local NUMBER, FLOOR = prop("MapAreaNumSafety"), prop("MapFloorNumSafety")
    local LAGS = { "_CreationLagTimeRange", "_EntryCreationLagTimeRange", "_NoEntryCreationLagTimeRange" } -- how long a place waits

    -- spots: what the marks are for, by address. { region, x, y, z, number, floor, seen = <round>, marks = { [id] = mark } }, a
    -- place besides with { area, place, most, no_guess, never, data, point = <where the game has it>, range, lag, host = <what it
    -- waits for if that isn't the player>, since = <the player is close>, came = { [id] = <whether there was one> } }. Without them
    -- it is a single creature the map never shows, with { holder }.
    local marks = {}   -- { [mark] = true }, a mark is { id, spot, x, y, z, holder, em, part, number, floor, idle, beast }
    local by_kind = {} -- the same: { [id] = { [mark] = true } }

    function drop(mark)
        marks[mark], by_kind[mark.id][mark], mark.spot.marks[mark.id], mark.beast = nil, nil, nil, nil
        leaving[#leaving + 1] = mark
    end

    function take_away(manager, game)
        for _ = 1, math.min(#leaving, 50) do
            local mark = table.remove(leaving)
            table.insert(leaving, 1, mark) -- an error here ends the map part. Then this one is tried again, after all others.
            game.remove:call(manager, mark.holder)
            table.remove(leaving, 1)
        end
    end

    -- Whether a mark is on the map. The title screen takes all of them off.
    local function is_there(manager, mark)
        local marker = map.find:call(manager, mark.em)
        if marker then
            if not maker.proven and maker.hides:call(marker) ~= false then has_changed("app.cGUIBeaconEM") end
            mark.there, maker.proven, maker.lost = true, true, 0
            return true
        end
        if not mark.there then
            maker.lost = maker.lost + 1
            if maker.lost >= 20 then has_changed("registerContext_Em") end -- the game takes none of them
        end
        drop(mark)
        return false
    end

    local function new_creature(id)
        local holder = sdk.create_instance("app.cEnemyContextHolder")
        holder = holder and holder:add_ref() -- before anything is written into it, or its parts are never freed
        local em = holder and map.em(holder) or not_found("app.cEnemyContextHolder")
        maker.build:call(em)
        for _, part in ipairs({ "Basic", "Area", "Collect", "AIStateManager", prop("Browser") }) do
            if not get(em, part) then has_changed(part) end -- the map reads these without a check
        end
        local basic = map.basic(em)
        basic:set_field("EmID", id)
        basic:set_field("Category", ANIMAL)
        maker.last = maker.last + 1
        maker.set_handle:call(holder, maker.CREATURE, maker.last)
        maker.set_flag:call(em, maker.READY)
        return holder, em
    end

    -- What the map asks each of its markers, asked here before the first one is made: an error here ends only the marks.
    local function try_out(holder, browser, x)
        if maker.tried then return end
        if maker.is_valid:call(holder) ~= true or maker.is_hidden:call(browser) ~= false or maker.is_shy:call(browser) ~= false
            or type(maker.is_catchable:call(browser)) ~= "boolean" or math.abs(maker.icon_at:call(holder).x - x) > 0.1 then
            has_changed("app.cEnemyBrowser")
        end
        maker.tried = true
    end

    -- The part of the region and the floor a creature is in, nil if there are none the map knows: then it never shows it.
    local function part_of(holder)
        local part = map.area(map.chara(holder))
        local number, floor = maker.number(part), maker.floor(part)
        if number >= 1 and number <= 64 and floor >= 0 then return number, floor end
    end

    -- The part of the region and the floor at a point, asked the way the game does for its creatures.
    local function ask_part(x, y, z)
        maker.asked = maker.asked + 1
        maker.part:set_field(NUMBER, -1) -- each of the two keeps its old number where the game finds none for it
        maker.part:set_field(FLOOR, -1)
        maker.ask_part:call(maker.part, Vector3f.new(x, y, z), maker.FOR_CREATURES)
        return part_of(maker.first)
    end

    -- The same for a spot. Some ponds and rocks belong to no part, then the nearest one counts.
    local function find_part(spot)
        local number, floor = ask_part(spot.x, spot.y, spot.z)
        for _, up in ipairs({ 2, -2, 5, -5 }) do
            if number then return number, floor end
            number, floor = ask_part(spot.x, spot.y + up, spot.z)
        end
        for _, far in ipairs({ 5, 10, 20, 40, 60 }) do
            for i = 0, 7 do
                if number then return number, floor end
                local angle = i * math.pi / 4
                number, floor = ask_part(spot.x + far * math.sin(angle), spot.y, spot.z + far * math.cos(angle))
            end
        end
        return number, floor
    end

    -- Room for one more icon at a spot: in the middle, else around it. Of several at the same point only one can be chosen.
    local function free_point(spot)
        for ring = 0, 3 do
            local n = math.max(ring * 6, 1)
            for i = 0, n - 1 do
                local angle, free = 2 * math.pi * i / n, true
                local x, z = spot.x + 6.5 * ring * math.sin(angle), spot.z + 6.5 * ring * math.cos(angle)
                for mark in pairs(marks) do
                    local near = mark.spot.region == spot.region and (mark.x - x) ^ 2 + (mark.z - z) ^ 2 < 5.5 ^ 2
                    if near then free = false break end
                end
                if free then return x, z end
            end
        end
        return spot.x, spot.z
    end

    -- Whether another spot close by has a mark for this kind.
    local function is_marked(spot, id)
        for mark in pairs(by_kind[id] or {}) do
            local other = mark.spot
            if other.region == spot.region and math.abs(other.y - spot.y) < 12
                and (other.x - spot.x) ^ 2 + (other.z - spot.z) ^ 2 < 15 ^ 2 then return true end
        end
        return false
    end

    local function add_mark(manager, spot, id)
        if not maker.first then
            maker.first = new_creature(id) -- this one never gets on the map
            maker.part = map.area(map.chara(maker.first))
        end
        if not spot.number then
            if os.clock() < (spot.again or 0) then return end
            spot.wait = math.min((spot.wait or 2) * 2, 60) -- while a region is being loaded there may be no answer yet
            spot.again = os.clock() + spot.wait
            spot.number, spot.floor = find_part(spot)
            if not spot.number then return end
        end
        local holder, em = new_creature(id)
        local mark = { id = id, spot = spot, x = spot.x, y = spot.y, z = spot.z, holder = holder, em = em,
            part = map.area(map.chara(holder)), number = spot.number, floor = spot.floor, idle = 0 }
        if spot.area then mark.x, mark.z = free_point(spot) end
        maker.move:call(holder, Vector3f.new(mark.x, mark.y, mark.z))
        mark.part:set_field("_StageID", spot.region)
        mark.part:set_field(NUMBER, mark.number)
        mark.part:set_field(FLOOR, mark.floor)
        -- The part the map asks for a creature's state has to point to a creature. To its own, that would be a circle of
        -- references the game never frees, so all of them point to the first one.
        local browser = get(em, prop("Browser"))
        maker.set_browser:call(browser, maker.first)
        try_out(holder, browser, mark.x)
        by_kind[id] = by_kind[id] or {}
        marks[mark], by_kind[id][mark], spot.marks[id] = true, true, mark -- first, so that it can't be left behind
        map.add:call(manager, holder)
        return mark
    end

    -- beasts: the creatures of its kind that are there. The mark goes with the same one as before, else with the nearest.
    -- Without any it stays at its spot.
    local function go_with(mark, beasts)
        local same, beast, least = mark.beast and mark.beast:get_address(), nil, nil
        for _, one in ipairs(beasts) do
            local at = maker.icon_at:call(one)
            local far = one:get_address() == same and -1 or (at.x - mark.x) ^ 2 + (at.z - mark.z) ^ 2
            if not least or far < least then beast, least = one, far end
        end
        local number, floor
        if beast then number, floor = part_of(beast) end
        if not number then number, floor = mark.spot.number, mark.spot.floor end
        if number ~= mark.number or floor ~= mark.floor then
            mark.part:set_field(NUMBER, number)
            mark.part:set_field(FLOOR, floor)
            mark.number, mark.floor = number, floor
        end
        if mark.beast and not beast then maker.move:call(mark.holder, Vector3f.new(mark.x, mark.y, mark.z)) end
        mark.beast = beast
    end

    -- Whether the map shows one of these creatures itself: then there is no need for a mark.
    local function is_shown(beasts)
        for _, one in ipairs(beasts) do
            if part_of(one) then return true end
        end
        return false
    end

    -- Brings the marks of a spot up to date. there: { [id] = <the creatures that are there, none if it can only come> }.
    -- room: how many marks can be made now. Returns how many were.
    local function set_marks(manager, spot, there, room, settled)
        for id, mark in pairs(spot.marks) do
            if not settled or is_there(manager, mark) then
                mark.idle = there[id] and 0 or mark.idle + 1
                if mark.idle > (spot.due and 0 or 1) then drop(mark) end -- not at the first doubt, or icons would blink
            end
        end
        spot.due = nil
        local order, made = {}, 0
        for id in pairs(there) do
            if wants(id, spot.region) then order[#order + 1] = id end
        end
        table.sort(order) -- the icons around a spot always stand the same way
        for _, id in ipairs(order) do
            local mark = spot.marks[id]
            if not mark and made < room and not is_shown(there[id]) and (not spot.area or not is_marked(spot, id)) then
                mark = add_mark(manager, spot, id)
                if mark then made = made + 1 end
            end
            if mark then go_with(mark, there[id]) end
        end
        return made
    end

    -- What is known of one of the game's places: where its creatures come, and how many at most if no table says so.
    local function new_spot(area, region)
        local data, shared = get(area, prop("PointData")), get(area, prop("PointSharedData"))
        local pop, target, at = get(data, "_PopInfo"), get(shared, "_TargetInfo"), maker.place_at:call(data)
        local crop, most = pop and get(pop, "_CropId"), pop and get(pop, "_CreationNumSelector")
        local spot = { area = area, region = region, x = at.x, y = at.y, z = at.z, marks = {}, came = {},
            most = most and most:call("getMaxValue") or 0, data = data, point = { x = at.x, y = at.y, z = at.z },
            range = get(data, "_DetectionRange"), lag = 0 }
        for _, field in ipairs(pop and LAGS or {}) do
            local from = offset(pop, field)
            spot.lag = math.max(spot.lag, pop:read_float(from) + pop:read_float(from + 4))
        end
        local category = target and get(target, "_Category") & M32
        if category and category ~= maker.PLAYER then
            -- It waits for a monster, or for a carcass and the like. If that may be anywhere around, there is no telling where.
            local param = category == maker.MONSTER and spot.range <= 40 and get(target, "_Param")
            local box = param and get(param, "_EnemyCheckBox")
            if box then spot.host = { box = box, likes = {} } else spot.no_guess = true end
        end
        for _, s in ipairs(SPOTS[stage_names[region]] or {}) do
            if s[4] == crop and math.abs(s[1] - at.x) < 1 and math.abs(s[2] - at.y) < 1 and math.abs(s[3] - at.z) < 1 then
                if s[5] then
                    spot.x, spot.y, spot.z, spot.never = s[5], s[6], s[7], s[8] and id_values[s[8]]
                else
                    spot.no_guess = true
                end
            end
        end
        return spot
    end

    -- Whether the game has no more of a kind. There are only a few of each, one that was caught is away for some minutes, and
    -- of the kinds the region doesn't load there are none.
    local function none_left(id)
        if maker.none_left[id] == nil then
            local pool = animal_part("PoolManager"):call("getPool", id)
            maker.none_left[id] = not pool
                or get(pool, "_CoolingPopInstanceSet"):call("get_Count") >= get(pool, "_AllPopInstanceSet"):call("get_Count")
        end
        return maker.none_left[id]
    end

    local function hatched() -- whether the Nu Yaya have left their eggs
        local manager = singleton("app.EnvironmentManager")
        local section = manager and get(manager, "_EnvironmentSection")
        local eggs = section and get(section, "_Em5222_00EggSectionParam")
        return eggs ~= nil and eggs:call("get_IsBabyRelease") == true
    end

    -- The kinds that can come to a place now: { [id] = <a chosen one, which comes before all others> }. The same for all places
    -- with the same table, so one answer counts for the whole round.
    local function can_come(place, season, time)
        local key = place.id or place.em
        if maker.can[key] then return maker.can[key] end
        local can, now = {}, {}
        maker.can[key] = can
        local function add(id, chosen)
            if can[id] == nil and not none_left(id) and (id ~= YAYA or stays(YAYA) or hatched()) then can[id] = chosen end
        end
        if place.em then
            add(place.em, false)
            return can
        end
        for _, i in ipairs(row_at(place.id, season, time)) do
            if i.chance > 0 and i.value then now[i.value] = true end
        end
        for _, i in ipairs(group_list(place.id, season, time)) do
            if i.chance > 0 and i.value and picked(i.value) and rare(i.value) then add(i.value, true) end
        end
        for id in pairs(now) do add(id, false) end
        return can
    end

    -- How many creatures a place can get at most, with what this script has written into its table. On a Steam Deck, and with the
    -- option Endemic Life Display Count on Reduced, the game makes only a part of them.
    local function most_of(spot, season, time)
        local row, most = spot.place.num and row_at(spot.place.num, season, time), spot.most
        if row then
            most = 0
            for _, i in ipairs(row.lent or row) do
                if i.now > 0 then most = math.max(most, i.value) end
            end
        end
        local platform = get(spot.area, "_ActivePlatformInfo")
        local share = platform and get(platform, "_PopAreaCreatingNumRate") or 1
        return most > 0 and math.max(math.floor(most * share), get(spot.area, "_MinCreateNum")) or 0
    end

    local function is_away(holder) -- in a camp, caught or killed, or not there today
        local browser = get(map.em(holder), prop("Browser"))
        return not browser or maker.is_hidden:call(browser) or maker.is_shy:call(browser)
    end

    -- The creatures the game has made at a place: { [id] = { those the map can show } }, how many, and { [id] = true } for each
    -- of their kinds. One that was caught counts in both until its wait is over. The place gets no other one in its stead before.
    local function residents(area)
        local there, made, known = {}, 0, {}
        local list = get(area, "_PopInstanceInfoDictionry") -- the game's spelling
        local entries = list and get(list, "_entries")
        for i = 0, (entries and get(list, "_count") or 0) - 1 do
            local one = entries:get_element(i):get_field("key")
            if one then
                local id = maker.kind(one) & M32
                made, known[id] = made + 1, true
                if maker.is_active(one) then
                    local holder = maker.is_made(one) and maker.find_creature:call(nil, maker.key(one), false)
                    if not holder or not is_away(holder) then
                        there[id] = there[id] or {}
                        if holder then table.insert(there[id], holder) end
                    end
                end
            end
        end
        return there, made, known
    end

    -- The small monsters of the region, by kind. One list is enough for a round.
    local function monsters()
        if maker.monsters then return maker.monsters end
        local found, array, n = {}, creatures(maker.SMALL_MONSTER)
        for i = 0, n - 1 do
            local info = array:get_element(i)
            local holder = info and map.holder(info)
            local id = holder and not map.gone(holder) and not is_away(holder) and kind_of(holder)
            if id then
                found[id] = found[id] or {}
                table.insert(found[id], holder)
            end
        end
        maker.monsters = found
        return found
    end

    -- Whether somebody at this point is where the game wants them for a place.
    local function is_inside(spot, at)
        local from, up = offset(spot.data, "_DetectionRangeY"), at.y - spot.point.y
        local low = spot.data:read_float(from)
        return (at.x - spot.point.x) ^ 2 + (at.z - spot.point.z) ^ 2 <= spot.range ^ 2
            and up >= low and up <= low + spot.data:read_float(from + 4)
    end

    -- Whether the monster a place waits for is there. Downy Crakes ride on Rafma, and their two herds wander about.
    local function is_awaited(spot)
        local likes = spot.host.likes
        for id, herd in pairs(monsters()) do
            if likes[id] == nil then likes[id] = maker.is_liked:call(spot.host.box, id) == true end
            for _, one in ipairs(likes[id] and herd or {}) do
                if not map.gone(one) and is_inside(spot, maker.is_at:call(one)) then return true end
            end
        end
        return false
    end

    -- Whether the player has been close to a place for so long that all that comes has come. Creatures are drawn up to 60 m away
    -- or more, so within 45 m none is missing because of that.
    local function is_complete(spot)
        local me, now = maker.me, os.clock()
        local close = me and (me.x - spot.x) ^ 2 + (me.z - spot.z) ^ 2 < 30 ^ 2 and math.abs(me.y - spot.y) < 45
            and (spot.host or is_inside(spot, me))
        spot.since = close and (spot.since or now) or nil
        return close and now - spot.since > spot.lag + 4 or false
    end

    -- As set_marks needs it. number: how many the place gets, drawn when the player is about 400 m away, and -1 until then.
    local function what_is_at(spot, season, time)
        local area, there, made, known = spot.area, {}, 0, {}
        local number = maker.drawn(area)
        if number == 0 or not maker.is_usable(area) or not maker.is_enabled(area) then return there end
        if number > 0 then there, made, known = residents(area) end
        for id in pairs(known) do spot.came[id] = true end
        if spot.host and not is_awaited(spot) then return there end
        local complete = number > 0 and is_complete(spot)
        local can, waiting = can_come(spot.place, season, time), 0
        for id, chosen in pairs(can) do
            if chosen and not known[id] then waiting = waiting + 1 end
        end
        local left = (number > 0 and number or most_of(spot, season, time)) - made
        for id, chosen in pairs(can) do
            local comes = chosen and not known[id] or left > waiting
            if left > 0 and id ~= spot.never and comes then
                -- one that did not come is not expected again before the season or the time of day changes
                if complete and spot.came[id] == nil then spot.came[id] = false end
                if not complete and spot.came[id] ~= false then there[id] = there[id] or {} end
            end
        end
        return there
    end

    local function season_and_time()
        local schedule = animal_part("ScheduleManager")
        if not schedule then return end
        local season, time = schedule:call("get_CurrentEnvironmentType"), schedule:call("get_CurrentTimeZoneType")
        if season >= 0 and season < SEASONS and time >= 0 and time < TIMES then return season, time end
    end

    local function visit(manager, area, stage, season, time, room, settled)
        local key, region = area:get_address(), maker.stage(area) & M32
        local spot = spots[key]
        if region ~= stage or not season then
            -- In a passage between two regions the one behind is still there, but the season is no longer its own.
            if spot then spot.seen = round end
            return 0
        end
        if not spot then
            spot = new_spot(area, region)
            spots[key] = spot
        end
        if spot.tables ~= tables then spot.place, spot.tables = place_of(area), tables end
        spot.seen = round
        if not spot.place or spot.no_guess then return 0 end
        return set_marks(manager, spot, what_is_at(spot, season, time), room, settled)
    end

    -- Some of the game's places, one after the other. True once all have had their turn.
    function visit_some(manager, stage, settled, since)
        local areas, season, time = animal_part("PopAreaManager"), season_and_time()
        local list = areas and get(areas, "_PointDataAndPopAreaDictionary")
        local entries, n = list and get(list, "_entries"), list and get(list, "_count") or 0
        if season ~= maker.season or time ~= maker.time then forget() end
        if turn_place == 0 or season ~= maker.season or time ~= maker.time then
            maker.can, maker.none_left, maker.monsters, maker.season, maker.time = {}, {}, nil, season, time
        end
        local players = singleton("app.PlayerManager")
        local player = players and players:call("getMasterPlayer")
        local holder = player and player:call("get_ContextHolder")
        maker.me = holder and maker.is_at:call(holder)
        local last, room = math.min(turn_place + 10, n), settled and 5 or 0
        while turn_place < last do
            local area = entries:get_element(turn_place):get_field("value")
            turn_place = turn_place + 1
            if area then room = room - visit(manager, area, stage, season, time, room, settled) end
            -- enough for one step, or it could be felt
            if settled and room == 0 or maker.asked > 8 or os.clock() - since > 0.002 then break end
        end
        return turn_place >= n
    end

    -- A single creature the map has a marker for but never shows, as its part of the region has no number. Returns how many marks
    -- were made for it.
    function set_stray(manager, holder, id, region, room, settled)
        if part_of(holder) then return 0 end
        local key, away = holder:get_address(), is_away(holder)
        if not spots[key] then
            if away then return 0 end
            local at = maker.icon_at:call(holder)
            -- held, so that no other creature gets this address meanwhile
            spots[key] = { holder = holder, region = region, x = at.x, y = at.y, z = at.z, marks = {} }
        end
        spots[key].seen = round
        return set_marks(manager, spots[key], { [id] = not away and { holder } or nil }, room, settled)
    end

    -- In every step: the marks go with their creatures.
    function follow(manager, stage, settled)
        local due = {}
        for mark in pairs(marks) do
            if mark.beast and map.gone(mark.beast) then -- caught, or the player has left
                due[mark.spot], mark.beast = true, nil
                maker.move:call(mark.holder, Vector3f.new(mark.x, mark.y, mark.z))
            elseif mark.beast then
                maker.move:call(mark.holder, maker.icon_at:call(mark.beast))
            end
        end
        for spot in pairs(due) do
            spot.due = true
            if spot.area then
                visit(manager, spot.area, stage, maker.season, maker.time, 0, settled)
            else
                for _, mark in pairs(spot.marks) do drop(mark) end
            end
        end
    end

    -- The marks an earlier run of this script has left: when the scripts are reset is no moment to take them off the map.
    function sweep(manager)
        local list, found = get(maker.markers(manager), "_BeaconListSafe"), {}
        local array = get(list, "_Array")
        for i = 0, get(list, "_Count") - 1 do
            local marker = array:get_element(i)
            local holder = marker and maker.holder_of(marker)
            local number = holder and get(maker.handle(holder), prop("ID"))
            if number and number >= FIRST and number <= LAST then
                found[#found + 1], maker.last = holder, math.max(maker.last or 0, number)
            end
        end
        for _, holder in ipairs(found) do map.remove:call(manager, holder) end
        maker.last = maker.last or FIRST - 1
    end
end

local function drop_all()
    for _, spot in pairs(spots) do
        for _, mark in pairs(spot.marks) do drop(mark) end
    end
    spots = {}
end

local no_maker

-- For what only the script's own marks need: an error ends them and nothing else.
local function with_maker(fn, ...)
    if not maker then return end
    local ok, result = pcall(fn, ...)
    if ok then return result end
    no_maker(result or "?")
end

---------------------------------------------------------------------------------------------------------------------
-- the markers of the creatures the game has made

-- The creatures that are already there are looked at one after the other, round after round: those that were made before
-- they were chosen have no marker yet, and in a passage two regions with different lists are there at the same time.
local function start_round(stage)
    kinds, listed, turn, turn_place, round_stage, marked = {}, {}, 0, nil, stage, map_on()
    if marked then clean = 0 end
    for _, one in ipairs(LISTS) do
        local on = map_on(one.box)
        for key, region in pairs(stage_values) do
            for _, entry in ipairs(entries_of(one, key)) do
                for _, creature in ipairs(entry.Creatures) do
                    local id = id_values[creature]
                    if id then
                        local yes = on and not left_out(one.box, id) and (not HERCUDROMES[creature] or hercudrome_time(id))
                        local at = kinds[id] or {}
                        kinds[id], listed[region] = at, true
                        at[region], at.somewhere = yes, at.somewhere or yes
                    end
                end
            end
        end
    end
    -- The game makes the markers for what counts where the player is, so that none of the others shows up for a moment.
    for id, at in pairs(kinds) do
        local ours, by_game = set_entry(id, wants(id, stage))
        if ours then at.by_game = by_game else kinds[id] = nil end
    end
    for key, spot in pairs(spots) do
        local left_behind = not marked or spot.seen < round - 2
        for id, mark in pairs(spot.marks) do
            if left_behind or not wants(id, spot.region) then drop(mark) end
        end
        if left_behind then spots[key] = nil end
    end
end

-- Returns how many markers it gets now. room: how many can be made in this step.
local function look_at(manager, holder, room, settled)
    local id, em = kind_of(holder)
    if not id or not kinds[id] or kinds[id].by_game or map.gone(holder) then return 0 end
    local want, made = false, 0
    if map_on() then
        local chara = map.chara(holder)
        local area = chara and map.area(chara)
        local region = area and map.region(area) & M32
        if not region or region == NOWHERE then return 0 end
        want = wants(id, region)
        -- There are an ordinary and a gold Hercudrome for every tree. Whether they come is drawn at night, once the player has
        -- been near, and one that doesn't come keeps this flag. Both stand at the same point, so before that only the gold one
        -- is marked.
        if want and HERCUDROMES[id_names[id]] then
            want = not map.flag:call(em, map.SETTING_UP) and (id == GOLD or map.body(holder) ~= nil or not wants(GOLD, region))
        end
        if want and not grouped[id] then made = with_maker(set_stray, manager, holder, id, region, room, settled) or 0 end
    end
    local marker = map.find:call(manager, em)
    if marker and not want then
        map.remove:call(manager, holder)
        marked = true
    elseif want and not marker and room > made then
        map.add:call(manager, holder)
        return made + 1
    end
    return made
end

-- A few at a time, all the time while there are to be any. Afterwards until no marker is left.
local function step(now)
    local swept = not maker or maker.last
    if now < next_step or not map_on() and clean > 1 and swept and not leaving[1] then return end
    next_step = now + 0.05
    local stage, manager = player_stage(), singleton("app.GUIMapBeaconManager")
    if not stage or stage == NOWHERE or not manager then return end
    local array, n = creatures(ANIMAL)
    if not array then return end
    local settled = all_made(manager)
    if settled then
        if not swept then with_maker(sweep, manager) end
        take_away(manager, map)
    elseif not swept then
        return
    end
    if not turn or stage ~= round_stage then start_round(stage) end
    if maker then
        maker.asked = 0
        with_maker(follow, manager, stage, settled)
    end
    if not turn_place then
        local last, room = math.min(turn + 25, n), settled and 5 or 0 -- many new markers at once could be felt
        while turn < last do
            local info = array:get_element(turn)
            local holder = info and map.holder(info)
            turn = turn + 1
            if holder then room = room - look_at(manager, holder, room, settled) end
            -- the next step goes on from there
            if settled and room == 0 or maker and maker.asked > 8 then break end
        end
        if turn >= n then turn_place = 0 end
    end
    if turn_place and (not maker or not map_on() or with_maker(visit_some, manager, stage, settled, now) ~= false) then
        turn, turn_place, round, clean = nil, nil, round + 1, marked and 0 or clean + 1
    end
end

---------------------------------------------------------------------------------------------------------------------
-- what the menu lists

local menu_changed = true

-- As in LISTS: the creatures the game rates as rare and single ones whose coming is a matter of luck, then the others that
-- belong to the endemic life on the map. patient: gives nothing as long as the rating of a creature is missing.
local function list_region(region, patient)
    local found = {}
    local function note(id, season, time, luck, place)
        local f = found[id] or { cells = {} }
        found[id], f.cells[season * TIMES + time], f.luck = f, true, f.luck or luck
        f.near = f.near or not place.single
    end
    local same = {} -- creatures that share a table can only be chosen together
    local shared = {}
    for _, place in pairs(places[region]) do
        for season = 0, SEASONS - 1 do
            for time = 0, TIMES - 1 do
                local own = place.single or place.num
                local some = own and row_at(own, season, time).some or 100
                if some > 0 and place.id then
                    for _, i in ipairs(row_at(place.id, season, time)) do
                        if i.chance > 0 and i.value then
                            note(i.value, season, time, rare(i.value) and (some < 100 or i.chance < 100), place)
                        end
                    end
                elseif some > 0 then
                    note(place.em, season, time, some < 100, place)
                    if some < 100 then
                        local first = shared[own] or place.em
                        shared[own] = first
                        if first ~= place.em then same[math.max(first, place.em)] = math.min(first, place.em) end
                    end
                end
            end
        end
    end
    local order, lists, all, by_lead = {}, { {}, {} }, {}, {}
    for id, f in pairs(found) do
        local is, entry, by_game = rare(id), nil, nil
        if is == nil and patient then return nil end
        if map and is == false then entry, by_game = entry_of(id) end
        -- the map shows some by itself, but where the game makes them only near the player, there is something left to do
        f.list = f.luck and lists[1] or entry and (f.near or not by_game) and lists[2]
        if f.list then order[#order + 1] = id end
    end
    table.sort(order)
    for _, id in ipairs(order) do
        local lead = id
        while same[lead] do lead = same[lead] end
        local line = by_lead[lead]
        if not line then
            line = { Creatures = {}, cells = {} }
            by_lead[lead], all[#all + 1] = line, line
            table.insert(found[id].list, line)
        end
        table.insert(line.Creatures, id_names[id])
        for c in pairs(found[id].cells) do line.cells[c] = true end
    end
    for _, line in ipairs(all) do
        if count(line.cells) < SEASONS * TIMES then
            line.When = {}
            for season = 0, SEASONS - 1 do
                local at = {}
                for time = 0, TIMES - 1 do
                    if line.cells[season * TIMES + time] then at[#at + 1] = time_names[time] end
                end
                if at[1] then line.When[season_names[season]] = at end
            end
        end
        line.cells = nil
    end
    return lists
end

local function same_list(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if not same_list(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function remember(region, patient)
    local lists = list_region(region, patient)
    if not lists then return end
    fresh[region] = nil
    local name, changed, new = stage_names[region], false, {}
    for _, lines in ipairs(lists) do
        for _, line in ipairs(lines) do
            for _, creature in ipairs(line.Creatures) do new[creature] = true end
        end
    end
    for n, one in ipairs(LISTS) do
        local lines, before = lists[n], settings[one.found][name]
        -- a quest may load only a part of a region: what was seen before stays listed
        for _, line in ipairs(before or {}) do
            local again = false
            for _, creature in ipairs(line.Creatures) do again = again or new[creature] end
            if not again then lines[#lines + 1] = line end
        end
        table.sort(lines, function(a, b)
            return (id_values[a.Creatures[1]] or 0) < (id_values[b.Creatures[1]] or 0)
        end)
        -- the passages between two regions have a few ordinary creatures, too, but no list of their own
        local listed = n == 1 or one.built_in[name] or settings.Known[name]
        if not listed or not lines[1] then lines = nil end
        if not same_list(lines, before) then
            settings[one.found][name], changed = lines, true
        end
    end
    if changed then
        menu_changed = true
        save()
    end
end

---------------------------------------------------------------------------------------------------------------------
-- start

local ENGLISH = { column = 1 } -- for the log

local function stop(problem)
    stopped = problem
    log.error("[RareEndemicLife] " .. reason(ENGLISH, problem))
    pcall(restore)
    if map then pcall(hide_kinds) end
end

-- An error stops the script, or only what give_up is for.
local function guard(fn, give_up)
    return function(...)
        if stopped then return end
        local ok, result = pcall(fn, ...)
        if ok then return result end
        (give_up or stop)(result or "?")
    end
end

-- What gives up only a part: the pictures on the map, the script's own marks there, or the whole map.
local function no_pictures(problem)
    log.warn("[RareEndemicLife] the map takes the usual pictures: " .. reason(ENGLISH, problem))
    if map then map.pictures = nil end
end

local given_up -- what the map part had of the game: enough to take the script's marks away
local function no_map(problem)
    log.warn("[RareEndemicLife] nothing is marked on the map: " .. reason(ENGLISH, problem))
    if map then pcall(hide_kinds) end
    map, given_up, menu_changed = nil, map, true
    drop_all()
end

function no_reaches(problem)
    log.warn("[RareEndemicLife] creatures only come while the player is as high as their place: " .. reason(ENGLISH, problem))
    BY_PLAYER = nil
    pcall(put_reaches_back)
end

function no_maker(problem)
    log.warn("[RareEndemicLife] the map shows only creatures the game has made: " .. reason(ENGLISH, problem))
    maker, menu_changed = nil, true
    drop_all()
end

local names = {} -- functions that give the game's names

guard(function()
    names.language = method("via.gui.GUISystem", "get_MessageLanguage") -- first, for the line that says what went wrong
    ids = by_fixed("app.EnemyDef.ID")
    id_values, id_names = enum("app.EnemyDef.ID")
    stages = by_fixed("app.FieldDef.STAGE")
    stage_values, stage_names = enum("app.FieldDef.STAGE")
    NOWHERE = stage_values.INVALID or M32
    stage_names[NOWHERE], stage_names[stage_values.MAX or M32] = nil, nil
    for _, base in ipairs(BASES) do stage_names[stage_values[base] or M32], stage_values[base] = nil, nil end
    local season, time = "app.EnvironmentType.ENVIRONMENT", "app.AnimalDef.TIME_ZONE_TYPE"
    seasons, times = by_fixed(season), by_fixed(time)
    season_names, time_names = select(2, enum(season)), select(2, enum(time))
    SEASONS, TIMES = steps(season, season_names, seasons), steps(time, time_names, times)
    RARE, ANIMAL = constant("app.ItemDef.GET_RANK", "RARE"), constant("app.EnemyDef.CATEGORY", "ANIMAL")
    rank_of = method("app.AnimalUtil", "fetchRareRank(app.EnemyDef.ID)")

    -- everything the script reads or writes later, so that a game it does not fit is found out now
    expect({
        ["app.user_data.AnimalPopIdLotteryTable"] = { "_LotteryTable" },
        ["app.user_data.AnimalPopIdLotteryTable.cLotteryInfo"] = { "_Probability", "_EmId" },
        ["app.user_data.AnimalPopNumLotteryTable"] = { "_LotteryTable" },
        ["app.user_data.AnimalPopNumLotteryTable.cLotteryInfo"] = { "_Probability", "_PopNum" },
        ["app.user_data.AnimalPopSingleLotteryTable"] = { "_LotteryTable" },
        ["app.user_data.AnimalPopSingleLotteryTable.cLotteryInfo"] = { "_Probability" },
        ["app.cAnimalPopAreaManager"] = { "_PointDataAndPopAreaDictionary" },
        ["app.cAnimalPopArea"] = { "_StageId", prop("PointData"), prop("PointSharedData") },
        ["app.cAnimalPopArea.cPopInfo"] = { "_PopInstances" },
        ["app.cAnimalPopInstance"] = { prop("EmId") },
        ["app.cAnimalPool"] = { "_CooledPopInstanceQueue" },
        ["app.point_graph_data.AnimalPopAreaPointData"] = { "_PopInfo" },
        ["app.point_graph_data.AnimalPopAreaPointData.cPopInfo"] = { "_PopNumLotteryTable" },
        ["app.point_graph_data.AnimalPopAreaPointData.cSharedData"] = { "_PopIdLotteryTable", "_EmId" },
        ["app.cEmModuleSchedule.mcScheduleUpdator"] = { "_Context" },
        ["app.cEnemyContextHolder"] = { "_Em" },
        ["app.cEnemyContext"] = { "PopLotteryTable", "Basic" },
        ["app.cEmModuleBasic"] = { "EmID", "LayoutTag" },
        ["app.cEnemyLayoutTag"] = { "_FieldID" },
        ["app.EnemyManager"] = { "_EnemyListByCategory" },
        ["app.cEnemyManageInfo"] = { prop("Context") },
    })
    typedef("System.Guid")
    for _, part in ipairs({ "PopAreaManager", "ScheduleManager", "PoolManager" }) do
        method("app.AnimalManager", "get_" .. part)
    end
    method("app.cAnimalScheduleManager", "get_CurrentEnvironmentType")
    method("app.cAnimalScheduleManager", "get_CurrentTimeZoneType")
    method("app.cAnimalPoolManager", "getPool")
    method("app.MasterFieldManager", "get_CurrentStage")
    names.creature = method("app.EnemyDef", "EnemyName(app.EnemyDef.ID)")
    names.region = method("app.GUIUtilApp.MapUtil", "getStageName")
    names.season = method("app.MessageUtil", "getEnvironmentMsg(app.EnvironmentType.ENVIRONMENT, app.FieldDef.STAGE)")
    names.find = method("via.gui.message", "getGuidByName")
    names.get = method("via.gui.message", "get(System.Guid)")
    names.get_in = method("via.gui.message", "get(System.Guid, via.Language)")
    names.english = constant("via.Language", "English")

    guard(function()
        local data = "app.point_graph_data.AnimalPopAreaPointData"
        expect({
            [data] = { "_DetectionRangeY" },
            [data .. ".cSharedData"] = { "_TargetInfo" },
            [data .. ".cTargetInfo"] = { "_Category" },
        })
        BY_PLAYER = constant("app.AnimalDef.POP_AREA_TARGET_CATEGORY_Fixed", "PLAYER")
    end, no_reaches)()

    local new_area = method("app.cAnimalPopArea", "initialize")
    local new_single = method("app.cEmModuleSchedule.mcScheduleUpdator", "updateBegin")
    local fill = method("app.cAnimalPopArea", "createPopInstance")
    local draw = method("app.point_graph_data.AnimalPopAreaPointData.cSharedData", "pickEmId")
    local before = guard(function(args) thread.get_hook_storage().this = sdk.to_managed_object(args[2]) end)
    local chosen = guard(choose)

    sdk.hook(new_area, function(args) before(args) end, function(retval)
        guard(add_area)(thread.get_hook_storage().this)
        return retval
    end)
    sdk.hook(new_single, function(args) before(args) end, function(retval)
        guard(function(updater) add_single(get(updater, "_Context")) end)(thread.get_hook_storage().this)
        return retval
    end)
    sdk.hook(fill, function(args)
        if settings.Always then area_at, group_at = args[2], args[3] end
    end, function(retval)
        area_at, group_at = nil, nil
        return retval
    end)
    sdk.hook(draw, function() end, function(retval)
        local id = group_at and chosen()
        return id and sdk.to_ptr(id) or retval
    end)

    -- The own code of two creatures. If an update changes it, only that creature is left alone.
    GOLD, YAYA = id_values.EM5208_10_0, id_values.EM5222_00_0
    if GOLD then home[GOLD] = stage_values.ST102 end
    if YAYA then home[YAYA] = stage_values.ST103 end

    local function no_gold(problem)
        log.warn("[RareEndemicLife] Gold Hercudrome left to chance: " .. reason(ENGLISH, problem))
        home[GOLD], menu_changed = nil, true
        pcall(apply_nights, false)
        pcall(let_go)
    end
    if home[GOLD] then guard(function()
        local own_code = "app.cEm5208ContextUnique.mcEm5208PermanentUnique"
        expect({
            [own_code] = { "_ParamUnique", "_IsAppearanceChecked", "_IsExitRequested", "_Context" },
            ["app.cEm5208ParamUniqueInfo"] = { "_PossibilityWith5211" },
            ["app.cEm5208ParamUniqueInfo.AppearancePossibility"] = { "_Possibility" },
        })
        local first, last = guard(keep_by_day, no_gold), guard(add_nights, no_gold)
        sdk.hook(method(own_code, "updateMain"), function(args)
            if not home[GOLD] or stopped then return end
            local this = sdk.to_managed_object(args[2])
            thread.get_hook_storage().this = this
            first(this)
        end, function(retval)
            local this = thread.get_hook_storage().this
            if this and home[GOLD] then last(this) end
            return retval
        end)
    end, no_gold)() end

    local function no_yaya(problem)
        log.warn("[RareEndemicLife] Nu Yaya only in their season: " .. reason(ENGLISH, problem))
        TIED.ST103.EM5222_00_0, menu_changed = true, true
        guard(apply_all)()
    end
    if home[YAYA] then guard(function()
        local own_code, theirs = "app.cEm5222Extend", "app.cEm5222_00Extend" -- Xu Yo has the same code
        expect({ [own_code] = { "_IsExitRequested" } })
        typedef(theirs)
        local may_come, may_leave = method("app.cAnimalPopAreaCreationCondition", "checkCreatable"), method(own_code, "checkExit")
        local asked = guard(function(id) return id & M32 == YAYA and stays(YAYA) end, no_yaya)
        local keep = guard(function(args) -- each of them in every step, so the quick questions come first
            local one = stays(YAYA) and sdk.to_managed_object(args[2])
            if one and not flag(one, "_IsExitRequested") and one:get_type_definition():get_full_name() == theirs then hold(one, YAYA) end
        end, no_yaya)
        sdk.hook(may_come, function(args)
            thread.get_hook_storage().yes = settings.AnyTime and asked(sdk.to_int64(args[3]))
        end, function(retval)
            return thread.get_hook_storage().yes and sdk.to_ptr(1) or retval
        end)
        sdk.hook(may_leave, function(args) keep(args) end, function(retval) return retval end)
    end, no_yaya)() end

    -- The map. Without something this needs there are no boxes for it and no ordinary creatures in the menu, all the rest stays.
    guard(function()
        local entry, holder, context = "app.user_data.EnemyData.cData", "app.cEnemyContextHolder", "app.cEnemyContext"
        local manager, filter = "app.GUIMapBeaconManager", "app.GUIMapFilteringType.TYPE"
        expect({ [manager] = { "_AddEMBeaconDataList" } })
        map = {
            SHOWN = constant(filter, "ANIMAL"), HIDDEN = constant(filter, "INVISIBLE"),
            SHOWN_STORED = constant(filter .. "_Fixed", "ANIMAL"), HIDDEN_STORED = constant(filter .. "_Fixed", "INVISIBLE"),
            SETTING_UP = constant("app.EnemyDef.FLAG_BIT", "FORCE_CONTEXT"),
            entry = method("app.EnemyDef", "Data(app.EnemyDef.ID)"),
            stored_id = reader(entry, "_enemyId"), stored_type = reader(entry, "_MapFilteringType"),
            get_type = method(entry, "get_MapFilteringType"), set_type = method(entry, "set_MapFilteringType"),
            holder = reader("app.cEnemyManageInfo", prop("Context")),
            em = reader(holder, "_Em"), chara = reader(holder, "_Chara"),
            gone = reader(holder, prop("IsDestroyed")), body = reader(holder, prop("Object")),
            basic = reader(context, "Basic"), id = reader("app.cEmModuleBasic", "EmID"),
            flag = method(context, "checkFlagBit"),
            area = reader("app.cCharacterContext", prop("FieldAreaInfo")),
            region = reader("app.cFieldAreaInfo", "_StageID"),
            find = method(manager, "findBeacon_Em"), add = method(manager, "registerContext_Em"),
            remove = method(manager, "removeContext_Em"),
        }
    end, no_map)()

    -- The words beside an icon: those for the first catch. An entry has a reference for each of its texts, but some of these lead
    -- to none. Two kinds the game does not mark have words for the map, too: drafts, in English alone and wrong about the region.
    if map then
        local ON_MAP, FIRST_CATCH = "_EnemyExp", "_FirstCapture"
        local changed = {} -- { [address of an entry] = { entry, <its own reference> } }, false for one without such words

        local function reference(entry, field) -- 16 bytes, in two halves
            local at = offset(entry, field)
            return entry:read_qword(at), entry:read_qword(at + 8)
        end

        local function put(entry, first, second)
            local at = offset(entry, ON_MAP)
            entry:write_qword(at, first)
            entry:write_qword(at + 8, second)
        end

        local function put_back(key)
            local before = changed[key]
            changed[key] = nil
            if before then put(table.unpack(before)) end
        end

        local function text(guid)
            local found = names.get:call(nil, guid)
            return found ~= "" and found or nil
        end

        -- The entry that has them: a few creatures exist twice, and only one of the two has words.
        local function with_words(entry, name)
            if text(get(entry, FIRST_CATCH)) then return entry end
            for other in pairs(kinds) do
                local twin = text(names.creature:call(nil, other)) == name and entry_of(other)
                if twin and text(get(twin, FIRST_CATCH)) then return twin end
            end
        end

        local function no_words(problem)
            log.warn("[RareEndemicLife] no words beside the icons on the map: " .. reason(ENGLISH, problem))
            map.words = nil
            map.old_words()
        end

        function map.old_words()
            for key in pairs(changed) do pcall(put_back, key) end
        end

        guard(function()
            expect({ ["app.user_data.EnemyData.cData"] = { ON_MAP, FIRST_CATCH } })
            map.words = guard(function(id, entry, yes)
                local key = entry:get_address()
                if not yes then return put_back(key) end
                local name = changed[key] == nil and text(names.creature:call(nil, id))
                if not name then return end -- done, or the game has no texts yet
                local from = with_words(entry, name)
                changed[key] = from and { entry, reference(entry, ON_MAP) } or false
                if from then put(entry, reference(from, FIRST_CATCH)) end
            end, no_words)
        end, no_words)()
    end

    -- The script's own marks there. Without something these need, only creatures the game has made are marked.
    if map then guard(function()
        local area, data, one = "app.cAnimalPopArea", "app.point_graph_data.AnimalPopAreaPointData", "app.cAnimalPopInstance"
        local holder, creature, browser = "app.cEnemyContextHolder", "app.cEnemyContext", "app.cEnemyBrowser"
        local part, marker, FLAGS = "app.cFieldAreaInfo", "app.cGUIBeaconEM", "app.EnemyDef.FLAG_BIT"
        expect({
            [area] = { "_PopInstanceInfoDictionry", "_ActivePlatformInfo", "_MinCreateNum" },
            ["app.user_data.AnimalEachPlatformConfig.cInfo"] = { "_PopAreaCreatingNumRate" },
            [data] = { "_DetectionRange", "_DetectionRangeY" },
            [data .. ".cPopInfo"] = { "_CropId", "_CreationNumSelector", "_CreationLagTimeRange", "_EntryCreationLagTimeRange",
                "_NoEntryCreationLagTimeRange" },
            [data .. ".cSharedData"] = { "_TargetInfo" },
            [data .. ".cTargetInfo"] = { "_Category", "_Param" },
            [data .. ".cTargetParam_Enemy"] = { "_EnemyCheckBox" },
            ["app.cAnimalPool"] = { "_CoolingPopInstanceSet", "_AllPopInstanceSet" },
            [creature] = { "Area", "Collect", "AIStateManager", prop("Browser") },
            ["app.cEmModuleBasic"] = { "Category" },
            ["app.CONTEXT_HANDLE"] = { prop("ID") },
            ["app.cGUIEMAnimalBeaconContainer"] = { "_BeaconListSafe" },
            ["app.EnvironmentManager"] = { "_EnvironmentSection" },
            ["app.EnvironmentSectionManager"] = { "_Em5222_00EggSectionParam" },
        })
        method("app.cEm5222_00EggSectionParam", "get_IsBabyRelease")
        method("app.cNumSelectorI", "getMaxValue")
        method("app.PlayerManager", "getMasterPlayer")
        method("app.cPlayerManageInfo", "get_ContextHolder")
        maker = {
            lost = 0, asked = 0,
            SMALL_MONSTER = constant("app.EnemyDef.CATEGORY", "ZAKO"),
            CREATURE = constant("app.ContextDef.CATEGORY", "ANIMAL"), READY = constant(FLAGS, "DONE_CONTEXT_SETUP_END"),
            FOR_CREATURES = constant("app.CollisionFilter.MASK_ZONE", "ZONE_ENEMY"),
            PLAYER = constant("app.AnimalDef.POP_AREA_TARGET_CATEGORY_Fixed", "PLAYER"),
            MONSTER = constant("app.AnimalDef.POP_AREA_TARGET_CATEGORY_Fixed", "ENEMY"),
            -- a creature for the map
            build = method(creature, "createModule"), set_flag = method(creature, "onFlagBit"),
            set_handle = method(holder, "setContextID(app.ContextDef.CATEGORY, System.Int32)"),
            set_browser = method(browser, "setup(app.cEnemyContextHolder)"), move = method(holder, "set_Pos(via.vec3)"),
            ask_part = method(part, "captureFieldAreaInfo(via.vec3, app.CollisionFilter.MASK_ZONE)"),
            number = reader(part, prop("MapAreaNumSafety")), floor = reader(part, prop("MapFloorNumSafety")),
            -- what the map asks
            is_valid = method(holder, "get_Valid"), icon_at = method(holder, "getIconPos"),
            is_hidden = method(browser, "get_IsHideMapIcon"), is_shy = method(browser, "get_IsHideMapIconWithDisablePin"),
            is_catchable = method(browser, "get_IsCollectable"), hides = method(marker, "isHideIcon"),
            markers = reader("app.GUIMapBeaconManager", prop("EmAnimalBeaconContainer")),
            holder_of = reader(marker, prop("ContextHolder")), handle = reader(holder, "_Handle"),
            -- the places
            stage = reader(area, "_StageId"), drawn = reader(area, "_CompletePopNum"), is_usable = reader(area, prop("IsValid")),
            is_enabled = reader(area, prop("IsEnabled")), place_at = method(data, "get_Position"),
            is_liked = method("app.cEnemyCheckBox", "isEnable(app.EnemyDef.ID)"), is_at = method("app.cGameContextHolder", "get_Pos"),
            -- and their creatures
            kind = reader(one, prop("EmId")), is_active = reader(one, prop("IsActive")),
            is_made = reader(one, prop("IsContextCreated")), key = reader(one, prop("TargetAccessKey")),
            find_creature = method("app.TargetAccessKeyUtil", "getEnemyContext(app.TARGET_ACCESS_KEY, System.Boolean)"),
        }
    end, no_maker)() end

    -- Their pictures. For nearly all of them the map would take the same beetle or fish, as the game's lists of items do,
    -- but every creature has its own picture in the field guide.
    if map then guard(function()
        local get_picture = method("app.user_data.EnemyData.cData", "get_AnimalIconType")
        local util, list = "app.GUIUtilApp.MapUtil", "app.cGUIBeaconEM"
        local ANIMALS, NO_COLOUR = constant("app.IconDef.CATEGORY", "ANIMAL"), constant("app.ColorPreset.TYPE", "I_NONE")
        local MATERIAL = constant("app.IconDef.OBJECT_TYPE", "MATERIAL")
        local on_map, in_list = method(util, "setEnemyIconMesh"), method(util, "setMapIconFromBeacon")
        local paint = method(util, "setIconMesh(via.gui.MeshInstance, app.IconDef.CATEGORY, System.Int32, "
            .. "app.ColorPreset.TYPE, System.Single)")
        local paint_in_list = method("app.IconUtil", "setAnimalIcon")
        local holder_of = reader(list, prop("ContextHolder"))
        local find = guard(function(args, storage)
            local picture = map.pictures[sdk.to_int64(args[3]) & M32]
            if picture then storage.picture, storage.mesh = picture, sdk.to_managed_object(args[2]) end
        end, no_pictures)
        local find_in_list = guard(function(args, storage)
            local marker = sdk.to_managed_object(args[2])
            if not marker or marker:get_type_definition():get_full_name() ~= list then return end
            local holder = holder_of(marker)
            local id = holder and kind_of(holder)
            if id and map.pictures[id] then storage.id, storage.panel = id, sdk.to_managed_object(args[3]) end
        end, no_pictures)
        local change = guard(function(mesh, picture)
            paint:call(nil, mesh, ANIMALS, picture, NO_COLOUR, 1.0)
        end, no_pictures)
        local change_in_list = guard(function(panel, id)
            paint_in_list:call(nil, panel, id, MATERIAL, nil, nil)
        end, no_pictures)
        sdk.hook(on_map, function(args)
            if map_on() and map.pictures then find(args, thread.get_hook_storage()) end
        end, function(retval)
            local storage = thread.get_hook_storage()
            if storage.mesh then change(storage.mesh, storage.picture) end
            return retval
        end)
        sdk.hook(in_list, function(args)
            if map_on() and map.pictures then find_in_list(args, thread.get_hook_storage()) end
        end, function(retval)
            local storage = thread.get_hook_storage()
            if storage.panel then change_in_list(storage.panel, storage.id) end
            return retval
        end)
        map.get_picture, map.pictures = get_picture, {}
    end, no_pictures)() end
    scan()
end)()

local next_look, next_rating = 0, 0
local look = guard(function()
    local now = os.clock()
    if now < next_look then return end
    next_look = now + 0.5
    local stage = player_stage()
    if stage and stage ~= here then
        here = stage
        if count(tables) > 400 or count(reaches) > 1500 then scan() end
        tries, beetles = {}, {}
        apply_all()
    elseif waiting and now > next_rating then
        -- the ratings come soon after the places, but a table may also name a creature the region never loads
        next_rating = now + (now - changed_at < 60 and 0.5 or 10)
        apply_all()
    end
    if now - changed_at > 3 then
        for region in pairs(fresh) do remember(region, now - changed_at < 60) end
    end
end)

local function clean_up()
    local manager = singleton("app.GUIMapBeaconManager")
    if manager and all_made(manager) then take_away(manager, given_up) end
end

-- The only moment when the game's lists of markers may be changed: later in a picture other threads read them.
re.on_pre_application_entry("UpdateBehavior", function()
    look()
    -- also when an error elsewhere has stopped the script: then it takes away what is left on the map
    if map then
        local ok, problem = pcall(step, os.clock())
        if not ok then no_map(problem) end
    elseif leaving[1] and not pcall(clean_up) then
        leaving = {}
    end
end)

re.on_script_reset(function()
    stopped = "reset" -- the hooks may run once more before they are gone
    pcall(restore)
    if map then pcall(hide_kinds) end -- what is left on the map goes with its creatures, or when the script starts again
end)

---------------------------------------------------------------------------------------------------------------------
-- what the menu says about the creatures

local COLUMNS = { [12] = 2, [13] = 3 } -- via.Language: the two Chinese ones. All others get the English labels.
-- fonts players usually have for Chinese, Japanese and Korean. Without one of them everything is in English.
local FONTS = { "NotoSansSC-Regular.otf", "NotoSansSC-Medium.ttf", "NotoSansSC-Bold.otf", "NotoSansTC-Regular.otf",
    "NotoSansTC-Medium.ttf", "NotoSansJP-Regular.otf", "NotoSansKR-Regular.otf", "NotoSansKR-Bold.otf" }
local GLYPHS = { 0x20, 0x52F, 0x2000, 0x206F, 0x3000, 0x30FF, 0x4E00, 0x9FFF, 0xAC00, 0xD7A3, 0xFF00, 0xFFEF, 0 }
-- The game's texts for what its functions give no name for: the times of day, of which its screens know five and its
-- creatures six, and the seasons of a region that has no own names for them.
local TEXTS = {
    RUIN = "0002_0001", ABNORMAL = "0002_0002_0", FERTILITY = "0002_0000",
    DAWN = "0003_0001", MORNING = "0003_0002", DAYTIME = "0003_0002", EVENING = "0003_0003", NIGHT = "0003_0004",
    MIDNIGHT = "0003_0000",
}
local DAY = { "DAWN", "MORNING", "DAYTIME", "EVENING", "NIGHT", "MIDNIGHT" }

-- What is drawn: { column = <of LABELS>, english = <the names, too>, where = <the note on the map>, marked = <the one on what the
-- game marks itself>, regions = { { key, stage, name } }, kinds = { rare = {}, common = {} }, language = <the game's when it was
-- written>, named = <whether the game had texts by then> }. For a kind see kinds_of.
local shown = { column = 1, where = "", marked = "", regions = {}, kinds = { rare = {}, common = {} } }
local translated        -- the same in the game's language, until a font shows it
local font = { at = 0 } -- at: the font in use or being tried, 0 for the menu's own; good: it has every letter
local next_try = 0      -- when to ask for the texts again if the game had none

local function game_text(view, guid)
    local text
    if view.english then text = names.get_in:call(nil, guid, names.english) else text = names.get:call(nil, guid) end
    if not text or text == "" then return nil end
    view.named = true
    return text
end

local function text_of(view, name) return game_text(view, names.find:call(nil, name)) end

local function name_of(view, key, found)
    return found or TEXTS[key] and text_of(view, "RefEnvironment_" .. TEXTS[key]) or key
end

local function region_name(view, key, stage)
    local guid = ValueType.new(typedef("System.Guid"))
    return name_of(view, key, names.region:call(nil, stage, guid) and game_text(view, guid))
end

local function season_name(view, season, stage)
    return name_of(view, season_names[season], game_text(view, names.season:call(nil, season, stage)))
end

local function creature_name(view, creature)
    local id = id_values[creature]
    return id and game_text(view, names.creature:call(nil, id)) or creature
end

-- Seasons with their times of day in words, those with the same times together: the ones of when, or with rest all others.
local function spells(view, when, stage, rest)
    local list, by_times = {}, {}
    for season = 0, SEASONS - 1 do
        local at, there, names_at, whole = when[season_names[season]], {}, {}, true
        for _, time in ipairs(type(at) == "table" and at or {}) do there[name_of(view, time)] = true end
        for _, time in ipairs(DAY) do
            local name = name_of(view, time)
            if (there[name] == nil) ~= rest then
                whole = false
            elseif name ~= names_at[#names_at] then
                names_at[#names_at + 1] = name
            end
        end
        if names_at[1] then
            local text = whole and "" or table.concat(names_at, say(view, "list"))
            if not by_times[text] then
                by_times[text] = { times = text, seasons = {} }
                list[#list + 1] = by_times[text]
            end
            table.insert(by_times[text].seasons, season_name(view, season, stage))
        end
    end
    for i, one in ipairs(list) do
        local text = table.concat(one.seasons, say(view, "both"))
        if #one.seasons == SEASONS then
            text = one.times
        elseif one.times ~= "" then
            text = say(view, "within", { seasons = text, times = one.times })
        end
        list[i] = text
    end
    return list
end

-- When a creature is there: "only during ..." or "not during ...", whichever takes fewer words.
local function when_text(view, entry, stage)
    local texts = {}
    if entry.When then
        local only, but = spells(view, entry.When, stage, false), spells(view, entry.When, stage, true)
        local form, list = "only", only
        if #but < #only or #but == #only and utf8.len(table.concat(but)) < utf8.len(table.concat(only)) then form, list = "but", but end
        if list[1] then texts[1] = say(view, form, { when = table.concat(list, say(view, "either")) }) end
    end
    if entry.After then
        texts[#texts + 1] = say(view, "after", { monster = text_of(view, entry.After) or entry.After })
    end
    return table.concat(texts, say(view, "comma"))
end

local function by_id(a, b) return id_values[a] < id_values[b] end

-- The seasons and times of two entries together
local function both_times(a, b)
    if not a or not b then return nil end
    local both = {}
    for season in pairs(season_names) do
        local name, at, there = season_names[season], {}, {}
        for _, when in ipairs({ a, b }) do
            for _, time in ipairs(type(when[name]) == "table" and when[name] or {}) do
                if not there[time] then there[time], at[#at + 1] = true, time end
            end
        end
        both[name] = at[1] and at
    end
    return both
end

-- The creatures of one of LISTS, each only once whatever regions it lives in: { creatures, members = { { name, creatures, places = {
-- { region, creature, when, tied = <true, or the name of the bird it needs> } }, text = <what the menu made of the places> } },
-- by_itself = <a place, if it comes without any luck wherever it lives> }. Most kinds are a single creature.
-- Those that share a table somewhere can only be chosen together: then a kind has more members. And a few creatures exist twice in
-- the game, with the same name and the same looks: they are one member.
local function kinds_of(view, one)
    local lead, by_name, there = {}, {}, {} -- there: { [region] = { [creature] = its entry } }
    local function first(creature)
        while lead[creature] ~= creature do creature = lead[creature] end
        return creature
    end
    local function tie(a, b) lead[first(b)] = first(a) end
    for _, region in ipairs(view.regions) do
        there[region] = {}
        for _, entry in ipairs(entries_of(one, region.key)) do
            local last
            for _, creature in ipairs(entry.Creatures) do
                -- none that the game does not have, and no Hercudrome when the script can't do anything about them
                if id_values[creature] and (home[GOLD] or not HERCUDROMES[creature]) then
                    lead[creature] = lead[creature] or creature
                    there[region][creature] = there[region][creature] or entry
                    if last then tie(last, creature) end
                    last = creature
                end
            end
        end
    end
    local creatures, kinds, of_lead = {}, {}, {}
    for creature in pairs(lead) do creatures[#creatures + 1] = creature end
    table.sort(creatures, by_id)
    for _, creature in ipairs(creatures) do
        local name = creature_name(view, creature)
        by_name[name] = by_name[name] or { name = name, creatures = {}, places = {}, text = {} }
        if by_name[name].creatures[1] then tie(by_name[name].creatures[1], creature) end
        table.insert(by_name[name].creatures, creature)
    end
    for _, creature in ipairs(creatures) do
        local member = by_name[creature_name(view, creature)]
        local key = first(creature)
        local kind = of_lead[key]
        if not kind then
            kind = { creatures = {}, members = {} }
            of_lead[key], kinds[#kinds + 1] = kind, kind
        end
        table.insert(kind.creatures, creature)
        if creature == member.creatures[1] then table.insert(kind.members, member) end
    end
    for _, kind in ipairs(kinds) do
        local luck = false
        for _, member in ipairs(kind.members) do
            for _, region in ipairs(view.regions) do
                local entry, first_one
                for _, creature in ipairs(member.creatures) do
                    local other = there[region][creature]
                    if other then
                        entry = entry and { When = both_times(entry.When, other.When), After = entry.After } or other
                        first_one = first_one or creature
                    end
                end
                if entry then
                    local tied = TIED[region.key] and TIED[region.key][first_one]
                    local place = { region = region, creature = first_one, when = when_text(view, entry, region.stage),
                        tied = type(tied) == "string" and creature_name(view, tied) or tied }
                    table.insert(member.places, place)
                    luck = luck or not entry.After
                    kind.by_itself = not luck and place or nil
                end
            end
        end
    end
    return kinds
end

local function new_view(column, english)
    local view = { column = column, english = english, where = "", marked = "", regions = {}, kinds = { rare = {}, common = {} } }
    if stopped then return view end
    if map then
        local on_map = {
            filter = text_of(view, "MsgGUI060101_0004") or say(view, "filter"),
            animals = text_of(view, "MsgGUI060101_0007_00_4") or say(view, "animals"),
            traps = text_of(view, "MsgGUI060101_0007_00_3") or say(view, "traps"),
        }
        view.where, view.marked = say(view, maker and "where" or "near", on_map), say(view, "marked_why", on_map)
    end
    for key, stage in pairs(stage_values) do
        if entries_of(LISTS[1], key)[1] or entries_of(LISTS[2], key)[1] then
            table.insert(view.regions, { key = key, stage = stage, name = region_name(view, key, stage) })
        end
    end
    table.sort(view.regions, function(a, b) return a.stage < b.stage end)
    view.kinds.rare = kinds_of(view, LISTS[1])
    if map then view.kinds.common = kinds_of(view, LISTS[2]) end -- the others only have to do with the map
    for _, kind in ipairs(view.kinds.rare) do kind.rare = true end
    for _, kinds in pairs(view.kinds) do -- by their regions, those with the same ones as in the lists of the game's map
        for _, kind in ipairs(kinds) do
            local letters = {}
            for i, region in ipairs(view.regions) do
                for _, member in ipairs(kind.members) do
                    for _, place in ipairs(member.places) do
                        if place.region == region then letters[#letters + (letters[#letters] == i and 0 or 1)] = i end
                    end
                end
            end
            kind.order = utf8.char(table.unpack(letters))
        end
        table.sort(kinds, function(a, b)
            if a.order ~= b.order then return a.order < b.order end
            return by_id(a.creatures[1], b.creatures[1])
        end)
    end
    return view
end

-- Whether the font in use has every letter. A letter it lacks is drawn as the same sign as one that does not exist.
local function has_letters(view)
    local missing, seen = imgui.calc_text_size("\u{10FFFF}").x, {}
    local function fine(text)
        for _, c in utf8.codes(text, true) do
            if c > 0x7E and not seen[c] then
                seen[c] = true
                if imgui.calc_text_size(utf8.char(c)).x == missing then return false end
            end
        end
        return true
    end
    for key in pairs(LABELS) do
        if not fine(say(view, key)) then return false end
    end
    if not fine(view.where .. view.marked) then return false end
    for _, region in ipairs(view.regions) do
        if not fine(region.name) then return false end
    end
    for _, kinds in pairs(view.kinds) do
        for _, kind in ipairs(kinds) do
            for _, member in ipairs(kind.members) do
                if not fine(member.name) then return false end
                for _, place in ipairs(member.places) do
                    if not fine(place.when .. (type(place.tied) == "string" and place.tied or "")) then return false end
                end
            end
        end
    end
    return true
end

-- Everything in the game's language as soon as a font shows it, until then in English. The player can change the language at any
-- time, also while the menu is open.
local function prepare()
    local language = os.clock() >= next_try and names.language:call(nil)
    if language and (menu_changed or language ~= shown.language) then
        shown, translated = new_view(1, true), new_view(COLUMNS[language] or 1)
        shown.language, translated.language, font.tries = language, language, 0
        menu_changed = not (stopped or translated.named)
        if menu_changed then next_try = os.clock() + 1 end
        if not font.good then font.at = 0 end
    end
    if not translated then return end
    if font.at > 0 then imgui.push_font(font[font.at]) end
    -- widths are whole pixels, and in small letters the sign for a missing one can be as wide as a real one
    if imgui.push_font_size then imgui.push_font_size(32) end
    local ok, good = pcall(has_letters, translated)
    if imgui.push_font_size then imgui.pop_font_size() end
    if font.at > 0 then imgui.pop_font() end
    if ok and good then
        shown, translated, font.good = translated, nil, true
        return
    end
    font.tries = font.tries + 1
    if font.at > 0 and font.tries < 10 then return end -- a font may need a few pictures until it is ready
    font.tries, font.at, font.good = 0, font.good and 0 or font.at + 1, false
    if font.at > #FONTS then
        font.at, translated = 0, nil -- there is none: it stays English
    elseif font.at > 0 and not font[font.at] then
        local size = imgui.get_default_font_size and imgui.get_default_font_size() or 18
        font[font.at] = imgui.load_font(FONTS[font.at], size, GLYPHS)
    end
end

---------------------------------------------------------------------------------------------------------------------
-- the menu: first what the script does and for which creatures, then all creatures, each with one box for every such thing

local draw_menu = (function()
    -- The three things to choose. Each is off, on for all creatures of its list, or on for the player's own choice of them.
    local CHOICES = {
        Always = { sign = "sure", list = "rare", fixed = "comes" },
        Map = { sign = "icon", list = "rare", fixed = "marked" },
        MapOrdinary = { sign = "icon", list = "common", fixed = "marked" },
    }
    local BOXES = { rare = { "Always", "Map" }, common = { "MapOrdinary" } } -- beside each creature of a list
    local BLOCKS = { sure = { rare = "Always" }, icon = { rare = "Map", common = "MapOrdinary" } } -- in the upper part
    local GREY, WHITE, PALE, LINE, HOLE = 0xFFA0A0A0, 0xFFFFFFFF, 0xFF6E6A6A, 0x28FFFFFF, 0xFF1C1A19 -- 0xAABBGGRR
    local COLOUR = { sure = 0xFF5CC8F8, icon = 0xFFFFBE6A } -- gold and blue
    local TICK = 18 -- the number of imgui's colour for it
    local FOR_TOOLTIP = 4096 -- imgui's way to ask whether the mouse rests on something

    local letter, padding, high, gap, line -- in pixels: a letter, the edge of a box, a box, what is between it and its text, a line
    local spaces, sign_wide -- as many as a sign is wide
    local left, right, y -- where a line begins and ends, and where the next one goes
    local canvas, to_x, to_y -- what signs and lines are drawn on, and what makes a place in the window one on the screen
    local open = {} -- the lists a click has just opened
    -- how wide a text is, and what is left of one that doesn't fit, with the room it had: the same as long as the letters are,
    -- which means as long as one text has this width
    local widths, cut, letters = {}, {}, 0

    local function point(x, up) return Vector2f.new(x, up) end
    local function width(text)
        widths[text] = widths[text] or imgui.calc_text_size(text).x
        return widths[text]
    end
    local function under_mouse() return imgui.is_item_hovered(FOR_TOOLTIP) end
    local function hint(text) if text ~= "" and under_mouse() then imgui.set_tooltip(text) end end

    -- What fits, and whether that is less than everything
    local ENDS = {}
    for _, c in utf8.codes(" ,.:;(\u{3001}\u{3002}\u{FF0C}\u{FF1A}\u{FF1B}\u{FF08}") do ENDS[c] = true end
    local function fit(text, room)
        if width(text) <= room then return text, false end
        local short = cut[text]
        if not short or short.room ~= room then
            short = { room = room, text = text }
            repeat
                short.text = short.text:sub(1, (utf8.offset(short.text, -1) or 1) - 1)
            until short.text == ""
                or width(short.text .. "…") <= room and not ENDS[utf8.codepoint(short.text, utf8.offset(short.text, -1))]
            cut[text] = short
        end
        return short.text .. "…", true
    end

    local function draw_text(text, x, colour)
        imgui.set_cursor_pos(point(x, y + padding))
        imgui.text_colored(text, colour or WHITE)
    end

    -- A paw for a creature that comes for certain, a pin for an icon on the map. The paw: right, down and radius in letters.
    local PAW = { { 0.27, 0.72, 0.15 }, { 0.55, 0.72, 0.15 }, { 0.41, 0.58, 0.17 }, { 0.09, 0.47, 0.09 }, { 0.28, 0.24, 0.1 },
        { 0.54, 0.24, 0.1 }, { 0.73, 0.47, 0.09 } }
    local function draw_sign(sign, x, colour)
        local at, top = x + to_x, y + to_y + padding
        if sign == "sure" then
            for _, part in ipairs(PAW) do
                canvas:add_circle_filled(point(at + part[1] * letter, top + part[2] * letter), part[3] * letter, colour, 16)
            end
            return
        end
        local r = letter * 0.27
        local middle, up = at + letter * 0.41, top + letter * 0.36
        canvas:add_triangle_filled(point(middle - r * 0.9, up + r * 0.45), point(middle + r * 0.9, up + r * 0.45),
            point(middle, top + letter * 0.92), colour)
        canvas:add_circle_filled(point(middle, up), r, colour, 20)
        canvas:add_circle_filled(point(middle, up), r * 0.42, HOLE, 12)
    end

    local function after_change()
        turn = nil -- the map begins again at once
        forget()
        save()
        guard(apply_all)()
    end

    -- What the game does by itself, so there is nothing to choose
    local function is_fixed(box, kind)
        if box == "Always" then
            local place = kind.by_itself
            return place ~= nil and not (settings.Always and free(place.region.stage, id_values[place.creature]))
        end
        return MARKED[kind.creatures[1]] == "always"
    end

    -- Whether the player's own choice has a kind. Its creatures go together, so one of them is enough.
    local function in_own(box, kind)
        for _, creature in ipairs(kind.creatures) do
            if not settings[LEFT_OUT[box]][creature] then return true end
        end
        return false
    end

    local function is_on(box, kind) return settings[box] and (not settings.Own[box] or in_own(box, kind)) end

    local function mode_of(box) return not settings[box] and "off" or settings.Own[box] and "own" or "all" end

    local function count(box)
        local on, all = 0, 0
        for _, kind in ipairs(shown.kinds[CHOICES[box].list]) do
            if not is_fixed(box, kind) then
                all = all + #kind.members
                if in_own(box, kind) then on = on + #kind.members end
            end
        end
        return on, all
    end

    local function put(box, kind, on)
        for _, creature in ipairs(kind.creatures) do settings[LEFT_OUT[box]][creature] = not on or nil end
    end

    local function put_all(box, on)
        for _, kind in ipairs(shown.kinds[CHOICES[box].list]) do put(box, kind, on) end
    end

    -- A click on the box of a kind changes only what this box shows. From "all" or "off" that becomes the player's own choice.
    local function click(box, kind, on)
        if mode_of(box) ~= "own" then
            put_all(box, settings[box])
            settings[box], settings.Own[box] = true, true
        end
        put(box, kind, on)
        after_change()
    end

    local function names_of(kind, but) -- of all in it, or of all but one
        local names = {}
        for _, member in ipairs(kind.members) do if member ~= but then names[#names + 1] = member.name end end
        return table.concat(names, say(shown, "list"))
    end

    local function hint_of(box, kind)
        if box == "Always" then return say(shown, "soon") end
        return kind and MARKED[kind.creatures[1]] and shown.where .. "\n" .. say(shown, "near_marked") or shown.where
    end

    -- What the box for any time does not free
    local function exceptions()
        local text = ""
        for _, kind in ipairs(shown.kinds.rare) do
            for _, member in ipairs(kind.members) do
                for _, place in ipairs(member.places) do
                    if place.tied and place.when ~= "" then
                        local still = say(shown, "still", { when = place.when })
                        text = text .. "\n" .. say(shown, "except", { name = member.name,
                            place = say(shown, "in_brackets", { place = place.region.name, when = still }) })
                    end
                end
            end
        end
        return text
    end

    -- off, all, own: a round box with a dot for the one that counts. Behind the last one, or from above on in the line before,
    -- how many the player has chosen. What has no room there begins another line.
    local function draw_modes(box, x, widths, above)
        local mode, on, all = mode_of(box), count(box)
        local chosen, colour = settings.Own[box] ~= nil, COLOUR[CHOICES[box].sign]
        local start, top = x, y
        for i, one in ipairs({ "off", "all", "own" }) do
            local wide = high + gap + width(say(shown, one))
            if x + wide > right then x, y = start, y + line end
            imgui.set_cursor_pos(point(x, y))
            imgui.push_style_var(imgui.ImGuiStyleVar.FrameRounding, 100.0)
            imgui.push_style_color(TICK, 0)
            local changed = imgui.checkbox(say(shown, one) .. "##" .. box .. one, mode == one)
            imgui.pop_style_color(1)
            imgui.pop_style_var(1)
            hint(hint_of(box))
            if mode == one then
                local middle = point(x + to_x + high / 2, y + to_y + high / 2)
                canvas:add_circle_filled(middle, high / 4, one == "off" and WHITE or colour, 20)
            end
            if changed and (one ~= "own" or chosen or all > 0) then -- nothing to choose from before the game has its texts
                -- the player's own choice comes back; the first one begins with what the boxes show now, and opens the list
                local first = one == "own" and not chosen
                open[CHOICES[box].list] = first or one == mode and one == "own"
                if first then put_all(box, mode == "all") end
                settings[box] = one ~= "off"
                if first or chosen then settings.Own[box] = one == "own" end
                after_change()
            end
            x = x + (widths[i] or wide + gap * 2)
        end
        -- it goes where the longest one has room, and this room is there without a count, too: so no click on a creature moves the list
        local widest, last = width(say(shown, "kinds", { on = all, all = all })), y
        if above and above + widest <= right then
            x, y = above, top - line
        elseif x + widest > right then
            x, y = start, y + line
            last = y
        end
        if chosen and all > 0 then
            draw_text(say(shown, "kinds", { on = on, all = all }), x, mode == "own" and WHITE or GREY)
            hint(hint_of(box))
        end
        y = last
    end

    -- The upper part: the sign and the name of what the script does, then for the rare and for the common ones a line each.
    local function draw_top()
        local widths = {} -- of "off" and "all", with the room behind them
        for i, one in ipairs({ "off", "all" }) do widths[i] = high + gap + width(say(shown, one)) + letter * 0.8 end
        local own = 0
        for _, box in ipairs({ "Map", "MapOrdinary" }) do
            local _, all = count(box)
            own = math.max(own, width(say(shown, "own")) + gap * 2 + width(say(shown, "kinds", { on = all, all = all })))
        end
        local first = sign_wide + gap
        local name = first + math.max(width(say(shown, "sure")), width(say(shown, "icon"))) + letter
        local who = math.max(width(say(shown, "rare")), width(say(shown, "common"))) + letter
        local modes = who + widths[1] + widths[2] + high + gap + own
        local two = left + name + modes > right -- the name of what it does has a line of its own then
        local three = two and left + first + modes > right -- and so has the group
        local x = left + (three and 0 or two and first or name)
        local function draw_block(sign, common)
            draw_sign(sign, left, COLOUR[sign])
            local title, cut_off = fit(say(shown, sign), right - left - first)
            draw_text(title, left + first, COLOUR[sign])
            hint((cut_off and say(shown, sign) .. "\n" or "") .. hint_of(sign == "sure" and "Always" or "Map"))
            if two then y = y + line end
            for _, list in ipairs({ "rare", "common" }) do
                local box = BLOCKS[sign][list]
                if box or common then
                    local group, short_group = fit(say(shown, list), right - x)
                    draw_text(group, x)
                    if short_group then hint(say(shown, list)) end
                    if three then y = y + line end
                    local at = three and x or x + who
                    if box then
                        draw_modes(box, at, widths, three and x + who)
                        local note, behind = say(shown, sign == "sure" and "soon" or "here"), at + modes - who + letter
                        if list == "rare" and (sign == "sure" or maker) and behind + width(note) <= right then
                            draw_text(note, behind, GREY)
                            hint(hint_of(box))
                        end
                    else
                        local text, short = fit(say(shown, "as_it_is"), right - at)
                        draw_text(text, at, GREY)
                        if short then hint(say(shown, "as_it_is")) end
                    end
                    y = y + line
                    if box == "Always" then
                        local text, short = fit(say(shown, "any_time"), right - at - high - gap)
                        imgui.set_cursor_pos(point(at, y))
                        imgui.begin_disabled(not settings.Always)
                        imgui.push_style_color(TICK, COLOUR.sure)
                        local changed, now = imgui.checkbox(text .. "##AnyTime", settings.Always and settings.AnyTime)
                        imgui.pop_style_color(1)
                        imgui.end_disabled()
                        if under_mouse() then
                            hint((short and say(shown, "any_time") .. "\n" or "") .. hint_of(box) .. exceptions())
                        end
                        if changed then
                            settings.AnyTime = now
                            after_change()
                        end
                        y = y + line
                    end
                end
            end
        end
        draw_block("sure", map ~= nil)
        if map then
            y = y + gap
            draw_block("icon", true)
        end
        y = y + gap
    end

    -- Where a creature lives and when it is there. Season and time of day may not matter as long as it comes for certain.
    local function at_any_time(kind) return settings.AnyTime and kind.rare and is_on("Always", kind) or false end
    local function where_text(kind, member, any_time)
        if member.text[any_time] then return member.text[any_time] end
        local list, same = {}, true
        for i, place in ipairs(member.places) do
            local when = place.when
            if any_time and when ~= "" then when = place.tied and say(shown, "still", { when = when }) or "" end
            list[i] = { place.region.name, when }
            same = same and when == list[1][2]
        end
        local when = same and list[1][2] or ""
        for i, one in ipairs(list) do
            list[i] = (same or one[2] == "") and one[1] or say(shown, "in_brackets", { place = one[1], when = one[2] })
        end
        local text = same and #list == #shown.regions and say(shown, "everywhere") or table.concat(list, say(shown, "list"))
        if when ~= "" then text = say(shown, "colon", { place = text, when = when }) end
        if kind.members[2] then
            text = say(shown, "in_brackets", { place = text, when = say(shown, "shared", { names = names_of(kind, member) }) })
        end
        member.text[any_time] = text
        return text
    end

    -- What the mouse shows there: all of a text that was too long, why a creature keeps to its season although the box for any
    -- time is ticked, and what that box has made pointless
    local function where_hint(kind, member, short)
        local any_time = at_any_time(kind)
        local lines, bird = { short and where_text(kind, member, any_time) or nil }, nil
        for _, place in ipairs(any_time and member.places or {}) do bird = bird or type(place.tied) == "string" and place.tied end
        if bird then
            lines[#lines + 1] = say(shown, "because", { bird = bird })
        elseif any_time and where_text(kind, member, false) ~= where_text(kind, member, true) then
            lines[#lines + 1] = say(shown, "in_game", { text = where_text(kind, member, false) })
        end
        return table.concat(lines, "\n")
    end

    -- The box of a creature for one of the three things, with its sign, or the word for what the game does by itself (brief: only
    -- the sign). Creatures that can only be chosen together have boxes with a bracket around them: a click on one changes all.
    local function draw_box(box, kind, member, x, name, more, brief)
        local one, on = CHOICES[box], is_on(box, kind)
        if is_fixed(box, kind) then
            local word = brief and spaces or say(shown, one.fixed)
            draw_text(word .. (name and "  " .. name or ""), brief and x + high + gap or x, GREY)
            hint(box == "Always" and say(shown, "comes_why") or shown.marked)
            if brief then draw_sign(one.sign, x + high + gap, COLOUR[one.sign]) end
            return
        end
        imgui.set_cursor_pos(point(x, y))
        imgui.push_style_color(TICK, COLOUR[one.sign])
        local changed, now = imgui.checkbox(spaces .. (name or "") .. "##" .. box .. member.creatures[1], on)
        imgui.pop_style_color(1)
        if under_mouse() then
            local lines = { more or nil }
            if kind.members[2] then lines[#lines + 1] = say(shown, "together", { names = names_of(kind) }) end
            lines[#lines + 1] = hint_of(box, kind)
            hint(table.concat(lines, "\n"))
        end
        draw_sign(one.sign, x + high + gap, on and COLOUR[one.sign] or PALE)
        if member ~= kind.members[1] then
            local colour, at, below = on and COLOUR[one.sign] or PALE, x + to_x, y + to_y + high / 2
            local edge = at - letter * 0.3 // 1
            for _, up in ipairs({ below - line, below }) do canvas:add_line(point(edge, up), point(at, up), colour, 2.0) end
            canvas:add_line(point(edge, below - line - 1), point(edge, below + 1), colour, 2.0)
        end
        if changed then click(box, kind, now) end
    end

    -- A line for every creature: a box for each thing there is to choose, its name, where and when it is there. With enough room
    -- the list has two halves side by side.
    local function draw_list(list)
        local kinds, boxes = shown.kinds[list], {}
        for _, box in ipairs(BOXES[list]) do
            if map or box == "Always" then boxes[#boxes + 1] = box end
        end
        local lines, names, texts, widths = 0, 0, {}, {}
        for _, kind in ipairs(kinds) do
            for _, member in ipairs(kind.members) do
                lines, names = lines + 1, math.max(names, width(member.name))
                texts[member] = where_text(kind, member, at_any_time(kind))
                widths[lines] = width(where_text(kind, member, false)) -- the same whatever is ticked
            end
        end
        table.sort(widths)
        local x, name = {}, nil -- where the boxes and the names go
        local function place(heads, brief) -- whether the names have room
            name = 0
            for i, box in ipairs(boxes) do
                local one = CHOICES[box]
                x[i] = name
                name = name + letter * 0.6 + math.max(high + gap + sign_wide, brief and 0 or width(say(shown, one.fixed)),
                    heads and width(say(shown, one.sign)) or 0)
            end
            return left + name + names <= right
        end
        local heads, brief = place(true), false
        if not heads and not place(false) then -- a narrow window: the signs must do, first for these words, then for the others
            brief = true
            place(false, true)
        end
        local single = #boxes == 1 -- then the name belongs to the box
        if single then name = high + gap + sign_wide end
        local where = name + names + letter
        local half = (right - left - letter) / 2
        local columns = where + widths[lines - lines // 20] <= half and 2 or 1 -- room for nearly every text
        local wide = columns == 2 and half or right - left
        local room = wide - where
        local narrow = room < letter * 5 -- then only the mouse shows where a creature lives
        local top, at, bottom, drawn = y, left, y, 0
        local function draw_heads()
            if not heads then return end
            for i, box in ipairs(boxes) do draw_text(say(shown, CHOICES[box].sign), at + x[i], COLOUR[CHOICES[box].sign]) end
            y = y + line
        end
        draw_heads()
        for _, kind in ipairs(kinds) do
            if columns == 2 and at == left and drawn * 2 >= lines then
                y, at, bottom = top, left + half + letter, y
                draw_heads()
            end
            canvas:add_line(point(at + to_x, y + to_y - 2), point(at + to_x + wide, y + to_y - 2), LINE, 1.0)
            for _, member in ipairs(kind.members) do
                local called, short_name = fit(member.name, wide - name)
                local hidden = {} -- what there is no room for goes under the mouse
                if short_name then hidden[1] = member.name end
                if narrow then hidden[#hidden + 1] = where_hint(kind, member, true) end
                hidden = table.concat(hidden, "\n")
                for i, box in ipairs(boxes) do
                    draw_box(box, kind, member, at + x[i], single and called, single and hidden ~= "" and hidden, brief)
                end
                if not single then
                    draw_text(called, at + name)
                    hint(hidden)
                end
                if not narrow then
                    local text, short = fit(texts[member], room)
                    draw_text(text, at + where, GREY)
                    if under_mouse() then hint(where_hint(kind, member, short)) end
                end
                y, drawn = y + line, drawn + 1
            end
        end
        y = math.max(y, bottom)
    end

    return function()
        local size = imgui.calc_text_size("Rare Endemic Life 100%")
        letter = size.y
        if letters ~= size.x then widths, cut, letters = {}, {}, size.x end -- REFramework's font can change at any time
        padding = letter * 0.12 // 1
        high, gap = letter + padding * 2, letter * 0.25 // 1
        line = high + 4
        spaces = (" "):rep(math.ceil(letter * 1.05 / width(" ")))
        sign_wide = width(spaces)
        local corner, screen = imgui.get_cursor_pos(), imgui.get_cursor_screen_pos()
        canvas, to_x, to_y = imgui.get_window_draw_list(), screen.x - corner.x, screen.y - corner.y
        left, y, right = corner.x, corner.y, imgui.get_window_size().x - 30 -- 30: the scroll bar and the edge
        imgui.push_style_var(imgui.ImGuiStyleVar.FramePadding, point(padding + 2, padding))
        imgui.push_style_var(imgui.ImGuiStyleVar.ItemInnerSpacing, point(gap, gap))
        draw_top()
        for _, list in ipairs({ "rare", "common" }) do
            if shown.kinds[list][1] then
                imgui.set_cursor_pos(point(left, y))
                if open[list] then imgui.set_next_item_open(true) end
                open[list] = nil
                local title, short = fit(say(shown, "pick_" .. list), right - left - letter * 1.5)
                local opened = imgui.tree_node(title .. "###" .. list) -- three: it stays open when its title is cut in another place
                if short then hint(say(shown, "pick_" .. list)) end
                if opened then
                    left, y = imgui.get_cursor_pos().x, imgui.get_cursor_pos().y
                    draw_list(list)
                    imgui.tree_pop()
                    left = corner.x
                else
                    y = imgui.get_cursor_pos().y
                end
            end
        end
        imgui.set_cursor_pos(point(left, y))
        imgui.spacing()
        imgui.pop_style_var(2)
    end
end)()

-- REFramework breaks no lines. In a narrow window a line ends after a space, a dot or a Chinese mark.
local BREAKS = {}
for mark in (" .\u{3002}\u{FF0C}\u{FF1A}"):gmatch(utf8.charpattern) do BREAKS[mark] = mark .. "\n" end

local function draw_problem()
    for _, text in ipairs({ say(shown, "stopped"), reason(shown, stopped) }) do
        local room, drawn = imgui.get_window_size().x - imgui.get_cursor_pos().x - 30, ""
        for part in text:gsub(utf8.charpattern, BREAKS):gmatch("[^\n]+") do
            if drawn ~= "" and imgui.calc_text_size(drawn .. part).x > room then
                imgui.text(drawn)
                drawn = ""
            end
            drawn = drawn .. part
        end
        imgui.text(drawn)
    end
end

re.on_draw_ui(function()
    if not imgui.tree_node("Rare Endemic Life") then
        menu_changed = true -- opened again, it also looks for a font again
        return
    end
    if not pcall(prepare) then translated, next_try = nil, os.clock() + 1 end
    local own_font = font.good and font.at > 0
    if own_font then imgui.push_font(font[font.at]) end
    if stopped then draw_problem() else draw_menu() end
    if own_font then imgui.pop_font() end
    imgui.tree_pop()
end)
