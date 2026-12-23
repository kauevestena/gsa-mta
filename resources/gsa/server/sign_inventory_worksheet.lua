-- Prepared examples of the original PROC-PLACAS. No live job or state.
-- The local fixture test verifies the original bilingual title and every seed row.
local offers = {
    ['0'] = {level=2, coords=295, xp=90, ids={'02', '04', '05'}},
    ['1'] = {level=0, coords=295, xp=90, ids={'08', '10', '12'}},
    ['7'] = {level=0, coords=320, xp=95, ids={'07', '09', '11', '12'}},
    ['8'] = {level=2, coords=320, xp=95, ids={'01', '03', '04', '05'}},
    ['21'] = {level=0, coords=370, xp=105, ids={'07', '08', '09', '10', '11', '12'}},
    ['22'] = {level=2, coords=370, xp=105, ids={'01', '02', '03', '04', '05', '06'}},
}

local copy = {
    en = {
        title='Urban corridor traffic signage',
        intro='%s: practice only. No contract starts and no Coords are paid.',
        help='Try /gsasignworksheet 0 or /gsasignworksheet 0 0.15 80 yes yes 02,04,05.',
        fields='Inputs: seed, reported relative RMSE (m), usable photos (%), redaction, format, sign IDs.',
        offer='Assigned signs: %s. Required platform level: %d. Original base quote: %d Coords / %d XP.',
        bad='Use seed 0, 1, 7, 8, 21 or 22 and valid review inputs.',
        ok='Prepared review passed. Reported values only.',
        failed='Prepared review did not pass. Reported values only.',
        missing='Missing assigned signs: %s.',
        relative='Reported relative 3D pair RMSE is above 0.15 m.',
        usable='Usable photos are below 80%.',
        privacy='Privacy redaction is missing.',
        format='The delivery format is invalid.',
    },
    pt = {
        title='Sinalização viária de corredor urbano',
        intro='%s: só prática. Não abre contrato nem paga Coords.',
        help='Use /gsasignworksheet pt 0 ou /gsasignworksheet pt 0 0,15 80 sim sim 02,04,05.',
        fields='Entradas: semente, RMSE relativo informado (m), fotos válidas (%), máscara, formato, placas.',
        offer='Placas designadas: %s. Nível mínimo da plataforma: %d. Valor-base original: %d Coords / %d XP.',
        bad='Use semente 0, 1, 7, 8, 21 ou 22 e entradas válidas.',
        ok='Exemplo aprovado. Somente valores informados.',
        failed='Exemplo reprovado. Somente valores informados.',
        missing='Placas designadas que faltam: %s.',
        relative='O RMSE relativo 3D informado está acima de 0,15 m.',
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

local function sign_ids(s)
    if s == '-' then return {} end
    if type(s) ~= 'string' or #s > 35 then return nil end
    local ids, ordered = {}, {}
    for id in s:gmatch('[^,]+') do
        if (not id:match('^0[1-9]$') and not id:match('^1[0-2]$')) or ids[id] then return nil end
        ids[id], ordered[#ordered+1] = true, id
    end
    return #ordered > 0 and table.concat(ordered, ',') == s and ids or nil
end

addCommandHandler('gsasignworksheet', function(player, _, ...)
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
    local rmse, usable = number(args[2], 10000), number(args[3], 100)
    local private, format = yes_no(args[4]), yes_no(args[5])
    local ids = sign_ids(args[6])
    if not rmse or not usable or private == nil or format == nil or not ids then
        tell(player, t.bad); return
    end
    local missing = {}
    for _, id in ipairs(offer.ids) do if not ids[id] then missing[#missing+1] = id end end
    local bad_rmse, bad_usable = rmse > 0.15 + 1e-12, usable < 80
    local passed = #missing == 0 and not bad_rmse and not bad_usable and private and format
    tell(player, passed and t.ok or t.failed)
    if #missing > 0 then tell(player, t.missing:format(table.concat(missing, ', '))) end
    if bad_rmse then tell(player, t.relative) end
    if bad_usable then tell(player, t.usable) end
    if not private then tell(player, t.privacy) end
    if not format then tell(player, t.format) end
end)
