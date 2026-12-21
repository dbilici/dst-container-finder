local _G = GLOBAL

-- DST runs mods in a sandbox where some standard Lua globals may not be
-- available directly. Always take them from GLOBAL to avoid nil global errors
-- such as: attempt to call global 'tonumber' (a nil value).
local type = _G.type
local tostring = _G.tostring
local tonumber = _G.tonumber
local ipairs = _G.ipairs
local pairs = _G.pairs
local table = _G.table
local string = _G.string
local print = _G.print
local MOD_RPC_NAMESPACE = "Finder"
local VERSION = "1.6.7"
local DEFAULT_SEARCH_RADIUS = 20
local MAX_RESULTS = 80

-- Debug modes:
--   off      : no extra output
--   log      : print [Finder] lines to client/server logs
--   announce : print to logs and also announce/say debug lines in game chat while testing
-- Backwards compatibility: old boolean true / "on" values are treated as "log".
local DEBUG_MODE_OFF = "off"
local DEBUG_MODE_LOG = "log"
local DEBUG_MODE_ANNOUNCE = "announce"

local function normalize_debug_mode(value)
    if value == true or value == "true" or value == "on" or value == DEBUG_MODE_LOG then
        return DEBUG_MODE_LOG
    end

    if value == DEBUG_MODE_ANNOUNCE or value == "chat" or value == "chat_log" or value == "chat+log" then
        return DEBUG_MODE_ANNOUNCE
    end

    return DEBUG_MODE_OFF
end

-- Read config through the modmain sandbox helper, not GLOBAL.GetModConfigData.
-- GLOBAL.GetModConfigData needs an explicit mod name and can crash dedicated
-- servers during startup when called with only the option name.
local DEBUG_MODE = normalize_debug_mode(GetModConfigData("debug_mode"))

local function get_config_enabled(name, default_enabled)
    local value = GetModConfigData(name)

    if value == nil then
        return default_enabled == true
    end

    return value == true or value == "true" or value == "on" or value == "enabled"
end

local function get_config_number(name, default_value)
    local value = tonumber(GetModConfigData(name))
    return value ~= nil and value or default_value
end

local SEARCH_RADIUS = get_config_number("search_radius", DEFAULT_SEARCH_RADIUS)
local INCLUDE_STORAGE_CONTAINERS = get_config_enabled("include_storage_containers", true)
local INCLUDE_COOKING_STATIONS = get_config_enabled("include_cooking_stations", false)
local INCLUDE_DROPPED_BACKPACKS = get_config_enabled("include_dropped_backpacks", false)
local INCLUDE_DRYING_RACKS = get_config_enabled("include_drying_racks", false)

local function get_runtime_side()
    if _G.TheNet == nil then
        return "NO_NET"
    end

    if _G.TheNet.IsDedicated ~= nil and _G.TheNet:IsDedicated() then
        return "DEDICATED_SERVER"
    end

    if _G.TheNet.GetIsServer ~= nil and _G.TheNet:GetIsServer() then
        return "HOST_SERVER"
    end

    return "CLIENT"
end

local function debug_announce(message)
    if DEBUG_MODE ~= DEBUG_MODE_ANNOUNCE then
        return
    end

    -- DST chat/speech is not ideal for very long diagnostic payloads.
    -- Keep the full line in logs, but trim the in-game copy.
    local chat_message = message
    if string.len(chat_message) > 180 then
        chat_message = string.sub(chat_message, 1, 177) .. "..."
    end

    if _G.TheNet ~= nil and _G.TheNet.GetIsServer ~= nil and _G.TheNet:GetIsServer() and _G.TheNet.Announce ~= nil then
        _G.TheNet:Announce(chat_message)
        return
    end

    -- Client fallback: show the line locally as player speech when we are not
    -- allowed to make a server announcement from this Lua context.
    if _G.ThePlayer ~= nil and _G.ThePlayer.components ~= nil and _G.ThePlayer.components.talker ~= nil then
        _G.ThePlayer.components.talker:Say(chat_message)
    end
end

local function debug_log(...)
    if DEBUG_MODE == DEBUG_MODE_OFF or print == nil then
        return
    end

    local parts = { ... }
    for i, value in ipairs(parts) do
        parts[i] = tostring(value)
    end

    local message = "[Finder][" .. get_runtime_side() .. "] " .. table.concat(parts, " ")
    print(message)
    debug_announce(message)
end

