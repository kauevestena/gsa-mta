-- Prepared original PROC-FACHADAS examples, not the HIST-01 or a live job.
-- Exact vendored fixture and the command are compared in both Lua versions.
local offers = {
    ['0'] = {level=0, coords=295, xp=90, ids={'02', '08', '09'}},
    ['1'] = {level=0, coords=295, xp=90, ids={'14', '17', '20'}},
    ['7'] = {level=0, coords=320, xp=95, ids={'11', '13', '18', '20'}},
    ['8'] = {level=0, coords=320, xp=95, ids={'01', '03', '04', '09'}},
    ['49'] = {level=0, coords=470, xp=125, ids={'11', '12', '13', '14', '15', '16', '17', '18', '19', '20'}},
    ['50'] = {level=0, coords=470, xp=125, ids={'01', '02', '03', '04', '05', '06', '07', '08', '09', '10'}},
}

local copy = {
    en = {
        title='Commerce block building facades',
        intro='%s: practice only, not HIST-01. No contract starts and no Coords are paid.',
        help='Try /gsafacadeworksheet 0 or /gsafacadeworksheet 0 85 80 yes yes 02,08,09.',
        fields='Inputs: seed, reported area coverage (%), usable photos (%), redaction, format, facade IDs.',
        offer='Assigned facades: %s. Required platform level: %d. Original base quote: %d Coords / %d XP.',
        bad='Use seed 0, 1, 7, 8, 49 or 50 and valid review inputs.',
        ok='Prepared review passed. Reported values only.',
        failed='Prepared review did not pass. Reported values only.',
        missing='Missing assigned facades: %s.',
        area='Area coverage over the assigned facades is below 85%.',
        usable='Usable photos are below 80%.',
        privacy='Privacy redaction is missing.',
        format='The delivery format is invalid.',
    },
    pt = {
        title='Fachadas comerciais do centro',
        intro='%s: só prática, não é HIST-01. Não abre contrato nem paga Coords.',
        help='Use /gsafacadeworksheet pt 0 ou /gsafacadeworksheet pt 0 85 80 sim sim 02,08,09.',
        fields='Entradas: semente, cobertura de área informada (%), fotos válidas (%), máscara, formato, fachadas.',
        offer='Fachadas designadas: %s. Nível mínimo da plataforma: %d. Valor-base original: %d Coords / %d XP.',
        bad='Use semente 0, 1, 7, 8, 49 ou 50 e entradas válidas.',
        ok='Exemplo aprovado. Somente valores informados.',
        failed='Exemplo reprovado. Somente valores informados.',
        missing='Fachadas designadas que faltam: %s.',
        area='A cobertura sobre as fachadas designadas ficou abaixo de 85%.',
        usable='Fotos válidas abaixo de 80%.',
        privacy='Falta mascaramento de privacidade.',
        format='O formato de entrega é inválido.',
    },
}

local function tell(player, msg)
    outputChatBox('[GSA] '..msg, player, 190, 220, 200, false)
end

local function number(s, hi)
    if type(s) ~= 'string' or #s > 10 or not s:match('^%d+[,%.]?%d*$') or s:match('[,%.]$') then
        return nil
    end
    local n = tonumber((s:gsub(',', '.')))
    return n and n >= 0 and n <= hi and n or nil
end

local function yes_no(s)
    if s == 'yes' or s == 'sim' then return true end
    if s == 'no' or s == 'nao' or s == 'não' then return false end
end

local function facade_ids(s)
    if s == '-' then return {} end
    if type(s) ~= 'string' or #s > 59 then return nil end
    local ids, ordered = {}, {}
    for id in s:gmatch('[^,]+') do
        if (not id:match('^0[1-9]$') and not id:match('^1%d$') and id ~= '20') or ids[id] then return nil end
        ids[id], ordered[#ordered+1] = true, id
    end
    return #ordered > 0 and table.concat(ordered, ',') == s and ids or nil
end

addCommandHandler('gsafacadeworksheet', function(player, _, ...)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local args, lang = {...}, 'en'
    if args[1] == 'en' or args[1] == 'pt' then lang = table.remove(args, 1) end
    local t = copy[lang]
    if #args == 0 then
        tell(player, t.help); tell(player, t.fields); return
    end
    local offer = type(args[1]) == 'string' and offers[args[1]]
    if not offer or (#args ~= 1 and #args ~= 6) then tell(player, t.bad); return end
    if #args == 1 then
        tell(player, t.intro:format(t.title))
        tell(player, t.offer:format(table.concat(offer.ids, ', '), offer.level, offer.coords, offer.xp))
        tell(player, t.help)
        return
    end
    local area, usable = number(args[2], 100), number(args[3], 100)
    local private, format = yes_no(args[4]), yes_no(args[5])
    local ids = facade_ids(args[6])
    if not area or not usable or private == nil or format == nil or not ids then
        tell(player, t.bad); return
    end
    local missing = {}
    for _, id in ipairs(offer.ids) do if not ids[id] then missing[#missing+1] = id end end
    local bad_area, bad_usable = area < 85, usable < 80
    local passed = #missing == 0 and not bad_area and not bad_usable and private and format
    tell(player, passed and t.ok or t.failed)
    if #missing > 0 then tell(player, t.missing:format(table.concat(missing, ', '))) end
    if bad_area then tell(player, t.area) end
    if bad_usable then tell(player, t.usable) end
    if not private then tell(player, t.privacy) end
    if not format then tell(player, t.format) end
end)
