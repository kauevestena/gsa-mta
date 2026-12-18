-- Original HIST-11 Office selection after range/mount reconstruction.
-- Takes protected batches only. Returns independent lists of selected IDs.
GSA = GSA or {}
local F = {}
GSA.finale_sector_office_preparation = F
local G = GSA.finale_sector_geometry

local function finite(x)
    return type(x) == 'number' and x == x and math.abs(x) < math.huge
end

-- Only already-protected batches belong here. The supplied records are
-- georeferenced by the caller; this function neither uploads nor copies them.
function F.select(protected_batches, sector_id)
    assert(G.anchors(sector_id), 'unknown finale sector')
    local result = {uploaded=false, samples={}, frames={}, frame_ids={}}
    for _, batch in ipairs(protected_batches) do
        if batch.sector == sector_id then
            for _, slice in ipairs(batch.slices) do
                result.uploaded = true
                if slice.rack_needs_calibration == false then
                    if type(slice.frame_id) == 'string' then result.frame_ids[#result.frame_ids+1] = slice.frame_id end
                    if type(slice.pavement_frame) == 'table' then
                        result.frames[#result.frames+1] = slice.pavement_frame
                    end
                    for _, sample in ipairs(slice.samples) do
                        local p = sample.position_enu_m
                        if sample.synthetic_rain == false and finite(p[1]) and finite(p[2]) and finite(p[3])
                                and math.abs(p[3]-G.surface_up(sector_id,p[1],p[2])) <= .4 then
                            result.samples[#result.samples+1] = sample
                        end
                    end
                end
            end
        end
    end
    return result
end

function F.prepare(batches, sector_id)
    local selected = F.select(batches, sector_id)
    local anchor = G.anchors(sector_id)
    local east, north = anchor.start[1], anchor.start[2]
    local length = anchor.finish[1]-east
    local result = {uploaded=selected.uploaded, cloud_input_ids={}, frame_ids=selected.frame_ids, station_bins={}}
    local bins = {}
    for _, sample in ipairs(selected.samples) do
        result.cloud_input_ids[#result.cloud_input_ids+1] = sample.id
        local p = sample.position_enu_m
        local chainage = p[1]-east
        if chainage >= 0 and chainage < length and math.abs(p[2]-north) <= anchor.view_half_width_m then
            local metre = math.floor(chainage)
            if not bins[metre] then bins[metre] = {} end
            local ids = bins[metre]
            ids[#ids+1] = sample.id
        end
    end
    for metre=0,length-1 do
        if bins[metre] then result.station_bins[#result.station_bins+1] = {chainage_m=metre,ids=bins[metre]} end
    end
    return result
end

-- Evaluate the same protected, georeferenced evidence twice, using separate
-- cloud and pavement gates. Cloud identity deduplication must not alter the
-- raw retained point set used by the original pavement fitter.
function F.review_sector(protected_batches, sector_id)
    local prepared = F.select(protected_batches, sector_id)
    local cloud = GSA.finale_sector_cloud_replay.review(sector_id, prepared.samples)
    local pavement = GSA.finale_sector_pavement_replay.review(sector_id, prepared.samples, prepared.frames)
    return {id=sector_id, uploaded=prepared.uploaded, cloud=cloud, pavement=pavement,
        passes=prepared.uploaded and cloud.passes and pavement.pavement.passes}
end