local is_dst = _G.TheSim ~= nil and _G.TheSim:GetGameID() == "DST"
if not is_dst then
    return
end

debug_log(
    "Loaded version=" .. VERSION,
    "debug_mode=", DEBUG_MODE,
    "radius=", SEARCH_RADIUS,
    "storage=", INCLUDE_STORAGE_CONTAINERS,
    "cooking=", INCLUDE_COOKING_STATIONS,
    "backpacks=", INCLUDE_DROPPED_BACKPACKS,
    "drying=", INCLUDE_DRYING_RACKS
)

-- --------------------------------------------------------------------------
-- Client-side highlight helpers
-- --------------------------------------------------------------------------
local highlit = {}
local accept_highlight_response = false
local active_item_prefab = nil
local current_highlight_prefab = nil
local current_highlight_request_id = nil
local next_highlight_request_id = 0
local focused_ingredient_ui = nil

local Highlight = _G.require("components/highlight")
local __Highlight_ApplyColour = Highlight.ApplyColour
local __Highlight_UnHighlight = Highlight.UnHighlight

local highlight_colour = { r = 0, g = 0.25, b = 0 }

local function custom_ApplyColour(self, ...)
    local r, g, b =
        (self.base_add_colour_red or 0),
        (self.base_add_colour_green or 0),
        (self.base_add_colour_blue or 0)

    self.base_add_colour_red = r + highlight_colour.r
    self.base_add_colour_green = g + highlight_colour.g
    self.base_add_colour_blue = b + highlight_colour.b

    local result = __Highlight_ApplyColour(self, ...)

    self.base_add_colour_red = r
    self.base_add_colour_green = g
    self.base_add_colour_blue = b

    return result
end

local function custom_UnHighlight(self, ...)
    local flashing = self.flashing
    self.flashing = true

    local result = __Highlight_UnHighlight(self, ...)

    self.flashing = flashing

    if not self.flashing then
        local r, g, b =
            (self.highlight_add_colour_red or 0),
            (self.highlight_add_colour_green or 0),
            (self.highlight_add_colour_blue or 0)

        self.highlight_add_colour_red = 0
        self.highlight_add_colour_green = 0
        self.highlight_add_colour_blue = 0

        self:ApplyColour()

        self.highlight_add_colour_red = r
        self.highlight_add_colour_green = g
        self.highlight_add_colour_blue = b
    end

    return result
end

