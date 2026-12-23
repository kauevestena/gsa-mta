-- Offline-quality evidence, reviewed privately on request; no active contract
-- or account access. These answers are the player's exercise inputs, not
-- evidence of a measurement by this client.
local Park = GSA.park_photo_review
local seeds = {['0']=0, ['1']=1, ['7']=7, ['8']=8}
local copy = {
    en = {intro='Central park calm photo survey: practice only. No job starts and no Coords are paid.',
        assigned='Assigned benches: %s. Minimum: 85%% area and 80%% usable images.',
        help='Use /gsaparkworksheet 0, or /gsaparkworksheet 0 99 100 yes yes 01,02,03.',
        inputs='Inputs: offer seed, area %, usable images %, redaction (yes/no), format (yes/no), bench IDs.',
        bad='Use a practice seed (0, 1, 7, 8), percentages from 0 to 100, yes/no, and benches 01–08.',
        approved='Practice review: all checks passed.',
        failed='Practice review: not approved.',
        missing='Missing assigned benches: %s.',
        area='Area coverage is below 85%.',
        images='Usable images are below 80%.',
        privacy='Privacy redaction is missing.',
        format='The delivery format is invalid.',
        clock_help='Use /gsaparkworksheet clock 22:00 to compare the two original clocks.',
        clock_bad='Enter a game time as HH:MM, from 00:00 to 23:59.',
        clock_board='City board: due %s; expires %s.',
        clock_template='Standalone generator, not the board: due %s; expires %s.'},
    pt = {intro='Levantamento tranquilo no parque central: só prática. Não abre contrato nem paga Coords.',
        assigned='Bancos designados: %s. Mínimos: 85%% de área e 80%% de imagens válidas.',
        help='Use /gsaparkworksheet pt 0 ou /gsaparkworksheet pt 0 99 100 sim sim 01,02,03.',
        inputs='Entradas: semente da oferta, % área, % imagens válidas, máscara (sim/não), formato (sim/não), bancos.',
        bad='Use uma semente (0, 1, 7, 8), percentuais de 0 a 100, sim/não e bancos 01–08.',
        approved='Revisão de prática: todos os critérios passaram.',
        failed='Revisão de prática: não aprovada.',
        missing='Bancos designados que faltam: %s.',
        area='A cobertura de área ficou abaixo de 85%.',
        images='As imagens válidas ficaram abaixo de 80%.',
        privacy='Falta mascaramento de privacidade.',
        format='O formato de entrega é inválido.',
        clock_help='Use /gsaparkworksheet pt clock 22:00 para comparar os dois relógios originais.',
        clock_bad='Informe a hora do jogo no formato HH:MM, de 00:00 a 23:59.',
        clock_board='Quadro da cidade: entrega às %s; expira às %s.',
        clock_template='Gerador isolado, não o quadro: entrega às %s; expira às %s.'},
}

local function tell(player, message)
    outputChatBox('[GSA Park] '..message, player, 180, 230, 255)
end

local function ratio(s)
    if type(s) ~= 'string' or #s > 7 or not s:match('^%d+[,%.]?%d*$')
        or s:match('[,%.]$') then return nil end
    local v = tonumber((s:gsub(',', '.')))
    return v and v >= 0 and v <= 100 and v/100 or nil
end

local function boolean(s)
    if s == 'yes' or s == 'sim' then return true end
    if s == 'no' or s == 'nao' or s == 'não' then return false end
end

local function benches(s)
    if s == '-' then return {} end
    if type(s) ~= 'string' or #s > 23 then return nil end -- At most eight entries.
    local ids, rebuilt = {}, {}
    for id in s:gmatch('[^,]+') do
        if not id:match('^0[1-8]$') then return nil end
        rebuilt[#rebuilt+1] = id
        ids[#ids+1] = 'park_bench_'..id
    end
    if #ids == 0 or table.concat(rebuilt, ',') ~= s then return nil end
    return ids
end

local function labels(ids)
    local parts = {}
    for i, id in ipairs(ids) do parts[i] = id:sub(-2) end
    return table.concat(parts, ', ')
end

-- This is an illustrative time-of-day comparison, not a contract clock.
-- Values are the two original PROC-PARQUE paths, not a shared RTK timer.
local function clock_label(seconds)
    local day = math.floor(seconds/86400)
    local time = seconds%86400
    local label = ('%02d:%02d'):format(math.floor(time/3600), math.floor((time%3600)/60))
    return day == 0 and label or ('%s (+%d d)'):format(label, day)
end

local function show_clock(player, t, args)
    local hh, mm
    if #args == 2 and type(args[2]) == 'string' and #args[2] == 5 then
        hh, mm = args[2]:match('^(%d%d):(%d%d)$')
    end
    local hour, minute = tonumber(hh), tonumber(mm)
    if not hour or not minute or hour > 23 or minute > 59 then tell(player,t.clock_bad); return end
    local accepted = hour*3600 + minute*60
    tell(player,t.intro)
    tell(player,t.clock_board:format(clock_label(accepted+28800), clock_label(accepted+43200)))
    tell(player,t.clock_template:format(clock_label(accepted+7200), clock_label(accepted+12600)))
end

addCommandHandler('gsaparkworksheet', function(player, _, ...)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local args = {...}
    local lang = 'en'
    if args[1] == 'en' or args[1] == 'pt' then lang = table.remove(args, 1) end
    local t = copy[lang]
    if #args == 0 then tell(player,t.help); tell(player,t.inputs); tell(player,t.clock_help); return end
    if args[1] == 'clock' then show_clock(player,t,args); return end
    local seed = seeds[args[1]]
    if seed == nil or (#args ~= 1 and #args ~= 6) then tell(player,t.bad); return end
    local offer = assert(Park.prepared_offer(seed))
    if #args == 1 then
        tell(player,t.intro)
        tell(player,t.assigned:format(labels(offer.target_ids)))
        return
    end
    local result = Park.review(seed, {area_fraction=ratio(args[2]), valid_fraction=ratio(args[3]),
        redacted=boolean(args[4]), valid_format=boolean(args[5]), covered_ids=benches(args[6])})
    if not result then tell(player,t.bad); return end
    tell(player,t.intro)
    tell(player,result.approved and t.approved or t.failed)
    if not result.checks.all_required_features then tell(player,t.missing:format(labels(result.missing_ids))) end
    if not result.checks.area_coverage then tell(player,t.area) end
    if not result.checks.valid_image_fraction then tell(player,t.images) end
    if not result.checks.privacy_redacted then tell(player,t.privacy) end
    if not result.checks.format_valid then tell(player,t.format) end
end)
