-- Original HIST-06 Office diagnostic examples, from synthetic qualified samples.
-- Never reads or changes the active contract, vehicle, saved cloud or payout.
local Practice = GSA.tunnel_recollection_practice
local usage = 'Use /gsatunnelreview <west-gap|east-gap|repeat-west>.'


local function tell(player,message)
    outputChatBox('[GSA Tunnel Review] '..message,player,180,230,255)
end

addCommandHandler('gsatunnelreview',function(player,_,...)
    if not isElement(player) or getElementType(player)~='player' then return end
    local mode=...
    if select('#',...)~=1 or mode~='west-gap' and mode~='east-gap' and mode~='repeat-west' then
        return tell(player,usage)
    end
    local report=Practice.example(mode)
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
        tell(player,'Recollect '..table.concat(spans,', ')..' from the west road edge (24 m beyond the west portal).')
    else
        tell(player,'No road sections need recollection.')
    end
    tell(player,'Practice only. An actual delivery also needs independent plate and height-difference checks.')
end)
