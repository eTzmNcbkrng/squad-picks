-- List combat-suitable dwarves with potential ratings and weapon skills.
--[====[

squad-picks
===========

Tags: fort | military | units

Lists adult male citizens suited to the military, grouped by dream tier, with
melee and ranged effectiveness, potential and combat skills.

Usage::

    squad-picks [early|late] [melee|ranged] [all] [leaders] [officials]

Options::

    early   (default) masterwork and great-art dreamers are allowed
    late    hide dwarves whose best dream is masterwork or great art
    melee   (default) sort by melee potential within each dream tier
    ranged  sort by ranged potential within each dream tier
    all     also list the valued craftsmen who are normally held back
    leaders show the leadership table instead of the fighter table
    officials also list officials, including existing militia captains

Dream tiers::

    1  legendary warrior
    2  master a skill, raise a family
    3  anything else, or no dream

Columns::

    Dream   * means the dream has been achieved
    Eff     DFHack "melee effect." or "ranged effect.": how good he is today
    Pot     innate potential, from attributes (and size for melee)
    #       place by potential among those listed (1 is best)
    Temp    temperament total, higher is more warlike (not a DFHack number)
    Sq      Y if already in a squad

Skill columns are levels, blank if below 1 (including Dabbling)::

    Melee    Axe Swd Mac Ham Spr, Fgt (fighter)
    Ranged   Xbw (crossbow), Arc (archer)
    Unarmed  Wre (wrestler), Bit (biter), Str (striker), Kck (kicker)
    Defence  Shd (shield), Arm (armor), Ddg (dodger)

The leaders table shows melee Eff and Fgt, then Tea (teacher), Tac (military
tactics), Led (leader) and Org (organizer). Existing captains count as
officials; add officials to list them.

For a sortable window with temperament detail, run gui/squad-picks.

On the Prepare Carefully Dwarves tab it lists your starting dwarves, with all filters off.
Excluded dwarves and craftsman protection are set at the top of the script.

]====]

--@ module = true
-- gui/squad-picks uses this file too, so keep both up to date together

local setbelief = reqscript('modtools/set-belief')

---------------------------------------------------------------- settings
local EXCLUDE = {
    officials    = true,
    nobles       = true,
    maimed       = true,
    hates_combat = true,
    in_squad     = false,  -- "Other squads"
    work_uniform = false,  -- "Uniformed": miners, woodcutters, hunters
}

-- Craftsman protection: anyone this good at a protected skill is held back.
-- Levels: 11 = Great, 12 = Master, 13 = High Master, 15 = Legendary
local PROTECT_LEVEL = 15
-- lower bar once he has achieved a masterwork, great art or skill dream
local PROTECT_LEVEL_ACHIEVED = 11
-- mining, wood cutting and pump operating are left out on purpose
local PROTECTED_SKILLS = {
    'CARPENTRY', 'ENGRAVE_STONE', 'MASONRY', 'ANIMALTRAIN', 'TANNER',
    'WEAVING', 'BREWING', 'CLOTHESMAKING', 'COOK', 'PLANT', 'SMELT',
    'EXTRACT_STRAND', 'FORGE_WEAPON', 'FORGE_ARMOR', 'FORGE_FURNITURE',
    'CUTGEM', 'ENCRUSTGEM', 'WOODCRAFT', 'STONECRAFT', 'METALCRAFT',
    'GLASSMAKER', 'LEATHERWORK', 'BONECARVE', 'SIEGECRAFT', 'BOWYER',
    'MECHANICS', 'DRESS_WOUNDS', 'DIAGNOSE', 'SURGERY', 'SET_BONE',
    'SUTURE', 'DYER', 'POTTERY', 'GLAZING', 'PAPERMAKING', 'BOOKBINDING',
    'CUT_STONE', 'CARVE_STONE',
}

