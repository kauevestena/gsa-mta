-- Bounded post-recipe HIST-08 quality review of a detached, immutable cloud.
-- Match the prepared density and panel witnesses without an unbounded tick.
-- This produces a report, not an approval, payment, or campaign transition.
local L,D=GSA.rain_reference_layout,GSA.rain_office_density
local Q={max_returns=160000,work_per_tick=2048}
GSA.rain_quality_stream=Q
local SIDE,MIN_DENSITY,MIN_COVERAGE=2,5,.9
local HALF_WINDOW,ABSOLUTE_LIMIT,RELATIVE_LIMIT,RELATIVE_MIN=.8,.20,.10,5

local function valid(sample)
    if not D.valid_prepared_point(sample) then return false end
    local p=sample.position_enu_m
    return math.abs(p[1])*1e5<2^53 and math.abs(p[2])*1e5<2^53 and math.abs(p[3])*1e5<2^53
end

function Q.start(samples,schedule,current,done)
    if type(done)~='function' then return end
    if type(samples)~='table' or #samples>Q.max_returns or type(schedule)~='function'
            or type(current)~='function' then return done(false,'invalid_quality_input') end
    local n,site=#samples,L.read()
    local lo,hi,road,tolerance=L.office_bounds(site)
    local nx,ny=(hi[1]-lo[1])/SIDE,(hi[2]-lo[2])/SIDE
    local total,area=nx*ny,(hi[1]-lo[1])*(hi[2]-lo[2])
    local counts,ids,keys={},{},{}
    local submitted,unique=0,0
    local cell_counts,occupied,gaps,seen_sections=0,{},{},{}
    local panels={}
    for i,reference in ipairs(site.panels) do
        local p=reference.point
        panels[i]={q=p,lo_x=p[1]-HALF_WINDOW,hi_x=p[1]+HALF_WINDOW,
            lo_y=p[2]-HALF_WINDOW,hi_y=p[2]+HALF_WINDOW,
            squares=0,hits=0,seen={},sum=0,found=0}
    end
    local key,verified,index,phase=nil,0,1,'keys'
    local finished,queued=false,false
    local function finish(ok,value)
        if finished then return end
        finished=true
        done(ok,value)
    end
    local function visit(sample)
        if not valid(sample) then return false end
        local p=sample.position_enu_m
        if not L.office_contains(site,p) then return true end
        submitted=submitted+1
        local scientific=false
        if not ids[sample.id] then
            ids[sample.id]=true
            local signature=D.scientific_key(sample)
            if not keys[signature] then
                keys[signature]=true
                scientific=true
                local east=math.min(nx-1,math.floor((p[1]-lo[1])/SIDE))
                local north=math.min(ny-1,math.floor((p[2]-lo[2])/SIDE))
                local cell=east*ny+north+1
                counts[cell]=(counts[cell] or 0)+1
                unique=unique+1
            end
        end
        -- Independent per-panel ID dedup, including a later return when an
        -- earlier occurrence of its ID was outside this panel. The absolute
        -- plane still uses the original global scientific dedup and ordering.
        for _,panel in ipairs(panels) do
            if p[1]>=panel.lo_x and p[1]<=panel.hi_x and p[2]>=panel.lo_y and p[2]<=panel.hi_y
                    and p[3]>=road-tolerance and p[3]<=road+tolerance then
                if scientific then
                    local residual=p[3]-panel.q[3]
                    panel.squares=panel.squares+residual*residual
                    panel.hits=panel.hits+1
                end
                if not panel.seen[sample.id] then
                    panel.seen[sample.id]=true
                    panel.sum=panel.sum+p[3]
                    panel.found=panel.found+1
                end
            end
        end
        return true
    end
    local function result()
        local coverage,density=cell_counts/total,unique/area
        local density_report={in_support=submitted,unique=unique,covered=cell_counts,useful_cells=total,
            useful_area_m2=area,coverage=coverage,mean_density=density,
            coverage_pass=unique>0 and coverage+1e-12>=MIN_COVERAGE,
            mean_density_pass=unique>0 and density+1e-12>=MIN_DENSITY,occupied_cells=occupied,
            gap_section_starts_m=gaps}
        local hits,estimates,worst,no_panel={},{},0,false
        for i,panel in ipairs(panels) do
            hits[i]=panel.hits
            if panel.hits==0 then no_panel=true else worst=math.max(worst,math.sqrt(panel.squares/panel.hits)) end
            if panel.found>=RELATIVE_MIN then estimates[i]=panel.sum/panel.found end
        end
        local pairs,sum=0,0
        for i=1,#panels-1 do
            if not estimates[i] or not estimates[i+1] then break end
            local observed=estimates[i+1]-estimates[i]
            local truth=panels[i+1].q[3]-panels[i].q[3]
            local e=observed-truth
            sum=sum+e*e;pairs=pairs+1
        end
        local relative=pairs==2 and math.sqrt(sum/pairs) or nil
        local panel_report={in_office=submitted,plane_counts=hits,
            absolute_status=not no_panel and worst<=ABSOLUTE_LIMIT+1e-12 and 'passed' or 'failed',
            worst_plane_rmse_m=not no_panel and worst or nil,
            relative_status=not relative and 'insufficient_data' or
                (relative<=RELATIVE_LIMIT+1e-12 and 'passed' or 'failed'),
            relative_rmse_m=relative,relative_pair_count=pairs}
        return {density=density_report,panels=panel_report,
            cloud_pass=density_report.coverage_pass and density_report.mean_density_pass
                and panel_report.absolute_status=='passed' and panel_report.relative_status=='passed'}
    end
    local tick
    local function wake()
        if finished or queued then return end
        queued=true
        schedule(function()queued=false;tick()end)
    end
    tick=function()
        if finished then return end
        if current()~=true then return finish(false,'quality_selection_changed') end
        for _=1,Q.work_per_tick do
            if phase=='keys' then
                key=next(samples,key)
                if key==nil then
                    if verified~=n then return finish(false,'invalid_quality_input') end
                    phase='samples'
                else
                    if type(key)~='number' or key%1~=0 or key<1 or key>n then
                        return finish(false,'invalid_quality_input')
                    end
                    verified=verified+1
                end
            elseif phase=='samples' then
                if index>n then phase,index='cells',1
                else
                    if not visit(samples[index]) then return finish(false,'invalid_quality_input') end
                    index=index+1
                end
            elseif index>total then
                if current()~=true then return finish(false,'quality_selection_changed') end
                return finish(true,result())
            else
                local count=counts[index] or 0
                local east,north=math.floor((index-1)/ny),(index-1)%ny
                if count>0 then occupied[#occupied+1]={east,north,count} end
                if count>0 and count/(SIDE*SIDE)+1e-12>=MIN_DENSITY then
                    cell_counts=cell_counts+1
                else
                    local section=math.floor(east*SIDE/25)*25
                    if not seen_sections[section] then
                        seen_sections[section]=true
                        gaps[#gaps+1]=section
                    end
                end
                index=index+1
            end
        end
        wake()
    end
    wake()
end
