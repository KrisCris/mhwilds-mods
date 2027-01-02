---@diagnostic disable: undefined-global

-- Lock-On Switcher 1.0.0
-- Author: _connlost

-- The game offers one monster for the lock-on: the quest target that is nearest, or the one in the middle of the screen.
-- R3 locks on to it or lets go. Here R3 goes through all large monsters one after the other and then lets go. Everything
-- else stays the game's: the lock itself, the camera, and the icon beside R3, which gets smaller ones to its right.

---------------------------------------------------------------------------------------------------------------------
-- settings

local FILE = "LockOnSwitcher.json"
local EVERY_FRAME = 60 -- this many updates per second or more
local settings = { On = true, Outside = true, Distance = true, Updates = EVERY_FRAME, Mark = true }

do
    local saved = json.load_file(FILE)
    if type(saved) == "table" then
        for name, value in pairs(settings) do if type(saved[name]) == type(value) then settings[name] = saved[name] end end
        settings.Updates = math.floor(math.max(1, math.min(EVERY_FRAME, settings.Updates)))
    end
end

local MOST = 5          -- monsters in the row
local LOOK_EVERY = 0.2  -- seconds between two looks at the monsters
local SERIES = 10       -- seconds after which R3 begins anew: every monster comes up once in a series
local ATTACK_STAYS = 30 -- seconds without a hit after which a monster no longer counts as attacked
local ATTACK_HOLDS = 1.5 -- seconds without a hit until another one can take its place, for attacks that hit two at once
local NEARER = 5        -- metres that a monster must be nearer to pass another one, or the row would flicker

---------------------------------------------------------------------------------------------------------------------
-- the game's types and functions

local CAMERA, OPERATOR, SELECTOR = "app.PlayerCameraController", "app.cPlayerCameraCommandOperator", "app.cCameraLockTargetSelector"
local KEY, KEYS, CONTEXT, BASIC = "app.TARGET_ACCESS_KEY", "app.TargetAccessKeyUtil", "app.cEnemyContext", "app.cEmModuleBasic"
local WIDGET, TARGET_ICON, PANEL, TEXT = "app.GUI020012", "app.cGUI020012TargetIcon", "via.gui.Control", "via.gui.Text"

local f = {}                 -- the game's functions
local AUTO, BOSS, MARK       -- values of its lists
local ALIVE = {}             -- [state] = true: what a living monster can be doing
local PLAYER, ENEMY

local stopped                -- why the script switched itself off
local row_fault              -- why there are no small icons
local mark_fault             -- whether marking on the screen has failed

local function typedef(name) return sdk.find_type_definition(name) or error("type not found: " .. name) end

local function method(type_name, name)
    return typedef(type_name):get_method(name) or error("function not found: " .. type_name .. "." .. name)
end

local function field(type_name, name)
    return typedef(type_name):get_field(name) or error("field not found: " .. type_name .. "." .. name)
end

local function value_of(type_name, name) return field(type_name, name):get_data(nil) end

---------------------------------------------------------------------------------------------------------------------
-- the monsters, in the order in which R3 goes through them

local list = {}     -- { index, key, browser, holder, rank, distance, near, id, role, legendary }, the first is the one R3 locks on to next
local known = {}    -- [index] = its entry, also of those that are not among the first five
local order = {}    -- [index] = its place among all of them
local waiting = {}  -- entries of the quest's monsters that the map shows but that the game lets nobody lock on to right now
local large = {}    -- [index] = true: every large monster one can lock on to, also those that are not in the list
local attacked      -- { index, at }: the one the player hits
local locked        -- index of the monster the camera is locked on to
local passed = {}   -- [index] = true: has had its turn in this series
local last_press = 0
local resting = false -- outside a quest, if the mod is not to work there
local marked        -- index of the one that was last marked on the screen
local next_look = 0
local readings = {} -- [index] = the metres on the screen
local next_update = 0

local function in_quest()
    local missions = sdk.get_managed_singleton("app.MissionManager")
    return missions and f.in_quest:call(missions)
end

