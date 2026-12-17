-- Original HIST-11 Office fit, after extractor and protected input selection.
-- Produces one observation or nil. Does not publish, score or settle a sector.
GSA = GSA or {}
local F = {}
GSA.finale_sector_pavement_fit = F

local function finite(x)
    return type(x) == 'number' and x == x and math.abs(x) < math.huge
end

function F.observe(case)
    if case.extractor_explicit_gap ~= false then return nil end
    local points = case.section_points_enu_m
    local station = case.station_center_en_m
    local rut = case.extracted_rut_depth_mm
    if type(points) ~= 'table' or #points < 15 or type(station) ~= 'table'
            or not finite(station[1]) or not finite(station[2]) or not finite(rut) then return nil end
    local count = #points
    local e0, n0, u0 = 0, 0, 0
    for i=1,count do
        local p = points[i]
        if type(p) ~= 'table' or not finite(p[1]) or not finite(p[2]) or not finite(p[3]) then return nil end
        e0, n0, u0 = e0+p[1], n0+p[2], u0+p[3]
    end
    e0, n0, u0 = e0/count, n0/count, u0/count
    local ee, en, nn, eu, nu = 0, 0, 0, 0, 0
    for i=1,count do
        local p = points[i]
        local e, n, u = p[1]-e0, p[2]-n0, p[3]-u0
        ee, en, nn, eu, nu = ee+e*e, en+e*n, nn+n*n, eu+e*u, nu+n*u
    end
    local determinant = ee*nn-en*en
    if not finite(determinant) or determinant <= 1e-8 then return nil end
    local grade = (eu*nn-nu*en)/determinant
    local crossfall = (nu*ee-eu*en)/determinant
    local ss = 0
    for i=1,count do
        local p = points[i]
        local residual = p[3]-u0-grade*(p[1]-e0)-crossfall*(p[2]-n0)
        ss = ss+residual*residual
    end
    local rmse = math.sqrt(ss/count)
    local elevation = u0+grade*(station[1]-e0)+crossfall*(station[2]-n0)
    if not finite(elevation) or not finite(grade) or not finite(crossfall) or not finite(rmse) then return nil end
    return {
        elevation_m=elevation, grade_fraction=grade, crossfall_fraction=crossfall,
        fit_vertical_rmse_m=rmse, rut_depth_mm=rut,
        simulated_iri_m_per_km=1.2+100*math.sqrt(math.max(0, rmse*rmse-.004*.004)),
        lidar_count=count,
    }
end
