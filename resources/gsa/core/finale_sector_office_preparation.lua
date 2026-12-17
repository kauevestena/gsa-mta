-- Original HIST-11 Office selection after range/mount reconstruction.
-- Takes protected batches only. Returns independent lists of selected IDs.
GSA = GSA or {}
local F = {}
GSA.finale_sector_office_preparation = F
local G = GSA.finale_sector_geometry

local function finite(x)
    return type(x) == 'number' and x == x and math.abs(x) < math.huge
end

function F.prepare(batches, sector_id)
    local anchor = assert(G.anchors(sector_id), 'unknown finale sector')
    local east, north = anchor.start[1], anchor.start[2]
    local length = anchor.finish[1]-east
    local result = {uploaded=false, cloud_input_ids={}, frame_ids={}, station_bins={}}
    local bins = {}
    for _, batch in ipairs(batches) do
        if batch.sector == sector_id then
            for _, slice in ipairs(batch.slices) do
                result.uploaded = true
                if slice.rack_needs_calibration == false then
                    if type(slice.frame_id) == 'string' then result.frame_ids[#result.frame_ids+1] = slice.frame_id end
                    for _, sample in ipairs(slice.samples) do
                        local p = sample.position_enu_m
                        if sample.synthetic_rain == false and finite(p[1]) and finite(p[2]) and finite(p[3])
                                and math.abs(p[3]-G.surface_up(sector_id,p[1],p[2])) <= .4 then
                            result.cloud_input_ids[#result.cloud_input_ids+1] = sample.id
                            local chainage = p[1]-east
                            if chainage >= 0 and chainage < length and math.abs(p[2]-north) <= anchor.view_half_width_m then
                                local metre = math.floor(chainage)
                                if not bins[metre] then bins[metre] = {} end
                                local ids = bins[metre]
                                ids[#ids+1] = sample.id
                            end
                        end
                    end
                end
            end
        end
    end
    for metre=0,length-1 do
        if bins[metre] then result.station_bins[#result.station_bins+1] = {chainage_m=metre,ids=bins[metre]} end
    end
    return result
end
