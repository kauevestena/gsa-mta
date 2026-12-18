-- Original HIST-06 Office diagnostic examples, from synthetic qualified samples.
-- Never reads or changes the active contract, vehicle, saved cloud or payout.
local Office = GSA.tunnel_office
local usage = 'Use /gsatunnelreview <west-gap|east-gap|repeat-west>.'
local west, north, floor = 500680, 7401820, 99.575

local function example(mode)
    local left, right, next_id = {}, {}, 0
    local function point(list,e,n,h)
        next_id=next_id+1
        list[#list+1]={id=next_id,east=e,north=n,up=h}
    end
    for i=0,99 do
        if not (mode=='west-gap' and i<20 or mode=='east-gap' and i>=80) then
            local list=i<50 and left or right
            for j=1,25 do
                point(list,west+2*i+.07*j,north-1.5,floor)
                point(list,west+2*i+.07*j,north+1.5,floor)
            end
        end
    end
    for i, offset in ipairs({30,100,170}) do
        -- The open end cannot supply its own plate; don't synthesize a pass there.
        if not (mode=='west-gap' and i==1 or mode=='east-gap' and i==3) then
            for j=1,5 do
                point(i==1 and left or right,west+offset-.5+.1*j,north+.2,floor+.04*i)
            end
        end
    end
    local function batch(id,tick,portal,samples)
        return {id=id,contract='HIST-06',stage='protected',lidar_slices={
            {tick=tick,tunnel_ranges=true,rack_calibrated=true,zupt_portal=portal,samples={}},
            {tick=tick+1,tunnel_ranges=true,rack_calibrated=true,samples=samples},
        }}
    end
    return Office.review({machine_protected_batch_ids={'west','east'},manifest_batch_ids={'west','east'},
        artifacts={batch('west',10,0,left),batch('east',20,mode=='repeat-west' and 0 or 1,right)}})
end

local function tell(player,message)
    outputChatBox('[GSA Tunnel Review] '..message,player,180,230,255)
end

addCommandHandler('gsatunnelreview',function(player,_,...)
    if not isElement(player) or getElementType(player)~='player' then return end
    local mode=...
    if select('#',...)~=1 or mode~='west-gap' and mode~='east-gap' and mode~='repeat-west' then
        return tell(player,usage)
    end
    local report=example(mode)
    local c=report.coverage
    tell(player,string.format('Road coverage %.0f%% (%s); mean density %.2f returns/m² (%s).',
        100*c.coverage_fraction,c.coverage_passed and 'pass' or 'fail',
        c.mean_density_pts_per_m2,c.density_passed and 'pass' or 'fail'))
    tell(player,report.custody.portal_stops_passed and 'Both distinct portal stops recorded.' or
        'West stop recorded twice; get the missing east stop. A second west stop does not count.')
    local spans={}
    for _, section in ipairs(report.recollection_sections) do
        spans[#spans+1]=string.format('%d–%d m',section.start_m,section.end_m)
    end
    if #spans>0 then
        tell(player,'Recollect '..table.concat(spans,', ')..' from the west portal.')
    else
        tell(player,'No road sections need recollection.')
    end
    tell(player,'Practice only. An actual delivery also needs independent plate and height-difference checks.')
end)
