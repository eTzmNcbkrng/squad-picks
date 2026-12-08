-- Lists combat-suitable dwarves with melee/ranged potential and weapon skills.
-- Read-only: it changes nothing in your fort.
--
-- Usage:  squad-picks [early|late] [melee|ranged] [all]
--   early   (default) masterwork / great-art dreamers are allowed
--   late    masterwork / great-art dreamers are hidden
--   melee   (default) sort by melee potential within each dream tier
--   ranged  sort by ranged potential within each dream tier
--   all     also show males whose dreams are not on your list (tier "x")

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

-- dream -> {tier, label}; lower tier is better; early=true is early game only
local DREAMS = {
    MASTER_A_SKILL             = {tier=1, label='Skill'},
    BECOME_A_LEGENDARY_WARRIOR = {tier=1, label='Warrior'},
    START_A_FAMILY             = {tier=2, label='Family'},
    CREATE_A_GREAT_WORK_OF_ART = {tier=3, label='Art', early=true},
    CRAFT_A_MASTERWORK         = {tier=3, label='Masterwork', early=true},
}

---------------------------------------------------------------- arguments
local late, sort_ranged, show_all = false, false, false
for _, arg in ipairs({...}) do
    if arg == 'late' then late = true
    elseif arg == 'early' then late = false
    elseif arg == 'ranged' then sort_ranged = true
    elseif arg == 'melee' then sort_ranged = false
    elseif arg == 'all' then show_all = true
    else qerror('usage: squad-picks [early|late] [melee|ranged] [all]') end
end

if not dfhack.world.isFortressMode() or not dfhack.isMapLoaded() then
    qerror('load a fortress first')
end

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
-- {name, direction, short word when high, short word when low}
local FACETS = {
    {'BRAVERY',               1, 'brave',     'cowardly'},
    {'VIOLENT',               1, 'brawler',   'avoids-fights'},
    {'EXCITEMENT_SEEKING',    1, 'thrills',   'cautious'},
    {'PERSEVERANCE',          1, 'stubborn',  'quitter'},
    {'ANXIETY_PROPENSITY',   -1, 'anxious',   'unworried'},
    {'STRESS_VULNERABILITY', -1, 'fragile',   'unshakable'},
}
local VALUES = {
    {'MARTIAL_PROWESS',  1, 'martial',   'anti-martial'},
    {'PEACE',           -1, 'pacifist',  'warlike'},
    {'TRANQUILITY',     -1, 'tranquil',  'restless'},
}

local function temperament(unit)
    local score, notes = 0, {}
    local function add(offset, dir, high, low)
        score = score + offset * dir
        if math.abs(offset) > 10 then
            local sign = (offset > 0) == (dir > 0) and '+' or '-'
            table.insert(notes, sign .. (offset > 0 and high or low))
        end
    end
    local traits = unit.status.current_soul.personality.traits
    for _, f in ipairs(FACETS) do add(traits[f[1]] - 50, f[2], f[3], f[4]) end
    for _, v in ipairs(VALUES) do add(belief(unit, v[1]), v[2], v[3], v[4]) end
    return score, table.concat(notes, ' ')
end

---------------------------------------------------------------- gather
local function best_dream(unit)
    local best
    for _, dream in ipairs(unit.status.current_soul.personality.dreams) do
        local d = DREAMS[df.goal_type[dream.type]]
        if d and not (late and d.early) and (not best or d.tier < best.tier) then
            best = d
        end
    end
    return best
end

local SKILLS = {
    {'Axe', 'AXE'}, {'Swd', 'SWORD'}, {'Mac', 'MACE'}, {'Ham', 'HAMMER'},
    {'Spr', 'SPEAR'}, {'Xbw', 'CROSSBOW'}, {'Fgt', 'MELEE_COMBAT'},
    {'Arc', 'RANGED_COMBAT'}, {'Shd', 'SHIELD'}, {'Arm', 'ARMOR'},
    {'Ddg', 'DODGING'},
}

local list = {}
for _, unit in ipairs(dfhack.units.getCitizens(true)) do
    if dfhack.units.isMale(unit) and dfhack.units.isAdult(unit)
        and unit.status.current_soul
        and not (EXCLUDE.officials and is_official(unit))
        and not (EXCLUDE.nobles and is_noble(unit))
        and not (EXCLUDE.maimed and is_maimed(unit))
        and not (EXCLUDE.hates_combat and hates_combat(unit))
        and not (EXCLUDE.in_squad and unit.military.squad_id > -1)
        and not (EXCLUDE.work_uniform and has_work_uniform(unit))
    then
        local dream = best_dream(unit)
        if dream or show_all then
            local melee, ranged = melee_potential(unit), ranged_potential(unit)
            local score, notes = temperament(unit)
            table.insert(list, {
                unit = unit,
                name = dfhack.translation.translateName(dfhack.units.getVisibleName(unit)),
                tier = dream and dream.tier or 9,
                dream = dream and dream.label or '(other)',
                melee = melee,
                ranged = ranged,
                melee_pct = rating_percent(melee, 350000, 2750000),
                ranged_pct = rating_percent(ranged, 0, 800000),
                score = score,
                notes = notes,
            })
        end
    end
end

if #list == 0 then
    print('No dwarves match. Try "squad-picks all", or relax EXCLUDE in the script.')
    return
end

-- position of each dwarf among everyone listed, 1 = best
local function assign_rank(key, field)
    local order = {table.unpack(list)}
    table.sort(order, function(a, b) return a[key] > b[key] end)
    for i, row in ipairs(order) do
        row[field] = (i > 1 and order[i-1][key] == row[key]) and order[i-1][field] or i
    end
end
assign_rank('melee', 'melee_rank')
assign_rank('ranged', 'ranged_rank')

local key = sort_ranged and 'ranged' or 'melee'
table.sort(list, function(a, b)
    if a.tier ~= b.tier then return a.tier < b.tier end
    if a[key] ~= b[key] then return a[key] > b[key] end
    if a.score ~= b.score then return a.score > b.score end
    return a.unit.id < b.unit.id
end)

---------------------------------------------------------------- print
-- names are CP437 (one byte per character), so pad first, convert last
local function fit(text, width)
    text = text:sub(1, width)
    return text .. (' '):rep(width - #text)
end

local header = ('T %s %s Melee  M# Range  R# Temp'):format(
    fit('Name', 22), fit('Dream', 10))
for _, s in ipairs(SKILLS) do header = header .. (' %3s'):format(s[1]) end
header = header .. ' Sq Notes'

print(('%d candidates (%s game, sorted by %s potential within dream tier)')
    :format(#list, late and 'late' or 'early', key))
print(header)
print(('-'):rep(#header))

local last_tier
for _, row in ipairs(list) do
    if last_tier and row.tier ~= last_tier then print('') end
    last_tier = row.tier
    local line = ('%s %s %s %5d %3d %5d %3d %+4d'):format(
        row.tier == 9 and 'x' or tostring(row.tier),
        dfhack.df2console(fit(row.name, 22)), fit(row.dream, 10),
        row.melee_pct, row.melee_rank, row.ranged_pct, row.ranged_rank, row.score)
    for _, s in ipairs(SKILLS) do
        local level = dfhack.units.getNominalSkill(row.unit, df.job_skill[s[2]])
        line = line .. (' %3s'):format(level > 0 and tostring(level) or '-')
    end
    line = line .. (row.unit.military.squad_id > -1 and '  Y ' or '  - ') .. row.notes
    print(line)
end