-- dream -> {tier, label}; lower tier is better. Dreams not listed are tier 3.
-- early=true means early game only
local DREAMS = {
    BECOME_A_LEGENDARY_WARRIOR  = {tier=1, label='Warrior'},
    MASTER_A_SKILL              = {tier=2, label='Skill', craft=true},
    START_A_FAMILY              = {tier=2, label='Family'},
    CREATE_A_GREAT_WORK_OF_ART  = {tier=3, label='Art', craft=true, early=true},
    CRAFT_A_MASTERWORK          = {tier=3, label='Masterwork', craft=true, early=true},
    STAY_ALIVE                  = {tier=3, label='StayAlive'},
    MAINTAIN_ENTITY_STATUS      = {tier=3, label='KeepStatus'},
    RULE_THE_WORLD              = {tier=3, label='Rule'},
    BRING_PEACE_TO_THE_WORLD    = {tier=3, label='Peace'},
    FALL_IN_LOVE                = {tier=3, label='Love'},
    SEE_THE_GREAT_NATURAL_SITES = {tier=3, label='Sights'},
    IMMORTALITY                 = {tier=3, label='Immortal'},
    MAKE_A_GREAT_DISCOVERY      = {tier=3, label='Discovery'},
    ATTAIN_RANK_IN_SOCIETY      = {tier=3, label='Rank'},
    BATHE_WORLD_IN_CHAOS        = {tier=3, label='Chaos'},
}
local OTHER_DREAM = {tier=3, label='(other)'}
local NO_DREAM = {tier=3, label='(none)'}

---------------------------------------------------------------- DFHack formulas
-- The functions in this section mirror DFHack's plugins/lua/sort.lua
local function rating_percent(val, baseline, range)
    return (math.min(range, val - baseline) * 100) // range
end

local function melee_potential(unit)
    local phys = unit.body.physical_attrs
    local ment = unit.status.current_soul.mental_attrs
    local top = df.skill_rating.Legendary5
    return top * 27000 + top * 9000
        + phys.STRENGTH.max_value * 180 + unit.body.size_info.size_base * 100
        + ment.KINESTHETIC_SENSE.max_value * 50 + phys.ENDURANCE.max_value * 50
        + phys.AGILITY.max_value * 30 + phys.TOUGHNESS.max_value * 20
        + ment.WILLPOWER.max_value * 20 + ment.SPATIAL_SENSE.max_value * 20
end

local function ranged_potential(unit)
    local phys = unit.body.physical_attrs
    local ment = unit.status.current_soul.mental_attrs
    local top = df.skill_rating.Legendary5
    return top * 24000 + top * 8000
        + phys.AGILITY.max_value * 15 + ment.SPATIAL_SENSE.max_value * 15
        + ment.KINESTHETIC_SENSE.max_value * 6 + ment.FOCUS.max_value * 6
end

-- effectiveness: what he can do today, with current attributes and skills
local function phys(unit, name)
    return dfhack.units.getPhysicalAttrValue(unit, df.physical_attribute_type[name])
end

local function ment(unit, name)
    return dfhack.units.getMentalAttrValue(unit, df.mental_attribute_type[name])
end

local function skill_now(unit, name)
    return dfhack.units.getNominalSkill(unit, df.job_skill[name], true)
end

local function melee_effectiveness(unit)
    local best = math.max(skill_now(unit, 'AXE'), skill_now(unit, 'SWORD'),
        skill_now(unit, 'MACE'), skill_now(unit, 'HAMMER'), skill_now(unit, 'SPEAR'))
    return best * 27000 + skill_now(unit, 'MELEE_COMBAT') * 9000
        + phys(unit, 'STRENGTH') * 180 + unit.body.size_info.size_base * 100
        + ment(unit, 'KINESTHETIC_SENSE') * 50 + phys(unit, 'ENDURANCE') * 50
        + phys(unit, 'AGILITY') * 30 + phys(unit, 'TOUGHNESS') * 20
        + ment(unit, 'WILLPOWER') * 20 + ment(unit, 'SPATIAL_SENSE') * 20
