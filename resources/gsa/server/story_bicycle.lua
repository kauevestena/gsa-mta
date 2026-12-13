-- Physical bicycles are session vehicles. The account receipt owns the purchase.
local Shop = GSA.story_shop
local bikes = {}
local bmx_model = 481
GSA.story_bicycle = {}

function GSA.story_bicycle.riddenBy(player)
    local deployment = bikes[player]
    if deployment and getPlayerAccount(player) == deployment.account and isElement(deployment.vehicle)
        and getVehicleOccupant(deployment.vehicle, 0) == player then
        return deployment.vehicle
    end
end

local function tell(player, message)
    outputChatBox('[GSA Shop] ' .. message, player, 180, 230, 255)
end

local function retire(player)
    local deployment = bikes[player]
    local bike = deployment and deployment.vehicle
    if isElement(bike) and not destroyElement(bike) then return false end
    bikes[player] = nil
    return true
end

local function releasePlayer()
    retire(source)
end

addEventHandler('onPlayerQuit', root, releasePlayer)
addEventHandler('onPlayerLogout', root, releasePlayer)
addEventHandler('onPlayerLogin', root, releasePlayer)
addEventHandler('onResourceStop', resourceRoot, function()
    for player in pairs(bikes) do retire(player) end
end)

local messages = {
    login_required = 'Log in to deploy your campaign bicycle.',
    invalid_receipt = 'The bicycle purchase receipt could not be loaded.',
    invalid_save = 'Campaign save could not be loaded.'
}

addCommandHandler('gsastorybike', function(player)
    local view, account, reason = Shop.inspect(player)
    if not view then
        if reason ~= 'player_required' then tell(player, messages[reason]) end
        return
    end
    if not view.owned then
        tell(player, 'Buy the campaign bicycle before deploying it. /gsastoryshop')
        return
    end
    if getElementInterior(player) ~= 0 or isPedDead(player) or not isPedOnGround(player) then
        tell(player, 'Stand outdoors on clear ground to deploy the bicycle.')
        return
    end
    local x, y, z = getElementPosition(player)
    local bike = createVehicle(bmx_model, x + 2, y, z + 0.5)
    if not bike then tell(player, 'Could not deploy the bicycle. Retry in a clear area.'); return end

    local dimension = getElementDimension(player)
    local function checkRider(ped)
        if ped ~= player or getPlayerAccount(player) ~= account then cancelEvent() end
    end
    if (dimension ~= 0 and not setElementDimension(bike, dimension))
        or not addEventHandler('onVehicleStartEnter', bike, checkRider, false)
        or not retire(player) then
        destroyElement(bike)
        tell(player, 'Could not deploy the bicycle. Retry in a clear area.')
        return
    end
    bikes[player] = {vehicle = bike, account = account}
    tell(player, 'Campaign bicycle deployed two metres east.')
end)
