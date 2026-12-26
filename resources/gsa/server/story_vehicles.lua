-- Each player has one deployed campaign vehicle. Ownership follows the account receipt.
local Shop = GSA.story_shop
local deployments = {}
local models = {bicycle = 481, scooter = 462, car = 404}
local Vehicles = {}
GSA.story_vehicles = Vehicles

function Vehicles.riddenBy(player, platform)
    local deployment = deployments[player]
    if deployment and not deployment.retiring and deployment.platform == platform
        and getPlayerAccount(player) == deployment.account and isElement(deployment.vehicle)
        and getVehicleOccupant(deployment.vehicle, 0) == player then
        return deployment.vehicle
    end
end

-- Exact server-owned deployment identity, intentionally independent of
-- current occupancy and native player death. A receipt or model alone
-- cannot identify the vehicle whose field buffer might need recovery.
-- This is only an identity witness, not evidence of destruction or loss.
function Vehicles.isDeployedVehicle(player, platform, vehicle)
    if not isElement(player) or getElementType(player) ~= 'player'
        or not isElement(vehicle) or getElementType(vehicle) ~= 'vehicle' then return false end
    local deployment = deployments[player]
    if not deployment or deployment.retiring or deployment.platform ~= platform
        or deployment.vehicle ~= vehicle then return false end
    local owner = getPlayerAccount(player)
    return owner ~= nil and owner ~= false and not isGuestAccount(owner)
        and owner == deployment.account and deployments[player] == deployment
        and not deployment.retiring and getPlayerAccount(player) == owner
end

local function tell(player, message)
    outputChatBox('[GSA Shop] ' .. message, player, 180, 230, 255)
end

local function retire(player)
    local deployment = deployments[player]
    local vehicle = deployment and deployment.vehicle
    -- Ordinary recall/logout is not vehicle loss. While destroyElement
    -- emits callbacks, neither identity nor riddenBy may certify this
    -- intentionally retired vehicle. On failure keep the prior deployment.
    if deployment and deployment.retiring then return false end
    if deployment then deployment.retiring = true end
    if isElement(vehicle) and not destroyElement(vehicle) then
        if deployments[player] == deployment then deployment.retiring = nil end
        return false
    end
    if deployments[player] == deployment then deployments[player] = nil end
    return true
end

local function releasePlayer()
    retire(source)
end

addEventHandler('onPlayerQuit', root, releasePlayer)
addEventHandler('onPlayerLogout', root, releasePlayer)
addEventHandler('onPlayerLogin', root, releasePlayer)
addEventHandler('onResourceStop', resourceRoot, function()
    for player in pairs(deployments) do retire(player) end
end)

local messages = {
    login_required = 'Log in to deploy a campaign vehicle.',
    invalid_drainage_award = 'City Hall career credit could not be verified.',
    invalid_university_award = 'University career credit could not be verified.',
    invalid_receipt = 'A campaign purchase receipt could not be loaded.',
    invalid_save = 'Campaign save could not be loaded.'
}

local function deploy(player, platform)
    local view, account, reason = Shop.inspect(player, platform)
    if not view then
        if reason ~= 'player_required' then tell(player, messages[reason]) end
        return
    end
    if not view.owned then
        tell(player, 'Buy the campaign ' .. platform .. ' before deploying it. /gsastoryshop')
        return
    end
    if getElementInterior(player) ~= 0 or isPedDead(player) or not isPedOnGround(player)
        or (platform == 'car' and getPedOccupiedVehicle(player)) then
        tell(player, 'Stand outdoors on clear ground to deploy the ' .. platform .. '.')
        return
    end
    local x, y, z = getElementPosition(player)
    local offset = platform == 'car' and 4 or 2
    local vehicle = createVehicle(models[platform], x + offset, y, z + 0.5)
    local failure = 'Could not deploy the ' .. platform .. '. Retry in a clear area.'
    if not vehicle then tell(player, failure); return end

    local dimension = getElementDimension(player)
    local function checkRider(ped)
        if ped ~= player or getPlayerAccount(player) ~= account then cancelEvent() end
    end
    if (dimension ~= 0 and not setElementDimension(vehicle, dimension))
        or not addEventHandler('onVehicleStartEnter', vehicle, checkRider, false)
        or not retire(player) then
        destroyElement(vehicle)
        tell(player, failure)
        return
    end
    deployments[player] = {vehicle = vehicle, account = account, platform = platform}
    tell(player, 'Campaign ' .. platform .. (platform == 'car' and ' deployed four metres east.' or ' deployed two metres east.'))
end

addCommandHandler('gsastorybike', function(player) deploy(player, 'bicycle') end)
addCommandHandler('gsastoryscooter', function(player) deploy(player, 'scooter') end)

addCommandHandler('gsastorycar', function(player) deploy(player, 'car') end)
