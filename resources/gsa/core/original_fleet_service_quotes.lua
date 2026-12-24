-- Prepared quote reference from gsa-spec #247 (33f19850c18e41e1654288768054e6e3acccfd39).
-- Explicit inputs only. No ledger, account, vehicle, custody or mission mutation.
GSA = GSA or {}
local Q = {}
GSA.originalFleetServiceQuote = Q

local function integer(value, limit)
    return type(value)=='number' and value>=0 and value<=limit and value==math.floor(value)
end

-- Original nonnegative binary64 multiplication and midpoint-away rounding.
-- Do not add 0.5 before flooring: it could shift a value just below a midpoint.
local function rounded(value)
    local whole, fraction = math.modf(value)
    return whole + (fraction>=0.5 and 1 or 0)
end

local function percent(value, rate)
    if value<=0 or rate<=0 then return 0 end
    return math.max(1, rounded(value*rate))
end

function Q.reference(input)
    -- The reference accepts explicit nonnegative damage, rather than the
    -- original stateful -1 sentinel. Reject inputs outside the original int domain.
    if type(input)~='table' or not integer(input.platform_level,6)
        or not integer(input.damage_points,2147483647)
        or not integer(input.negotiation_rank,3) then return nil end
    for _,key in ipairs({'platform_price_coords','sensors_value_coords','contract_value_coords','insured_value_coords'}) do
        if not integer(input[key],2147483647) then return nil end
    end
    for _,key in ipairs({'insured_policy_active','insured_platform_matches','apply_negotiation_discount'}) do
        if type(input[key])~='boolean' then return nil end
    end
    local assets=input.platform_price_coords+input.sensors_value_coords
    if assets>2147483647 then return nil end
    local kind=input.kind
    local cargo=input.contract_value_coords
    local eligible,fee=true,0
    if kind=='RefuelOrCorn' then
        fee=input.platform_level<=1 and 10 or 50
    elseif kind=='VehicleMaintenance' then
        fee=percent(input.platform_price_coords,0.01*math.ceil(math.min(input.damage_points,100)/10))
    elseif kind=='InsurancePolicy' then
        eligible=assets>0
        fee=percent(assets,0.02)
    elseif kind=='InsuranceClaim' then
        eligible=input.insured_policy_active and input.insured_platform_matches and input.insured_value_coords>0
        fee=eligible and percent(input.insured_value_coords,0.10) or 0
    elseif kind=='FieldBaseStationSetup' then
        fee=20
    elseif kind=='TemporaryCustodyStorage' then
        fee=percent(cargo,0.01)
    elseif kind=='ValetParkingGuard' then
        fee=10
    elseif kind=='SecurityEscort' then
        eligible=cargo>0
        fee=percent(cargo,0.10)
    elseif kind=='VehicleDisguise' then
        fee=200
    elseif kind=='ControlledZoneAuthorization' then
        eligible=cargo>0
        fee=percent(cargo,0.05)
    else
        return nil
    end
    local discount=0
    if input.apply_negotiation_discount and kind~='InsuranceClaim' then
        discount=0.10*input.negotiation_rank
    end
    return {eligible=eligible,base_fee_coords=fee,discount_fraction=discount,
        final_fee_coords=math.max(0,fee-rounded(fee*discount))}
end
