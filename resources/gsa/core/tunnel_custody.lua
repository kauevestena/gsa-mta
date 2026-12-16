-- Necessary HIST-06 office predicates from already-inspected evidence snapshots.
-- No persistence, physical stop detection, mission approval or payment occurs here.
GSA = GSA or {}
local C = {}
GSA.tunnel_custody = C

local function id_set(ids)
    local set = {}
    for _, id in ipairs(ids) do
        assert(type(id) == 'string' and #id > 0 and not set[id], 'invalid or duplicate batch ID')
        set[id] = true
    end
    return set
end

local function collect(snapshot, recorded)
    local protected = id_set(snapshot.machine_protected_batch_ids)
    local manifest = id_set(snapshot.manifest_batch_ids)
    local batches, ticks, portals, slices = {}, {}, {}, {}
    local seen_batches, seen_ticks, seen_portals = {}, {}, {}

    for _, batch in ipairs(snapshot.artifacts) do
        local id = batch.id
        assert(type(id) == 'string' and #id > 0 and not seen_batches[id], 'invalid or duplicate artifact ID')
        seen_batches[id] = true
        if protected[id] and manifest[id] and batch.contract == 'HIST-06'
            and batch.stage == 'protected' and #batch.lidar_slices > 0 then
            batches[#batches + 1] = id
            for _, slice in ipairs(batch.lidar_slices) do
                local has_ranges = (recorded and type(slice.tunnel_ranges) == 'table')
                    or (not recorded and slice.tunnel_ranges == true)
                if has_ranges and slice.rack_calibrated == true then
                    local tick = slice.tick
                    assert(type(tick) == 'number' and tick >= 0 and tick % 1 == 0 and not seen_ticks[tick],
                        'invalid or duplicate eligible slice tick')
                    seen_ticks[tick] = true
                    ticks[#ticks + 1] = tick
                    local selected = slice
                    if recorded then selected = assert(GSA.tunnel_slice.reconstruct(slice)) end
                    slices[#slices + 1] = selected
                    local portal = selected.zupt_portal
                    if portal == 0 or portal == 1 then seen_portals[portal] = true end
                end
            end
        end
    end
    table.sort(batches)
    table.sort(ticks)
    for portal = 0, 1 do
        if seen_portals[portal] then portals[#portals + 1] = portal end
    end
    local result = {
        protected_lidar_batch_ids = batches, eligible_slice_ticks = ticks, distinct_zupt_portals = portals
    }
    if #batches > 0 then
        result.format_valid = #ticks > 0
        result.portal_stops_passed = #portals == 2
    end
    return result, slices
end

function C.evaluate(snapshot)
    local result = collect(snapshot, false)
    return result
end

-- The Office receives the receipt and the exact same selected slices in one pass.
-- Recorded input derives both scientific points and portal tags from measurements.
function C.inspect_for_office(snapshot, recorded)
    return collect(snapshot, recorded)
end
