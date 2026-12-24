-- Original initial-profile prepared scheduler trace. No camera/renderer/storage API.
GSA=GSA or {}
local A={}
GSA.originalCameraSchedulerReference=A
local function integer(v) return type(v)=='number' and v==v and v~=math.huge and v~=-math.huge and v%1==0 end
function A.sequence(trace)
    if type(trace)~='table' or not integer(trace.initial_sequence) or trace.initial_sequence<0 or trace.initial_sequence>1000000
        or type(trace.steps)~='table' or #trace.steps>1000 then return nil end
    local null=GSA.codec.null
    local pending,total,dropped,next_sequence=0,0,0,trace.initial_sequence
    local result={}
    for _,s in ipairs(trace.steps) do
        if type(s)~='table' then return nil end
        local accepted,reason,drained,capture=null,null,null,null
        if s.operation=='drain' then
            if not integer(s.max_to_drain) or s.max_to_drain<0 then return nil end
            drained=math.min(pending,s.max_to_drain)
            pending=pending-drained
        elseif s.operation=='capture' then
            if not integer(s.tick) or type(s.auto_drain)~='boolean' then return nil end
            accepted=s.tick>=0 and s.tick%30==0
            if accepted and pending>=1 then
                accepted=false
                reason='sensor_queue_saturated'
                dropped=dropped+1
            end
            if accepted then
                capture=next_sequence
                next_sequence=next_sequence+1
                pending=pending+1
                total=total+1
                if s.auto_drain then pending=pending-1 end
            end
        else return nil end
        result[#result+1]={accepted=accepted,stop_reason=reason,drained=drained,capture_sequence=capture,
            pending=pending,total_captured=total,saturated_dropped=dropped,next_sequence=next_sequence}
    end
    return result
end
