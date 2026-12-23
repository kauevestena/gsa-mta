-- Original PROC-ENERGIA examples; reported data, never a live job.
local offers = {
    ['0'] = {level=4, coords=4360, xp=220, ids={'02', '05', '08'}, storage=45, ridge=false},
    ['1'] = {level=5, coords=7360, xp=220, ids={'04', '06', '07'}, storage=60, ridge=true},
    ['11'] = {level=5, coords=7480, xp=235, ids={'04', '06', '07', '08'}, storage=60, ridge=true},
    ['12'] = {level=4, coords=4480, xp=235, ids={'03', '04', '05', '07'}, storage=45, ridge=false},
    ['54'] = {level=4, coords=4840, xp=280, ids={'01', '02', '04', '05', '06', '07', '08'}, storage=45, ridge=false},
    ['55'] = {level=5, coords=7960, xp=295, ids={'01', '02', '03', '04', '05', '06', '07', '08'}, storage=60, ridge=true},
    ['56'] = {level=4, coords=4960, xp=295, ids={'01', '02', '03', '04', '05', '06', '07', '08'}, storage=45, ridge=false},
    ['2000'] = {level=4, coords=4480, xp=235, ids={'02', '04', '05', '07'}, storage=45, ridge=false},
}

local copy = {
    en = {
        title='Serra utility pole inventory',
        intro='%s: practice only, not HIST-09. No contract starts and no Coords are paid.',
        help='Try /gsaenergyworksheet 0 or /gsaenergyworksheet 0 4 80 yes yes yes 02,05,08.',
        fields='Inputs: seed, absolute position RMSE (m), usable photos (%), protected input, redaction, format, pole IDs.',
        offer='Assigned poles: %s. Required platform level: %d. Original base quote: %d Coords / %d XP.',
        bad='Use seed 0, 1, 11, 12, 54, 55, 56 or 2000 and valid review inputs.',
        ok='Prepared review passed. Reported values only.',
        failed='Prepared review did not pass. Reported values only.',
        missing='Missing assigned poles: %s.',
        rmse='Absolute position RMSE is above the original 4 m game limit.',
        protected='Protected photos required before Office review.',
        route='Route: %s. Storage estimate: %d units. Camera and GNSS RTK.',
        foothill='foothill corridor', ridge='ridge feeder',
        usable='Usable photos are below 80%.',
        privacy='Privacy redaction is missing.',
        format='The delivery format is invalid.',
    },
    pt = {
        title='Inventário de postes da Serra',
        intro='%s: só prática, não é HIST-09. Não abre contrato nem paga Coords.',
        help='Use /gsaenergyworksheet pt 0 ou /gsaenergyworksheet pt 0 4 80 sim sim sim 02,05,08.',
        fields='Entradas: semente, RMSE absoluto de posição (m), fotos válidas (%), entrada protegida, máscara, formato, postes.',
        offer='Postes designados: %s. Nível mínimo da plataforma: %d. Valor-base original: %d Coords / %d XP.',
        bad='Use semente 0, 1, 11, 12, 54, 55, 56 ou 2000 e entradas válidas.',
        ok='Exemplo aprovado. Somente valores informados.',
        failed='Exemplo reprovado. Somente valores informados.',
        missing='Postes designados que faltam: %s.',
        rmse='RMSE absoluto de posição acima do limite de 4 m do jogo.',
        protected='Fotos protegidas são necessárias antes da revisão no escritório.',
        route='Rota: %s. Armazenamento estimado: %d unidades. Câmera e GNSS RTK.',
        foothill='corredor de sopé', ridge='alimentador da crista',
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

local function pole_ids(s)
    if s == '-' then return {} end
    if type(s) ~= 'string' or #s > 23 then return nil end
    local ids, ordered = {}, {}
    for id in s:gmatch('[^,]+') do
        if not id:match('^0[1-8]$') or ids[id] then return nil end
        ids[id], ordered[#ordered+1] = true, id
    end
    return #ordered > 0 and table.concat(ordered, ',') == s and ids or nil
end

addCommandHandler('gsaenergyworksheet', function(player, _, ...)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local args, lang = {...}, 'en'
    if args[1] == 'en' or args[1] == 'pt' then lang = table.remove(args, 1) end
    local t = copy[lang]
    if #args == 0 then
        tell(player, t.help); tell(player, t.fields); return
    end
    local offer = type(args[1]) == 'string' and offers[args[1]]
    if not offer or (#args ~= 1 and #args ~= 7) then tell(player, t.bad); return end
    if #args == 1 then
        tell(player, t.intro:format(t.title))
        tell(player, t.offer:format(table.concat(offer.ids, ', '), offer.level, offer.coords, offer.xp))
        tell(player, t.route:format(offer.ridge and t.ridge or t.foothill, offer.storage))
        tell(player, t.help)
        return
    end
    local rmse, usable = number(args[2], 100000), number(args[3], 100)
    local protected, private, format = yes_no(args[4]), yes_no(args[5]), yes_no(args[6])
    local ids = pole_ids(args[7])
    if not rmse or not usable or protected == nil or private == nil or format == nil or not ids then
        tell(player, t.bad); return
    end
    local missing = {}
    for _, id in ipairs(offer.ids) do if not ids[id] then missing[#missing+1] = id end end
    local bad_rmse, bad_usable = rmse > 4, usable < 80
    local passed = #missing == 0 and not bad_rmse and not bad_usable and protected and private and format
    tell(player, passed and t.ok or t.failed)
    if #missing > 0 then tell(player, t.missing:format(table.concat(missing, ', '))) end
    if bad_rmse then tell(player, t.rmse) end
    if not protected then tell(player, t.protected) end
    if bad_usable then tell(player, t.usable) end
    if not private then tell(player, t.privacy) end
    if not format then tell(player, t.format) end
end)
