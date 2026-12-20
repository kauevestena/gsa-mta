-- Original HIST-11 entry checks only. These functions never commit or relabel data.
GSA = GSA or {}
local F = {}
GSA.finale_sector_field = F
local Geometry = GSA.finale_sector_geometry

local transfer_states = {accepted=true, collecting=true, rework=true}
local active_states = {
    accepted=true, collecting=true, rework=true, ready_to_process=true,
    processing=true, in_qc=true, ready_to_deliver=true,
}

local function finite(v)
    return type(v) == 'number' and v == v and math.abs(v) < math.huge
end

local function eligible(state)
    return type(state) == 'table' and state.contract == 'HIST-11'
        and state.area == 'sao_datum_final_corridors' and state.product == 'pavement_profile'
        and state.mode == 'van' and finite(state.speed_m_s)
        and finite(state.now_s) and state.now_s >= 0
        and finite(state.expires_s) and state.now_s <= state.expires_s
end

function F.collect_sector(state, position)
    if not eligible(state) or not active_states[state.state] or state.owned ~= true
            or state.disabled ~= false or math.abs(state.speed_m_s) < 1 then
        return nil
    end
    local sector = Geometry.lane_at(position)
    if state.first_slice_corridor == nil or state.first_slice_corridor == sector then return sector end
end

function F.offload_sector(state, position)
    if not eligible(state) or not transfer_states[state.state] or math.abs(state.speed_m_s) > .5 then
        return nil
    end
    local pad = Geometry.upload_at(position)
    if pad == nil or pad ~= state.first_slice_corridor then return nil end
    for _, name in ipairs({'pending_lidar_returns','pending_photos','pending_boundary_shots'}) do
        local count = state[name]
        if finite(count) and count >= 1 and count % 1 == 0 then return pad end
    end
end

-- Original official delivery blocks on pending LiDAR before reading any
-- earlier protected batch. A clear buffer merely allows review to begin.
function F.delivery_entry(pending_lidar_returns)
    if not finite(pending_lidar_returns) or pending_lidar_returns<0 or pending_lidar_returns%1~=0 then
        return false,'invalid_buffer'
    end
    if pending_lidar_returns>0 then return false,'upload_first' end
    return true,'review_protected'
end


-- Prepared calendar comparison; not a quality or settlement decision.
-- Both clocks are the same non-resetting in-game calendar.
function F.calendar_window(accepted_calendar_s, office_calendar_s)
    if not finite(accepted_calendar_s) or not finite(office_calendar_s)
            or accepted_calendar_s < 0 or office_calendar_s < accepted_calendar_s then return nil end
    if office_calendar_s > accepted_calendar_s + 30 * 3600 then return 'expired' end
    local late = math.max(0, (office_calendar_s - (accepted_calendar_s + 24 * 3600)) / 3600)
    return late > 0 and 'late' or 'on_time', math.min(.5, late * .05)
end
