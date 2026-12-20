-- Prepared HIST-08 calendar comparison, not live mission state or settlement.
GSA = GSA or {}
local C = {acceptance_s=21*3600}
GSA.rain_calendar_window = C

local function finite(n)
    return type(n)=='number' and n==n and n<math.huge and n>=0
end

function C.compare(accepted_s, office_s)
    if not finite(accepted_s) or not finite(office_s) or office_s<accepted_s then return nil end
    local elapsed=office_s-accepted_s
    if elapsed>27000 then return 'expired',nil,elapsed end
    local late_hours=math.max(0,(elapsed-21600)/3600)
    return late_hours>0 and 'late' or 'on_time',late_hours*.05,elapsed
end

local office_examples={midnight=86400,due=97200,late=99000,edge=102600,expired=102601}
function C.example(name)
    local office_s=office_examples[name]
    if not office_s then return nil end
    local window,fraction,elapsed=C.compare(C.acceptance_s,office_s)
    return office_s,window,fraction,elapsed
end
