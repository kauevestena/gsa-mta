-- HIST-07's height-form gate only. Control bindings must come from a trusted office adapter.
-- Expected orthometric heights are calculated privately and not returned as form cues.
GSA = GSA or {}
local F = {}
GSA.viaduct_height_form = F

local tolerance_m = 0.02
local required = {V01 = true, V02 = true, V03 = true}
local valid = 'cq.viaduct_height_reference_valid'
local incomplete = 'city.viaduct.incomplete_heights'
local swapped = 'cq.error.vertical_reference_h_and_orthometric_H_swapped'
local outside = 'cq.error.vertical_reference_tolerance_exceeded'

-- Fresh public cues only. Practice must not expose the calculated answer.
function F.published_controls()
    return {
        {id='V01',h_m=100.8,n_g_m=11.2235},
        {id='V02',h_m=101.0,n_g_m=11.2815},
        {id='V03',h_m=101.2,n_g_m=11.3395}
    }
end

local function finite(value)
    return type(value) == 'number' and math.abs(value) < math.huge
end

local function field_errors(control, h, orthometric)
    local expected_h, expected_orthometric = control.h_m, control.h_m - control.n_g_m
    local maximum = math.max(math.abs(h - expected_h), math.abs(orthometric - expected_orthometric))
    local reversed = control.n_g_m > 2 * tolerance_m and math.abs(h - expected_orthometric) <= tolerance_m
        and math.abs(orthometric - expected_h) <= tolerance_m
    return maximum, reversed
end

-- Return only a diagnosis for a single standalone practice attempt.
function F.practice(control, h, orthometric)
    if not finite(h) or not finite(orthometric) then return 'invalid' end
    local maximum, reversed = field_errors(control, h, orthometric)
    if reversed then return 'swapped' end
    return maximum <= tolerance_m and 'passed' or 'retry'
end

function F.evaluate(controls, submissions)
    local by_id = {}
    assert(#controls == 3, 'expected the three published HIST-07 controls')
    for _, control in ipairs(controls) do
        assert(required[control.id] and not by_id[control.id] and finite(control.h_m)
            and finite(control.n_g_m) and finite(control.h_m-control.n_g_m), 'invalid published HIST-07 control')
        by_id[control.id] = control
    end

    local count = #submissions
    local function result(reason, maximum)
        return {height_gate_passed = reason == valid, reason_key = reason,
            evaluated_controls = count, max_field_error_m = maximum}
    end
    if count ~= 3 then return result(incomplete) end
    local seen = {}
    for key, row in pairs(submissions) do
        if type(key) ~= 'number' or key < 1 or key > count or key % 1 ~= 0 or type(row) ~= 'table'
            or not by_id[row.id] or seen[row.id] or row.bound_control ~= row.id
            or not finite(row.reported_h_m) or not finite(row.reported_orthometric_m) then
            return result(incomplete)
        end
        seen[row.id] = true
    end
    if not (seen.V01 and seen.V02 and seen.V03) then return result(incomplete) end

    local maximum, heights_swapped = 0, false
    for _, row in ipairs(submissions) do
        local error_m, reversed = field_errors(by_id[row.id], row.reported_h_m, row.reported_orthometric_m)
        maximum = math.max(maximum, error_m)
        heights_swapped = heights_swapped or reversed
    end
    if heights_swapped then return result(swapped, maximum) end
    return result(maximum <= tolerance_m and valid or outside, maximum)
end