end

local function ranged_effectiveness(unit)
    return skill_now(unit, 'CROSSBOW') * 24000 + skill_now(unit, 'RANGED_COMBAT') * 8000
        + phys(unit, 'AGILITY') * 15 + ment(unit, 'SPATIAL_SENSE') * 15
        + ment(unit, 'KINESTHETIC_SENSE') * 6 + ment(unit, 'FOCUS') * 6
end

local STABILITY_TRAITS = {
    ALTRUISM=0.13, ANXIETY_PROPENSITY=-0.06, BRAVERY=0.06, CHEER_PROPENSITY=0.41,
    CURIOUS=-0.06, DISCORD=0.14, DUTIFULNESS=-0.03, EMOTIONALLY_OBSESSIVE=-0.13,
    HUMOR=-0.05, LOVE_PROPENSITY=0.15, PERSEVERANCE=-0.07, POLITENESS=-0.14,
    PRIVACY=0.03, STRESS_VULNERABILITY=-0.20, TOLERANT=-0.11,
}
local STABILITY_VALUES = {
    CRAFTSMANSHIP=-0.01, FAMILY=-0.09, HARMONY=0.05, INDEPENDENCE=0.06,
    KNOWLEDGE=-0.30, LEISURE_TIME=0.24, NATURE=0.27, SKILL=-0.21,
}

local function belief(unit, name)
    return setbelief.getUnitBelief(unit, df.value_type[name])
end

local function hates_combat(unit)
    local traits = unit.status.current_soul.personality.traits
    local score = 0
    for name, weight in pairs(STABILITY_TRAITS) do
        score = score + traits[name] * weight
    end
    for name, weight in pairs(STABILITY_VALUES) do
        score = score + belief(unit, name) * weight
    end
    return rating_percent(score, -40, 80) < 35
end

local function is_official(unit)
    for _, occupation in ipairs(unit.occupations) do
        if occupation.type ~= df.occupation_type.MERCENARY then return true end
    end
    for _, np in ipairs(dfhack.units.getNoblePositions(unit) or {}) do
        if np.position.flags.ELECTED or
            (np.position.mandate_max == 0 and np.position.demand_max == 0)
        then
            return true
        end
    end
    return false
end

local function is_noble(unit)
    for _, np in ipairs(dfhack.units.getNoblePositions(unit) or {}) do
        if not np.position.flags.ELECTED and
            (np.position.mandate_max > 0 or np.position.demand_max > 0)
        then
            return true
        end
    end
    return false
end

local function is_maimed(unit)
    return not unit.flags2.vision_good or
        unit.status2.limbs_grasp_count < 2 or
        unit.status2.limbs_stand_count == 0
end

local function has_work_uniform(unit)
    local labors = unit.status.labors
    return labors[df.unit_labor.MINE] or labors[df.unit_labor.CUTWOOD]
        or labors[df.unit_labor.HUNT]
end

---------------------------------------------------------------- temperament
-- A rough guide of my own, NOT a DFHack or game formula.
-- {label, personality facet or value, direction (1 good, -1 bad for combat)}
-- All nine are weighted equally in Temp.
local FACETS = {
    {'Bravery',            'BRAVERY',               1},
    {'Readiness to brawl', 'VIOLENT',               1},
    {'Excitement seeking', 'EXCITEMENT_SEEKING',    1},
    {'Perseverance',       'PERSEVERANCE',          1},
    {'Calm',               'ANXIETY_PROPENSITY',   -1},
    {'Stress resistance',  'STRESS_VULNERABILITY', -1},
}
local VALUES = {
    {'Values martial skill', 'MARTIAL_PROWESS',  1},
    {'Accepts war',          'PEACE',           -1},
    {'Restlessness',         'TRANQUILITY',     -1},
}
TRAIT_LABELS = {}
for _, columns in ipairs({FACETS, VALUES}) do
    for _, c in ipairs(columns) do table.insert(TRAIT_LABELS, c[1]) end