-- As the game's map: from the hunter to the monster's icon.
local function metres(holder, me)
    local at = f.icon_position:call(holder)
    return math.sqrt((at.x - me.x) ^ 2 + (at.y - me.y) ^ 2 + (at.z - me.z) ^ 2)
end

-- The large monsters one can lock on to: the attacked one, then the quest's, then others. In a quest those are only as far away as
-- the game itself looks for them, outside one they are all that the game has loaded and shows on the map.
local function monsters(selector, me)
    local enemies, missions = sdk.get_managed_singleton("app.EnemyManager"), sdk.get_managed_singleton("app.MissionManager")
    local bosses = enemies and enemies:get_field("_EnemyListByCategory"):get_element(BOSS)
    local found = {}
    large, waiting = {}, {}
    if not (bosses and missions and me) then return found end
    local range, free = selector:get_field("_Setting"):get_field("_SearchRange"), not in_quest()
    local all = bosses:get_field("_Array")
    for i = 0, bosses:get_field("_Count") - 1 do
        local info = all:get_element(i)
        local holder = info and info:get_field("<Context>k__BackingField")
        local monster = holder and holder:get_field("_Em")
        local browser = monster and monster:get_field("<Browser>k__BackingField")
        local valid = browser and f.is_valid:call(selector, browser)
        local key = browser and monster:get_field("ThisKey")
        if valid or browser and f.is_quest_target:call(missions, key) and not f.is_hidden:call(browser)
            and ALIVE[monster:get_field("AIStateManager"):get_field("_CurrentAIStateID")] then
            local basic = monster:get_field("Basic")
            local index = key:get_field("UniqueIndex")
            if valid then large[index] = true end
            local distance = metres(holder, me)
            local rank = attacked and attacked.index == index and 1 or f.is_quest_target:call(missions, key) and 2 or 3
            local near = distance <= range * (known[index] and 1.2 or 1)
            if rank < 3 or index == locked or (near or free) and not f.is_hidden:call(browser) then
                local to = valid and found or waiting
                to[#to + 1] = { index = index, key = key, browser = browser, holder = holder, rank = rank, distance = distance, near = near,
                    id = basic:get_field("EmID"), role = basic:get_field("RoleID"), legendary = basic:get_field("LegendaryID") }
            end
        end
    end
    return found
end

-- By rank. Within a rank by distance, but two that were there before change places only if one is clearly nearer.
local function in_order(found)
    table.sort(found, function(a, b) -- as they were the last time, then the new ones
        local pa, pb = order[a.index] or math.huge, order[b.index] or math.huge
        if pa ~= pb then return pa < pb end
        return a.index < b.index
    end)
    repeat
        local moved = false
        for i = 2, #found do
            local a, b = found[i - 1], found[i]
            local lead = order[a.index] and order[b.index] and NEARER or 0
            if b.rank < a.rank or b.rank == a.rank and b.distance + lead < a.distance then found[i - 1], found[i], moved = b, a, true end
        end
    until not moved
    return found
end

local function look(selector, me, now)
    if attacked and now - attacked.at > ATTACK_STAYS then attacked = nil end
    local all = in_order(monsters(selector, me))
    list, known, order = {}, {}, {}
    for i, one in ipairs(all) do
        known[one.index], order[one.index] = one, i
        if i <= MOST then list[i] = one end
    end
end

-- The player has hit a monster.
local function hit(index, now)
    if not large[index] then return end
    local other = attacked and attacked.index ~= index and large[attacked.index]
    if other and now - attacked.at < ATTACK_HOLDS then return end
    attacked = { index = index, at = now }
end

-- What R3 does next: the monster it locks on to, or nil if it lets go.
local function next_one()
    for _, one in ipairs(list) do
        if not passed[one.index] then return one end
    end
end

---------------------------------------------------------------------------------------------------------------------
-- R3

-- The game's own mark, which it shows for a moment on the monster that L1 turns to. R3 works without it, so it may fail.
local function mark(key)
    local screens = sdk.get_managed_singleton("app.GUIManager")
    local screen = screens and f.screen:call(screens, MARK)
    if screen then f.mark:call(screen, key) end
end

