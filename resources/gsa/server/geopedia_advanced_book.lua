-- Original Geopédia level-3 acquisition: the enabled survey car becomes
-- the active platform on actual driver entry, not purchase/deployment.
-- MTA currently implements that platform only; M5/M6 stay unevaluated.
local Book = {}
GSA.geopedia_advanced_book = Book
local KEY = 'gsa.geopedia.platform.car.v1'
local VALUE = 'car-driver-v1'
local rows = {
    {id='geopedia_lever_arm',en='Lever arm',pt='Braço de alavanca (lever arm)'},
    {id='geopedia_boresight',en='Boresight: mounting orientation',pt='Boresight: orientação de montagem'},
    {id='geopedia_time_sync',en='Time synchronization',pt='Sincronização temporal'},
    {id='geopedia_imu_ins',en='IMU and inertial navigation',pt='IMU e navegação inercial'},
    {id='geopedia_base_rtk_ppk',en='Base, DGNSS, RTK and PPK',pt='Base, DGNSS, RTK e PPK'},
    {id='geopedia_rmse',en='RMSE and independent checks',pt='RMSE e checagem independente'},
    {id='geopedia_camera_calibration',en='Camera calibration',pt='Calibração de câmera'},
    {id='geopedia_historical_geodesy',en='Survey marks and historical geodesy',pt='Marcos e geodésia histórica'},
    {id='geopedia_territory_attention',en='Territory attention',pt='Atenção territorial'}
}

local function accountFor(p)
    if not isElement(p) or getElementType(p) ~= 'player' then return nil, 'player_required' end
    local account = getPlayerAccount(p)
    if not account or isGuestAccount(account) then return nil, 'login_required' end
    return account
end

function Book.status(p)
    local account, reason = accountFor(p)
    if not account then return nil, reason end
    local receipt = getAccountData(account, KEY)
    if receipt ~= false and receipt ~= nil and receipt ~= VALUE then
        return nil, 'invalid_receipt'
    end
    local result = {}
    for _, row in ipairs(rows) do
        result[#result+1] = {id=row.id,en=row.en,pt=row.pt,unlocked=receipt==VALUE}
    end
    return result
end

local function tell(p, message)
    outputChatBox('[GSA Geopedia M4] ' .. message, p, 180, 230, 255)
end

-- Server-only built-in event, after entry. Seat 0 is the driver. The
-- deployment's exact account, current occupancy and purchase are checked
-- again so an old, foreign, cancelled or guest entry cannot grant a book.
addEventHandler('onVehicleEnter', root, function(p, seat)
    if seat ~= 0 or not isElement(source) or getElementType(source) ~= 'vehicle' then return end
    local account = accountFor(p)
    if not account or GSA.story_vehicles.riddenBy(p, 'car') ~= source then return end
    local offer, owner = GSA.story_shop.inspect(p, 'car')
    if not offer or not offer.eligible or not offer.owned or owner ~= account then return end
    local existing = getAccountData(account, KEY)
    if existing == VALUE then return end
    if existing ~= false and existing ~= nil then
        return tell(p, 'Geopédia platform receipt invalid. No new entries awarded.')
    end
    if not setAccountData(account, KEY, VALUE) or getAccountData(account, KEY) ~= VALUE then
        return tell(p, 'Geopédia unlock not verified. Check /gsageoadvanced before retrying entry.')
    end
    tell(p, 'Nine original M4 Geopédia entries unlocked. /gsageoadvanced')
end)

local words = {
    en={title='Geopédia M4: first verified campaign survey-car driver entry.',
        pending='Pending', earned='Unlocked', login='Sign in to inspect your campaign book.',
        invalid='Platform receipt could not be verified. No entitlement inferred.',
        caution='Reference previews remain readable. No M5/M6 entries, mission credit or new purchase is granted here.'},
    pt={title='Geopédia M4: primeira entrada verificada como motorista do carro de levantamento.',
        pending='Pendente', earned='Desbloqueado', login='Entre na sua conta para consultar o livro da campanha.',
        invalid='Não foi possível verificar o recibo da plataforma. Nenhum direito inferido.',
        caution='As prévias continuam legíveis. Não são concedidos itens M5/M6, crédito de missão nem nova compra.'}
}
addCommandHandler('gsageoadvanced', function(p, _, lang, extra)
    if not isElement(p) or getElementType(p) ~= 'player' then return end
    local w = words[lang or 'en']
    if not w or extra then return tell(p, '/gsageoadvanced [en|pt]') end
    local result, reason = Book.status(p)
    if not result then return tell(p, reason=='login_required' and w.login or w.invalid) end
    tell(p, w.title)
    for _, row in ipairs(result) do
        tell(p, (row.unlocked and w.earned or w.pending) .. ' · ' .. row[lang or 'en'])
    end
    tell(p, w.caution)
end)
