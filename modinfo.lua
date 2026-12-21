name = 'Container Finder'
description = 'Highlights nearby storage containers that contain the selected item. Server-side scan, client-side highlight. Includes configurable range and optional backpack/cooking/drying target support.'
author = 'k0za1ak'
version = '1.6.7'
forumthread = ''
api_version = 10
-- api_version_dst = 10 -- not needed when api_version = 10
priority = 1

dont_starve_compatible = false
reign_of_giants_compatible = false
shipwrecked_compatible = false
dst_compatible = true

-- Server-side mod: the server scans real container contents.
-- Clients must also load the mod so they can send requests and render highlights.
client_only_mod = false
all_clients_require_mod = true
server_filter_tags = { 'finder' }

icon_atlas = 'modicon.xml'
icon = 'modicon.tex'


configuration_options =
{
    {
        name = 'search_radius',
        label = 'Search Range',
        hover = 'How far Container Finder scans around the player.',
        options =
        {
            { description = 'Short', data = 10, hover = 'Scan within 10 world units of the player.' },
            { description = 'Normal', data = 20, hover = 'Scan within 20 world units of the player.' },
            { description = 'Wide', data = 30, hover = 'Scan within 30 world units of the player.' },
            { description = 'Very Wide', data = 40, hover = 'Scan within 40 world units of the player.' },
        },
        default = 20,
    },
    {
        name = 'include_storage_containers',
        label = 'Storage Containers',
        hover = 'Highlight regular storage containers such as chests, ice boxes, and salt boxes.',
        options =
        {
            { description = 'Enabled', data = 'enabled' },
            { description = 'Disabled', data = 'disabled' },
        },
        default = 'enabled',
    },
    {
        name = 'include_cooking_stations',
        label = 'Cooking Stations',
        hover = 'Also highlight cooking stations such as crock pots when they contain the selected ingredient.',
        options =
        {
            { description = 'Disabled', data = 'disabled' },
            { description = 'Enabled', data = 'enabled' },
        },
        default = 'disabled',
    },
    {
        name = 'include_dropped_backpacks',
        label = 'Dropped Backpacks',
        hover = 'Also highlight dropped backpacks and portable bags when they contain the selected item.',
        options =
        {
            { description = 'Disabled', data = 'disabled' },
            { description = 'Enabled', data = 'enabled' },
        },
        default = 'disabled',
    },
    {
        name = 'include_drying_racks',
        label = 'Drying Racks',
        hover = 'Also highlight drying racks when they contain the selected item.',
        options =
        {
            { description = 'Disabled', data = 'disabled' },
            { description = 'Enabled', data = 'enabled' },
        },
        default = 'disabled',
    },
    {
        name = 'debug_mode',
        label = 'Debug Mode',
        hover = 'Choose how Finder reports diagnostic lines while testing.',
        options =
        {
            { description = 'Off', data = 'off', hover = 'Normal mode. No extra debug output.' },
            { description = 'Log', data = 'log', hover = 'Print useful [Finder] lines to client/server logs only.' },
            { description = 'Chat + Log', data = 'announce', hover = 'Print [Finder] lines to logs and also show them in game chat/speech while testing.' },
        },
        default = 'off',
    },
}
