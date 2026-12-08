-- Sortable window of combat-suitable dwarves.
--[====[

gui/squad-picks
===============

Tags: fort | military | units

A window version of squad-picks.

Usage::

    gui/squad-picks

Press v to switch between the fighter and leader tables.

Click a dwarf, or use the arrow keys, to see dream and temperament below the
list. Double click or press z to move the map to him. The hotkeys are shown in
the window. Settings for craftsman protection are in squad-picks.lua.

In the list, columns are grouped as in squad-picks (see man squad-picks): Eff
is current effectiveness, Pot is potential. Tmp is the temperament total and Sq
is Y if he is in a squad.

In the fighter table, the higher of the melee and ranged Pot is highlighted.
Neither is highlighted when they are equal.

]====]

local gui = require('gui')
local widgets = require('gui.widgets')
local picks = reqscript('squad-picks')

local function tier_then(field)
    return function(rows) picks.sort_by_tier(rows, field) end
end

local function highest(get)
    return function(rows)
        table.sort(rows, function(a, b)
            local x, y = get(a), get(b)
            if x ~= y then return x > y end
            if a.melee ~= b.melee then return a.melee > b.melee end
            return a.unit.id < b.unit.id
        end)
    end
end

local SORTS = {
    {label='Tier, then melee',  fn=tier_then('melee')},
    {label='Tier, then ranged', fn=tier_then('ranged')},
    {label='Melee effectiveness',  fn=highest(function(r) return r.melee_eff end)},
    {label='Ranged effectiveness', fn=highest(function(r) return r.ranged_eff end)},
    {label='Melee potential',   fn=highest(function(r) return r.melee end)},
    {label='Ranged potential',  fn=highest(function(r) return r.ranged end)},
    {label='Temperament',       fn=highest(function(r) return r.score end)},
    {label='Name', fn=function(rows)
        table.sort(rows, function(a, b)
            if a.name ~= b.name then return a.name < b.name end
            return a.unit.id < b.unit.id
        end)
    end},
}
for i, skill in ipairs(picks.SKILLS) do
    table.insert(SORTS, {label=skill[3] .. ' skill',
        fn=highest(function(r) return r.skills[i] end)})
end

for i, skill in ipairs(picks.LEADER_SKILLS) do
    table.insert(SORTS, {label=skill[3] .. ' skill',
        fn=highest(function(r) return r.leader[i] end)})
end

