-- Prepared Old Center occupation: no player coordinates, save, ledger, or mission access.
-- Original rules and sample cases: gsa-spec at 3ec96dc625d52d1d200b89d0eb7a32114886d7b8.
local zero = 'landmark_old_center_zero_stone'
local clock = 'landmark_old_center_clock_tower'
local port = 'landmark_port_customs_pillar'
local entries = {[zero] = 'geopedia_landmark_zero_stone', [clock] = 'geopedia_landmark_clock_tower'}
local marks = {
    [zero] = {en = 'Zero Stone of São Datum', pt = 'Marco Zero de São Datum'},
    [clock] = {en = 'Old Commerce Clock Bench', pt = 'Referência do Relógio do Comércio'},
    [port] = {en = 'Customs Wharf Pillar', pt = 'Pilar da Alfândega do Porto'},
}

-- Never derive an input from a player position or grant the quoted result.
local prepared = {
    short = {'below-hold-at-center', zero, 0, 0, 0, 4.99},
    first = {'first-at-exact-hold', zero, 0, 0, 0, 5},
    edge = {'inclusive-horizontal-radius', zero, 4, 0, 93, 5},
    outside = {'outside-horizontal-radius', zero, 3, 2.65, 0, 5},
    blocked = {'blocked-before-geometry', zero, 5, 0, 0, 1, true},
    locked = {'locked-before-blocked', port, 0, 0, 0, 5, true},
    stepaway = {'rejected-before-duplicate', zero, 4.1, 0, 0, 5, false, zero},
    repeatvisit = {'eligible-reload-repeat', zero, 0, 0, 0, 5, false, zero},
    other = {'other-active-mark-after-reload', clock, 0, 0, 0, 5, false, zero},
}

local function evaluate(id, e, n, seconds, blocked, prior)
    local radius = math.sqrt(e * e + n * n)
    local entry = entries[id]
    if not entry then return radius, false, false, 0, 'collectible.region_locked_until_expansion' end
    if blocked then return radius, false, false, 0, 'collectible.area_temporarily_blocked' end
    if radius > 4 then return radius, false, false, 0, 'collectible.landmark.too_far' end
    if seconds + 1e-9 < 5 then return radius, false, false, 0, 'collectible.landmark.occupation_too_short' end
    if prior == id then return radius, true, true, 0, 'collectible.already_claimed' end
    return radius, true, false, 25, nil, entry
end

-- This returns results for prepared scenarios only. No function here awards
-- Coords, accesses real progression, or records that an occupation occurred.
GSA.landmarkDrill = {
    read = function(alias)
        local c = prepared[alias]
        if not c then return nil end
        local radius, eligible, duplicate, reward, reason, entry = evaluate(c[2], c[3], c[4], c[6], c[7], c[8])
        return {
            id = c[1], landmark_id = c[2], offset_enu_m = {c[3], c[4], c[5]},
            occupation_s = c[6], blocked = c[7] == true, previously_occupied = c[8] and {c[8]} or {},
            radius_m = radius, eligible = eligible, duplicate = duplicate, reward_coords = reward,
            reason = reason, unlocked_entry = entry,
        }
    end,
}

local locales = {en = 'en', ['en-us'] = 'en', pt = 'pt', ['pt-br'] = 'pt'}
local help = '/gsalandmarkdrill <short|first|edge|outside|blocked|locked|stepaway|repeatvisit|other> [en|pt]'
local replies = {
    en = {
        ['collectible.region_locked_until_expansion'] = 'Not available in the original MVP.',
        ['collectible.area_temporarily_blocked'] = 'The site is temporarily blocked.',
        ['collectible.landmark.too_far'] = 'Too far: the horizontal limit is 4 m.',
        ['collectible.landmark.occupation_too_short'] = 'Too short: an eligible hold lasts 5 s.',
        ['collectible.already_claimed'] = 'Previously occupied: no second payout after reload.',
        awarded = 'The original would unlock its history and award 25 Coords once.',
        practice = 'Prepared practice only. No site occupied, progress saved or Coords awarded.',
        measure = '%s | horizontal distance %.4f m | hold %.2f s',
        height = 'Height is not part of this horizontal distance test.',
    },
    pt = {
        ['collectible.region_locked_until_expansion'] = 'Indisponível no MVP original.',
        ['collectible.area_temporarily_blocked'] = 'O local está temporariamente bloqueado.',
        ['collectible.landmark.too_far'] = 'Distância excessiva: o limite horizontal é 4 m.',
        ['collectible.landmark.occupation_too_short'] = 'Tempo insuficiente: a ocupação exige 5 s.',
        ['collectible.already_claimed'] = 'Marco já ocupado: reabrir o jogo não repete a recompensa.',
        awarded = 'No original, abre o verbete histórico e rende 25 Coords uma única vez.',
        practice = 'Exercício simulado. Não ocupa marcos, salva progresso nem concede Coords.',
        measure = '%s | distância horizontal %.4f m | ocupação %.2f s',
        height = 'A altura não entra neste teste de distância horizontal.',
    },
}

local function tell(player, message)
    outputChatBox('[GSA Reference] ' .. message, player)
end

addCommandHandler('gsalandmarkdrill', function(player, _, alias, locale, extra)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local lang = locale and locales[locale:lower()] or nil
    local result = not extra and (not locale or lang) and alias and GSA.landmarkDrill.read(alias:lower())
    if not result then tell(player, help); return end

    lang = lang or 'en'
    local copy = replies[lang]
    tell(player, copy.practice)
    tell(player, string.format(copy.measure, marks[result.landmark_id][lang], result.radius_m, result.occupation_s))
    tell(player, copy[result.reason or 'awarded'])
    if result.offset_enu_m[3] ~= 0 then tell(player, copy.height) end
end)
