-- Prepared examples only. No live artifact, account, upload or settlement.
local Grid, Office, Form = GSA.viaduct_underside_grid, GSA.viaduct_prepared_office, GSA.viaduct_height_form
local Pads = GSA.viaduct_field_range
local examples = {west=true,east=true,pass=true,density=true}
local reports = {}
local usage = 'Use /gsaviaductpractice [west|east|pass|density].'

local function tell(player, message)
    outputChatBox('[GSA Viaduct Practice] ' .. message, player, 180, 230, 255)
end

local function summary(mode)
    if reports[mode] then return reports[mode] end
    local rows = {}
    local total = mode == 'density' and 1999 or 2000
    local covered = (mode == 'east' or mode == 'west') and 89 or 90
    local extra = total-covered*20
    for row=0,1 do
        for column=0,49 do
            local sparse
            if mode == 'west' then
                sparse = column < 6-row
            elseif mode == 'east' then
                sparse = column >= 44+row
            else
                sparse = row == 1 and column >= 40
            end
            if not sparse then
                for _=1,20+extra do
                    rows[#rows+1] = {position_enu_m={500631+2*column,7401199+2*row,105.60}}
                end
                extra = 0
            end
        end
    end
    local report = assert(Grid.evaluate_prepared(rows))
    local accepted = report.coverage_pass and report.density_pass
    local spans = {}
    for _,span in ipairs(Grid.recollection_sections(report.sparse_cells,accepted)) do
        spans[#spans+1] = string.format('%d–%d m',span.start_m,span.end_m)
    end
    reports[mode] = {
        string.format('%d returns · %d/100 covered (%s) · mean %.4f returns/m² (%s).',
            report.point_count,report.covered_cells,report.coverage_pass and 'pass' or 'fail',
            report.mean_density,report.density_pass and 'pass' or 'fail'),
        accepted and 'Both grid checks pass in practice. Panel and height-form checks are separate. No campaign credit.'
            or 'Recollect ' .. table.concat(spans,', ') .. ' from the west edge. This is practice only.'
    }
    return reports[mode]
end

local office_usage = 'Use /gsaviaductpractice office <h> <H> for V02.'
local controls = Form.published_controls()
local fixed_clouds = {}
local function reviewed_cloud(mode)
    if fixed_clouds[mode] then return fixed_clouds[mode] end
    local worker, id = Office.accumulator(), 0
    local function point(east, north, up)
        id = id + 1
        -- The same synthetic survey was driven in both cases. Before the
        -- second pad offload, the east observations are still in the recorder.
        if mode == 'pending' and east >= 500680 then return end
        assert(worker.add({id=id,time_s=id*.001,number=1,east=east,north=north,up=up,spurious_rain=false}))
    end
    for cell=0,89 do
        local east, north = 500631+2*(cell%50),7401199+2*math.floor(cell/50)
        for _=1,(cell==0 and 205 or 20) do point(east,north,105.60) end
    end
    -- These observations evaluate the underside panels, not vertical form controls.
    for panel=1,3 do
        for _=1,5 do point(500620+30*panel,7401200,105.60-.04*(panel+1)) end
    end
    local batch_ids = {'synthetic-west-only'}
    if mode == 'protected' then batch_ids[2] = 'synthetic-east-only' end
    fixed_clouds[mode] = assert(worker.finish(batch_ids,controls,{}))
    return fixed_clouds[mode]
end

local function handoff(player, mode, count)
    if count ~= 2 or (mode ~= 'pending' and mode ~= 'protected') then
        return tell(player,'Use /gsaviaductpractice handoff pending, then /gsaviaductpractice handoff protected.')
    end
    local cloud = reviewed_cloud(mode)
    tell(player,string.format('Same synthetic drive: Office sees %d/100 cells and %d returns.',
        cloud.grid.covered_cells,cloud.grid.point_count))
    if mode == 'pending' and not cloud.cloud_passed then
        return tell(player,'Cloud needs rework. East scans are still in the recorder. Compare handoff protected after the east pad offload.')
    end
    if mode == 'protected' and cloud.cloud_passed then
        return tell(player,'Cloud passes with both protected halves. The height form still needs its own check. Practice only; no campaign credit.')
    end
    return tell(player,'Practice data unavailable. No campaign credit.')
end

local function decimal(text)
    if type(text) ~= 'string' or #text > 18 then return nil end
    text = text:gsub(',','.')
    if not (text:match('^[+-]?%d+%.?%d*$') or text:match('^[+-]?%.%d+$')) then return nil end
    return tonumber(text)
end

local pad_usage = 'Use /gsaviaductpractice pad <west|east> <east> <north> <up> (offsets in metres).'

local function pad(player, count, side, raw_e, raw_n, raw_u)
    if count ~= 5 then return tell(player,pad_usage) end
    local e,n,u = decimal(raw_e),decimal(raw_n),decimal(raw_u)
    local p = Pads.field_position_from_pad_offset(side,e,n,u)
    if not p then return tell(player,pad_usage) end
    local eligible = Pads.field_pad_at(p)
    tell(player,string.format('From the %s center: %.3f m horizontal, %.3f m in 3D (rounded). The limit is 8 m in 3D.',
        side,math.sqrt(e*e+n*n),math.sqrt(e*e+n*n+u*u)))
    if not eligible then
        return tell(player,'Outside both field pads. Move closer in 3D. Scans stay in the recorder.')
    end
    return tell(player,'Inside the ' .. eligible .. ' field pad. Location only: no scan was uploaded in this practice.')
end

-- A disposable physical walk-through of the original pad spacing and
-- membership, translated to an outdoor point the player explicitly chooses.
-- The walk-through may protect two prepared examples in memory. It is not
-- São Datum geometry, a capture route, a real offload, or a saved mission.
local field_starts = {}
local field_usage = 'Use /gsaviaductpractice field start, status, offload, review, form, or stop.'
local field_form_usage = 'Use /gsaviaductpractice field form <h> <H> for V02.'
local office
local west_center = assert(Pads.field_position_from_pad_offset('west',0,0,0))
local east_center = assert(Pads.field_position_from_pad_offset('east',0,0,0))

local function finite_position(x,y,z)
    return type(x)=='number' and type(y)=='number' and type(z)=='number'
        and math.abs(x)<math.huge and math.abs(y)<math.huge and math.abs(z)<math.huge
end

local function clear_field(player)
    local start=field_starts[player]
    if not start then return end
    field_starts[player]=nil
    for _,blip in ipairs(start.blips) do
        if isElement(blip) then destroyElement(blip) end
    end
end

local function make_pad_blips(player,start)
    local span=east_center[1]-west_center[1]
    for _,pad in ipairs({{0,225,168,58},{span,85,181,221}}) do
        -- The final argument scopes visibility at creation; never broadcast
        -- the practice coordinates or rely on dimension alone for privacy.
        local blip=createBlip(start.x+pad[1],start.y,start.z,0,2,pad[2],pad[3],pad[4],255,0,240,player)
        if blip and setElementDimension(blip,start.dimension) then
            start.blips[#start.blips+1]=blip
        else
            if blip then destroyElement(blip) end
            for _,placed in ipairs(start.blips) do
                if isElement(placed) then destroyElement(placed) end
            end
            start.blips={}
            return false
        end
    end
    return true
end

local function field(player,mode,count,raw_h,raw_H)
    if mode==nil and count==1 then mode='status'; count=2 end
    if mode=='form' and count~=2 and count~=4 then return tell(player,field_form_usage) end
    if mode~='form' and (count~=2 or (mode~='start' and mode~='status' and mode~='stop' and mode~='offload' and mode~='review')) then
        return tell(player,field_usage)
    end
    if mode=='stop' then
        clear_field(player)
        return tell(player,'Walk-through ended. Nothing was uploaded or saved.')
    end
    if isPedDead(player) then
        clear_field(player)
        return tell(player,'Spawn before using the pad walk-through.')
    end
    local interior,dimension=getElementInterior(player),getElementDimension(player)
    if interior~=0 then
        clear_field(player)
        return tell(player,'Use the pad walk-through outdoors on clear ground.')
    end
    local x,y,z=getElementPosition(player)
    if type(dimension)~='number' or not finite_position(x,y,z) then
        return tell(player,'Position unavailable. Try again once you are outdoors.')
    end
    if mode=='start' then
        clear_field(player)
        local start={x=x,y=y,z=z,dimension=dimension,blips={},protected_samples=0}
        local has_blips=make_pad_blips(player,start)
        field_starts[player]=start
        tell(player,string.format('West practice pad anchored here. East is %.0f m along map +X at the same height. Avoid obstacles.',
            east_center[1]-west_center[1]))
        if has_blips then
            return tell(player,'Radar: amber west, blue east. Use field status for 3D distance or field offload to try the synthetic handoff.')
        end
        return tell(player,'Radar unavailable. Use field status for 3D distance or field offload to try the synthetic handoff.')
    end
    local start=field_starts[player]
    if not start or start.dimension~=dimension then
        clear_field(player)
        return tell(player,'No active walk-through here. Use /gsaviaductpractice field start on clear ground.')
    end
    if mode=='form' then
        if start.protected_samples<2 then
            return tell(player,'The practice cloud has not passed yet. Use field review to see which evidence is protected.')
        end
        return office(player,count-1,raw_h,raw_H,field_form_usage)
    end
    local pos=assert(Pads.field_position_from_pad_offset('west',x-start.x,y-start.y,z-start.z))
    local function distance(center)
        local a,b,c=pos[1]-center[1],pos[2]-center[2],pos[3]-center[3]
        return math.sqrt(a*a+b*b+c*c)
    end
    local actual=Pads.field_pad_at(pos)
    if mode=='offload' then
        if not actual then return tell(player,'Outside both 3D pads. Nothing protected; the prepared samples stay pending.') end
        if start.protected_samples>=2 then return tell(player,'No prepared samples remain pending. Use field review.') end
        start.protected_samples=start.protected_samples+1
        return tell(player,string.format('Synthetic handoff at %s: %d/2 prepared batches protected. Use field review. No real upload or campaign credit.',
            actual,start.protected_samples))
    end
    if mode=='review' then
        if start.protected_samples==0 then return tell(player,'Office sees 0/100 cells and 0 returns. No synthetic handoff yet.') end
        local cloud=reviewed_cloud(start.protected_samples==1 and 'pending' or 'protected')
        tell(player,string.format('Practice Office sees %d/100 cells and %d returns.',cloud.grid.covered_cells,cloud.grid.point_count))
        if start.protected_samples==1 and not cloud.cloud_passed then
            return tell(player,'Cloud needs rework: one prepared batch is pending. Either 3D pad can protect it.')
        end
        if start.protected_samples==2 and cloud.cloud_passed then
            return tell(player,'Cloud passes. Use field form to check the heights without rescanning. Practice only; no campaign credit.')
        end
        return tell(player,'Practice data unavailable. No campaign credit.')
    end
    tell(player,string.format('3D distance: west %.2f m, east %.2f m (rounded).',distance(west_center),distance(east_center)))
    if actual then
        return tell(player,'Inside the ' .. actual .. ' practice pad. Location only; no scan was uploaded.')
    end
    return tell(player,'Outside both practice pads. Get within 8 m in 3D, including any height difference.')
end

local function clear_field_walkthrough()
    clear_field(source)
end
for _,event in ipairs({'onPlayerQuit','onPlayerWasted','onElementDimensionChange','onElementInteriorChange'}) do
    addEventHandler(event,root,clear_field_walkthrough)
end

office = function(player, count, raw_h, raw_H, form_usage)
    form_usage=form_usage or office_usage
    local h,H = decimal(raw_h),decimal(raw_H)
    if count == 1 then
        local cue = controls[2]
        tell(player,'Office practice: the synthetic cloud has passed. Keep it and correct the height form.')
        tell(player,string.format('V02: h %.1f m, N_g %.4f m. Enter h, then H = h - N_g. The other two controls are already filled.',
            cue.h_m,cue.n_g_m))
        tell(player,form_usage)
        return
    end
    if count ~= 3 or not h or not H then return tell(player,form_usage) end
    local cloud = reviewed_cloud('protected')
    local rows = {}
    for i,c in ipairs(controls) do
        rows[i]={id=c.id,bound_control=c.id,reported_h_m=c.h_m,reported_orthometric_m=c.h_m-c.n_g_m}
    end
    rows[2].reported_h_m, rows[2].reported_orthometric_m = h,H
    local result = Form.evaluate(controls,rows)
    tell(player,string.format('Same synthetic cloud: %d/100 cells, %.4f returns/m²; underside panels %s.',
        cloud.grid.covered_cells,cloud.grid.mean_density,cloud.cloud_passed and 'passed' or 'did not pass'))
    if not cloud.cloud_passed then
        return tell(player,'Practice data unavailable. No campaign credit.')
    end
    if result.height_gate_passed then
        return tell(player,'Height form passed. No new scan needed. Practice only; no campaign credit.')
    end
    if result.reason_key=='cq.error.vertical_reference_h_and_orthometric_H_swapped' then
        return tell(player,'h and H are swapped. Correct V02 on the same cloud; do not rescan.')
    end
    return tell(player,'Height form outside 0.02 m. Correct V02 on the same cloud; do not rescan.')
end

addCommandHandler('gsaviaductpractice',function(player, _, ...)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local mode, raw_h, raw_H = ...
    if mode == 'office' then return office(player,select('#',...),raw_h,raw_H) end
    if mode == 'pad' then return pad(player,select('#',...),select(2,...)) end
    if mode == 'field' then return field(player,raw_h,select('#',...),select(3,...)) end
    if mode == 'handoff' then return handoff(player,raw_h,select('#',...)) end
    if select('#',...) == 0 then
        tell(player,'Standalone exercise: can the same 2,000 returns leave a gap in two different places?')
        tell(player,usage .. ' Try office for forms, handoff for uploads, or field for a live walk-through.')
        return
    end
    if select('#',...) ~= 1 or type(mode) ~= 'string' or not examples[mode] then
        tell(player,usage)
        return
    end
    for _,message in ipairs(summary(mode)) do tell(player,message) end
end)