end

-- -50..50 offset to a mark from --- to +++ (same bands the game describes)
local function mark(offset)
    local size = math.abs(offset)
    local steps = size > 40 and 3 or size > 25 and 2 or size > 10 and 1 or 0
    return (offset > 0 and '+' or '-'):rep(steps)
end

-- returns the total score and one mark per column; + always favours combat
local function temperament(unit)
    local score, marks = 0, {}
    local function add(offset)
        score = score + offset
        table.insert(marks, mark(offset))
    end
    local traits = unit.status.current_soul.personality.traits
    for _, f in ipairs(FACETS) do add((traits[f[2]] - 50) * f[3]) end
    for _, v in ipairs(VALUES) do add(belief(unit, v[2]) * v[3]) end
    return score, marks
end

---------------------------------------------------------------- gather
-- best tier wins; also reports whether any craft dream has been achieved
local function read_dreams(unit)
    local best, best_done, craft_done = nil, false, false
    for _, dream in ipairs(unit.status.current_soul.personality.dreams) do
        local d = DREAMS[df.goal_type[dream.type]] or OTHER_DREAM
        local done = dream.flags.accomplished
        if d.craft and done then craft_done = true end
        -- on equal tiers, a dream that is not early-game-only wins
        if not best or d.tier < best.tier
            or (d.tier == best.tier and best.early and not d.early)
        then
            best, best_done = d, done
        end
    end
    return best or NO_DREAM, best_done, craft_done
end

-- returns "Armorsmith 17" style text if this dwarf is too valuable to risk
local function protected_craft(unit, craft_done)
    local limit = craft_done and PROTECT_LEVEL_ACHIEVED or PROTECT_LEVEL
    local top_name, top_level
    for _, name in ipairs(PROTECTED_SKILLS) do
        local id = df.job_skill[name]
        local level = dfhack.units.getNominalSkill(unit, id)
        if level >= limit and (not top_level or level > top_level) then
            top_name, top_level = df.job_skill.attrs[id].caption_noun, level
        end
    end
    if top_name then
        return ('%s %d%s'):format(top_name, top_level,
            craft_done and ', dream achieved' or '')
    end
end

-- {short heading, skill, long name}
SKILLS = {
    {'Axe', 'AXE', 'Axe'}, {'Swd', 'SWORD', 'Sword'}, {'Mac', 'MACE', 'Mace'},
    {'Ham', 'HAMMER', 'Hammer'}, {'Spr', 'SPEAR', 'Spear'},
    {'Fgt', 'MELEE_COMBAT', 'Fighter'},
    {'Xbw', 'CROSSBOW', 'Crossbow'}, {'Arc', 'RANGED_COMBAT', 'Archer'},
    {'Wre', 'WRESTLING', 'Wrestler'}, {'Bit', 'BITE', 'Biter'},
    {'Str', 'GRASP_STRIKE', 'Striker'}, {'Kck', 'STANCE_STRIKE', 'Kicker'},
    {'Shd', 'SHIELD', 'Shield user'}, {'Arm', 'ARMOR', 'Armor user'},
    {'Ddg', 'DODGING', 'Dodger'},
}

LEADER_SKILLS = {
    {'Tea', 'TEACHING', 'Teacher'}, {'Tac', 'MILITARY_TACTICS', 'Tactics'},
    {'Led', 'LEADERSHIP', 'Leader'}, {'Org', 'ORGANIZATION', 'Organizer'},
}

local function level_cell(level)
    return (' %3s'):format(level > 0 and tostring(level) or '')
end

-- column groups; first/last are positions in SKILLS
local GROUPS = {
    {title='Melee',   rating='melee',  first=1,  last=6},
    {title='Ranged',  rating='ranged', first=7,  last=8},
    {title='Unarmed',                  first=9,  last=12},
    {title='Defence',                  first=13, last=15},
}

