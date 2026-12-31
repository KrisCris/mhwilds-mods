---@diagnostic disable: undefined-global

-- Rocket Net 1.0.0
-- Author: _connlost

-- The game's net can only be aimed at points up to 9 m away, which is a number of the hunter. Its shot flies at 20 m/s for
-- up to 3 seconds and is pulled down hard after 3 m, so it drops after about 9 m, which is on the sheet of the shot.
-- Whatever ends the flight, the hunter pulls the net back half a second later.

---------------------------------------------------------------------------------------------------------------------
-- settings

local FILE = "RocketNet.json"
local LIMITS = { Speed = { 10, 100, 1 }, Time = { 0.5, 10, 10 }, Drop = { 0, 100, 1 } } -- lowest, highest, steps per one
local DEFAULTS = { Speed = 20.0, Time = 3.0, Drop = 100.0 } -- the game's: metres per second, seconds in the air, percent of its pull
local settings = { On = true, Speed = DEFAULTS.Speed, Time = DEFAULTS.Time, Drop = DEFAULTS.Drop }

-- A number on one of the slider's steps, or nil. The sliders also let one type a number.
local function within(name, value)
    if type(value) ~= "number" or value ~= value then return nil end
    local low, high, steps = table.unpack(LIMITS[name])
    return math.floor(math.max(low, math.min(high, value)) * steps + 0.5) / steps
end

-- Whether the net is to fly differently from the game's.
local function changed_net()
    if not settings.On then return false end
    for name, value in pairs(DEFAULTS) do if settings[name] ~= value then return true end end
    return false
end

-- How far the net gets at best, in metres: thrown at the best angle from the height of the shoulder, down to the ground.
local function reach()
    local speed, time, pull = settings.Speed, settings.Time, 32 * settings.Drop / 100
    if pull == 0 then return speed * time end
    local straight, best = math.min(3 / speed, time), 0
    for degrees = 0, 60, 5 do
        local up, along = speed * math.sin(math.rad(degrees)), speed * math.cos(math.rad(degrees))
        local falling = (up + math.sqrt(up ^ 2 + 2 * pull * (1.5 + up * straight))) / pull
        best = math.max(best, along * math.min(time, straight + falling))
    end
    return best
end

do
    local saved = json.load_file(FILE)
    if type(saved) == "table" then
        if type(saved.On) == "boolean" then settings.On = saved.On end
        for name in pairs(LIMITS) do settings[name] = within(name, saved[name]) or settings[name] end
    end
end

---------------------------------------------------------------------------------------------------------------------
-- the numbers

local PLAYERS, CATALOG, HUNTER = "app.PlayerManager", "app.cPlayerCatalogHolder", "app.user_data.PlayerGlobalParam"
local SHOOT, CHARACTER, SHOOTER = "app.PlayerCommonSubAction.cCaptureNetShoot", "app.HunterCharacter", "app.cAppShellCreateController"
local SHOTS, SHOT, PACKAGE = "ace.user_data.ShellList", "ace.user_data.ShellList.cData", "ace.cShellPackage"
local PARTS, NET, FLYING, COMMON = "ace.user_data.ShellMainParam", "app.cShellminiParamPlCaptureNet", "app.cShellminiParamMoveAccel", "ace.cShellminiParamCommon"
local PULL = "_Acceleration" -- three numbers, the middle one pulls downwards

-- What each number becomes, from what the game had there
local AIM = { _CaptureNet_SightCapsuleDist = function(own) return math.max(own, math.min(100, reach())) end } -- how far one can aim
local FLIGHT = {
    _MoveSpeed = function() return settings.Speed end,
    _Range_Distance = function() return settings.Speed * settings.Time + 16 * settings.Time ^ 2 + 10 end, -- ends the flight too: longer than any way it can fly
    [PULL] = function(own) return own * settings.Drop / 100 end,
}
local LIFE = { _LifeSec = function() return settings.Time end } -- the flight ends after so many seconds

local stopped               -- why the script switched itself off
local catalog_of, hunter_of -- the game's functions that lead to the hunter's numbers
local is_own                -- the game's function that tells the player's hunter from others
local flight, life          -- the two parts of the net's shot with these numbers, once a net was shot
local pull_at               -- where the pull downwards is in its part
local original, written = {}, {} -- [number] = what the game had there, what this script wrote

local function typedef(name) return sdk.find_type_definition(name) or error("type not found: " .. name) end

local function method(type_name, name)
    return typedef(type_name):get_method(name) or error("function not found: " .. type_name .. "." .. name)
end

local function field(type_name, name)
    return typedef(type_name):get_field(name) or error("field not found: " .. type_name .. "." .. name)
end

local function single(value) return string.unpack("<f", string.pack("<f", value)) end -- as exact as the game stores it

local function read(object, name)
    if name == PULL then return object:read_float(pull_at) end
    return object:get_field(name)
end

-- Writes the numbers of an object, or puts back what the game had, unless something else has written there since.
local function write(object, numbers, on)
    for name, make in pairs(numbers) do
        local now = read(object, name)
        local own = now == written[name] and original[name] or now
        local value = on and single(make(own)) or own
        original[name], written[name] = own, value
        if now ~= value then
            if name == PULL then object:write_float(pull_at, value) else object:set_field(name, value) end
        end
    end
end

local function write_aim(on)
    local manager = sdk.get_managed_singleton(PLAYERS)
    local catalog = manager and catalog_of:call(manager)
    local hunter = catalog and hunter_of:call(catalog)
    if hunter then write(hunter, AIM, on) end
end

