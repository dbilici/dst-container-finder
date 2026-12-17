local function noop() end

local modinfo = {}
setfenv(assert(loadfile("modinfo.lua")), modinfo)()
local range_setting
for _, setting in ipairs(modinfo.configuration_options) do
    if setting.name == "search_radius" then range_setting = setting end
end
assert(range_setting and range_setting.default == 20)
local expected_radii = { 10, 20, 30, 40 }
assert(#range_setting.options == #expected_radii)
for index, radius in ipairs(expected_radii) do
    local option = range_setting.options[index]
    assert(option.data == radius, "search radius changed")
    assert(option.hover:find(radius .. " world units", 1, true), "tooltip must label the existing radius accurately")
end

local Highlight = { ApplyColour = noop }

function Highlight:Highlight()
    self.active = true
end

function Highlight:UnHighlight()
    self.active = false
end

local modules = {
    ["components/highlight"] = Highlight,
    ["widgets/ingredientui"] = {},
    ["widgets/tabgroup"] = { DeselectAll = noop },
}

local function backpack(guid, network_id, has_rocks)
    local bag = {
        GUID = guid,
        prefab = "backpack",
        AnimState = {},
        components = {
            container = { Has = function(_, prefab) return has_rocks and prefab == "rocks" end },
        },
        replica = { container = {} },
        Transform = { GetWorldPosition = function() return 1, 0, 1 end },
    }
    if network_id ~= nil then
        bag.Network = { GetNetworkID = function() return network_id end }
    end

    function bag:IsValid() return true end

    function bag:AddComponent(name)
        assert(name == "highlight")
        self.components.highlight = setmetatable({}, { __index = Highlight })
    end

    return bag
end

-- The client entities have different local GUIDs and no authoritative contents.
local server_match = backpack(101, "18446744073709551600", true)
local server_neighbor = backpack(102, "18446744073709551601", false)
local server_local_only = backpack(103, nil, true)
local client_match = backpack(201, "18446744073709551600", nil)
local client_neighbor = backpack(202, "18446744073709551601", nil)
local client_local_only = backpack(203, nil, nil)
local server_entities = { server_neighbor, server_match, server_local_only }
local client_entities = { client_neighbor, client_match, client_local_only }

local player = {
    userid = "test-player",
    IsValid = function() return true end,
    Transform = { GetWorldPosition = function() return 0, 0, 0 end },
}
local request, receive, last_response, on_active_item

function player:ListenForEvent(event, callback)
    assert(event == "newactiveitem")
    on_active_item = callback
end

GLOBAL = setmetatable({
    ThePlayer = player,
    TheNet = { IsDedicated = function() return false end },
    TheSim = {
        GetGameID = function() return "DST" end,
        FindEntities = function(_, x, _, z, radius)
            if radius == 0.5 then
                assert(x == 1 and z == 1)
                return client_entities
            end
            assert(radius == 20, "default search radius must stay at 20 world units")
            return server_entities
        end,
    },
    require = function(name) return assert(modules[name], name) end,
    GetModRPC = noop,
    GetClientModRPC = noop,
    SendModRPCToServer = function(_, prefab, request_id)
        request(player, prefab, request_id)
    end,
    SendModRPCToClient = function(_, userid, payload, prefab, request_id)
        assert(userid == player.userid)
        last_response = { payload, prefab, request_id }
        receive(unpack(last_response))
    end,
}, { __index = _G })

function GetModConfigData(name)
    if name == "include_dropped_backpacks" then return true end
    return nil
end

function AddModRPCHandler(_, _, handler) request = handler end
function AddClientModRPCHandler(_, _, handler) receive = handler end

function AddPrefabPostInit(prefab, init)
    assert(prefab == "world")
    init({ ListenForEvent = function(_, event, callback)
        assert(event == "playeractivated")
        callback(nil, player)
    end })
end

dofile("modmain.lua")

on_active_item(player, { item = { prefab = "rocks" } })
assert(client_match.components.highlight.active, "the matching network entity should be highlighted")
assert(client_neighbor.components.highlight == nil, "an overlapping non-matching backpack must not be highlighted")
assert(client_local_only.components.highlight == nil, "an entity without a network ID must not be guessed")

on_active_item(player, {})
assert(not client_match.components.highlight.active, "dropping the active item should clear the highlight")
receive(unpack(last_response))
assert(not client_match.components.highlight.active, "a delayed response must not restore a cleared highlight")

-- The actual match can disappear before the reply reaches this client.
client_entities = { client_neighbor, client_local_only }
on_active_item(player, { item = { prefab = "rocks" } })
assert(client_neighbor.components.highlight == nil, "a missing match must not highlight its neighbor")

-- Lua's default tostring rounds these two distinct numeric IDs identically.
on_active_item(player, {})
local function numeric_match_id() return 9007199254740990 end
local function numeric_neighbor_id() return 9007199254740991 end
server_match.Network.GetNetworkID = numeric_match_id
client_match.Network.GetNetworkID = numeric_match_id
server_neighbor.Network.GetNetworkID = numeric_neighbor_id
client_neighbor.Network.GetNetworkID = numeric_neighbor_id
client_entities = { client_neighbor, client_match }
on_active_item(player, { item = { prefab = "rocks" } })
assert(client_match.components.highlight.active, "the matching numeric network ID should be highlighted")
assert(client_neighbor.components.highlight == nil, "distinct numeric IDs must not collide during serialization")

print("highlight_spec: OK")
