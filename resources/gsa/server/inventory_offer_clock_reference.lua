-- Compare old GSA reference paths only. The live MTA contract clock is
-- intentionally not imported or queried.
local routes = {
    ['drain-west'] = {1800, 'West drainage route', 'Rota de drenagem oeste'},
    ['drain-east'] = {2100, 'East drainage route', 'Rota de drenagem leste'},
    ['sidewalk-a'] = {1500, 'Sidewalk loop A', 'Circuito de calçadas A'},
    ['sidewalk-b'] = {2200, 'Sidewalk loop B', 'Circuito de calçadas B'},
}
local copy = {
    en = {
        column = 2,
        help = 'Use /gsaofferclock drain-east 22:00. Routes: drain-west, drain-east, sidewalk-a, sidewalk-b.',
        time = 'Use a game time from 00:00 to 23:59, in HH:MM.',
        heading = '%s: original clock example, not an active deadline.',
        board = 'City board: due %s; expires %s.',
        template = 'Standalone generator: due %s; expires %s.',
    },
    pt = {
        column = 3,
        help = 'Use /gsaofferclock pt drain-east 22:00. Rotas: drain-west, drain-east, sidewalk-a, sidewalk-b.',
        time = 'Informe uma hora do jogo entre 00:00 e 23:59, no formato HH:MM.',
        heading = '%s: exemplo do relógio original, não é prazo ativo.',
        board = 'Quadro da cidade: entrega às %s; expira às %s.',
        template = 'Gerador isolado: entrega às %s; expira às %s.',
    },
}

local function clock_label(seconds)
    local day = math.floor(seconds / 86400)
    local rest = seconds % 86400
    local time = ('%02d:%02d:%02d'):format(math.floor(rest / 3600), math.floor(rest % 3600 / 60), rest % 60)
    return day == 0 and time or ('%s (+%d d)'):format(time, day)
end

local function sample_time(value)
    if type(value) ~= 'string' or #value ~= 5 then return nil end
    local hh, mm = value:match('^(%d%d):(%d%d)$')
    local h, m = tonumber(hh), tonumber(mm)
    if not h or not m or h > 23 or m > 59 then return nil end
    return h * 3600 + m * 60
end

local function tell(player, message)
    outputChatBox('[GSA] '..message, player, 190, 220, 200, false)
end

addCommandHandler('gsaofferclock', function(player, _, ...)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local args, language = {...}, 'en'
    if args[1] == 'en' or args[1] == 'pt' then language = table.remove(args, 1) end
    local t = copy[language]
    local route = type(args[1]) == 'string' and routes[args[1]]
    if #args ~= 2 or not route then tell(player, t.help); return end
    local accepted = sample_time(args[2])
    if not accepted then tell(player, t.time); return end
    -- Original MvpProceduralContractGenerator and SaoDatumTablet paths.
    local generator_due = math.max(7200, math.ceil(route[1] * 4))
    local board_due = math.max(28800, generator_due)
    tell(player, t.heading:format(route[t.column]))
    tell(player, t.board:format(clock_label(accepted + board_due), clock_label(accepted + board_due + 14400)))
    tell(player, t.template:format(clock_label(accepted + generator_due), clock_label(accepted + generator_due + 5400)))
end)