-- the two heading lines over the grouped columns
function group_headings(show_rank, leaders)
    if leaders then
        local columns = ' | Eff Fgt |'
        for _, s in ipairs(LEADER_SKILLS) do columns = columns .. ' ' .. s[1] end
        return ' | Combat  | Leadership     ', columns
    end
    local titles, columns = '', ''
    for _, g in ipairs(GROUPS) do
        local cols = ''
        if g.rating then
            cols = ' Eff Pot' .. (show_rank and '   #' or '')
        end
        for i = g.first, g.last do cols = cols .. (' %3s'):format(SKILLS[i][1]) end
        titles = titles .. ' | ' .. g.title .. (' '):rep(#cols - #g.title - 1)
        columns = columns .. ' |' .. cols
    end
    return titles, columns
end

function group_cells(row, show_rank, leaders)
    if leaders then
        local line = (' | %3d'):format(row.melee_eff) .. level_cell(row.skills[6]) .. ' |'
        for _, level in ipairs(row.leader) do line = line .. level_cell(level) end
        return line
    end
    local line = ''
    for _, g in ipairs(GROUPS) do
        line = line .. ' |'
        if g.rating then
            line = line .. (' %3d %3d'):format(
                row[g.rating .. '_eff'], row[g.rating .. '_pct'])
            if show_rank then
                line = line .. (' %3d'):format(row[g.rating .. '_rank'])
            end
        end
        for i = g.first, g.last do
            local level = row.skills[i]
            line = line .. (' %3s'):format(level > 0 and tostring(level) or '')
        end
    end
    return line
end

-- position of each dwarf among everyone listed, 1 = best
local function assign_rank(list, key, field)
    local order = {table.unpack(list)}
    table.sort(order, function(a, b) return a[key] > b[key] end)
    for i, row in ipairs(order) do
        row[field] = (i > 1 and order[i-1][key] == row[key]) and order[i-1][field] or i
    end
end

-- opts: late, show_all, exclude (table like EXCLUDE). Returns list, held.
-- starting dwarves on the Prepare Carefully screen are units, but not citizens yet
function candidates()
    local scr = dfhack.gui.getDFViewscreen()
    if dfhack.gui.matchFocusString('setupdwarfgame/Dwarves', scr) then
        local units = {}
        for _, unit in ipairs(scr.s_unit) do table.insert(units, unit) end
        return units, true
    end
    return dfhack.units.getCitizens(true), false
end

function gather(opts)
    local units, embark = candidates()
    local exclude = embark and {} or opts.exclude or EXCLUDE
    local show_all = embark or opts.show_all
    local list, held = {}, {}
    for _, unit in ipairs(units) do
        if (opts.women or dfhack.units.isMale(unit)) and dfhack.units.isAdult(unit)
            and unit.status.current_soul
            and not (exclude.officials and is_official(unit))
            and not (exclude.nobles and is_noble(unit))
            and not (exclude.maimed and is_maimed(unit))
            and not (exclude.hates_combat and hates_combat(unit))
            and not (exclude.in_squad and unit.military.squad_id > -1)
            and not (exclude.work_uniform and has_work_uniform(unit))
        then
            local dream, done, craft_done = read_dreams(unit)
            local craft = protected_craft(unit, craft_done)
            local name = dfhack.translation.translateName(dfhack.units.getVisibleName(unit))
            if opts.late and dream.early then
                -- late game: not wanted
            elseif craft and not show_all then
                table.insert(held, {name=name, reason=craft})
            else
                local melee, ranged = melee_potential(unit), ranged_potential(unit)
                local score, marks = temperament(unit)
                local skills = {}
                for i, sk in ipairs(SKILLS) do
                    skills[i] = dfhack.units.getNominalSkill(unit, df.job_skill[sk[2]])
                end
                local leader = {}
                for i, sk in ipairs(LEADER_SKILLS) do
                    leader[i] = dfhack.units.getNominalSkill(unit, df.job_skill[sk[2]])
                end
                table.insert(list, {
                    leader = leader,
                    unit = unit,
                    name = name,
                    tier = dream.tier,
                    dream = dream.label .. (done and '*' or ''),
                    melee = melee,
                    melee_eff = rating_percent(melee_effectiveness(unit), 350000, 2750000),
                    ranged_eff = rating_percent(ranged_effectiveness(unit), 0, 800000),
                    ranged = ranged,
                    melee_pct = rating_percent(melee, 720000, 2380000),
                    ranged_pct = rating_percent(ranged, 640000, 160000),
                    score = score,
                    marks = marks,
                    skills = skills,
                    keep = craft,
                })
            end
        end
    end
    assign_rank(list, 'melee', 'melee_rank')
    assign_rank(list, 'ranged', 'ranged_rank')
    return list, held
end

function sort_by_tier(list, key)
    table.sort(list, function(a, b)
        if a.tier ~= b.tier then return a.tier < b.tier end
        if a[key] ~= b[key] then return a[key] > b[key] end
        if a.score ~= b.score then return a.score > b.score end
        return a.unit.id < b.unit.id
    end)
end

if dfhack_flags.module then return end

---------------------------------------------------------------- console output
local late, sort_ranged, show_all, leaders = false, false, false, false
local exclude = {}
for k, v in pairs(EXCLUDE) do exclude[k] = v end
for _, arg in ipairs({...}) do
    if arg == 'late' then late = true
    elseif arg == 'early' then late = false
    elseif arg == 'ranged' then sort_ranged = true
    elseif arg == 'melee' then sort_ranged = false
    elseif arg == 'all' then show_all = true
    elseif arg == 'leaders' then leaders = true
    elseif arg == 'officials' then exclude.officials = false
    else qerror('usage: squad-picks [early|late] [melee|ranged] [all] [leaders] [officials]') end
end

local _, on_embark = candidates()
if not on_embark and (not dfhack.world.isFortressMode() or not dfhack.isMapLoaded()) then
    qerror('load a fortress or open the Prepare Carefully Dwarves tab first')
end

local list, held = gather{late=late, show_all=show_all, exclude=exclude}

local function print_held()
    if #held == 0 then return end
    print('')
    print('Held back as valued craftsmen:')
    for _, h in ipairs(held) do
        print(('  %s  (%s)'):format(dfhack.df2console(h.name), dfhack.df2console(h.reason)))
    end
end

if #list == 0 then
    print('No dwarves match. Try relaxing EXCLUDE in the script.')
    print_held()
    return
end

local key = sort_ranged and 'ranged' or 'melee'
sort_by_tier(list, key)

-- names are CP437 (one byte per character), so pad first, convert last
local function fit(text, width)
    text = text:sub(1, width)
    return text .. (' '):rep(width - #text)
end

local titles, columns = group_headings(true, leaders)
local left = ('T %s %s'):format(fit('Name', 20), fit('Dream', 11))
local header = left .. columns .. ' | Temp Sq'
titles = (' '):rep(#left) .. titles .. ' |'

print(('%d candidates (%s game, sorted by %s potential within dream tier)')
    :format(#list, late and 'late' or 'early', key))
print('')
print(titles)
print(header)
print(('-'):rep(#header))

local last_tier
for _, row in ipairs(list) do
    if last_tier and row.tier ~= last_tier then print('') end
    last_tier = row.tier
    local line = ('%d %s %s'):format(row.tier,
        dfhack.df2console(fit(row.name, 20)), fit(row.dream, 11))
        .. group_cells(row, true, leaders)
        .. (' | %+4d  %s'):format(row.score,
            row.unit.military.squad_id > -1 and 'Y' or '-')
    if row.keep then
        line = line .. ' [KEEP: ' .. dfhack.df2console(row.keep) .. ']'
    end
    print(line)
end
print_held()
