-- Paid City Hall work lives in one account record. Its verified receipts
-- are the authority for money; practice keys and story unlocks are separate.
local D,P=GSA.drainage,GSA.drainage_career
local Hall={}
GSA.drainage_commission=Hall
local key='gsa.career.city_drainage.v1'
local cmd='gsacitydrain'
local routes={
    ['7']='proc_drenagem_drainage_east_7',['8']='proc_drenagem_drainage_west_8',
    ['21']='proc_drenagem_drainage_east_21',['22']='proc_drenagem_drainage_west_22'
}
local anchors={}
local function digest(bytes)
    local s=hash('sha256',bytes)
    if type(s)=='string' then return s:lower() end
end
local function account_id(account)
    if not account or isGuestAccount(account) then return nil end
    local id=getAccountID(account)
    if type(id)=='number' and id>=0 and id%1==0 then return 'account_'..id end
end
local function load(account)
    local id=account_id(account)
    if not id then return nil,nil,'login_required' end
    local saved=getAccountData(account,key)
    local state,credit=P.restore(saved,id,digest)
    if not state then return nil,nil,'invalid_save' end
    return state,credit or {coords=0,xp=0,city_hall_reputation=0}
end
function Hall.earned(account)
    local _,credit=load(account)
    return credit
end
function Hall.active_paid(account)
    local state=load(account)
    if not state then return nil end
    return state.active~=nil
end
local function persist(account,state,expected)
    local data=P.encode(state)
    return data and getAccountData(account,key)==expected
        and setAccountData(account,key,data) and getAccountData(account,key)==data
end
local function anchor(player,account,assignment,tick)
    anchors[player]=assignment and {account=account,assignment=assignment.assignment_id,
        real_online_ms=assignment.clock.real_online_ms,tick=tick} or nil
end
local function matches(mark,account,assignment)
    return mark and mark.account==account and mark.assignment==assignment.assignment_id
        and mark.real_online_ms==assignment.clock.real_online_ms
end
local function checkpoint(player,account,state,expected,now)
    local assignment=state.active.assignment
    if matches(anchors[player],account,assignment) then
        if P.sample(state,anchors[player].tick,now)==nil then return false end
        if not persist(account,state,expected) then return false end
    end
    -- If an earlier write succeeded without a verified readback, the saved
    -- clock is authoritative. Re-anchor rather than charging that time twice.
    anchor(player,account,assignment,now)
    return true
end
local function resume(player,account)
    anchors[player]=nil
    local state=load(account)
    if state and state.active then
        anchor(player,account,state.active.assignment,getTickCount())
    end
end
local function flush(player,account)
    local mark=anchors[player]
    if not mark or mark.account~=account then return end
    local expected=getAccountData(account,key)
    local state=load(account)
    if state and state.active then checkpoint(player,account,state,expected,getTickCount()) end
end
addEventHandler('onPlayerLogin',root,function(old,new)
    flush(source,old)
    resume(source,new)
end)
addEventHandler('onPlayerLogout',root,function(old)
    flush(source,old)
    anchors[source]=nil
end)
addEventHandler('onPlayerQuit',root,function()
    local mark=anchors[source]
    if mark then flush(source,mark.account) end
    anchors[source]=nil
end)
addEventHandler('onResourceStart',resourceRoot,function()
    for _,p in ipairs(getElementsByType('player')) do resume(p,getPlayerAccount(p)) end
end)
addEventHandler('onResourceStop',resourceRoot,function()
    for p,mark in pairs(anchors) do flush(p,mark.account) end
end)
setTimer(function()
    for p,mark in pairs(anchors) do
        if isElement(p) and getPlayerAccount(p)==mark.account then flush(p,mark.account)
        else anchors[p]=nil end
    end
end,30000,0)

local function tell(p,msg) outputChatBox('[GSA City Hall] '..msg,p,180,230,255) end
local function on_ground(p)
    return not isPedDead(p) and not getPedOccupiedVehicle(p) and isPedOnGround(p)
end
local function in_site(p,field)
    return getElementDimension(p)==field.dimension and getElementInterior(p)==field.interior
