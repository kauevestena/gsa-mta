-- Original HIST-11 centre-strip support after protected input preparation.
-- Does not run the wider fit, assess quality, or write the campaign.
GSA = GSA or {}
local F = {}
GSA.finale_sector_strip_support = F

local function finite(x)
    return type(x) == 'number' and x == x and math.abs(x) < math.huge
end

local function within(record, index)
    return type(record) == 'table' and finite(record.chainage_m)
        and record.chainage_m >= index and record.chainage_m < index+1
end

function F.support(case, index)
    assert(finite(index) and index >= 0 and index == math.floor(index), 'expected nonnegative station index')
    local lidar, usable, rut = 0, 0, 0
    local obstructed, occluded = false, false
    for _, p in ipairs(case.lidar) do
        if within(p, index) and p.synthetic_rain == false and finite(p.offset_m)
                and math.abs(p.offset_m) <= .125+1e-6 then
            lidar = lidar+1
        end
    end
    for _, frame in ipairs(case.camera) do
        if within(frame, index) and frame.strip_index == 0 then
            assert(type(frame.occluded) == 'boolean' and finite(frame.lens_obstruction)
                and finite(frame.rut_mm), 'invalid prepared camera observation')
            obstructed = obstructed or frame.lens_obstruction > .20
            occluded = occluded or frame.occluded
            if not frame.occluded and frame.lens_obstruction <= .20+1e-9 then
                usable = usable+1
                rut = rut+frame.rut_mm
            end
        end
    end
    local count = lidar+usable
    local result = {
        id=case.id, section_chainage_m=index+.5,
        lidar_count=lidar, usable_camera_count=usable, support_count=count,
    }
    if count < 4 or lidar == 0 or usable == 0 then
        result.gap_reason = obstructed and 'pavement.gap.lens_obstructed'
            or (occluded and 'pavement.gap.occluded' or 'pavement.gap.insufficient_samples')
    else
        result.rut_mm = rut/usable
    end
    return result
end