-- (operator): once per frame, the camera's own look at R3 and L1. It asks for a lock on the offered monster, or for none.
local function before_commands(args)
    local operator = sdk.to_managed_object(args[2])
    local camera = f.camera:call(operator)
    if not camera or not camera:get_field("_IsMaster") then return end
    local now = os.clock()
    local again = now >= next_look
    if again then resting = not settings.Outside and not in_quest() end
    if not settings.On or resting then
        list, known, order, large, waiting, locked, passed, marked = {}, {}, {}, {}, {}, nil, {}, nil
        if again then next_look = now + LOOK_EVERY end
        return
    end
    local selector = camera:get_field("_LockTargetSelector")
    local me = operator:get_field("_Ref"):get_field("_ContextHolder")
    me = me and f.position:call(me)
    if again then
        next_look = now + LOOK_EVERY
        look(selector, me, now)
    end
    if me and settings.Distance and now >= next_update then -- the metres, as on the map
        next_update = settings.Updates < EVERY_FRAME and math.max(next_update + 1 / settings.Updates, now) or now
        readings = {}
        for index, one in pairs(known) do
            if f.is_valid:call(selector, one.browser) then readings[index] = metres(one.holder, me) end
        end
    end

    local target = selector:get_field("_CurrentTarget")
    target = target and target:get_field("_Context")
    target = target and target:get_field("_Em")
    target = target and target:get_field("ThisKey"):get_field("UniqueIndex")
    if target ~= locked then
        if not target then passed, marked = {}, list[1] and list[1].index end -- no mark for having let go
        locked = target
    end
    if locked and now - last_press > SERIES then passed = {} end
    if locked then passed[locked] = true end

    if not list[1] then return end

    local pressed = operator:get_field("_CommandTarget")
    if not locked then f.offer:call(camera, list[1].key, AUTO) end -- for this frame: the icon and L1. Goes before one that is aimed at.
    if pressed then
        last_press = now
        local one = next_one()
        if one and not f.is_valid:call(selector, one.browser) then -- gone since the last look
            look(selector, me, now)
            one = next_one()
        end
        operator:set_field("_CommandTarget", false) -- or the game would take the one that is aimed at
        if one then f.lock:call(camera, one.key, true) else f.release:call(camera) end
    elseif not locked and list[2] and marked ~= list[1].index and (list[1].rank < 3 or list[1].near) then
        marked = list[1].index
        if settings.Mark and not mark_fault then
            local ok, problem = pcall(mark, list[1].key)
            if not ok then
                mark_fault = true
                log.error("[Lock-On Switcher] mark: " .. tostring(problem))
            end
        end
    end
end

-- (target, attacker, damage): every hit of any hunter.
local function before_hit(args)
    local target, attacker = sdk.to_valuetype(args[2], KEY), sdk.to_valuetype(args[3], KEY)
    if target:get_field("Category") ~= ENEMY or attacker:get_field("Category") ~= PLAYER then return end
    local hunter = f.hunter:call(nil, attacker)
    if hunter and f.is_own:call(hunter) then hit(target:get_field("UniqueIndex"), os.clock()) end
end

---------------------------------------------------------------------------------------------------------------------
-- the row of icons: copies of the game's icon beside it, and copies of a small text of the game below each one

local STEP = 56                           -- distance of two icons: room for the brackets around the game's own
local SMALL = 0.9                         -- the game's size of its icon while nothing is locked on; 1 is that of a locked one
local TEXT_Y, TEXT_SIZE = 48, 0.55        -- how far below the icons, size
local BOX = 80.0                          -- width of a text's box: room for four digits
local BRIGHT, DIM = { 1, 1, 1, 1 }, { 0.45, 0.45, 0.45, 0.8 }
local row -- { widget, icons = { { panel, icon, add, seen } }, texts = { { panel, text, seen } } }
local plate -- { widget, parts, on }: the round shade behind the game's icon

