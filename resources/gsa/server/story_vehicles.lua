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

-- A native explosion notification is cancelable. Only a later server
-- observation of the actual blown state may certify that exact deployment.
-- This is not a recovery transaction, and never discards or restores data.
function Vehicles.isConfirmedVehicleLoss(player, platform, vehicle)
    if not Vehicles.isDeployedVehicle(player, platform, vehicle) then return false end
    local deployment = deployments[player]
    if deployment ~= nil and deployment.loss_watch == true and deployment.loss_confirmed == true
        and isVehicleBlown(vehicle) == true and deployments[player] == deployment
        and Vehicles.isDeployedVehicle(player, platform, vehicle) then
        -- Stable within this deployment; future transaction owners can
        -- correlate duplicate reads without treating a respawn as a new car.
        return true, deployment.loss_serial
    end
    return false
end

local function clearLoss(deployment)
    -- A pending callback cannot certify a newer deployment or respawn.
    deployment.loss_pending = nil
    deployment.loss_confirmed = nil
    local timer = deployment.loss_timer
    deployment.loss_timer = nil
    if timer and isTimer(timer) then killTimer(timer) end
end

local function watchLoss(player, deployment)
    local vehicle, platform = deployment.vehicle, deployment.platform
    local function current()
        return deployments[player] == deployment and deployment.loss_watch == true
            and Vehicles.isDeployedVehicle(player, platform, vehicle)
    end
    local function exploded()
        -- The engine event source is the vehicle; the optional sender
        -- parameter is deliberately irrelevant to deployment ownership.
        if source ~= vehicle or not current() or deployment.loss_pending or deployment.loss_confirmed then return end
        local pending = {}
        deployment.loss_pending = pending
        local timer = setTimer(function()
            if deployment.loss_pending ~= pending then return end
            deployment.loss_pending = nil
            deployment.loss_timer = nil
            if current() and isVehicleBlown(vehicle) == true and current() then
                deployment.loss_serial = (deployment.loss_serial or 0) + 1
                deployment.loss_confirmed = true
                -- Only after the deferred native blown-state witness:
                -- notify the private HIST-05 field host once for this
                -- exact car and ordinal. Never dispatch from the event
                -- sender, player death, ordinary retirement or respawn.
                local host = GSA.bus_field_host
                if platform == 'car' and host and type(host.on_confirmed_vehicle_loss) == 'function' then
                    pcall(host.on_confirmed_vehicle_loss, player, vehicle, deployment.loss_serial)
                end
            end
        end, 50, 1)
        if not timer then
            if deployment.loss_pending == pending then deployment.loss_pending = nil end
            return
        end
        deployment.loss_timer = timer
    end
    local function respawned()
        if source == vehicle and deployments[player] == deployment then clearLoss(deployment) end
    end
    -- Keep existing deployment behavior if displaying this optional
    -- witness cannot be installed. Either missing handler denies loss.
    deployment.loss_watch = addEventHandler('onVehicleExplode', vehicle, exploded, false) == true
        and addEventHandler('onVehicleRespawn', vehicle, respawned, false) == true
end

local function tell(player, message)
    outputChatBox('[GSA Shop] ' .. message, player, 180, 230, 255)
end

local function can_voluntarily_retire(deployment)
    if not deployment or deployment.platform~='car' then return true end
    local field=GSA.bus_field_host
    if not field then return true end
    if type(field.can_voluntarily_retire)~='function' then return false end
    local ok,allowed=pcall(field.can_voluntarily_retire,deployment.vehicle)
    return ok and allowed==true
end

local function retire(player, voluntary)
    local deployment = deployments[player]
    -- Creation/handler setup may invoke other native callbacks. Recheck
    -- the exact retiring element before making the old deployment invalid.
    if voluntary and not can_voluntarily_retire(deployment) then return false end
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
    if deployment then clearLoss(deployment) end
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
    if not can_voluntarily_retire(deployments[player]) then
        tell(player, 'Close the Bus Corridor field session before replacing its car. Pending data stays in the field buffer.')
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
        or not retire(player,true) then
        destroyElement(vehicle)
        tell(player, failure)
        return
    end
    local deployment = {vehicle = vehicle, account = account, platform = platform}
    deployments[player] = deployment
    watchLoss(player, deployment)
    tell(player, 'Campaign ' .. platform .. (platform == 'car' and ' deployed four metres east.' or ' deployed two metres east.'))
end

addCommandHandler('gsastorybike', function(player) deploy(player, 'bicycle') end)
addCommandHandler('gsastoryscooter', function(player) deploy(player, 'scooter') end)

addCommandHandler('gsastorycar', function(player) deploy(player, 'car') end)
