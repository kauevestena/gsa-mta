-- Isolated HIST-06 stop timing examples. Advance synthetic IMU time, never a
-- player's navigation, packets, live portal tags, saved survey or payout.
local Nav, Pose = GSA.navigation, GSA.tunnel_pose
local west={500656,7401820,100}
local examples={early=119,fresh=123,late=124}

local function replay(ticks)
    local state=Nav.new('tactical')
    assert(Nav.update_gnss(state,{time_s=0,position_enu_m=west,sigma_m=.03,solution='rtk_fix'}))
    local corrected=false
    for tick=1,ticks do
        assert(Nav.predict_imu(state,{time_s=tick/60,
            specific_force_body_mps2={0,0,Nav.gravity_mps2},
            angular_rate_body_rps={0,0,0},dmi_speed_mps=tick<=120 and 0 or 1}))
        if tick==math.min(120,ticks) then
            corrected=Nav.update_zupt(state)
        end
    end
    local evidence=Nav.stationary_evidence(state)
    local slice=Pose.capture(west,0,ticks,evidence)
    local latency=evidence and evidence.estimate_time_s-evidence.last_zupt_time_s
    return corrected, slice.zupt_portal==0, latency
end

local function tell(player,body)
    outputChatBox('[GSA Tunnel Stop] '..body,player,180,230,255)
end

addCommandHandler('gsatunnelstop',function(player,_,...)
    if not isElement(player) or getElementType(player)~='player' then return end
    local mode=...
    if select('#',...)~=1 or type(mode)~='string' or not examples[mode] then
        return tell(player,'Use /gsatunnelstop <early|fresh|late> to try the west portal. These are practice examples.')
    end
    local corrected,tag,latency=replay(examples[mode])
    if not corrected then
        tell(player,'Not tagged. Stopped for 119/60 s: the 2-second stationary update did not apply.')
    else
        tell(player,string.format('Stopped for 2 s; the stationary update applied. Slice arrived %.1f ms later (limit 61 ms).',
            1000*latency))
        tell(player,tag and 'The west portal was tagged in this example. A full survey also needs a distinct east stop.' or
            'Not tagged. The update expired before the slice. Collect a new stop and capture while the update is fresh.')
    end
    tell(player,'Practice only. No live stop, upload or campaign credit was recorded.')
end)
