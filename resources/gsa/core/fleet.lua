-- Fleet and career core (MMS-07): capability-gated platforms, contract feasibility and idempotent unlocks.
-- Prices and tier balance are engine-local teaching values, not shared fixtures.
GSA = GSA or {}
local F = {}
GSA.fleet = F

F.platforms = {
    handcart_camera = {tier = 1, price = 0, capabilities = {camera = true}},
    bicycle_camera = {tier = 1, price = 0, capabilities = {camera = true}},
    vehicle_panoramic = {tier = 2, price = 600, requires = {product = 'facade', min_stars = 1},
        capabilities = {camera = true, panoramic = true}},
    vehicle_navigation = {tier = 3, price = 1500, requires = {product = 'facade', min_stars = 2},
        capabilities = {camera = true, panoramic = true, navigation = true}},
    profiler_rig = {tier = 4, price = 3000, requires = {product = 'facade', min_stars = 2},
        capabilities = {camera = true, navigation = true, profiler_lidar = true}},
    multichannel_rig = {tier = 5, price = 8000, requires = {product = 'profile', min_stars = 2},
        capabilities = {camera = true, navigation = true, profiler_lidar = true, multichannel_lidar = true}}
}

function F.new()
    return {owned = {handcart_camera = true, bicycle_camera = true}, balance = 0, best_stars = {}, deliveries = {}}
end

-- Record a delivered product once per delivery id; best stars per product type drive unlocks.
function F.record_delivery(state, delivery)
    if type(delivery) ~= 'table' or type(delivery.id) ~= 'string' or type(delivery.product) ~= 'string'
        or type(delivery.stars) ~= 'number' or delivery.stars < 0 then
        return false, 'invalid_delivery'
    end
    if state.deliveries[delivery.id] then return false, 'already_recorded' end
    state.deliveries[delivery.id] = true
    local reward = type(delivery.payment_coords) == 'number' and delivery.payment_coords > 0 and delivery.payment_coords or 0
    state.balance = state.balance + reward
    if delivery.stars > (state.best_stars[delivery.product] or 0) then state.best_stars[delivery.product] = delivery.stars end
    return true
end

function F.available(state, name)
    local p = F.platforms[name]
    if not p then return false, 'unknown_platform' end
    if state.owned[name] then return false, 'already_owned' end
    if p.requires and (state.best_stars[p.requires.product] or 0) < p.requires.min_stars then return false, 'quality_locked' end
    if state.balance < p.price then return false, 'insufficient_funds' end
    return true
end

function F.buy(state, name)
    local ok, why = F.available(state, name)
    if not ok then return false, why end
    state.balance = state.balance - F.platforms[name].price
    state.owned[name] = true
    return true
end

function F.capabilities(state, name)
    if not state.owned[name] then return nil end
    return F.platforms[name].capabilities
end

-- A contract is feasible with an owned platform holding every required capability.
function F.feasible(state, contract)
    local missing, any = {}, false
    for name in pairs(state.owned) do
        local caps, ok = F.platforms[name].capabilities, true
        for _, need in ipairs(contract.requires or {}) do if not caps[need] then ok = false end end
        if ok then any = true end
    end
    if any then return true end
    for _, need in ipairs(contract.requires or {}) do missing[#missing + 1] = need end
    return false, 'no_capable_platform', missing
end

-- Persistence: validated restore of an encoded state (see GSA.codec); rejects anything unknown.
function F.encode(state) return GSA.codec.encode(state) end
function F.restore(raw)
    local d = GSA.codec.decode(raw)
    assert(type(d) == 'table' and type(d.owned) == 'table' and type(d.best_stars) == 'table'
        and type(d.deliveries) == 'table' and type(d.balance) == 'number' and d.balance >= 0, 'invalid fleet save')
    local s = F.new()
    for name, v in pairs(d.owned) do
        assert(v == true and F.platforms[name], 'invalid owned platform')
        s.owned[name] = true
    end
    for product, stars in pairs(d.best_stars) do
        assert(type(product) == 'string' and type(stars) == 'number' and stars >= 0, 'invalid stars')
        s.best_stars[product] = stars
    end
    for id, v in pairs(d.deliveries) do
        assert(type(id) == 'string' and v == true, 'invalid delivery')
        s.deliveries[id] = true
    end
    s.balance = d.balance
    return s
end
