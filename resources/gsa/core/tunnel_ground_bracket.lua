-- Capture-side preparation only. Both bracketing poses must come from a
-- single trusted, grounded track. An estimated pose is not an IMU reading,
-- a standstill, or proof that contact continued between its endpoints.
GSA = GSA or {}
local Bracket={}
GSA.tunnel_ground_bracket=Bracket
local W=GSA.tunnel_tick_window
local Pose=GSA.tunnel_pose
local atan2=math.atan2 or math.atan

local function finite(x)
    return type(x)=='number' and x==x and math.abs(x)<math.huge
end

local function normalize(sample)
    if type(sample)~='table' or sample.grounded~=true or not finite(sample.x)
        or not finite(sample.y) or not finite(sample.fx) or not finite(sample.fy) then return nil end
    local n=math.sqrt(sample.fx^2+sample.fy^2)
    if not finite(n) or n<1e-8 then return nil end
    return {x=sample.x,y=sample.y,fx=sample.fx/n,fy=sample.fy/n}
end

function Bracket.new(timestamp_ms, max_span_ms, wx, wy, ex, ey, first)
    local track=Pose.bind_authored_ground_track(wx,wy,ex,ey)
    if not track then return nil end
    return {window=W.new(timestamp_ms,max_span_ms), track=track, previous=normalize(first)}
end

function Bracket.advance(state,timestamp_ms,sample)
    local window,reason=W.advance(state.window,timestamp_ms)
    if not window then return nil,reason end
    local before,after=state.previous,normalize(sample)
    state.previous=after
    if window.discontinuous or not before or not after then return {},'unbracketed' end

    -- Interpolate along the short heading arc rather than averaging raw
    -- euler angles through north. Exactly antipodal headings are ambiguous.
    local dot=before.fx*after.fx+before.fy*after.fy
    local cross=before.fx*after.fy-before.fy*after.fx
    if dot < -0.999999 and math.abs(cross)<0.000001 then return {},'ambiguous_heading' end
    local turn=atan2(cross,dot)
    local rows={}
    for tick=window.first,window.last do
        local t=W.fraction(window,tick)
        local x=before.x+(after.x-before.x)*t
        local y=before.y+(after.y-before.y)*t
        local sine,cosine=math.sin(turn*t),math.cos(turn*t)
        local fx,fy=before.fx*cosine-before.fy*sine,before.fy*cosine+before.fx*sine
        local at,yaw=state.track(x,y,fx,fy,true)
        if at then rows[#rows+1]={tick=tick,enu_m=at,yaw_rad=yaw} end
    end
    return rows
end