local function unhighlight_all()
    if #highlit > 0 then
        debug_log("UnhighlightAll", "count=", #highlit)
    end

    while #highlit > 0 do
        local ent = table.remove(highlit)
        if ent ~= nil and ent:IsValid() and ent.components ~= nil and ent.components.highlight ~= nil then
            if ent.components.highlight.ApplyColour == custom_ApplyColour then
                ent.components.highlight.ApplyColour = nil
            end

            if ent.components.highlight.UnHighlight == custom_UnHighlight then
                ent.components.highlight.UnHighlight = nil
            end

            ent.components.highlight:UnHighlight()
        end
    end
end

local function clear_highlights(reason)
    accept_highlight_response = false
    current_highlight_prefab = nil
    current_highlight_request_id = nil
    debug_log("Clear highlights", "reason=", reason or "unspecified")
    unhighlight_all()
end

local function highlight_ent(ent)
    if ent == nil or not ent:IsValid() then
        return
    end

    if ent.entity ~= nil and ent.entity.IsVisible ~= nil and not ent.entity:IsVisible() then
        return
    end

    if ent.components == nil then
        return
    end

    -- The highlight component drives AnimState. Never try to highlight an
    -- entity that has no AnimState (e.g. classified/network-only entities);
    -- doing so would nil-index inside the component and crash the client.
    if ent.AnimState == nil then
        return
    end

    if ent.components.highlight == nil then
        ent:AddComponent("highlight")
    end

    if ent.components.highlight ~= nil then
        ent.components.highlight.ApplyColour = custom_ApplyColour
        ent.components.highlight.UnHighlight = custom_UnHighlight
        ent.components.highlight:Highlight(0, 0, 0)
        debug_log("HighlightEnt", "guid=", ent.GUID or "nil", "prefab=", ent.prefab or "nil")
        table.insert(highlit, ent)
    end
end

local function get_network_id(ent)
    if ent.Network == nil or ent.Network.GetNetworkID == nil then
        return nil
    end

    local id = ent.Network:GetNetworkID()
    if type(id) == "number" and id ~= 0 then
        -- Preserve every digit of integer IDs that Lua's tostring would round.
        return string.format("%.0f", id)
    end
    if type(id) == "string" and id ~= "" and id ~= "0" then
        return id
    end
end

-- Coordinates narrow the client lookup. The network ID identifies the exact
-- match across server and client, since local GUIDs can differ.
local function unpack_matches(packed_matches)
    local matches = {}
    if type(packed_matches) ~= "string" then
        return matches
    end

    for entry in string.gmatch(packed_matches, "[^,]+") do
        local sx, sz, network_id = string.match(entry, "^([^_]+)_([^_]+)_(.+)$")
        local x = tonumber(sx)
        local z = tonumber(sz)
        if x ~= nil and z ~= nil then
            table.insert(matches, { x = x, z = z, network_id = network_id })
        end
    end

    return matches
end

-- Allow for coordinate rounding and small movements while a reply is in flight.
local RECEIVE_LOOKUP_RADIUS = 0.5

local COOKING_STATION_PREFABS = {
    cookpot = true,
    portablecookpot = true,
    archive_cookpot = true,
}

local DRYING_RACK_PREFABS = {
    meatrack = true,
}

local BACKPACK_PREFABS = {
    backpack = true,
    piggyback = true,
    krampus_sack = true,
    candybag = true,
    icepack = true,
    seedpouch = true,
    spicepack = true,
    beargerfur_sack = true,
}

local function has_tag(ent, tag)
    return ent ~= nil and ent.HasTag ~= nil and ent:HasTag(tag)
end

local function has_component(ent, component_name)
    return ent ~= nil
        and ent.components ~= nil
        and ent.components[component_name] ~= nil
end

local function is_cooking_station(ent)
    return ent ~= nil
        and (
            has_component(ent, "stewer")
            or COOKING_STATION_PREFABS[ent.prefab or ""] == true
            or has_tag(ent, "stewer")
        )
end

local function is_drying_rack(ent)
    return ent ~= nil
        and (
            has_component(ent, "dryer")
            or DRYING_RACK_PREFABS[ent.prefab or ""] == true
            or has_tag(ent, "dryer")
        )
end

local function is_dropped_backpack(ent)
    return ent ~= nil
        and ent.components ~= nil
        and ent.components.container ~= nil
        and (
            BACKPACK_PREFABS[ent.prefab or ""] == true
            or has_tag(ent, "backpack")
            or has_tag(ent, "portableitem")
            or has_component(ent, "inventoryitem")
        )
end

local function is_client_dropped_backpack(ent)
    return ent ~= nil
        and ent.replica ~= nil
        and ent.replica.container ~= nil
        and (
            BACKPACK_PREFABS[ent.prefab or ""] == true
            or has_tag(ent, "backpack")
            or has_tag(ent, "portableitem")
            or (
                ent.replica.inventoryitem ~= nil
                or has_component(ent, "inventoryitem")
            )
        )
end

local function is_storage_container(ent)
    return ent ~= nil
        and ent.components ~= nil
        and ent.components.container ~= nil
        and not is_cooking_station(ent)
        and not is_drying_rack(ent)
        and not is_dropped_backpack(ent)
end

local function is_client_storage_container(ent)
    return ent ~= nil
        and ent.replica ~= nil
        and ent.replica.container ~= nil
        and not is_cooking_station(ent)
        and not is_drying_rack(ent)
        and not is_client_dropped_backpack(ent)
end

local function is_client_highlight_target(ent)
    if INCLUDE_STORAGE_CONTAINERS and is_client_storage_container(ent) then
        return true
    end

    if INCLUDE_COOKING_STATIONS and is_cooking_station(ent) then
        return true
    end

    if INCLUDE_DROPPED_BACKPACKS and is_client_dropped_backpack(ent) then
        return true
    end

    if INCLUDE_DRYING_RACKS and is_drying_rack(ent) then
        return true
    end

    return false
end

local function highlight_match(match)
    local found = _G.TheSim:FindEntities(match.x, 0, match.z, RECEIVE_LOOKUP_RADIUS, nil, { "player", "FX", "INLIMBO", "NOCLICK" }) or {}

    for _, ent in ipairs(found) do
        if get_network_id(ent) == match.network_id and is_client_highlight_target(ent) then
            highlight_ent(ent)
            return
        end
    end
end

-- Server -> client: receives the exact containers selected by the server.
AddClientModRPCHandler(MOD_RPC_NAMESPACE, "ReceiveHighlight", function(packed_matches, response_prefab, response_request_id)
    if not accept_highlight_response
        or response_prefab ~= current_highlight_prefab
        or response_request_id ~= current_highlight_request_id then
        debug_log(
            "ReceiveHighlight ignored",
            "response_prefab=", response_prefab or "nil",
            "current_prefab=", current_highlight_prefab or "nil",
            "response_request_id=", response_request_id or "nil",
            "current_request_id=", current_highlight_request_id or "nil"
        )
        return
    end

    unhighlight_all()

    local matches = unpack_matches(packed_matches)
    debug_log(
        "ReceiveHighlight",
        "prefab=", response_prefab,
        "request_id=", response_request_id,
        "count=", #matches,
        "payload=", packed_matches or ""
    )

    for _, match in ipairs(matches) do
        highlight_match(match)
    end
end)

-- --------------------------------------------------------------------------
-- Server-side container scan
-- --------------------------------------------------------------------------
local function item_matches_prefab(item, prefab)
    if item == nil or prefab == nil or prefab == "" then
        return false
    end

    if type(item) == "string" then
        return item == prefab
    end

    if type(item) ~= "table" then
        return false
    end

    return item.prefab == prefab
end

local function container_component_has_prefab(ent, prefab)
    if ent == nil or prefab == nil or prefab == "" then
        return false
    end

    if ent.components == nil or ent.components.container == nil then
        return false
    end

    return ent.components.container:Has(prefab, 1)
end

local function stewer_has_prefab(ent, prefab)
    local stewer = ent ~= nil and ent.components ~= nil and ent.components.stewer or nil
    if stewer == nil or prefab == nil or prefab == "" then
        return false
    end

    if item_matches_prefab(stewer.product, prefab) then
        return true
    end

    if stewer.ingredients ~= nil then
        for key, item in pairs(stewer.ingredients) do
            if item_matches_prefab(key, prefab) or item_matches_prefab(item, prefab) then
                return true
            end
        end
    end

    if stewer.ingredient_prefabs ~= nil then
        for key, ingredient_prefab in pairs(stewer.ingredient_prefabs) do
            if key == prefab or ingredient_prefab == prefab then
                return true
            end
        end
    end

    return false
end

local function dryer_has_prefab(ent, prefab)
    local dryer = ent ~= nil and ent.components ~= nil and ent.components.dryer or nil
    if dryer == nil or prefab == nil or prefab == "" then
        return false
    end

    return item_matches_prefab(dryer.ingredient, prefab)
        or item_matches_prefab(dryer.product, prefab)
        or item_matches_prefab(dryer.item, prefab)
        or item_matches_prefab(dryer.drieditem, prefab)
end

local function entity_has_prefab(ent, prefab)
    if ent == nil or prefab == nil or prefab == "" then
        return false
    end

    if is_cooking_station(ent) then
        return INCLUDE_COOKING_STATIONS
            and (container_component_has_prefab(ent, prefab) or stewer_has_prefab(ent, prefab))
    end

    if is_drying_rack(ent) then
        return INCLUDE_DRYING_RACKS
            and (container_component_has_prefab(ent, prefab) or dryer_has_prefab(ent, prefab))
    end

    if is_dropped_backpack(ent) then
        return INCLUDE_DROPPED_BACKPACKS
            and container_component_has_prefab(ent, prefab)
    end

    return INCLUDE_STORAGE_CONTAINERS
        and is_storage_container(ent)
        and container_component_has_prefab(ent, prefab)
end

local function is_valid_entity(ent)
    return ent ~= nil and ent.IsValid ~= nil and ent:IsValid()
end

local function find_player_by_userid(userid)
    if type(userid) ~= "string" or userid == "" then
        return nil
    end

    -- DST usually exposes UserToPlayer on the server. Use it first when available.
    if _G.UserToPlayer ~= nil then
        local player = _G.UserToPlayer(userid)
        if is_valid_entity(player) then
            return player
        end
    end

    -- Fallback for builds/mod contexts where UserToPlayer is not exported.
    if _G.AllPlayers ~= nil then
        for _, player in ipairs(_G.AllPlayers) do
            if is_valid_entity(player) and player.userid == userid then
                return player
            end
        end
    end

    return nil
end

local function resolve_rpc_player(sender)
    -- In most cases AddModRPCHandler passes the player entity directly.
    if is_valid_entity(sender) and sender.Transform ~= nil then
        return sender, sender.userid
    end

    -- Some multiplayer/client contexts can pass a sender/client-like table instead.
    local userid = nil

    if type(sender) == "string" then
        userid = sender
    elseif sender ~= nil then
        userid = sender.userid or sender.user_id or sender.clientuserid

        if is_valid_entity(sender.inst) and sender.inst.Transform ~= nil then
            return sender.inst, sender.inst.userid or userid
        end
    end

    local player = find_player_by_userid(userid)
    if player ~= nil then
        return player, player.userid or userid
    end

    return nil, userid
end

local function scan_nearby_containers(player, prefab)
    if not is_valid_entity(player) or player.Transform == nil or prefab == nil or prefab == "" then
        debug_log("Scan skipped", "valid_player=", tostring(is_valid_entity(player)), "has_transform=", tostring(player ~= nil and player.Transform ~= nil), "prefab=", prefab or "nil")
        return ""
    end

    local x, y, z = player.Transform:GetWorldPosition()
    debug_log("Scan started", "userid=", player.userid or "nil", "prefab=", prefab, "x=", x, "y=", y, "z=", z, "radius=", SEARCH_RADIUS)

    local entities = _G.TheSim:FindEntities(x, y, z, SEARCH_RADIUS, nil, { "NOBLOCK", "player", "FX", "INLIMBO" }) or {}
    local matches = {}

    for _, ent in ipairs(entities) do
        if is_valid_entity(ent) and ent.Transform ~= nil and entity_has_prefab(ent, prefab) then
            local network_id = get_network_id(ent)
            if network_id ~= nil then
                local ex, _, ez = ent.Transform:GetWorldPosition()
                table.insert(matches, string.format("%.2f_%.2f_%s", ex, ez, network_id))
                if #matches >= MAX_RESULTS then
                    break
                end
            end
        end
    end

    debug_log("Scan finished", "prefab=", prefab, "entities=", #entities, "matches=", #matches)
    return table.concat(matches, ",")
end

-- Client -> server: asks the server to scan real container contents.
AddModRPCHandler(MOD_RPC_NAMESPACE, "RequestHighlight", function(sender, prefab, request_id)
    local player, userid = resolve_rpc_player(sender)
    debug_log(
        "RequestHighlight received",
        "sender_type=", type(sender),
        "userid=", userid or "nil",
        "prefab=", prefab or "nil",
        "request_id=", request_id or "nil"
    )

    if userid == nil or userid == "" then
        debug_log("RequestHighlight aborted: missing userid")
        return
    end

    if type(prefab) ~= "string" then
        prefab = ""
    end

    -- Avoid accepting unexpectedly large RPC payloads.
    if #prefab > 128 then
        prefab = ""
    end

    if type(request_id) ~= "number" then
        debug_log("RequestHighlight aborted: invalid request id")
        return
    end

    local packed_matches = scan_nearby_containers(player, prefab)
    debug_log("RequestHighlight sending", "userid=", userid, "payload=", packed_matches)
    _G.SendModRPCToClient(
        _G.GetClientModRPC(MOD_RPC_NAMESPACE, "ReceiveHighlight"),
        userid,
        packed_matches,
        prefab,
        request_id
    )
end)

-- --------------------------------------------------------------------------
-- Client UI hooks
-- --------------------------------------------------------------------------
local function request_highlight_for_prefab(prefab)
    debug_log("Client request", "prefab=", prefab or "nil")

    if type(prefab) ~= "string" or prefab == "" then
        debug_log("Client request skipped: empty prefab")
        clear_highlights("empty prefab request")
        return
    end

    if accept_highlight_response and current_highlight_prefab == prefab then
        debug_log("Client request skipped: prefab already active", "prefab=", prefab)
        return
    end

    unhighlight_all()
    next_highlight_request_id = next_highlight_request_id + 1
    if next_highlight_request_id > 1000000000 then
        next_highlight_request_id = 1
    end

    accept_highlight_response = true
    current_highlight_prefab = prefab
    current_highlight_request_id = next_highlight_request_id
    _G.SendModRPCToServer(
        _G.GetModRPC(MOD_RPC_NAMESPACE, "RequestHighlight"),
        prefab,
        current_highlight_request_id
    )
end

local function restore_active_item_or_clear(reason)
    if type(active_item_prefab) == "string" and active_item_prefab ~= "" then
        debug_log("Restore active item highlight", "prefab=", active_item_prefab, "reason=", reason or "unspecified")
        request_highlight_for_prefab(active_item_prefab)
    else
        clear_highlights(reason)
    end
end

local function onactiveitem(owner, data)
    debug_log("newactiveitem", "owner=", owner ~= nil and (owner.userid or owner.prefab or "unknown") or "nil", "item=", data ~= nil and data.item ~= nil and (data.item.prefab or "no_prefab") or "nil")

    active_item_prefab = data ~= nil and data.item ~= nil and data.item.prefab or nil

    if focused_ingredient_ui == nil then
        if active_item_prefab ~= nil then
            request_highlight_for_prefab(active_item_prefab)
        else
            clear_highlights("active item cleared")
        end
    else
        debug_log("Active item change deferred while ingredient is focused")
    end
end

local function init_client_player(owner)
    if owner == nil or owner._finder_server_side_inited then
        return
    end

    owner._finder_server_side_inited = true
    debug_log("Init client player", "userid=", owner.userid or "nil", "prefab=", owner.prefab or "nil")
    owner:ListenForEvent("newactiveitem", onactiveitem)
end

if not _G.TheNet:IsDedicated() then
    AddPrefabPostInit("world", function(world)
        world:ListenForEvent("playeractivated", function(_, owner)
            if owner == _G.ThePlayer then
                init_client_player(owner)
            end
        end)
    end)

    local IngredientUI = _G.require("widgets/ingredientui")
    local __IngredientUI_OnGainFocus = IngredientUI.OnGainFocus
    local __IngredientUI_OnLoseFocus = IngredientUI.OnLoseFocus
    local sw_remap

    function IngredientUI:OnGainFocus(...)
        local tex = self.ing and self.ing.texture and self.ing.texture:match("[^/]+$")
        if tex ~= nil then
            tex = tex:gsub("%.tex$", "")
        end

        local owner = self.parent and self.parent.parent and self.parent.parent.owner

        if tex ~= nil and owner ~= nil then
            focused_ingredient_ui = self

            if _G.SaveGameIndex ~= nil and _G.SaveGameIndex.IsModeShipwrecked ~= nil and
                _G.SaveGameIndex:IsModeShipwrecked() and _G.SW_ICONS ~= nil then
                if sw_remap == nil then
                    sw_remap = {}
                    for prefab, icon in pairs(_G.SW_ICONS) do
                        sw_remap[icon] = prefab
                    end
                end

                if sw_remap[tex] ~= nil then
                    tex = sw_remap[tex]
                end
            end

            debug_log("Ingredient focus", "tex=", tex, "owner=", owner.userid or owner.prefab or "unknown")
            request_highlight_for_prefab(tex)
        end

        if __IngredientUI_OnGainFocus ~= nil then
            return __IngredientUI_OnGainFocus(self, ...)
        end
    end

    function IngredientUI:OnLoseFocus(...)
        if focused_ingredient_ui == self then
            focused_ingredient_ui = nil
            debug_log("Ingredient focus cleared")
            restore_active_item_or_clear("ingredient focus lost")
        else
            debug_log("Ingredient focus loss ignored: widget was not active")
        end

        if __IngredientUI_OnLoseFocus ~= nil then
            return __IngredientUI_OnLoseFocus(self, ...)
        end
    end

    local TabGroup = _G.require("widgets/tabgroup")
    local __TabGroup_DeselectAll = TabGroup.DeselectAll

    function TabGroup:DeselectAll(...)
        debug_log("TabGroup DeselectAll")
        if focused_ingredient_ui ~= nil then
            focused_ingredient_ui = nil
            restore_active_item_or_clear("crafting tab deselected")
        end
        return __TabGroup_DeselectAll(self, ...)
    end
end

_G.CONTAINER_FINDER_DEBUG = function()
    if print == nil then
        return
    end

    local message = "[Finder][" .. get_runtime_side() .. "] status"
        .. " version=" .. VERSION
        .. " debug_mode=" .. tostring(DEBUG_MODE)
        .. " radius=" .. tostring(SEARCH_RADIUS)
        .. " storage=" .. tostring(INCLUDE_STORAGE_CONTAINERS)
        .. " cooking=" .. tostring(INCLUDE_COOKING_STATIONS)
        .. " backpacks=" .. tostring(INCLUDE_DROPPED_BACKPACKS)
        .. " drying=" .. tostring(INCLUDE_DRYING_RACKS)
        .. " active_highlights=" .. tostring(#highlit)

    print(message)
end
