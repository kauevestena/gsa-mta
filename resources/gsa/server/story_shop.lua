-- Campaign purchases are receipts against committed story earnings.
local Story, P, J = GSA.story, GSA.progression, GSA.codec
local Quote = GSA.originalFleetQuote
local Shop = {}
GSA.story_shop = Shop

local starter_coords = 250
local catalog = {
    {id = 'bicycle', title = 'Bicycle', price = Quote.basePrice('bicycle'), mission = 'HIST-02', deploy = '/gsastorybike'},
    {id = 'scooter', title = 'Scooter', price = Quote.basePrice('scooter'), mission = 'HIST-03', deploy = '/gsastoryscooter'},
    -- Original GSA FleetShopAndProgression: completing Act 1 unlocks
    -- the car offer, while original price and global standing still apply.
    {id = 'car', title = 'Survey car', price = Quote.basePrice('car'), mission = 'HIST-04', reputation = 10, deploy = '/gsastorycar'}
}

local function receiptKey(platform)
    return 'gsa.story.' .. platform .. '.v1'
end

local function readPrice(raw, entry)
    local ok, receipt = pcall(J.decode, raw)
    if not ok or type(receipt) ~= 'table' or receipt.schema_version ~= 1 or receipt.platform ~= entry.id then
        return nil
    end
    local paid = receipt.paid_coords
    local min_price = Quote.price(entry.id, 150)
    if type(paid) == 'number' and paid % 1 == 0 and paid >= min_price and paid <= entry.price then
        return paid
    end
end

local function loadPortfolio(player)
    local facades, account, reason = Story.load(player, 'HIST-01')
    if not facades then return nil, nil, reason end
    local first = P.view(facades)
    local optional = GSA.university_commission.earned(account)
    if not optional then return nil, nil, 'invalid_university_award' end
    local hall = GSA.drainage_commission.earned(account)
    if not hall then return nil, nil, "invalid_drainage_award" end
    -- Client-specific reputation never becomes story reputation or an unlock.
    local earned, reputation = starter_coords + first.story_coords + optional.coords + hall.coords, first.story_reputation
    local unlocks = {}
    for _, mission in ipairs({'HIST-02', 'HIST-03', 'HIST-04'}) do
        local campaign, owner, why = Story.load(player, mission)
        if getPlayerAccount(player) ~= account or (campaign and owner ~= account) then
            return nil, nil, 'login_required'
        end
        if not campaign and why ~= 'mission_locked' then return nil, nil, why end
        if campaign then
            local view = P.view(campaign)
            earned, reputation = earned + view.story_coords, reputation + view.story_reputation
            for _, id in ipairs(view.vehicle_unlocks) do unlocks[id] = true end
        end
    end

    local offers, spent = {}, 0
    for _, entry in ipairs(catalog) do
        local unlocked = unlocks[entry.id] == true
        local reputation_met = reputation >= (entry.reputation or 0)
        local eligible = unlocked and reputation_met
        local raw = getAccountData(account, receiptKey(entry.id))
        local paid = 0
        if raw then
            paid = readPrice(raw, entry)
            if not paid or not eligible then return nil, nil, 'invalid_receipt' end
        end
        spent = spent + paid
        local final_price = Quote.price(entry.id, reputation)
        offers[entry.id] = {eligible = eligible, unlocked = unlocked, reputation_met = reputation_met,
            owned = paid > 0, price = final_price}
    end
    if getPlayerAccount(player) ~= account then return nil, nil, 'login_required' end
    if spent > earned then return nil, nil, 'invalid_receipt' end
    return {offers = offers, balance = earned - spent}, account
end

function Shop.inspect(player, platform)
    local portfolio, account, reason = loadPortfolio(player)
    if not portfolio then return nil, nil, reason end
    local view = portfolio.offers[platform or 'bicycle']
    if not view then return nil, nil, 'unknown_platform' end
    view.balance = portfolio.balance
    return view, account
end

function Shop.buy(player, platform)
    platform = platform or 'bicycle'
    local view, account, reason = Shop.inspect(player, platform)
    if not view then return reason end
    if not view.unlocked then return 'locked' end
    if not view.reputation_met then return 'reputation_required' end
    if view.owned then return 'owned' end
    if view.balance < view.price then return 'insufficient_funds' end
    local receipt = {schema_version = 1, platform = platform, paid_coords = view.price}
    local key, raw = receiptKey(platform), J.encode(receipt)
    -- The offer was unowned in the loaded portfolio. Do not overwrite a
    -- newly created receipt (which can contain a different historical price).
    if getPlayerAccount(player) ~= account or getAccountData(account, key)
        or not setAccountData(account, key, raw) or getAccountData(account, key) ~= raw then
        return 'save_failed'
    end
    return 'purchased', view.price, view.balance - view.price