end
local function at_desk(p,field)
    local x,y,z=getElementPosition(p)
    return on_ground(p) and in_site(p,field)
        and (x-field.anchor[1])^2+(y-field.anchor[2])^2<=2.5^2 and math.abs(z-field.anchor[3])<=1.5
end
local errors={
    no_field_evidence='Take paired views before offloading.',
    missing_features='The protected copy needs paired views of every assigned drain.',
    absolute_rmse='The protected copy fails the independent 2 m limit.',
    image_quality='At least 80% of protected views must be usable.',
    privacy_not_redacted='Redact the field batch and offload it again.',
    format_invalid='The protected copy failed format review.',
    expired='This commission expired. No charge or credit; cancel to accept a new one.',
    already_settled='This offer has already been paid in this career.',
    review_required='Review and correct the protected copy first.'
}
local function report_error(p,reason)
    tell(p,errors[reason] or 'The requested action could not be verified.')
end
local function save(p,a,state,expected,msg)
    if not persist(a,state,expected) then
        tell(p,'Save not verified. Check status before retrying.')
        return false
    end
    tell(p,msg)
    return true
end
-- Original board cards present target count and the base quote, not a
-- promised settlement amount. Status reflects this port's verified receipts.
local function show_offers(player)
    local state,_,reason=load(getPlayerAccount(player))
    if not state and reason~='login_required' then
        tell(player,'Your paid City Hall record could not be verified.')
        return
    end
    local active=state and state.active and state.active.assignment.offer_id
    local paid={}
    for _,entry in ipairs(state and state.settled or {}) do
        paid[entry.assignment.offer_id]=entry.receipt.credit.coords
    end
    local next_offer
    tell(player,'City Hall drainage offers. Final credit can differ from the base quote.')
    for _,number in ipairs({'7','8','21','22'}) do
        local id=routes[number]
        local offer=D.optional_offer(id)
        local area=offer.variant=='drainage_east' and 'East' or 'West'
        local status
        if paid[id] then
            status=string.format('Paid %d Coords',paid[id])
        elseif active==id then
            status='In progress'
        elseif active then
            status='Available after current job'
        elseif state then
            status='Available'
            next_offer=next_offer or number
        else
            status='Log in to accept'
        end
        tell(player,string.format('%s %s: %d drains, base %d Coords. %s.',
            number,area,#offer.target_ids,offer.base_coords,status))
    end
    if active then
        tell(player,'Continue with /'..cmd..' status. Review and settle at the original field desk.')
    elseif next_offer then
        tell(player,'Start an unclaimed offer on level outdoor ground, e.g. /'..cmd..' start '..next_offer..'.')
    elseif state then
        tell(player,'All four posted offers have paid receipts. Browse other paid work with /gsauniversity offers.')
    end
end

addCommandHandler(cmd,function(p,_,action,arg)
    if not isElement(p) or getElementType(p)~='player' then return end
    if action==nil or action=='offers' then
        show_offers(p)
        return
    end
    local a=getPlayerAccount(p)
    local state,credit,why=load(a)
    if not state then
        tell(p,why=='login_required' and 'Log in to accept paid work.' or 'Your paid City Hall record could not be verified.')
        return
    end
    local expected=getAccountData(a,key)
    local now=getTickCount()
    if action=='start' then
        local bus=GSA.bus_assignment_host
        if bus and bus.active_for_account(a)~=false then
            tell(p,'Finish the active Bus Corridor assignment or verify its saved record before accepting paid work.')
            return
        end
        if state.active then tell(p,'You already have an active City Hall job.'); return end
        if not routes[arg] then tell(p,'Choose offer 7, 8, 21 or 22.'); return end
        if not on_ground(p) or getElementInterior(p)~=0 then
            tell(p,'Stand on level outdoor ground before setting the field desk.'); return
        end
        local university=GSA.university_commission
        local busy=university and university.active_paid and university.active_paid(a)
        if busy~=false then
            tell(p,busy and 'Finish, claim or cancel your active paid University commission first. Use /gsauniversity offers.'
                or 'Could not verify paid University work. No job was started.')
            return
        end
        local assignment,reason=P.begin(state,routes[arg],{getElementPosition(p)},getElementDimension(p),0,getMinuteDuration())
        if not assignment then report_error(p,reason); return end
        if getPlayerAccount(p)~=a or (bus and bus.active_for_account(a)~=false) then
            tell(p,'Contract eligibility changed. No job was started.');return
        end
        if save(p,a,state,expected,'Paid job accepted. Use status to find the first camera station.') then
            anchor(p,a,assignment,now)
        end
        return
    end
    if not state.active then
        tell(p,string.format('No active City Hall job. Verified earnings: %d Coords.',credit.coords))
        return
    end
    local mark=anchors[p]
    if not matches(mark,a,state.active.assignment) then
        anchor(p,a,state.active.assignment,now)
        mark=anchors[p]
    end
    if P.sample(state,mark.tick,now)==nil then
        tell(p,'The connected-play clock could not be verified; no credit issued.')
        return
    end
    local field=state.active.assignment.field
    local elapsed=GSA.optional_contract_clock.game_seconds(state.active.assignment.clock)
    local msg
    if action=='status' then
        local view=D.inspect(field)
        local scope=D.optional_offer(state.active.assignment.offer_id)
        tell(p,string.format('%d/%d drains; %d/%d usable field views; %.0f/43200 in-game seconds. Verified earnings: %d Coords.',
            view.feature_count,#scope.target_ids,view.usable_images,view.images,elapsed,credit.coords))
        if view.next_position and in_site(p,field) then
            local x,y=getElementPosition(p)
            tell(p,string.format('Next %s view: east %.1f m, north %.1f m.',
                view.next_side,view.next_position[1]-x,view.next_position[2]-y))
        elseif not in_site(p,field) then tell(p,'Return to the dimension and interior of the field desk.') end
        return
    elseif action=='capture' then
        if not in_site(p,field) or not on_ground(p) then tell(p,'Use the camera on foot at this site.'); return end
        local vx,vy,vz=getElementVelocity(p)
        if type(vx)~='number' or type(vy)~='number' or type(vz)~='number' then tell(p,'Motion data unavailable.'); return end
        local shot,reason=D.capture(field,{getElementPosition(p)},{vx*50,vy*50,vz*50})
        if not shot then
            tell(p,reason=='unassigned_target' and 'That drain is not on this offer.' or 'Move to a listed camera station.'); return
        end
        msg=shot.ray and (shot.feature_id..' '..shot.side..' view saved.') or 'View rejected. Stop or slow and retry.'
    elseif action=='redact' then
        if not in_site(p,field) or #field.exposures==0 then tell(p,'Collect views at this site before redacting.'); return end
        field.redacted_through=#field.exposures
        msg='Field batch redacted. Offload it to update the protected copy.'
    elseif action=='offload' or action=='review' or action=='settle' or action=='cancel' then
        if not at_desk(p,field) then tell(p,'Return to the original field desk on foot.'); return end
        if action=='offload' then
            local yes,reason=P.protect(state,digest)
            if not yes then report_error(p,reason); return end
            msg=reason=='already_protected' and 'This exact batch is already protected.' or 'Protected batch verified.'
        elseif action=='review' then
            local view=P.review(state,digest)
            if not view then tell(p,'Offload a verified copy first.'); return end
            if view.qc.status~='approved' then report_error(p,view.qc.reason); return end
            tell(p,string.format('Protected copy passes: %d drains, independent 3D RMSE %.3f m. Use settle for payment.',
                view.report.feature_count,view.report.absolute_rmse_m))
            return
        elseif action=='settle' then
            local receipt,reason=P.settle(state,digest)
            if not receipt then report_error(p,reason); return end
            msg=string.format('Verified City Hall receipt: %d Coords, %d XP. This offer cannot be paid again.',
                receipt.credit.coords,receipt.credit.xp)
        else
            if arg~='confirm' then tell(p,'Use /'..cmd..' cancel confirm to discard the active job.'); return end
            P.cancel(state)
            msg='Active job cancelled. Previous receipts kept.'
        end
    else
        tell(p,'Use offers, start, status, capture, redact, offload, review, settle or cancel confirm.')
        return
    end
    if save(p,a,state,expected,msg) then
        anchor(p,a,state.active and state.active.assignment,now)
    end
end)