local function fit(text, width)
    text = text:sub(1, width)
    return text .. (' '):rep(width - #text)
end

local LEFT_WIDTH = #('T ' .. fit('Name', 20) .. ' ' .. fit('Dream', 11))

local function header_text(leaders)
    local titles, columns = picks.group_headings(false, leaders)
    return (' '):rep(LEFT_WIDTH) .. titles .. ' |',
        ('T %s %s'):format(fit('Name', 20), fit('Dream', 11)) .. columns .. ' |  Tmp Sq'
end

local BETTER_PEN = {fg=COLOR_BLACK, bg=COLOR_LIGHTGREEN}

-- where the melee and ranged Pot cells start within group_cells()
local _, COLUMNS = picks.group_headings(false, false)
local MELEE_POT = COLUMNS:find('Pot', 1, true)
local RANGED_POT = COLUMNS:find('Pot', MELEE_POT + 1, true)

local function row_text(row, leaders)
    local left = ('%d %s %s'):format(row.tier, fit(row.name, 20), fit(row.dream, 11))
    local cells = picks.group_cells(row, false, leaders)
    local right = (' | %+4d  %s'):format(row.score,
        row.unit.military.squad_id > -1 and 'Y' or ' ')
    if leaders or row.melee_pct == row.ranged_pct then
        return left .. cells .. right
    end
    local pos = row.melee_pct > row.ranged_pct and MELEE_POT or RANGED_POT
    return {
        left .. cells:sub(1, pos - 1),
        {text=cells:sub(pos, pos + 2), pen=BETTER_PEN},
        cells:sub(pos + 3) .. right,
    }
end

---------------------------------------------------------------- window
SquadPicks = defclass(SquadPicks, widgets.Window)
SquadPicks.ATTRS{
    frame_title='Squad picks',
    frame={w=134, h=44},
    resizable=true,
    resize_min={w=104, h=30},
}

function SquadPicks:init()
    local function changed() self:reload() end
    local function resort() self:show_rows() end

    local sort_options = {}
    for i, s in ipairs(SORTS) do sort_options[i] = {label=s.label, value=i} end

    local function filter(view_id, key, label, frame, excluded)
        return widgets.CycleHotkeyLabel{
            view_id=view_id, frame=frame, key=key, label=label,
            options={
                {label='Exclude', value=true, pen=COLOR_LIGHTRED},
                {label='Include', value=false, pen=COLOR_GREEN},
            },
            initial_option=excluded,
            on_change=changed,
        }
    end

    local titles, columns = header_text(false)

    self:addviews{
        widgets.CycleHotkeyLabel{
            view_id='sort', frame={t=0, l=0, w=44},
            key='CUSTOM_S', key_back='CUSTOM_SHIFT_S', label='Sort',
            options=sort_options, on_change=resort,
        },
        widgets.CycleHotkeyLabel{
            view_id='view', frame={t=0, l=90, w=30}, key='CUSTOM_V', label='View',
            options={{label='Fighters', value=false}, {label='Leaders', value=true}},
            on_change=resort,
        },
        widgets.EditField{
            view_id='search', frame={t=0, l=48, w=40},
            key='CUSTOM_ALT_S', label_text='Search: ', on_change=resort,
        },
        widgets.CycleHotkeyLabel{
            view_id='late', frame={t=1, l=0, w=30}, key='CUSTOM_L', label='Game',
            options={{label='Early', value=false}, {label='Late', value=true}},
            on_change=changed,
        },
        widgets.ToggleHotkeyLabel{
            view_id='show_all', frame={t=2, l=0, w=30}, key='CUSTOM_H',
            label='Show craftsmen', initial_option=false, on_change=changed,
        },
        filter('officials', 'CUSTOM_O', 'Officials', {t=1, l=32, w=30}, true),
        filter('nobles', 'CUSTOM_N', 'Nobility', {t=2, l=32, w=30}, true),
        filter('maimed', 'CUSTOM_M', 'Maimed', {t=3, l=32, w=30}, true),
        filter('hates_combat', 'CUSTOM_C', 'Hates combat', {t=1, l=64, w=32}, true),
        filter('in_squad', 'CUSTOM_Q', 'In a squad', {t=2, l=64, w=32}, false),
        filter('work_uniform', 'CUSTOM_W', 'Work uniform', {t=3, l=64, w=32}, false),
        widgets.ToggleHotkeyLabel{
            view_id='women', frame={t=1, l=98, w=22}, key='CUSTOM_F',
            label='Women', initial_option=false, on_change=changed,
        },
        widgets.Label{view_id='count', frame={t=3, l=0, w=30}, text=''},
        widgets.Label{view_id='titles', frame={t=4, l=0, r=0}, text=titles, text_pen=COLOR_WHITE},
        widgets.Label{view_id='columns', frame={t=5, l=0, r=0}, text=columns, text_pen=COLOR_YELLOW},
        widgets.List{
            view_id='list', frame={t=6, l=0, r=0, b=9},
            on_select=function(_, choice) self:show_detail(choice) end,
            on_double_click=function() self:zoom() end,
        },
        widgets.Label{view_id='detail', frame={b=2, l=0, r=0, h=6}, text=''},
        widgets.HotkeyLabel{
            frame={b=0, l=0, w=24}, key='CUSTOM_Z', label='Zoom to dwarf',
            on_activate=function() self:zoom() end,
        },
        widgets.HotkeyLabel{
            frame={b=0, l=28, w=16}, key='CUSTOM_R', label='Refresh',
            on_activate=changed,
        },
    }
    self:reload()
end

-- read the fort again, using the current filters
function SquadPicks:reload()
    local v = self.subviews
    local exclude = {}
    for _, name in ipairs{'officials', 'nobles', 'maimed', 'hates_combat',
                          'in_squad', 'work_uniform'} do
        exclude[name] = v[name]:getOptionValue()
    end
    self.rows, self.held = picks.gather{
        late=v.late:getOptionValue(),
        show_all=v.show_all:getOptionValue(),
        women=v.women:getOptionValue(),
        exclude=exclude,
    }
    self:show_rows()
end

-- apply sort and search, keeping the same dwarf selected if possible
function SquadPicks:show_rows()
    local list = self.subviews.list
    local _, current = list:getSelected()
    local current_id = current and current.row.unit.id

    SORTS[self.subviews.sort:getOptionValue()].fn(self.rows)
    local needle = dfhack.toSearchNormalized(self.subviews.search.text)
    local choices, selected = {}, 1
    local leaders = self.subviews.view:getOptionValue()
    local titles, columns = header_text(leaders)
    self.subviews.titles:setText(titles)
    self.subviews.columns:setText(columns)
    for _, row in ipairs(self.rows) do
        if dfhack.toSearchNormalized(row.name):find(needle, 1, true) then
            table.insert(choices, {text=row_text(row, leaders), row=row})
            if row.unit.id == current_id then selected = #choices end
        end
    end
    self.subviews.count:setText(('%d shown, %d held back'):format(#choices, #self.held))
    list:setChoices(choices, selected)
    local _, choice = list:getSelected()
    self:show_detail(choice)
end

function SquadPicks:show_detail(choice)
    local detail = self.subviews.detail
    if not detail then return end
    if not choice then
        detail:setText('No dwarves match these filters.')
        return
    end
    local row = choice.row
    local squad = row.unit.military.squad_id
    local text = {
        {text=row.name, pen=COLOR_WHITE},
        ('   Dream: %s   Melee #%d   Ranged #%d'):format(
            row.dream, row.melee_rank, row.ranged_rank),
        NEWLINE,
        'Squad: ' .. (squad > -1 and dfhack.military.getSquadName(squad) or 'none'),
    }
    if row.keep then
        table.insert(text, {text='   Valued craftsman: ' .. row.keep, pen=COLOR_LIGHTRED})
    end
    -- nine traits in three lines of three
    for i, label in ipairs(picks.TRAIT_LABELS) do
        if i % 3 == 1 then table.insert(text, NEWLINE) end
        local mark = row.marks[i]
        local pen = COLOR_GREY
        if mark:sub(1, 1) == '+' then pen = COLOR_GREEN
        elseif mark:sub(1, 1) == '-' then pen = COLOR_LIGHTRED end
        table.insert(text, {text=fit(label, 21) .. fit(mark, 10), pen=pen})
    end
    detail:setText(text)
end

function SquadPicks:zoom()
    local _, choice = self.subviews.list:getSelected()
    if not choice then return end
    local x, y, z = dfhack.units.getPosition(choice.row.unit)
    if x then dfhack.gui.revealInDwarfmodeMap(x, y, z, true, true) end
end

SquadPicksScreen = defclass(SquadPicksScreen, gui.ZScreen)
SquadPicksScreen.ATTRS{focus_path='squad-picks'}

function SquadPicksScreen:init()
    self:addviews{SquadPicks{}}
end

function SquadPicksScreen:onDismiss()
    view = nil
end

local _, on_embark = picks.candidates()
if not on_embark and (not dfhack.isMapLoaded() or not dfhack.world.isFortressMode()) then
    qerror('gui/squad-picks requires a fort map or the Prepare Carefully screen')
end

view = view and view:raise() or SquadPicksScreen{}:show()
