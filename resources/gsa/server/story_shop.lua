-- Campaign purchases are receipts against committed story earnings.
local Story, P, J = GSA.story, GSA.progression, GSA.codec
local Shop = {}
GSA.story_shop = Shop

local key = 'gsa.story.bicycle.v1'
local base_price, max_discount = 400, 0.15

local function readPrice(raw)
    local ok, receipt = pcall(J.decode, raw)
    if not ok or type(receipt) ~= 'table' or receipt.schema_version ~= 1 or receipt.platform ~= 'bicycle' then
        return nil
    end
    local paid = receipt.paid_coords
    if type(paid) == 'number' and paid % 1 == 0 and paid >= base_price * (1 - max_discount)
        and paid <= base_price then
        return paid
    end
end

function Shop.inspect(player)
    local facades, account, reason = Story.load(player, 'HIST-01')
    if not facades then return nil, nil, reason end
    local drainage, _, drainage_reason = Story.load(player, 'HIST-02')
    if not drainage and drainage_reason ~= 'mission_locked' then return nil, nil, drainage_reason end
    local first = P.view(facades)
    local second = drainage and P.view(drainage)
    local eligible = second ~= nil and second.vehicle_unlocks[1] == 'bicycle'
    local earned = first.story_coords + (second and second.story_coords or 0)
    local reputation = first.story_reputation + (second and second.story_reputation or 0)
    if eligible then
        local sidewalk, _, sidewalk_reason = Story.load(player, 'HIST-03')
        if not sidewalk then return nil, nil, sidewalk_reason end
        local third = P.view(sidewalk)
        earned, reputation = earned + third.story_coords, reputation + third.story_reputation
    end
    local discount = math.floor(base_price * math.min(reputation / 1000, max_discount) + 0.5)

    local paid = 0
    local raw = getAccountData(account, key)
    if raw then
        paid = readPrice(raw)
        if not paid or not eligible or paid > earned then return nil, nil, 'invalid_receipt' end
    end
    return {eligible = eligible, owned = paid > 0, balance = earned - paid, price = base_price - discount}, account
end

function Shop.buy(player)
    local view, account, reason = Shop.inspect(player)
    if not view then return reason end
    if not view.eligible then return 'locked' end
    if view.owned then return 'owned' end
    if view.balance < view.price then return 'insufficient_funds' end
    local receipt = {schema_version = 1, platform = 'bicycle', paid_coords = view.price}
    if not setAccountData(account, key, J.encode(receipt)) then return 'save_failed' end
    return 'purchased', view.price, view.balance - view.price
end

local messages = {
    login_required = 'Log in to use the campaign shop.',
    invalid_save = 'Campaign save could not be loaded.',
    invalid_receipt = 'The bicycle purchase receipt could not be loaded.',
    locked = 'Deliver HIST-02 to unlock bicycle purchase.',
    owned = 'You already own a campaign bicycle. /gsastorybike',
    insufficient_funds = 'Insufficient campaign Coords.',
    save_failed = 'Purchase save failed. Your balance and ownership were kept.'
}

local function tell(player, message)
    outputChatBox('[GSA Shop] ' .. message, player, 180, 230, 255)
end

addCommandHandler('gsastoryshop', function(player)
    local view, _, reason = Shop.inspect(player)
    if not view then
        if reason ~= 'player_required' then tell(player, messages[reason]) end
        return
    end
    local bicycle = view.owned and messages.owned or messages.locked
    if view.eligible and not view.owned then
        bicycle = string.format('Bicycle: %d Coords. /gsastorybuy bicycle', view.price)
    end
    tell(player, string.format('Campaign balance: %d Coords. %s', view.balance, bicycle))
end)

addCommandHandler('gsastorybuy', function(player, _, platform)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    if platform ~= 'bicycle' then tell(player, 'Usage: /gsastorybuy bicycle'); return end
    local outcome, price, balance = Shop.buy(player)
    if outcome == 'purchased' then
        tell(player, string.format('Bicycle purchased for %d Coords. Campaign balance: %d Coords. /gsastorybike', price, balance))
    else
        tell(player, messages[outcome])
    end
end)
