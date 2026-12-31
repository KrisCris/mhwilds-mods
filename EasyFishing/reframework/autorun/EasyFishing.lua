---@diagnostic disable: undefined-global

-- Easy Fishing 1.0.0
-- Author: _connlost
-- The line and the landing of big fish follow Easy Big Game by Synthlight

-- Every kind of fish has one sheet of numbers that all its fish read: how likely each movement of the lure brings them or
-- scares them off, whether they bite or only nibble, and whether the net takes them. The first two boxes and the last one
-- change these sheets while the game has them loaded and put the game's own numbers back afterwards. The other two act
-- during the fight with a big fish.

---------------------------------------------------------------------------------------------------------------------
-- settings

local FILE = "EasyFishing.json"
local settings = { AnyLure = true, BiteAtOnce = true, StrongLine = true, LandAtOnce = false, NetBigFish = false }

do
    local saved = json.load_file(FILE)
    for name in pairs(settings) do
        if type(saved) == "table" and type(saved[name]) == "boolean" then settings[name] = saved[name] end
    end
end

---------------------------------------------------------------------------------------------------------------------
-- the sheets

local MANAGER, FIGHT, FISHING = "app.EnemyManager", "app.cEmModuleFishing.cBigGame", "app.user_data.EmParamFishing"
local ANIMAL, SHEETS = "app.user_data.EmParamBasicAnimal", "app.user_data.EnemyStageResident"
local MOVEMENTS = { "_Shake", "_Pull", "_PullFast", "_Stop" }

-- For each box what it writes: { the part of the sheet, the number in it, the value }
local CHANGES = { AnyLure = {}, BiteAtOnce = {}, NetBigFish = { { "", "_IsCapturable", true } } }
for _, movement in ipairs(MOVEMENTS) do
    local lured, after = movement .. "LuredData", movement .. "LuredAfterData"
    -- In percent per second. The wrong special lure takes some off, so this is far above 100, where the game stops counting.
    table.insert(CHANGES.AnyLure, { lured, "_Enabled", true })
    table.insert(CHANGES.AnyLure, { lured, "_LuredRate", 1000 })
    table.insert(CHANGES.AnyLure, { lured, "_EscapeRate", 0 })
    table.insert(CHANGES.BiteAtOnce, { after, "_EatRate", 100 })
    table.insert(CHANGES.BiteAtOnce, { after, "_FeintRate", 0 })
    table.insert(CHANGES.BiteAtOnce, { after, "_EscapeRate", 0 })
end

local stopped     -- why the script switched itself off
local species     -- the kinds of fish
local sheets_of   -- the game's function that has the sheets of a kind
local line_health -- the health a line has at first
local original = {} -- [kind][part .. number] = what the game had there

local function typedef(name) return sdk.find_type_definition(name) or error("type not found: " .. name) end

local function method(type_name, name)
    return typedef(type_name):get_method(name) or error("function not found: " .. type_name .. "." .. name)
end

local function field(type_name, name)
    return typedef(type_name):get_field(name) or error("field not found: " .. type_name .. "." .. name)
end

-- Brings the sheets of a kind in line with the boxes, or back to the game's own numbers. Does nothing while the game
-- doesn't have them loaded.
local function write_sheets(kind, own)
    local manager = sdk.get_managed_singleton(MANAGER)
    local sheets = manager and sheets_of:call(manager, kind)
    if not sheets then return end
    local fishing, animal = sheets:get_field("_Fishing"), sheets:get_field("_BasicAnimal")
    original[kind] = original[kind] or {}
    for box, changes in pairs(CHANGES) do
        for _, change in ipairs(changes) do
            local part, name, value = table.unpack(change)
            local object
            if part == "" then object = animal else object = fishing and fishing:get_field(part) end
            if object then
                local now, key = object:get_field(name), part .. name
                if original[kind][key] == nil then original[kind][key] = now end
                if own or not settings[box] then value = original[kind][key] end
                if now ~= value then object:set_field(name, value) end
            end
        end
    end
