-- HIST-07 replay from measured angles/ranges and the saved mount.
-- The caller, not the geometry replay, must verify protected custody.
GSA = GSA or {}
local V = {max_projection_returns=128}
GSA.viaduct_lidar_slice = V
local Polar = assert(GSA.tunnel_slice)
local Range = assert(GSA.viaduct_field_range)
local AREA = 'port_viaduct'
local invalid = 'invalid_viaduct_protected_slice_input'

local function prepare(slice)
    assert(Polar.valid_calibrated_header(slice), 'invalid calibrated viaduct slice')
    assert(Polar.valid_mount(slice.mount), 'invalid capture-time viaduct mount')
    assert(Polar.valid_return_array(slice.returns, 1, 1024), 'invalid viaduct return count')
    local solved = Range.solve(slice.viaduct_ranges, slice.time_s)
    return Polar.prepare_return_projection(slice,solved)
end

local function viaduct_rows(rows)
    for _, row in ipairs(rows) do
        row.spurious_rain, row.rain = row.rain, nil
    end
    return rows
end

function V.reconstruct(slice)
    return {tick=slice.tick,samples=viaduct_rows(prepare(slice)(1,#slice.returns))}
end

-- One calibrated slice from an already verified immutable snapshot.
-- Windows keep the original physical tick and return ordinal, rather than
-- synthesizing shorter captures that would restart sample IDs at zero.
function V.prepare_slice(slice)
    local project=prepare(slice)
    local first,count=1,#slice.returns
    return {
        tick=slice.tick,
        step=function(limit)
            if type(limit)~='number' or limit<1 or limit>V.max_projection_returns or limit%1~=0 then
                return nil,'invalid_projection_budget'
            end
            if first>count then return {},true end
            local last=math.min(first+limit-1,count)
            local rows=viaduct_rows(project(first,last))
            first=last+1
            return rows,first>count
        end
    }
end

-- Accept only the already-protected LiDAR batch list of the active contract.
-- Batch IDs stay separate from the corridor/calibration filter on slices.
function V.replay_already_protected_batches(batches)
    if not Polar.valid_return_array(batches, 0, math.huge) then return nil, invalid end
    local ids, replays = {}, {}
    for _, batch in ipairs(batches) do
        if type(batch) ~= 'table' or type(batch.id) ~= 'string' or batch.id == ''
                or not Polar.valid_return_array(batch.slices, 1, math.huge) then return nil, invalid end
        ids[#ids+1] = batch.id
        for _, slice in ipairs(batch.slices) do
            if type(slice) ~= 'table' or type(slice.rack_calibrated) ~= 'boolean' then return nil, invalid end
            local record = slice.viaduct_ranges
            if record ~= nil and (type(record) ~= 'table' or type(record.corridor) ~= 'string') then
                return nil, invalid
            end
            if slice.rack_calibrated and record and record.corridor == AREA then
                local ok, replay = pcall(V.reconstruct, slice)
                if not ok then return nil, invalid end
                replay.ordinal = #replays + 1
                replays[#replays+1] = replay
            end
        end
    end
    table.sort(replays, function(a, b)
        if a.tick == b.tick then return a.ordinal < b.ordinal end
        return a.tick < b.tick
    end)
    local rows = {}
    for _, replay in ipairs(replays) do
        for _, sample in ipairs(replay.samples) do rows[#rows+1] = sample end
    end
    return {batch_ids=ids, samples=rows}
end