-- The hunter has a list of everything that can be shot. The net is the entry with the net's own part.
local function find_flight(hunter)
    local shots = hunter:get_field("_ShellCreateController"):get_field("_ShellList"):get_field("_DataList")
    for i = 0, shots:call("get_Count") - 1 do
        local shot = shots:call("get_Item", i)
        local package = shot and shot:get_field("_ShellPackage")
        local sheet = package and package:get_field("_MainParam")
        local parts = sheet and sheet:get_field("_ShellMiniParams")
        local net, flying
        for k = 0, parts and parts:call("get_Count") - 1 or -1 do
            local part = parts:call("get_Item", k)
            local kind = part and part:get_type_definition():get_full_name()
            if kind == NET then net = true elseif kind == FLYING then flying = part end
        end
        if net and flying then return flying, sheet:get_field("_CommonParam") or error("the net's lifetime was not found") end
    end
    error("the net was not found")
end

local function write_flight(on)
    if not flight then return end
    write(flight, FLIGHT, on)
    write(life, LIFE, on)
end

-- One after the other, so that a fault in one doesn't keep the other from going back.
local function restore()
    pcall(write_aim, false)
    pcall(write_flight, false)
end

---------------------------------------------------------------------------------------------------------------------
-- the game's functions

local function guard(fn)
    return function(...)
        if stopped then return end
        local ok, problem = pcall(fn, ...)
        if ok then return end
        stopped = tostring(problem):gsub("^.-%.lua:%d+: ", "")
        log.error("[Rocket Net] " .. tostring(problem))
        restore()
    end
end

guard(function()
    -- everything first, so that nothing is changed if a part is missing
    local get_catalog, get_hunter, shoot = method(PLAYERS, "get_Catalog"), method(CATALOG, "get_GlobalParam"), method(SHOOT, "doEnter")
    is_own = method(CHARACTER, "get_IsMaster")
    for name in pairs(AIM) do field(HUNTER, name) end
    for name in pairs(FLIGHT) do field(FLYING, name) end
    for name in pairs(LIFE) do field(COMMON, name) end
    local pull = field(FLYING, PULL)
    if pull:get_type():get_full_name() ~= "via.vec3" then error("the net's pull downwards is stored differently") end
    pull_at = pull:get_offset_from_base() + 4
    for _, f in ipairs({ { SHOOT, "<Chara>k__BackingField" }, { CHARACTER, "_ShellCreateController" }, { SHOOTER, "_ShellList" }, { SHOTS, "_DataList" },
        { SHOT, "_ShellPackage" }, { PACKAGE, "_MainParam" }, { PARTS, "_ShellMiniParams" }, { PARTS, "_CommonParam" } }) do field(f[1], f[2]) end
    typedef(NET)
    catalog_of, hunter_of = get_catalog, get_hunter

    -- (action): someone starts to shoot a net. All hunters share the sheet, and the others' nets fly as in the game.
    sdk.hook(shoot, guard(function(args)
        local hunter = sdk.to_managed_object(args[2]):get_field("<Chara>k__BackingField")
        local own = is_own:call(hunter)
        if own then flight, life = find_flight(hunter) end
        write_flight(own and changed_net())
    end), nil)

    -- once a second, because the game loads the hunter's numbers some time after its start
    local next_look = 0
    re.on_pre_application_entry("UpdateBehavior", guard(function()
        local now = os.clock()
        if now < next_look then return end
        next_look = now + 1
        write_aim(changed_net())
    end))
end)()

re.on_script_reset(function()
    if stopped then return end
    stopped = "reset" -- the functions above may run once more before they are gone
    restore()
end)

---------------------------------------------------------------------------------------------------------------------
-- the menu, in the game's language if that is Chinese and a font has the letters

local TEXTS = {
    { -- all other languages
        On = "On",
        Speed = "Speed",
        Time = "Air time",
        Drop = "Drop",
        reach = "Reaches up to %.0f m",
        reset = "Reset",
        stopped = "Switched off after an error:",
    },
    [12] = {
        On = "開啟",
        Speed = "速度",
        Time = "滯空時間",
        Drop = "下墜",
        reach = "最遠 %.0f 公尺",
        reset = "重設",
        stopped = "發生錯誤，模組已停用：",
    },
    [13] = {
        On = "开启",
        Speed = "速度",
        Time = "滞空时间",
        Drop = "下坠",
        reach = "最远 %.0f 米",
        reset = "重置",
        stopped = "发生错误，模组已停用：",
    },
}
local SLIDERS = { { "Speed", "%.0f m/s" }, { "Time", "%.1f s" }, { "Drop", "%.0f%%" } }
local GREY = 0xFFA0A0A0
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
    local changed, ticked = imgui.checkbox(texts.On .. "##On", settings.On)
    if changed then settings.On = ticked end
    imgui.begin_disabled(not settings.On)
    for _, slider in ipairs(SLIDERS) do
        local name, unit = slider[1], slider[2]
        imgui.set_next_item_width(width("M") * 14)
        local moved, value = imgui.slider_float(texts[name] .. "##" .. name, settings[name], LIMITS[name][1], LIMITS[name][2], unit)
        value = moved and within(name, value)
        if value and value ~= settings[name] then settings[name], changed = value, true end
    end
    imgui.text_colored(texts.reach:format(reach()), GREY)
    if imgui.button(texts.reset .. "##reset") then
        for name, value in pairs(DEFAULTS) do settings[name] = value end
        changed = true
    end
    imgui.end_disabled()
    if changed then
        json.dump_file(FILE, settings)
        guard(write_aim)(changed_net())
        guard(write_flight)(changed_net())
    end
end

re.on_draw_ui(function()
    if not imgui.tree_node("Rocket Net") then return end
    local texts = texts_to_show()
    if texts == TEXTS[1] then draw(texts) else with_font(function() draw(texts) end) end
    imgui.tree_pop()
end)
