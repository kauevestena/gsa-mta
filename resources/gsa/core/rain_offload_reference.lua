-- Original HIST-08 unload reference, not a native MTA transfer or route.
local R={}
GSA.rain_offload_reference=R
local L=GSA.rain_reference_layout

local function finite(n)
    return type(n)=='number' and n==n and math.abs(n)<math.huge
end

local function valid_point(p)
    return type(p)=='table' and finite(p[1]) and finite(p[2]) and finite(p[3])
end

local function squared(a,b,horizontal)
    local e,n=a[1]-b[1],a[2]-b[2]
    local u=horizontal and 0 or a[3]-b[3]
    return e*e+n*n+u*u
end

function R.near(point, generic_markers)
    if not valid_point(point) or type(generic_markers)~='table' then return false end
    for _,marker in ipairs(generic_markers) do
        if valid_point(marker) and squared(point,marker,true)<=100 then return true end
    end
    for _,pad in ipairs(L.read().pads) do
        if squared(point,pad,false)<=64 then return true end
    end
    return false
end

-- The state is the original contract state after calendar refresh. The
-- operation result is supplied by the caller, never committed by practice.
function R.preview(row)
    if type(row)~='table' or type(row.active_contract)~='boolean'
            or not finite(row.pending_returns) or row.pending_returns<0
            or row.pending_returns>=2^53 or row.pending_returns%1~=0 then return nil end
    local pending=row.pending_returns
    if not row.active_contract or not R.near(row.position_enu_m,row.generic_markers) then
        return 'upload_location',pending
    end
    if pending==0 then return 'nothing_to_upload',pending end
    local state=row.state_after_clock
    if state=='expired' then return 'expired',pending end
    if state~='accepted' and state~='collecting' and state~='rework' then return 'processing_failed',pending end
    if row.custody_outcome~='executed' and row.custody_outcome~='idempotent_no_op' then
        return 'upload_failed',pending
    end
    return 'uploaded',0
end
