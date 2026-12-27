---@diagnostic disable: undefined-global

-- Author: _connlost
-- Version: 1.2.1
-- Description: Inf Lucky Vouchers
-- Note: Re-post this mod is strongly prohibited! 禁止转载!

local settings = {
    AutoUse = true,
    InfLuckyTicket = true,
}

local function save_settings()
    json.dump_file("LuckyDog.json", settings)
end

local function load_settings()
    local loadedTable = json.load_file("LuckyDog.json")
    if loadedTable ~= nil then
        for key in pairs(settings) do
            if loadedTable[key] ~= nil then settings[key] = loadedTable[key] end
        end
        return
    end
    save_settings()
end

load_settings()

re.on_draw_ui(function()
    if imgui.tree_node("LuckyDog | @_connlost") then
        if imgui.checkbox("Inf Lucky Vouchers", settings.InfLuckyTicket) then
            settings.InfLuckyTicket = not settings.InfLuckyTicket
            save_settings()
        end
        if imgui.checkbox("Auto Use", settings.AutoUse) then
            settings.AutoUse = not settings.AutoUse
            save_settings()
        end
        imgui.tree_pop();
    end
end)

sdk.hook(
    sdk.find_type_definition("app.savedata.cBasicParam"):get_method("getTicketNum()"),
    function(args)
        if settings.InfLuckyTicket then
            local storage = thread.get_hook_storage()
            storage["this"] = sdk.to_managed_object(args[2])
        end
    end,
    function(retval)
        if settings.InfLuckyTicket then
            local this = thread.get_hook_storage()["this"]
            if this then
                local num = sdk.to_int64(retval) & 0xFF
                local MAX_NUM = this:get_field("LUCKY_TICKET_MAX") & 0xFF
                if num < MAX_NUM then
                    this:call("addTicket", MAX_NUM - num)
                end
                return sdk.to_ptr(MAX_NUM)
            end
        end
        return retval
    end
)

sdk.hook(
    sdk.find_type_definition("app.GUI050001_AcceptList"):get_method("onOpen()"),
    function(args)
        if settings.AutoUse then
            local storage = thread.get_hook_storage()
            storage["this"] = sdk.to_managed_object(args[2])
        end
    end, 
    function(retval)
        if settings.AutoUse then
            local this = thread.get_hook_storage()["this"]
            if this and this:call("get_IsCanUseTicket") then
                this:call("setUseTicketToggle", true, true)
            end
        end
        return retval
    end
)
