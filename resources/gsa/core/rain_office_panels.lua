-- Read-only review of a bounded, prepared Night of Rain panel witness.
local L,D=GSA.rain_reference_layout,GSA.rain_office_density
local P={}
GSA.rain_office_panels=P

local HALF_WINDOW=0.8
local ABSOLUTE_LIMIT,RELATIVE_LIMIT,RELATIVE_MIN=0.20,0.10,5

local function review(samples)
    local site=L.read()
    local _,_,road,tolerance=L.office_bounds(site)
    local in_support,unique,ids,keys={},{},{},{}
    for _,sample in ipairs(samples) do
        assert(D.valid_prepared_point(sample),'invalid prepared panel return')
        if L.office_contains(site,sample.position_enu_m) then
            in_support[#in_support+1]=sample
            if not ids[sample.id] then
                ids[sample.id]=true
                local key=D.scientific_key(sample)
                if not keys[key] then
                    keys[key]=true
                    unique[#unique+1]=sample
                end
            end
        end
    end
    local counts,estimates={},{}
    local worst,no_panel=0,false
    for i,reference in ipairs(site.panels) do
        local q=reference.point
        local function inside(p)
            return p[1]>=q[1]-HALF_WINDOW and p[1]<=q[1]+HALF_WINDOW
                and p[2]>=q[2]-HALF_WINDOW and p[2]<=q[2]+HALF_WINDOW
                and p[3]>=road-tolerance and p[3]<=road+tolerance
        end
        local squares,hits=0,0
        for _,sample in ipairs(unique) do
            local p=sample.position_enu_m
            if inside(p) then
                local residual=p[3]-q[3]
                squares=squares+residual*residual
                hits=hits+1
            end
        end
        counts[i]=hits
        if hits==0 then no_panel=true else worst=math.max(worst,math.sqrt(squares/hits)) end
        -- Original checkpoint estimates consider distinct IDs per panel,
        -- independently of the cloud-wide scientific sample dedup above.
        local seen,sum,found={},0,0
        for _,sample in ipairs(in_support) do
            local p=sample.position_enu_m
            if inside(p) and not seen[sample.id] then
                seen[sample.id]=true
                sum=sum+p[3]
                found=found+1
            end
        end
        if found>=RELATIVE_MIN then estimates[i]=sum/found end
    end
    local pairs,sum_pairs=0,0
    for i=1,#site.panels-1 do
        if not estimates[i] or not estimates[i+1] then break end
        local observed=estimates[i+1]-estimates[i]
        local truth=site.panels[i+1].point[3]-site.panels[i].point[3]
        local error=observed-truth
        sum_pairs=sum_pairs+error*error
        pairs=pairs+1
    end
    local relative=pairs==2 and math.sqrt(sum_pairs/pairs) or nil
    local relative_status=not relative and 'insufficient_data' or
        (relative<=RELATIVE_LIMIT+1e-12 and 'passed' or 'failed')
    return {in_office=#in_support,plane_counts=counts,
        absolute_status=not no_panel and worst<=ABSOLUTE_LIMIT+1e-12 and 'passed' or 'failed',
        worst_plane_rmse_m=not no_panel and worst or nil,
        relative_status=relative_status,relative_rmse_m=relative,relative_pair_count=pairs}
end

function P.review(samples)
    assert(#samples<=256,'panel practice requires a bounded witness')
    return review(samples)
end

function P.review_prepared(samples)
    assert(#samples<=7200,'invalid full-size panel witness')
    return review(samples)
end

function P.prepared_example(residuals,additional)
    local rows={}
    local site=L.read()
    local function append(p)
        local id=#rows+1
        rows[id]={id=id,time_s=1+id/60,number=1,position_enu_m=p}
    end
    for i,panel in ipairs(site.panels) do
        local p=panel.point
        for j,residual in ipairs(residuals[i]) do
            append({p[1]-0.4+0.2*(j-1),p[2],p[3]+residual})
        end
    end
    for _,p in ipairs(additional or {}) do append({p[1],p[2],p[3]}) end
    return rows
end
