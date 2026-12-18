-- Original HIST-11 pavement review of retained, georeferenced Office inputs.
-- Cloud QC, live uploads and settlement remain separate.
GSA = GSA or {}
local F = {}
GSA.finale_sector_pavement_replay = F
local G, S = GSA.finale_sector_geometry, GSA.finale_sector_strip_support
local P, Q = GSA.finale_sector_pavement_fit, GSA.finale_sector_pavement_qc

local function bin(bins, local_e, length)
    if local_e < 0 or local_e >= length then return nil end
    local index = math.floor(local_e)
    if not bins[index] then bins[index] = {lidar={},camera={},wide={}} end
    return bins[index]
end

local function round_rut(rut)
    local scaled = rut*1000
    local lower = math.floor(scaled)
    local distance = scaled-lower
    if distance > .5 or (distance == .5 and lower%2 ~= 0) then lower = lower+1 end
    return lower/1000
end

function F.review(sector_id, lidar, camera)
    local a = assert(G.anchors(sector_id), 'unknown finale sector')
    local e, n = a.start[1], a.start[2]
    local length = a.finish[1]-e
    local bins, truth, observations, measured, support_gaps = {}, {}, {}, {}, {}
    for _, sample in ipairs(lidar) do
        if sample.synthetic_rain == false then
            local p = sample.position_enu_m
            local chainage, offset = p[1]-e, p[2]-n
            if math.abs(offset) <= a.view_half_width_m then
                local b = bin(bins,chainage,length)
                if b then
                    b.lidar[#b.lidar+1] = {chainage_m=chainage,offset_m=offset,synthetic_rain=false}
                    b.wide[#b.wide+1] = p
                end
            end
        end
    end
    for _, frame in ipairs(camera) do
        local b = bin(bins,frame.chainage_m,length)
        if b then b.camera[#b.camera+1] = frame end
    end
    local empty = {lidar={},camera={},wide={}}
    for index=0,length-1 do
        local id = string.format('%s_strip_0_st_%03d',sector_id,index)
        local center = e+index+.5
        truth[#truth+1] = {section_id=id,values={G.surface_up(sector_id,center,n),a.crossfall_fraction,0,1.2}}
        local b = bins[index] or empty
        local support = S.support(b,index)
        if support.gap_reason then
            support_gaps[id] = support.gap_reason
        else
            local fit = P.observe({section_points_enu_m=b.wide,station_center_en_m={center,n},
                extractor_explicit_gap=false,extracted_rut_depth_mm=round_rut(support.rut_mm)})
            if fit then
                fit.section_id, fit.chainage_m = id, support.section_chainage_m
                measured[id] = fit
                observations[#observations+1] = {section_id=id,point_count=fit.lidar_count,
                    values={fit.elevation_m,fit.crossfall_fraction,fit.rut_depth_mm,fit.simulated_iri_m_per_km}}
            end
        end
    end
    return {support_gaps=support_gaps, measurements=measured, pavement=Q.review(truth,observations)}
end


-- Route already-protected, georeferenced records through original Office
-- custody/calibration/surface selection before the wide fit. Pending records
-- are deliberately outside this entry point. A rejected rack still arrived.
function F.review_protected(sector_id, protected_batches)
    local selected = GSA.finale_sector_office_preparation.select(protected_batches, sector_id)
    local result = F.review(sector_id, selected.samples, selected.frames)
    result.uploaded = selected.uploaded
    result.retained_returns, result.retained_frames = #selected.samples, #selected.frames
    return result
end
