-- Original HIST-11 per-sector conjunction on prepared Office evidence.
GSA = GSA or {}
local F = {}
GSA.finale_sector_review = F

local sectors = {
    {'final_sector_old_center', 'Old Center'}, {'final_sector_port', 'Port'},
    {'final_sector_waterfront', 'Waterfront'}, {'final_sector_serra', 'Serra'}
}

function F.review(protected, quality)
    local uploaded, by_id = {}, {}
    for _, batch in ipairs(protected) do
        if batch.lidar_slice_count > 0 then uploaded[batch.sector_id] = true end
    end
    for _, row in ipairs(quality) do by_id[row.id] = row end

    local result = {passed = false, uploaded_ids = {}, passed_ids = {}, sectors = {}}
    for _, sector in ipairs(sectors) do
        local id, name = sector[1], sector[2]
        local qc = by_id[id] or {}
        local reason
        if not uploaded[id] then
            reason = 'missing_upload'
        else
            result.uploaded_ids[#result.uploaded_ids+1] = id
            if qc.cloud_pass ~= true then
                reason = 'cloud_review'
            elseif qc.pavement_pass ~= true then
                reason = 'pavement_review'
            else
                result.passed_ids[#result.passed_ids+1] = id
                reason = 'complete'
            end
        end
        result.sectors[#result.sectors+1] = {id=id, title=name, reason=reason}
    end
    result.passed = #result.passed_ids == #sectors
    return result
end

local minimum_gate = {
    lidar_coverage = true,
    lidar_density_points_per_m2 = true,
    pavement_coverage = true,
}

local function takes_priority(name, next, incumbent)
    if next.passed ~= incumbent.passed then return not next.passed end
    if next.value == nil then return incumbent.value ~= nil end
    if incumbent.value == nil or next.value == incumbent.value then return false end
    if minimum_gate[name] then return next.value < incumbent.value end
    return next.value > incumbent.value
end

-- Presentation summary for the separately evaluated Office sectors. Keep
-- status precedence and stable ties without altering acceptance or reward.
function F.summarize(quality, upload_failure, format_failure)
    local by_id, order, selected, seen = {}, {}, {}, {}
    local result = {metrics={}, reasons={}, areas={}}
    for _, report in ipairs(quality) do by_id[report.id] = report end

    local function remember_reason(reason)
        if reason ~= nil and not seen[reason] then
            seen[reason] = true
            result.reasons[#result.reasons+1] = reason
        end
    end

    local function admit_metrics(group, sector_id)
        for _, row in ipairs(group) do
            local name = row.name
            local item = {name=name, sector_id=sector_id, status=row.status,
                passed=row.status == 'passed', value=row.value}
            if not selected[name] then
                order[#order+1] = name
                selected[name] = item
            elseif takes_priority(name, item, selected[name]) then
                selected[name] = item
            end
        end
    end

    for _, sector in ipairs(sectors) do
        local sector_id = sector[1]
        local report = by_id[sector_id]
        if report then
            admit_metrics(report.cloud_metrics, sector_id)
            admit_metrics(report.pavement_metrics, sector_id)
            for _, reason in ipairs(report.reasons) do remember_reason(reason) end
            for _, area in ipairs(report.areas) do result.areas[#result.areas+1] = area end
        end
    end
    remember_reason(upload_failure)
    remember_reason(format_failure)
    for i, name in ipairs(order) do result.metrics[i] = selected[name] end
    return result
end

-- Project only verified scientific rows into the existing original roll-up.
-- A missing independent plane sample was +infinity and failed in the
-- original evaluator; an absent pavement RMSE was insufficient data.
-- Preserve the distinction without returning a non-finite JSON number.
-- No upload/format predicate, approval, recollection geometry or settlement.
local pavement_rows = {
    {'pavement_elevation_rmse_m','cq.failure.pavement_elevation_rmse'},
    {'pavement_cross_slope_rmse','cq.failure.pavement_cross_slope'},
    {'pavement_rut_depth_rmse_mm','cq.failure.pavement_rut_depth'},
    {'pavement_iri_rmse_m_per_km','cq.failure.pavement_iri_roughness'},
}
local function finite_nonnegative(v)
    return type(v)=='number' and v>=0 and v<math.huge
end
local function row(name,value,passed)
    return {name=name,value=value,status=passed and 'passed' or 'failed'}
end
function F.protected_scientific_metrics(reports)
    if type(reports)~='table' or #reports~=#sectors then return nil end
    local quality={}
    for i,sector in ipairs(sectors) do
        local r=reports[i]
        local q=type(r)=='table' and r.review
        if type(q)~='table' or r.sector~=sector[1] or q.id~=sector[1]
                or type(q.cloud)~='table' or type(q.pavement)~='table' then return nil end
        local g,p,road=q.cloud.grid,q.cloud.planes,q.pavement.pavement
        if type(g)~='table' or type(p)~='table' or type(road)~='table'
                or not finite_nonnegative(g.coverage) or g.coverage>1
                or not finite_nonnegative(g.mean_density)
                or type(g.coverage_pass)~='boolean' or type(g.density_pass)~='boolean'
                or type(p.passes)~='boolean' or type(p.patches)~='table' or #p.patches~=2
                or not finite_nonnegative(road.coverage) or road.coverage>1
                or type(road.failure_keys)~='table' then return nil end
        local worst=0
        local all_planes=true
        for _,patch in ipairs(p.patches) do
            if type(patch)~='table' or not finite_nonnegative(patch.sample_count)
                    or patch.sample_count%1~=0 or type(patch.passed)~='boolean' then return nil end
            if patch.sample_count==0 then
                if patch.passed or patch.rmse_m~=nil then return nil end
                worst=math.huge
            else
                if not finite_nonnegative(patch.rmse_m) then return nil end
                worst=math.max(worst,patch.rmse_m)
            end
            all_planes=all_planes and patch.passed
        end
        if all_planes~=p.passes then return nil end
        local failures={}
        for _,key in ipairs(road.failure_keys) do
            if type(key)~='string' then return nil end
            failures[key]=true
        end
        local cloud={row('lidar_coverage',g.coverage,g.coverage_pass),
            row('lidar_density_points_per_m2',g.mean_density,g.density_pass),
            row('plane_to_plane_rmse_m',worst,p.passes)}
        local pavement={row('pavement_coverage',road.coverage,not failures['cq.failure.pavement_coverage'])}
        if road.rmse~=nil and (type(road.rmse)~='table' or #road.rmse~=4) then return nil end
        for j,metric in ipairs(pavement_rows) do
            if road.rmse==nil then
                if not failures[metric[2]] then return nil end
                pavement[#pavement+1]={name=metric[1],status='insufficient_data'}
            else
                if not finite_nonnegative(road.rmse[j]) then return nil end
                pavement[#pavement+1]=row(metric[1],road.rmse[j],not failures[metric[2]])
            end
        end
        quality[i]={id=sector[1],cloud_metrics=cloud,pavement_metrics=pavement,reasons={},areas={}}
    end
    local selected=F.summarize(quality).metrics
    for _,metric in ipairs(selected) do
        if metric.value==math.huge then
            metric.value=nil
            metric.unbounded=true
        end
    end
    return selected
end

-- Translate actual replay gaps to the original bounded Office boxes.
-- Canonical manifest surface IDs are distinct from sector IDs.
local surface_ids={'old_center_ring_surface','port_tunnel_mouth_surface',
    'waterfront_promenade_surface','serra_works_surface'}
function F.protected_scientific_guidance(reports)
    if type(reports)~='table' or #reports~=#sectors then return nil end
    local G=GSA.finale_sector_geometry
    local reasons,areas,seen={},{},{}
    local upload_required=false
    local function add_reason(key)
        if not seen[key] then reasons[#reasons+1]=key;seen[key]=true end
    end
    local function reason_group(keys)
        if type(keys)~='table' then return false end
        local ordered={}
        for i,key in ipairs(keys) do
            if type(key)~='string' then return false end
            ordered[i]=key
        end
        table.sort(ordered)
        for _,key in ipairs(ordered) do add_reason(key) end
        return true
    end
    local function box(id,key,center,extents,missing)
        areas[#areas+1]={area_id=id,reason_key=key,center_enu_m=center,
            extents_enu_m=extents,missing_feature_ids=missing}
    end
    for i,sector in ipairs(sectors) do
        local r=reports[i]
        local q=type(r)=='table' and r.review
        local id=sector[1]
        if type(q)~='table' or q.id~=id or r.sector~=id or type(q.uploaded)~='boolean'
                or type(q.cloud)~='table' or type(q.pavement)~='table' then return nil end
        local g,p,road=q.cloud.grid,q.cloud.planes,q.pavement.pavement
        if type(g)~='table' or type(g.sparse_cells)~='table' or type(p)~='table'
                or type(p.patches)~='table' or #p.patches~=2 or type(p.recollect)~='table'
                or type(road)~='table' or type(road.recollect_sections)~='table' then return nil end
        if not reason_group(q.cloud.reasons) or not reason_group(road.failure_keys) then return nil end
        upload_required=upload_required or not q.uploaded
        local anchor=G.anchors(id)
        local west,north,east=anchor.start[1],anchor.start[2],anchor.finish[1]
        local half=anchor.view_half_width_m
        local south,base=north-half,G.surface_up(id,west,north)
        local grid=GSA.finale_sector_cloud_grid.grid({west,south,east,north+half},2)
        local previous=-1
        -- Original raster order: north row first, east index second.
        -- The final northern row is clipped to 0.5 m, not 2 m.
        for _,cell in ipairs(g.sparse_cells) do
            if type(cell)~='table' or not finite_nonnegative(cell.east_index)
                    or not finite_nonnegative(cell.north_index)
                    or cell.east_index%1~=0 or cell.north_index%1~=0
                    or cell.east_index>=grid.east.cells or cell.north_index>=grid.north.cells
                    or cell.reason~='cq.failure.lidar_density' then return nil end
            local order=cell.north_index*grid.east.cells+cell.east_index
            if order<=previous then return nil end
            previous=order
            local x0,x1=grid.east.bounds[cell.east_index+1],grid.east.bounds[cell.east_index+2]
            local y0,y1=grid.north.bounds[cell.north_index+1],grid.north.bounds[cell.north_index+2]
            box(string.format('%s:c_%d_%d',surface_ids[i],cell.east_index,cell.north_index),
                cell.reason,{(x0+x1)*.5,(y0+y1)*.5,base},{(x1-x0)*.5,(y1-y0)*.5,2},{})
        end
        -- Planes follow grid cells in the original check-patch order.
        -- A missing check is never assigned an invented residual.
        for j,ref in ipairs(G.cloud_check_patches(id)) do
            local patch=p.patches[j]
            if type(patch)~='table' or patch.id~=ref.id or type(patch.passed)~='boolean' then return nil end
            local key=p.recollect[ref.id]
            if patch.passed then
                if key~=nil then return nil end
            else
                local wanted=patch.sample_count==0 and 'cq.failure.plane_no_samples'
                    or 'cq.failure.plane_rmse_exceeded'
                if key~=wanted then return nil end
                local c=ref.center_enu_m
                box('plane:'..ref.id,key,{c[1],c[2],((c[3]-.4)+(c[3]+.4))*.5},
                    {1,ref.half_width_m,.5},{})
            end
        end
        previous=-1
        for _,section in ipairs(road.recollect_sections) do
            if type(section)~='string' then return nil end
            local prefix=id..'_strip_0_st_'
            if section:sub(1,#prefix)~=prefix then return nil end
            local suffix=section:sub(#prefix+1)
            local station=tonumber(suffix)
            if not station or not suffix:match('^%d%d%d$') or station>=east-west or station<=previous then return nil end
            previous=station
            local x=west+station+.5
            box('pavement:'..section,'cq.failure.pavement_section_sparse_or_missing',
                {x,north,G.surface_up(id,x,north)},{5,2.5,1},{section})
        end
    end
    if upload_required then add_reason('city.finale.upload_required') end
    return {reasons=reasons,areas=areas}
end
