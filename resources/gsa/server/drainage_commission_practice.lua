-- The City Hall practice combines real MTA position/velocity with simulated
-- camera observations. It cannot settle a contract or change a career save.
local D,J=GSA.drainage,GSA.codec
local command='/gsacitydrainpractice'
local offers={
    ['7']={id='proc_drenagem_drainage_east_7',key='gsa.practice.city_drainage.east_7.v1'},
    ['8']={id='proc_drenagem_drainage_west_8',key='gsa.practice.city_drainage.west_8.v1'},
    ['21']={id='proc_drenagem_drainage_east_21',key='gsa.practice.city_drainage.east_21.v1'},
    ['22']={id='proc_drenagem_drainage_west_22',key='gsa.practice.city_drainage.west_22.v1'}
}

local function tell(player, message)
    outputChatBox('[GSA City Hall] '..message,player,180,230,255)
end

local function file_digest(bytes)
    local sha=hash('sha256',bytes)
    if type(sha)=='string' and #sha==64 and sha:match('^[a-fA-F0-9]+$') then return sha:lower() end
end

local function save(account,key,state)
    local bytes=J.encode(state)
    return setAccountData(account,key,bytes) and getAccountData(account,key)==bytes
end

local function restore(bytes,offer)
    local state=J.decode(bytes)
    assert(type(state)=='table' and state.version==1, 'Bad City Hall training save')
    local model=assert(D.optional_offer(offer.id))
    state.field=D.restore(state.field,model.variant,offer.id)
    if state.protected~=nil then
        assert(type(state.protected)=='string' and type(state.sha256)=='string'
            and file_digest(state.protected)==state.sha256, 'Unverified protected copy')
        local copy=D.restore(J.decode(state.protected),model.variant,offer.id)
        assert(#copy.exposures>0 and #copy.exposures<=#state.field.exposures
            and copy.dimension==state.field.dimension and copy.interior==state.field.interior
            and J.encode(copy.anchor)==J.encode(state.field.anchor), 'Different site')
        for i,shot in ipairs(copy.exposures) do
            assert(J.encode(shot)==J.encode(state.field.exposures[i]), 'Different field exposure')
        end
        return state,copy
    end
    assert(state.sha256==nil,'Unaccompanied digest')
    return state
end

local function on_ground(player)
    return not isPedDead(player) and not getPedOccupiedVehicle(player) and isPedOnGround(player)
end

local function same_site(player,field)
    return getElementDimension(player)==field.dimension and getElementInterior(player)==field.interior
end

local function at_desk(player,field)
    local x,y,z=getElementPosition(player)
    return on_ground(player) and same_site(player,field)
        and (x-field.anchor[1])^2+(y-field.anchor[2])^2<=2.5^2 and math.abs(z-field.anchor[3])<=1.5
end

local failures={
    missing_features='Every assigned drain needs a usable paired view.',
    absolute_rmse='Independent 3D checks did not meet the 2 m limit.',
    image_quality='At least 80% of protected views must be usable.',
    privacy_not_redacted='Redact the field copies and offload them again.',
    format_invalid='Protected evidence did not pass format review.'
}