end

local function write_all(own)
    for kind in pairs(species) do write_sheets(kind, own) end
end

---------------------------------------------------------------------------------------------------------------------
-- the game's functions

local function restore() pcall(function() write_all(true) end) end

local function guard(fn)
    return function(...)
        if stopped then return end
        local ok, problem = pcall(fn, ...)
        if ok then return end
        stopped = tostring(problem):gsub("^.-%.lua:%d+: ", "")
        log.error("[Easy Fishing] " .. tostring(problem))
        if species and sheets_of then restore() end
    end
end

guard(function()
    -- everything first, so that nothing is changed if a part is missing
    sheets_of = method(MANAGER, "getEnemyStageResident")
    local added, removed = method(MANAGER, "registerEnemyStageResidentList"), method(MANAGER, "unregisterEnemyStageResidentList")
    local fight = method(FIGHT, "calcRodParam")
    line_health = field(FIGHT, "ROD_MAX_HP")
    for _, name in ipairs({ "_RodHP", "_RodTension", "_ForceSuccess" }) do field(FIGHT, name) end
    for _, name in ipairs({ "_Fishing", "_BasicAnimal" }) do field(SHEETS, name) end
    field(ANIMAL, "_IsCapturable")
    for _, box in ipairs({ "AnyLure", "BiteAtOnce" }) do
        for _, change in ipairs(CHANGES[box]) do
            field(field(FISHING, change[1]):get_type():get_full_name(), change[2])
        end
    end
    local fish = {}
    for _, f in ipairs(typedef("app.EnemyDef.ID"):get_fields()) do
        if f:is_static() and f:get_name():find("^EM53%d%d_") then fish[f:get_data(nil)] = true end
    end
    if not next(fish) then error("no fish found") end
    species = fish

    -- (manager, kind, sheets): a region is being loaded, its creatures come later
    sdk.hook(added, function(args)
        thread.get_hook_storage().kind = sdk.to_int64(args[3]) & 0xFFFFFFFF
    end, function(retval)
        local kind = thread.get_hook_storage().kind
        if species[kind] then guard(write_sheets)(kind) end
        return retval
    end)
    -- (manager, kind): a region is left. Its sheets go back as they were, in case the game keeps them for the next time.
    sdk.hook(removed, guard(function(args)
        local kind = sdk.to_int64(args[3]) & 0xFFFFFFFF
        if species[kind] then write_sheets(kind, true) end
    end), nil)

    -- (fight, ...): several times a second while a big fish is on the line, right before the game looks who has won
    sdk.hook(fight, guard(function(args)
        if not settings.StrongLine and not settings.LandAtOnce then return end
        local this = sdk.to_managed_object(args[2])
        if settings.StrongLine then
            this:set_field("_RodTension", 0.0)
            this:set_field("_RodHP", math.max(line_health:get_data(nil), this:get_field("_RodHP")))
        end
        if settings.LandAtOnce then this:set_field("_ForceSuccess", true) end -- won as soon as the player reels in
    end), nil)

    write_all()
end)()

re.on_script_reset(function()
    if stopped then return end
    stopped = "reset" -- the hooks may run once more before they are gone
    restore()
end)

---------------------------------------------------------------------------------------------------------------------
-- the menu, in the game's language if that is Chinese and a font has the letters