end

local messages = {
    login_required = 'Log in to use the campaign shop.',
    invalid_save = 'Campaign save could not be loaded.',
    invalid_receipt = 'A campaign purchase receipt could not be loaded.',
    invalid_drainage_award = 'City Hall career credit could not be verified.',
    invalid_university_award = 'University career credit could not be verified.',
    insufficient_funds = 'Insufficient campaign Coords.',
    save_failed = 'Purchase not verified. Check /gsastoryshop before retrying.'
}

local function tell(player, message)
    outputChatBox('[GSA Shop] ' .. message, player, 180, 230, 255)
end

-- Keep the original PT-BR platform names: Bicicleta, Motoneta, Carro Sedã.
-- The same verified portfolio drives both languages; no account write here.
local pt_titles = {bicycle = 'Bicicleta', scooter = 'Motoneta', car = 'Carro Sedã'}
local shop_text = {
    en = {
        balance = 'Campaign balance: %d Coords.',
        owned = '%s owned. %s',
        locked = '%s: deliver %s to unlock purchase.',
        reputation = '%s: requires %d global reputation.',
        shortfall = '%s: %d Coords. You need %d more Coords.',
        buy = '%s: %d Coords. /gsastorybuy %s',
        errors = messages
    },
    pt = {
        balance = 'Saldo da campanha: %d Coords.',
        owned = '%s: veículo próprio. %s',
        locked = '%s: entregue %s para desbloquear a compra.',
        reputation = '%s: exige %d de reputação global.',
        shortfall = '%s: %d Coords. Faltam %d Coords.',
        buy = '%s: %d Coords. /gsastorybuy %s',
        errors = {
            login_required = 'Entre na sua conta para usar a loja da campanha.',
            invalid_save = 'Não foi possível carregar o progresso da campanha.',
            invalid_receipt = 'Não foi possível verificar um recibo de compra.',
            invalid_drainage_award = 'Não foi possível verificar o crédito da Prefeitura.',
            invalid_university_award = 'Não foi possível verificar o crédito da Universidade.'
        }
    }
}

addCommandHandler('gsastoryshop', function(player, _, locale, extra)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local lang = locale and locale:lower() or 'en'
    if lang == 'pt-br' then lang = 'pt' elseif lang == 'en-us' then lang = 'en' end
    local words = shop_text[lang]
    if not words or extra then tell(player, 'Usage / Uso: /gsastoryshop [en|pt]'); return end
    local portfolio, _, reason = loadPortfolio(player)
    if not portfolio then
        if reason ~= 'player_required' then
            tell(player, words.errors[reason] or (lang == 'pt' and 'Loja indisponível.' or 'Shop unavailable.'))
        end
        return
    end
    tell(player, string.format(words.balance, portfolio.balance))
    for _, entry in ipairs(catalog) do
        local offer = portfolio.offers[entry.id]
        local title = lang == 'pt' and pt_titles[entry.id] or entry.title
        if offer.owned then
            tell(player, string.format(words.owned, title, entry.deploy))
        elseif not offer.unlocked then
            tell(player, string.format(words.locked, title, entry.mission))
        elseif not offer.reputation_met then
            tell(player, string.format(words.reputation, title, entry.reputation))
        elseif entry.id == 'car' and portfolio.balance < offer.price then
            tell(player, string.format(words.shortfall, title, offer.price, offer.price - portfolio.balance))
        else
            tell(player, string.format(words.buy, title, offer.price, entry.id))
        end
    end
end)

addCommandHandler('gsastorybuy', function(player, _, platform)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local entry
    for _, item in ipairs(catalog) do
        if platform == item.id then entry = item; break end
    end
    if not entry then tell(player, 'Usage: /gsastorybuy bicycle|scooter|car'); return end
    local outcome, price, balance = Shop.buy(player, platform)
    if outcome == 'purchased' then
        tell(player, string.format('%s purchased for %d Coords. Campaign balance: %d Coords. %s',
            entry.title, price, balance, entry.deploy))
    elseif outcome == 'owned' then
        tell(player, string.format('You already own a campaign %s. %s', entry.id, entry.deploy))
    elseif outcome == 'locked' then
        tell(player, string.format('Deliver %s to unlock %s purchase.', entry.mission, entry.id))
    elseif outcome == 'reputation_required' then
        tell(player, string.format('The %s requires %d global reputation.', entry.title:lower(), entry.reputation))
    else
        tell(player, messages[outcome])
    end
end)