addCommandHandler('gsacitydrainpractice',function(player,_,seed,verb,confirm)
    if not isElement(player) or getElementType(player)~='player' then return end
    if not offers[seed] then
        tell(player,'Short drainage practice: 7 east (07/09/11/12), 8 west (01/03/04/05). No career credit.')
        tell(player,'Full practice: 21 east (07–12), 22 west (01–06). The Office requires all six drains.')
        tell(player,'Use '..command..' 7 start on clear level outdoor ground; then status, capture, redact, offload or review.')
        return
    end
    local offer=offers[seed]
    local model=D.optional_offer(offer.id)
    local account=getPlayerAccount(player)
    if not account or isGuestAccount(account) then tell(player,'Log in to save your practice.'); return end
    local saved=getAccountData(account,offer.key)
    if verb=='start' and not saved then
        if not on_ground(player) or getElementInterior(player)~=0 then
            tell(player,'Stand on clear level outdoor ground before setting the field desk.'); return
        end
        local field=D.new({getElementPosition(player)},getElementDimension(player),0,model.variant,offer.id)
        if not save(account,offer.key,{version=1,field=field}) then
            tell(player,'Practice save not verified. Check status before retrying.'); return
        end
        tell(player,string.format('Practice route set. Collect paired views of all %d assigned drains. No career credit.',#model.target_ids))
        verb='status'
        saved=getAccountData(account,offer.key)
    end
    if not saved then tell(player,'Set this practice route with '..command..' '..seed..' start.'); return end
    local verified,state,copy=pcall(restore,saved,offer)
    if not verified then tell(player,'Practice save could not be verified. No evidence was changed.'); return end
    local field=state.field
    if verb=='status' or verb==nil or verb=='start' then
        local report=D.inspect(field)
        tell(player,string.format('%d/%d drains, %d/%d usable views; %d protected views.',
            report.feature_count,#model.target_ids,report.usable_images,report.images,copy and #copy.exposures or 0))
        if not same_site(player,field) then
            tell(player,'Return to the dimension and interior of the field desk.')
        elseif report.next_position then
            local x,y=getElementPosition(player)
            tell(player,string.format('Next %s view: east %.1f m, north %.1f m. %s %s capture',
                report.next_side,report.next_position[1]-x,report.next_position[2]-y,command,seed))
        end
    elseif verb=='capture' then
        if not same_site(player,field) or not on_ground(player) then tell(player,'Use the camera on foot at the practice site.'); return end
        local vx,vy,vz=getElementVelocity(player)
        if type(vx)~='number' or type(vy)~='number' or type(vz)~='number' then tell(player,'Motion data unavailable.'); return end
        local frame,reason=D.capture(field,{getElementPosition(player)},{vx*50,vy*50,vz*50})
        if not frame then
            tell(player,reason=='unassigned_target' and 'That drain is not assigned to this offer.' or 'Move to the assigned camera station or check status.')
            return
        end
        if not save(account,offer.key,state) then tell(player,'Capture save not verified. Check status.'); return end
        tell(player,frame.ray and (frame.feature_id..' '..frame.side..' view saved.') or 'View rejected. Stop or slow and retry.')
    elseif verb=='redact' then
        if not same_site(player,field) then tell(player,'Return to the practice site.'); return end
        if #field.exposures==0 then tell(player,'Collect views before redacting.'); return end
        field.redacted_through=#field.exposures
        tell(player,save(account,offer.key,state) and 'Field batch redacted; offload to update the protected copy.'
            or 'Privacy save not verified. Check status.')
    elseif verb=='offload' or verb=='review' then
        if not at_desk(player,field) then tell(player,'Return to the original field desk on foot.'); return end
        if verb=='offload' then
            if #field.exposures==0 then tell(player,'Capture views before offloading.'); return end
            local sealed=J.encode(field)
            if sealed==state.protected then tell(player,'This exact batch is already protected.'); return end
            local sha=file_digest(sealed)
            if not sha then tell(player,'Could not verify the batch checksum.'); return end
            state.protected,state.sha256=sealed,sha
            tell(player,save(account,offer.key,state) and 'Protected copy verified. Review it at the desk.'
                or 'Offload not verified. Check status.')
            return
        end
        if not copy then tell(player,'Offload first. Office review only uses a protected copy.'); return end
        local report=D.report(copy,D.build(copy))
        local qc=D.evaluate_optional(report,offer.id)
        tell(player,qc.status=='approved'
            and string.format('Protected practice passed: %d drains, absolute 3D RMSE %.3f m. No campaign credit.',
                report.feature_count,report.absolute_rmse_m)
            or failures[qc.reason] or 'Protected practice did not pass.')
    elseif verb=='cancel' then
        if confirm~='confirm' or not at_desk(player,field) then
            tell(player,'At the original desk, use '..command..' '..seed..' cancel confirm to clear this practice.'); return
        end
        tell(player,setAccountData(account,offer.key,false) and not getAccountData(account,offer.key)
            and 'Selected practice cleared.' or 'Cancellation not verified. Check status.')
    else
        tell(player,'Practice controls: start, status, capture, redact, offload, review, cancel confirm. No career credit.')
    end
end)