local GREY = 0xFFA0A0A0
local BOXES = { "AnyLure", "BiteAtOnce", "StrongLine", "LandAtOnce", "NetBigFish" }
local TEXTS = {
    { -- all other languages
        AnyLure = "Any lure works",
        BiteAtOnce = "Fish bite at once",
        StrongLine = "Line never breaks",
        LandAtOnce = "Land big fish at once",
        NetBigFish = "Net catches big fish",
        later = "for fish that appear from now on",
        stopped = "Switched off after an error:",
    },
    [12] = {
        AnyLure = "用什麼擬餌都能吸引魚",
        BiteAtOnce = "魚一碰餌就上鉤",
        StrongLine = "釣線不會斷",
        LandAtOnce = "瞬間釣起大魚",
        NetBigFish = "用網子也能抓大魚",
        later = "只對之後出現的魚有效",
        stopped = "發生錯誤，模組已停用：",
    },
    [13] = {
        AnyLure = "用什么拟饵都能吸引鱼",
        BiteAtOnce = "鱼一碰饵就上钩",
        StrongLine = "钓线不会断",
        LandAtOnce = "瞬间钓起大鱼",
        NetBigFish = "用网子也能抓大鱼",
        later = "只对之后出现的鱼有效",
        stopped = "发生错误，模组已停用：",
    },
}
-- REFramework's own font first, then the files players usually have for Chinese in reframework/fonts
local FONTS = { false, "NotoSansSC-Regular.otf", "NotoSansSC-Medium.ttf", "NotoSansSC-Bold.otf", "NotoSansTC-Regular.otf",
    "NotoSansTC-Medium.ttf", "NotoSansJP-Regular.otf", "NotoSansKR-Regular.otf", "NotoSansKR-Bold.otf" }
local LETTERS = { 0x20, 0xFF, 0x2000, 0x206F, 0x3000, 0x30FF, 0x4E00, 0x9FFF, 0xFF00, 0xFFEF, 0 }
local font = { index = 1 } -- index: which one of the list, nil once all have failed; good: it has all letters; code: for which language

local function width(s) return imgui.calc_text_size(s).x end

-- A letter that the font doesn't have is drawn as a stand-in, so it is as wide as one that no font has. In a Chinese font the
-- stand-in may be as wide as its characters, but not as a narrow one.
local function readable(texts)
    local missing, half = width("\u{10FFFD}"), width("\u{FF71}")
    for _, text in pairs(texts) do
        for _, letter in utf8.codes(text) do
            if letter > 0xFF and width(utf8.char(letter)) == missing and half == missing then return false end
        end
    end
    return true
end

local function with_font(draw)
    if font.id then imgui.push_font(font.id) end
    local ok, result = pcall(draw)
    if font.id then imgui.pop_font() end
    if not ok then error(result, 0) end
    return result
end

local get_language = sdk.find_type_definition("via.gui.GUISystem")
get_language = get_language and get_language:get_method("get_MessageLanguage")

-- Tries one font per frame, because a font that was just loaded may not be ready yet.
local function texts_to_show()
    local ok, code = pcall(function() return get_language:call(nil) end)
    local texts = ok and code ~= 1 and TEXTS[code]
    if not texts then
        font = { index = 1 }
        return TEXTS[1]
    end
    if font.code ~= code then font = { index = 1, code = code } end
    if font.good then return texts end
    if not font.index then return TEXTS[1] end
    font.good = with_font(function() return readable(texts) end)
    if font.good then return texts end
    font.index, font.id = font.index + 1, nil
    if FONTS[font.index] then
        font.id = imgui.load_font(FONTS[font.index], imgui.get_default_font_size and imgui.get_default_font_size() or 18, LETTERS)
    else
        font.index = nil
    end
    return TEXTS[1]
end

local function draw(texts)
    if stopped then
        imgui.text(texts.stopped)
        imgui.text(stopped)
        return
    end
    for _, box in ipairs(BOXES) do
        local changed, ticked = imgui.checkbox(texts[box] .. "##" .. box, settings[box])
        if changed then
            settings[box] = ticked
            json.dump_file(FILE, settings)
            if CHANGES[box] then guard(write_all)() end
        end
    end
    local beside = imgui.calc_text_size("M").y + 10 -- a box and the gap after it: the note stands under the last box's text
    imgui.indent(beside)
    imgui.text_colored(texts.later, GREY)
    imgui.unindent(beside)
end

re.on_draw_ui(function()
    if not imgui.tree_node("Easy Fishing") then return end
    local texts = texts_to_show()
    if texts == TEXTS[1] then draw(texts) else with_font(function() draw(texts) end) end
    imgui.tree_pop()
end)