-- The first part with this name, those next to the panel before those farther in.
local function find(panel, name)
    local level = { panel }
    for _ = 1, 6 do
        local farther = {}
        for _, parent in ipairs(level) do
            local part = f.child:call(parent)
            while part do
                if f.name:call(part) == name then return part end
                if part:get_type_definition():is_a(PANEL) then farther[#farther + 1] = part end
                part = f.next:call(part)
            end
        end
        level = farther
    end
    error("part not found: " .. name)
end

local function shown(part, on) f.hide:call(part, not on) end

-- A copy in the same place as the game's icon. One from before the scripts were reset is used again.
local function copy(source, home, name)
    local part = f.child:call(home)
    while part do
        if f.name:call(part) == name then return part end
        part = f.next:call(part)
    end
    part = f.copy:call(source, name) or error("no copy of " .. name)
    shown(part, false)
    f.add:call(home, part)
    f.visible:call(part, true)
    return part
end

local function place(part, x, y, size)
    f.move:call(part, Vector3f.new(x, y, 0.0))
    f.scale:call(part, Vector3f.new(size, size, 1.0))
end

local function colour_of(rgba)
    local value = ValueType.new(typedef("via.Color"))
    value:set_field("rgba", rgba)
    return value
end

local function build(icon, widget)
    local main = icon:get_field("_TargetIcon"):get_field("_IconMain")
    local home = f.parent:call(main)
    local source, source_text = find(main, "PNL_EMicon"), find(find(home, "PNL_ref_pin00"), "PNL_txt")
    -- a dark edge as on the game's other texts. What is copied is softer and hardly shows at this size.
    local black = colour_of(0xFF000000)
    local shadow = { ShadowColor = black, ShadowBlurSize = Vector3f.new(5.0, 5.0, 0.0), ShadowStrength = 4.0,
        GlowColor = black, GlowBlurSize = Vector3f.new(3.0, 3.0, 0.0), GlowStrength = 4.0 }
    local made = { widget = widget:get_address(), icons = {}, texts = {} }
    for i = 1, MOST - 1 do
        local panel = copy(source, home, "PNL_LockOnIcon" .. i)
        place(panel, STEP * i, 0.0, SMALL)
        f.blend:call(panel, 1.0) -- and its darker colour, which the game mixes in then
        f.glow:call(panel, 0.0)  -- what the game's states of the icon may have left in the copy
        made.icons[i] = { panel = panel, icon = find(panel, "PNL_ref_icon00"), add = find(panel, "PNL_ref_EM_Add"), seen = {} }
    end
    for i = 1, MOST do
        local panel = copy(source_text, home, "PNL_LockOnText" .. i)
        place(panel, STEP * (i - 1), TEXT_Y, TEXT_SIZE)
        f.state:call(panel, "DEFAULT")
        local text = find(panel, "txt_pin")
        f.visible:call(text, true)
        shown(text, true)
        for name, value in pairs(shadow) do f[name]:call(text, value) end
        f.fit:call(text, 0)                            -- not squeezed into its box, or each number has digits of another width
        f.box:call(text, Vector3f.new(BOX, 36.0, 0.0)) -- width and height
        f.align:call(text, 5)                          -- centred in it
        f.move_text:call(text, Vector3f.new(-BOX / 2, 0.0, 0.0)) -- where it begins
        made.texts[i] = { panel = panel, seen = {}, text = text }
    end
    return made
end

local function colour(part, one, dim)
    if one.seen.dim == dim then return end
    one.seen.dim = dim
    f.colour:call(part, Vector4f.new(table.unpack(dim and DIM or BRIGHT)))
end

local function draw_icon(one, monster, dim)
    local on = monster ~= nil
    if on then
        local id = monster.id == f.unknown_id and f.is_unknown:call(nil) and -1 or monster.id -- as the game's own icon
        local what = id .. " " .. monster.role .. " " .. monster.legendary
        if one.seen.what ~= what then
            one.seen.what = what
            f.picture:call(nil, one.icon, id, 0, nil, one.add, monster.role, monster.legendary, 0)
        end
        colour(one.panel, one, dim)
    end
    if one.seen.on ~= on then
        one.seen.on = on
        shown(one.panel, on)
    end
end

local function draw_text(one, monster, dim)
    local on = settings.Distance and monster ~= nil
    if on then
        readings[monster.index] = readings[monster.index] or monster.distance
        local words = ("%dm"):format(math.floor(readings[monster.index])) -- cut off, not rounded, as on the map
        if one.seen.words ~= words then
            one.seen.words = words
            f.write:call(one.text, words)
        end
        colour(one.panel, one, dim)
    end
    if one.seen.on ~= on then
        one.seen.on = on
        shown(one.panel, on)
    end
end

-- The monster of the game's icon, which is the locked one or the next, and those beside it: the next ones, then those that had
-- their turn, so that the row moves on by one with each press. At the end, dimmed, those that can't be locked on to right now.
local function in_row()
    local main = known[locked] or not locked and list[1] or nil
    local beside, had, dim = {}, {}, {}
    for _, one in ipairs(list) do
        if one ~= main then
            local to = passed[one.index] and had or beside
            to[#to + 1] = one
        end
    end
    for _, one in ipairs(had) do beside[#beside + 1] = one end
    if list[1] then for _, one in ipairs(waiting) do beside[#beside + 1], dim[#beside + 1] = one, true end end
    return main, beside, dim
end

-- In the game the shade is always there. Beside the small icons, which have none, it looks as if one were locked on, so here it
-- is only there when one is.
local function draw_plate(icon, widget, on)
    if not plate then
        local home = f.parent:call(icon:get_field("_TargetIcon"):get_field("_IconMain"))
        plate = { widget = widget:get_address(), parts = {}, on = true }
        local part = f.child:call(home)
        while part do
            local name = f.name:call(part)
            if name == "tex_base" or name == "PNL_Base" then plate.parts[#plate.parts + 1] = part end
            part = f.next:call(part)
        end
    end
    if plate.on == on then return end
    plate.on = on
    for _, part in ipairs(plate.parts) do shown(part, on) end
end

local function draw_row(icon)
    local widget = icon:get_field("_Parent")
    local here = widget:get_address()
    if row and row.widget ~= here then row = nil end
    if plate and plate.widget ~= here then plate = nil end
    local main, beside, dim = in_row()
    local riding = widget:get_field("_RideGaugeParts"):get_field("<IsActiveRideGauge>k__BackingField")
    if riding then main, beside = nil, {} end
    draw_plate(icon, widget, locked ~= nil or riding or not settings.On or resting)
    if not row then
        if not (main or beside[1]) then return end -- most of the time there is nothing to show
        row = build(icon, widget)
    end
    draw_text(row.texts[1], main, false)
    for i = 1, MOST - 1 do
        draw_icon(row.icons[i], beside[i], dim[i] or false)
        draw_text(row.texts[i + 1], beside[i], dim[i] or false)
    end
end

-- Only hides: what is in the game's screen can't be taken out safely at any time. It is used again after a reset.
local function hide_row()
    for _, part in ipairs(plate and plate.parts or {}) do pcall(shown, part, true) end
    plate = nil
    if not row then return end
    for _, kind in ipairs({ row.icons, row.texts }) do
        for _, one in ipairs(kind) do pcall(shown, one.panel, false) end
    end
    row = nil
end

---------------------------------------------------------------------------------------------------------------------
-- into the game

local function plain(problem) return (tostring(problem):gsub("^.-%.lua:%d+: ", "")) end

local function guard(fn)
    return function(...)
        if stopped then return end
        local ok, problem = pcall(fn, ...)
        if ok then return end
        stopped = plain(problem)
        log.error("[Lock-On Switcher] " .. tostring(problem))
        list, known = {}, {}
        hide_row()
    end
end

guard(function()
    -- everything first, so that nothing is changed if a part is missing
    AUTO = value_of("app.CameraDef.LOCK_TARGET_PREVIEW_PRIORITY", "AUTO")
    BOSS = value_of("app.EnemyDef.CATEGORY", "BOSS")
    MARK = value_of("app.GUIID.ID", "UI020021")
    PLAYER, ENEMY = value_of(KEY .. ".CATEGORY", "PLAYER"), value_of(KEY .. ".CATEGORY", "ENEMY")
    f.camera = method(OPERATOR, "get_PlCam")
    f.lock = method(CAMERA, "requestLock(" .. KEY .. ", System.Boolean)")
    f.offer, f.release = method(CAMERA, "requestLockPreviewTarget"), method(CAMERA, "requestLockRelease")
    f.is_valid = method(SELECTOR, "isValidTarget")
    f.is_quest_target, f.in_quest = method("app.MissionManager", "isQuestTarget"), method("app.MissionManager", "get_IsActiveQuest")
    f.is_hidden = method("app.cEnemyBrowser", "get_IsHideMapIcon")
    for _, name in ipairs({ "LIFE", "COMBAT", "COMBAT_EM", "CAUTION", "PREDATOR", "ESCAPE", "AREA_MOVE_LIFE", "AREA_MOVE_COMBAT", "AREA_MOVE_CHILD" }) do
        ALIVE[value_of("app.EnemyDef.AI_STATE_ID", name)] = true
    end
    f.position, f.icon_position = method("app.cGameContextHolder", "get_Pos"), method("app.cEnemyContextHolder", "getIconPos")
    f.hunter = method(KEYS, "getHunterCharacter")
    f.is_own = method("app.HunterCharacter", "get_IsMaster")
    f.screen = method("app.GUIManager", "getGUI")
    f.mark = method("app.GUI020021", "requestDispTargetLock")
    for _, one in ipairs({ { OPERATOR, "_Ref" }, { OPERATOR, "_CommandTarget" }, { "app.cRefByCameraAction", "_ContextHolder" }, { CAMERA, "_IsMaster" },
        { CAMERA, "_LockTargetSelector" }, { SELECTOR, "_CurrentTarget" }, { SELECTOR, "_Setting" }, { SELECTOR .. ".cSetting", "_SearchRange" },
        { "app.cEnemyBrowser", "_Context" }, { "app.cEnemyContextHolder", "_Em" }, { "app.EnemyManager", "_EnemyListByCategory" },
        { "app.cEnemyManageInfo", "<Context>k__BackingField" }, { CONTEXT, "<Browser>k__BackingField" }, { CONTEXT, "ThisKey" }, { CONTEXT, "Basic" },
        { CONTEXT, "AIStateManager" }, { "app.cEmAIStateManager", "_CurrentAIStateID" },
        { BASIC, "EmID" }, { BASIC, "RoleID" }, { BASIC, "LegendaryID" }, { KEY, "Category" }, { KEY, "UniqueIndex" } }) do field(one[1], one[2]) end
    local commands, record = method(OPERATOR, "update"), method("app.HunterUtil", "recordAttackHistory")

    -- R3 works without the small icons, so these may be missing
    local ok, problem = pcall(function()
        f.child, f.add = method(PANEL, "get_Child"), method(PANEL, "addChild")
        f.next, f.parent, f.name = method(PANEL, "get_Next"), method(PANEL, "get_Parent"), method(PANEL, "get_Name")
        f.hide, f.visible = method(PANEL, "set_ForceInvisible"), method(PANEL, "set_Visible")
        f.copy, f.move, f.scale = method(PANEL, "duplicate"), method(PANEL, "set_Position"), method(PANEL, "set_Scale")
        f.colour, f.state = method(PANEL, "set_ColorScale"), method(PANEL, "set_PlayState")
        f.blend, f.glow = method(PANEL, "set_ColorScalePresetBlendRate"), method(PANEL, "set_AdjustAddColorPresetBlendRate")
        f.write, f.align, f.move_text = method(TEXT, "set_Message"), method(TEXT, "set_PageAlignment"), method(TEXT, "set_Position")
        for _, name in ipairs({ "ShadowColor", "ShadowBlurSize", "ShadowStrength", "GlowColor", "GlowBlurSize", "GlowStrength" }) do f[name] = method(TEXT, "set_" .. name) end
        field("via.Color", "rgba")
        f.fit, f.box = method(TEXT, "set_AutoRegionFit"), method(TEXT, "set_RegionSize")
        f.picture = method("app.IconUtil", "setEnemyIcon(via.gui.Panel, app.EnemyDef.ID, app.IconDef.OBJECT_TYPE, via.gui.Panel, via.gui.Panel, "
            .. "app.EnemyDef.ROLE_ID, app.EnemyDef.LEGENDARY_ID, app.IconDef.ENEMY_STATE_TYPE)")
        f.unknown_id, f.is_unknown = 0x2B, method("app.MenuUtil", "isSpecialQuestEm1152")
        for _, one in ipairs({ { TARGET_ICON, "_Parent" }, { TARGET_ICON, "_TargetIcon" }, { TARGET_ICON .. ".cTargetIcon", "_IconMain" },
            { WIDGET, "_RideGaugeParts" }, { "app.cGUI020012RideGauge", "<IsActiveRideGauge>k__BackingField" } }) do field(one[1], one[2]) end
        local update, destroy = method(TARGET_ICON, "onUpdate"), method(WIDGET, "guiHudDestroy")

        -- (icon): once per frame while the game shows its icon
        sdk.hook(update, function(args)
            if stopped or row_fault then return end
            local fine, why = pcall(draw_row, sdk.to_managed_object(args[2]))
            if fine then return end
            row_fault = plain(why)
            log.error("[Lock-On Switcher] icons: " .. tostring(why))
            hide_row()
        end, nil)
        sdk.hook(destroy, function() row, plate = nil, nil end, nil) -- the copies go with the game's icon
    end)
    if not ok then
        row_fault = plain(problem)
        log.error("[Lock-On Switcher] icons: " .. tostring(problem))
    end

    sdk.hook(commands, guard(before_commands), nil)
    sdk.hook(record, guard(before_hit), nil)
end)()

re.on_script_reset(function()
    if stopped then return end
    stopped = "reset" -- the functions above may run once more before they are gone
    hide_row()
end)

---------------------------------------------------------------------------------------------------------------------
-- the menu, in the game's language if that is Chinese and a font has the letters

local TEXTS = {
    { -- all other languages
        On = "On",
        Outside = "Enable outside quests",
        Distance = "Show distances",
        Updates = "Distance refresh rate",
        rate = "%d per second",
        always = "Every frame",
        Mark = "Mark the next target",
        row = "Couldn't show the icons:",
        stopped = "Disabled after an error:",
    },
    [12] = {
        On = "啟用",
        Outside = "任務外啟用",
        Distance = "顯示距離",
        Updates = "距離更新頻率",
        rate = "每秒 %d 次",
        always = "每幀",
        Mark = "標示下一個目標",
        row = "無法顯示圖示：",
        stopped = "發生錯誤，模組已停用：",
    },
    [13] = {
        On = "启用",
        Outside = "任务外启用",
        Distance = "显示距离",
        Updates = "距离刷新频率",
        rate = "每秒 %d 次",
        always = "每帧",
        Mark = "标记下一个目标",
        row = "无法显示图标：",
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
    for _, name in ipairs({ "On", "Outside", "Distance", "Mark" }) do
        if name == "Outside" then imgui.begin_disabled(not settings.On) end
        local changed, ticked = imgui.checkbox(texts[name] .. "##" .. name, settings[name])
        if changed then
            settings[name] = ticked
            json.dump_file(FILE, settings)
        end
        if name == "Distance" then
            imgui.begin_disabled(not settings.Distance)
            imgui.set_next_item_width(width("M") * 14)
            local moved, value = imgui.slider_int(texts.Updates .. "##Updates", settings.Updates, 1, EVERY_FRAME, settings.Updates < EVERY_FRAME and texts.rate or texts.always)
            imgui.end_disabled()
            value = moved and math.max(1, math.min(EVERY_FRAME, value)) -- a typed number can be outside
            if value and value ~= settings.Updates then
                settings.Updates, next_update = value, 0
                json.dump_file(FILE, settings)
            end
        end
    end
    imgui.end_disabled()
    if row_fault then
        imgui.text(texts.row)
        imgui.text(row_fault)
    end
end

re.on_draw_ui(function()
    if not imgui.tree_node("Lock-On Switcher") then return end
    local texts = texts_to_show()
    if texts == TEXTS[1] then draw(texts) else with_font(function() draw(texts) end) end
    imgui.tree_pop()
end)
