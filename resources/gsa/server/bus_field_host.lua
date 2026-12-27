-- Host-only exclusive field-session boundary. This binds an already
-- accepted account assignment, its verified protected sequence seed and
-- the currently ridden purchased survey car. No native acquisition,
-- capture command or contract settlement. An optional trusted
-- route declaration adds only a native vehicle place/time sample.
local M={}
GSA.bus_field_host=M
local careers,vehicles={},{}
-- One process-local committed loss watermark per career; no image or ledger write.
local retained_losses={}
local function account(player)
    if not isElement(player) or getElementType(player)~='player' then return nil end
    local owner=getPlayerAccount(player)
    return owner and not isGuestAccount(owner) and owner or nil
end
local function driven(player)
    local vehicle=GSA.story_vehicles.riddenBy(player,'car')
    if not vehicle or not isElement(vehicle) or getElementType(vehicle)~='vehicle'
        or getPedOccupiedVehicle(player)~=vehicle or getPedOccupiedVehicleSeat(player)~=0
        or getVehicleOccupant(vehicle,0)~=player or isPedDead(player)
        or getElementInterior(player)~=0 or getElementInterior(vehicle)~=0
        or getElementDimension(player)~=getElementDimension(vehicle) then return nil end
    -- A blown vehicle cannot open a fresh field lease or take another
    -- ordinary sample, even if the native occupant still appears seated.
    if (type(isVehicleBlown)=='function' and isVehicleBlown(vehicle)==true)
        or GSA.story_vehicles.isConfirmedVehicleLoss(player,'car',vehicle)==true then return nil end
    return vehicle
end

-- A voluntary replacement must not retire the exact native element
-- while its private field is opening or held. Its own host must close
-- the reconciled buffer first. Forced native logout/quit stays separate.
function M.can_voluntarily_retire(vehicle)
    return vehicle~=nil and vehicles[vehicle]==nil
end

-- The course may have unmounted on native exit. A nonempty private
-- field lease persists independently of that caller; never require the
-- destroyed car to be occupied merely to inspect its pending custody.
local function confirmed_loss(player,done,apply,expected_vehicle,expected_serial)
    if type(done)~='function' then return false end
    local owner=account(player)
    local career=owner and getAccountName(owner)
    local record=career and careers[career]
    if not record or type(record.inspect_loss)~='function' then
        done(nil,'no_field_session');return false
    end
    if expected_vehicle and vehicles[expected_vehicle]~=record then
        done(nil,'field_host_changed');return false
    end
    return record.inspect_loss(player,done,apply,expected_serial)
end
function M.inspect_confirmed_loss(player,done) return confirmed_loss(player,done,false) end
function M.apply_confirmed_loss(player,done) return confirmed_loss(player,done,true) end

-- Read-only callback witness: a native loss is not sufficient until the
-- private field mutation and its retained sequence floor have committed.
function M.is_applied_native_loss(player,vehicle,serial)
    if not vehicle or type(serial)~='number' then return false end
    local owner=account(player)
    local career=owner and getAccountName(owner)
    local record=vehicles[vehicle]
    if not record or not career or careers[career]~=record or record.applied_loss_serial~=serial then return false end
    local ok,confirmed,current=pcall(GSA.story_vehicles.isConfirmedVehicleLoss,player,'car',vehicle)
    return ok and confirmed==true and current==serial and account(player)==owner
        and careers[career]==record and vehicles[vehicle]==record and record.applied_loss_serial==serial
end

-- Trusted server-side notification from the deferred native watcher.
-- No remote event or command, and no retry for an unresolved transaction.
-- The private host independently verifies the exact car and ordinal.
function M.on_confirmed_vehicle_loss(player,vehicle,serial)
    if not vehicle or type(serial)~='number' or serial~=serial
        or serial<1 or serial>=math.huge or serial%1~=0 then return false end
    local owner=account(player)
    local career=owner and getAccountName(owner)
    local bound=vehicles[vehicle]
    -- A player-facing result can describe only the authenticated loss
    -- ordinal and the private field it actually changed. Native callbacks
    -- may complete after a logout, new seat, respawn or course closure.
    local function still_recipient()
        if not owner or not career or not bound or account(player)~=owner
            or getAccountName(owner)~=career or careers[career]~=bound or vehicles[vehicle]~=bound then return false end
        local ok,confirmed,current=pcall(GSA.story_vehicles.isConfirmedVehicleLoss,player,'car',vehicle)
        return ok and confirmed==true and current==serial and account(player)==owner
            and careers[career]==bound and vehicles[vehicle]==bound
    end
    local function tell(message)
        if type(outputChatBox)=='function' and still_recipient() then
            pcall(outputChatBox,'[GSA Bus] '..message,player,180,230,255)
        end
    end
    return confirmed_loss(player,function(result,reason)
        if result and still_recipient() and M.is_applied_native_loss(player,vehicle,serial) then
            -- These are verified sample IDs, not the original coordinator's
            -- batch count or a claim that the physical vehicle was restored.
            tell(string.format('Vehicle loss confirmed. Pending photos lost: %d; verified protected photos retained: %d. %s',
                result.lost_count,#result.protected_sample_ids,
                result.expired and 'Assignment expired.' or 'Assignment clock unchanged by loss recovery.'))
            local course=GSA.bus_course_host
            if course and type(course.complete_confirmed_loss)=='function'
                and M.is_applied_native_loss(player,vehicle,serial) then
                -- Success may release only the matching private course;
                -- the course checks this independent applied witness too.
                pcall(course.complete_confirmed_loss,player,vehicle,serial)
            end
        elseif not result and reason~='no_field_session' then
            -- No player notification for duplicates or a revoked/unknown
            -- witness. Keep the existing diagnostic for server operators.
            if reason~='loss_already_applied' and reason~='field_host_changed'
                and reason~='confirmed_loss_required' and still_recipient()
                and bound.applied_loss_serial~=serial then
                tell('Vehicle loss confirmed, but field custody could not be reconciled. No pending photos were discarded by this recovery.')
            end
            if type(outputDebugString)=='function' then
                outputDebugString('[GSA] HIST-05 confirmed loss not committed: '..tostring(reason),2)
            end
        end
    end,true,vehicle,serial)
end

function M.open(player,assignment,store,done,route)
    if type(done)~='function' then return false end
    local owner=account(player)
    local career=owner and getAccountName(owner)
    local vehicle=owner and driven(player)
    if not career then done(nil,'login_required');return false end
    if not vehicle then done(nil,'owned_driver_required');return false end
    local routes=GSA.bus_route_declaration
    if route~=nil and (not routes or not routes.matches_world(route,vehicle)) then
        done(nil,'invalid_route_declaration');return false
    end
    if type(store)~='table' or type(store.career_scope)~='function' or store.career_scope()~=career then
        done(nil,'invalid_career_store');return false
    end
    if careers[career] or vehicles[vehicle] then done(nil,'field_session_exists');return false end
    -- The independent trusted calendar host is already anchored and
    -- must continue even outside the vehicle; acquisition never creates
    -- a second anchor or drops elapsed connected time.
    if not GSA.bus_assignment_host.bound_to(player,assignment) or GSA.bus_calendar_session.handle(player)~=assignment then
        done(nil,'invalid_assignment');return false
    end
    local live,why=assignment.advance()
    if not live or live.expired or live.contract~='HIST-05' or live.variant~='ordinary' then
        done(nil,why or 'invalid_assignment');return false
    end
    local id=live.id
    local record={}
    careers[career],vehicles[vehicle]=record,record
    local finished=false
    local function release()
        if careers[career]~=record or vehicles[vehicle]~=record then return false end
        careers[career],vehicles[vehicle]=nil,nil
        return true
    end
    local function same()
        return careers[career]==record and vehicles[vehicle]==record and account(player)==owner
            and getAccountName(owner)==career and driven(player)==vehicle and store.career_scope()==career
            and GSA.bus_assignment_host.bound_to(player,assignment) and GSA.bus_calendar_session.handle(player)==assignment
            and (route==nil or routes.matches_world(route,vehicle))
    end
    local function finish(value,reason)
        if finished then return end
        finished=true
        if not value then release() end
        done(value,reason)
    end
    -- The calendar session intentionally drops its active handle on
    -- expiry. A previously bound field keeps a separate read-only
    -- expired-scope witness; it does not become an active assignment.
    local function loss_assignment(requester,who)
        if requester~=player or who~=owner or careers[career]~=record or vehicles[vehicle]~=record
            or account(player)~=owner or getAccountName(owner)~=career or store.career_scope()~=career then return nil end
        if GSA.bus_assignment_host.bound_to(player,assignment)
            and GSA.bus_calendar_session.handle(player)==assignment then
            return assignment.current_assignment(player,owner)
        end
        return GSA.bus_assignment_host.expired_loss_snapshot(player,owner,assignment,id)
    end
    local protection=GSA.bus_campaign_protection.bind(player,id,assignment.current_assignment,loss_assignment)
    if not protection then finish(nil,'invalid_recovery_scope');return false end
    local started=protection.recovery_scope(store,function(seed,error)
        if finished then return end
        if not same() then return finish(nil,'field_host_changed') end
        if not seed then return finish(nil,error) end
        local advanced,reason=assignment.advance()
        if not advanced or advanced.expired or advanced.id~=id or not same() then
            return finish(nil,reason or 'field_host_changed')
        end
        local retained=retained_losses[career]
        if retained and retained.floor.assignment_id==id then
            if retained.owner~=owner then return finish(nil,'loss_owner_changed') end
        else retained=nil end
        local identity={career_id=career,assignment_id=id}
        local field=GSA.bus_field_admission.from_protected_seed(identity,seed,retained and retained.floor)
        if not field then return finish(nil,'invalid_protected_sequence') end
        -- Read-only loss preparation: use the original bound account,
        -- vehicle and calendar, not the current driver or map coordinates.
        -- Every callback must see the same native loss ordinal and buffer
        -- revision. An unresolved offload is never classified as lost.
        local function loss_state(expected)
            local function bound()
                return careers[career]==record and vehicles[vehicle]==record and account(player)==owner
                    and getAccountName(owner)==career and store.career_scope()==career
            end
            if not bound() then return nil end
            local ok,confirmed,serial=pcall(GSA.story_vehicles.isConfirmedVehicleLoss,player,'car',vehicle)
            if not ok or confirmed~=true or type(serial)~='number' or serial~=serial
                or serial<1 or serial>=math.huge or serial%1~=0 or (expected and serial~=expected) then return nil end
            local current=loss_assignment(player,owner)
            if not current or current.id~=id or current.contract~='HIST-05' or current.variant~='ordinary'
                or type(current.expired)~='boolean' or not bound() then return nil end
            local good,still,latest=pcall(GSA.story_vehicles.isConfirmedVehicleLoss,player,'car',vehicle)
            if not good or still~=true or latest~=serial or not bound() then return nil end
            local final=loss_assignment(player,owner)
            if not final or final.id~=current.id or final.calendar_s~=current.calendar_s
                or final.expired~=current.expired or final.status~=current.status or not bound() then return nil end
            return final,serial
        end
        record.inspect_loss=function(requester,complete,apply,expected_serial)
            local replied=false
            local function reply(value,why)
                if replied then return end
                replied=true;complete(value,why)
            end
            if requester~=player then reply(nil,'field_host_changed');return false end
            local current,serial=loss_state(expected_serial)
            if not current then reply(nil,'confirmed_loss_required');return false end
            if apply and record.applied_loss_serial==serial then reply(nil,'loss_already_applied');return false end
            local pending,why=field.buffer.inspect_pending_loss()
            if not pending then reply(nil,why);return false end
            local function verify(protected,reason,custody_current)
                if replied then return end
                local final=loss_state(serial)
                if not final or not pending.current() then return reply(nil,'loss_scope_changed') end
                if not protected then return reply(nil,reason or 'unverified_loss_inventory') end
                if protected.career_id~=career or protected.assignment_id~=id
                    or type(protected.protected_sample_ids)~='table' then
                    return reply(nil,'unverified_loss_inventory')
                end
                local photos,error=pending.snapshot()
                if not photos then return reply(nil,error or 'loss_scope_changed') end
                local seen,ids={},{}
                for _,key in ipairs(protected.protected_sample_ids) do
                    if seen[key] then return reply(nil,'unverified_loss_inventory') end
                    seen[key]=true
                end
                for _,photo in ipairs(photos) do
                    if seen[photo.sample_id] then return reply(nil,'overlapping_photo_custody') end
                    seen[photo.sample_id]=true
                    ids[#ids+1]=photo.sample_id
                end
                local last=loss_state(serial)
                if not last or not pending.current() or #ids~=pending.count then
                    return reply(nil,'loss_scope_changed')
                end
                local result={career_id=career,assignment_id=id,loss_serial=serial,
                    pending_count=#ids,pending_sample_ids=ids,
                    protected_sample_ids=GSA.codec.decode(GSA.codec.encode(protected.protected_sample_ids),true),
                    committed_calendar_s=last.calendar_s,expired=last.expired}
                if apply then
                    -- No asynchronous work between the final verified
                    -- inventory callback and the pending-only mutation.
                    -- The protected read's callback-local witness and the
                    -- original vehicle ordinal must still agree.
                    if type(custody_current)~='function' then return reply(nil,'unverified_loss_inventory') end
                    local floor=GSA.bus_field_admission.loss_floor(identity,field.watermarks(),photos)
                    if not floor or not pending.current() then return reply(nil,'unverified_loss_sequence') end
                    local previous=retained_losses[career]
                    if previous and previous.floor.assignment_id==id then
                        if previous.owner~=owner then return reply(nil,'loss_owner_changed') end
                        for face,n in pairs(previous.floor.next_sequence) do
                            floor.next_sequence[face]=math.max(floor.next_sequence[face],n)
                        end
                        floor.last_calendar_s=math.max(floor.last_calendar_s,previous.floor.last_calendar_s)
                    end
                    local lost,error=pending.discard_verified_loss(function()
                        return custody_current() and loss_state(serial)~=nil and custody_current()
                            and record.applied_loss_serial~=serial
                    end)
                    if not lost then return reply(nil,error or 'loss_scope_changed') end
                    record.applied_loss_serial=serial
                    retained_losses[career]={owner=owner,floor=floor}
                    result.lost_sample_ids=lost
                    result.lost_count=#lost
                    result.pending_sample_ids={}
                    result.pending_count=0
                end
                -- Detached custody result: never a contract settlement,
                -- physical reset, reward or new vehicle deployment.
                return reply(result)
            end
            local ok,started=pcall(protection.loss_recovery_scope,store,vehicle,serial,verify)
            if not ok or (not started and not replied) then reply(nil,'unverified_loss_inventory');return false end
            return started==true
        end
        -- Field coordinator remains private. Later native camera
        -- integration must use this lease, not issue a second buffer.
        local function read_sample(advance)
            if not same() then return nil,'field_host_changed' end
            local current,why
            if advance then current,why=assignment.advance()
            else current=assignment.current_assignment(player,owner) end
            if not current or current.expired or current.id~=id or not same() then
                return nil,why or 'field_host_changed'
            end
            local location
            if route~=nil then
                location=routes.read(route,vehicle,current.calendar_s)
                if not location or not same() then return nil,'field_route_changed' end
            end
            return {career_id=career,assignment_id=id,calendar_s=current.calendar_s,
                lane_open=current.lane_open,status=current.status,pending_count=field.buffer.count(),route=location}
        end
        local function sample()return read_sample(true)end
        -- Read the owned native route against the last committed clock.
        -- A status view must not checkpoint or advance physical epochs.
        local function peek()return read_sample(false)end
        -- Private read-only location witness. Recheck the lease and
        -- independent committed assignment clock after both native
        -- reads; an upload edge may change inside declaration roundoff.
        local function upload_location()
            if route==nil then return nil,'route_declaration_required' end
            local current,why=peek()
            if not current then return nil,why end
            local witness,error=routes.unload_location(route,vehicle)
            if not witness or not same() then return nil,error or 'field_host_changed' end
            local final=assignment.current_assignment(player,owner)
            if not final or final.expired or final.id~=id or final.calendar_s~=current.calendar_s
                or final.status~=current.status or not same() then return nil,'field_host_changed' end
            local first=routes.upload_reference(route,current.route.reference_enu_m)
            -- The radius and nearest object can each change inside the
            -- coordinate tolerance, e.g. at the Office/Wi-Fi midpoint.
            if not first or not routes.same_position(witness.native_position_m,current.route.native_position_m)
                or first.near~=witness.near or first.nearest_anchor_id~=witness.nearest_anchor_id then
                return nil,'native_pose_changed'
            end
            witness.career_id=career
            witness.assignment_id=id
            witness.calendar_s=current.calendar_s
            witness.pending_count=field.buffer.count()
            return witness
        end
        -- A trusted server-only bridge for the modeled buffer. The native
        -- upload point and committed clock are independently read; autonomy
        -- and hazard values are explicitly prepared, never client evidence.
        local transfer_busy=false
        local unresolved_transfer
        local modeled_stream,modeled_pending,modeled_busy,modeled_reference,last_modeled_calendar
        -- Explicit opt-in prepared simulation, not a native fuel or
        -- continuous-motion reading. Only the bound course may advance it.
        local modeled_autonomy
        local function modeled_autonomy_status()
            if not same() then return nil,'field_host_changed' end
            if not modeled_autonomy then return nil,'modeled_autonomy_not_started' end
            return {source='prepared_modeled_autonomy_not_native_inventory',
                remaining_autonomy_s=modeled_autonomy.remaining,step_index=modeled_autonomy.index,
                used_storage_units=field.buffer.count()}
        end
        local function modeled_autonomy_start(course_guard)
            if not same() or type(course_guard)~='function' or course_guard()~=true then
                return nil,'field_host_changed'
            end
            if modeled_autonomy or modeled_busy or transfer_busy or unresolved_transfer then
                return nil,'modeled_autonomy_already_started_or_busy'
            end
            local profile=GSA.bus_capture_readiness.profile_resources('car')
            modeled_autonomy={remaining=profile.autonomy_s,index=0}
            return modeled_autonomy_status()
        end
        local function modeled_autonomy_step(index,dt,delta,course_guard)
            if not same() or type(course_guard)~='function' or course_guard()~=true then
                return nil,'field_host_changed'
            end
            if not modeled_autonomy then return nil,'modeled_autonomy_not_started' end
            if modeled_busy then return nil,'modeled_provider_busy' end
            if transfer_busy or unresolved_transfer then return nil,'resolve_prior_offload' end
            if index~=modeled_autonomy.index+1 then return nil,'invalid_prepared_autonomy_step_index' end
            local remaining,why=GSA.bus_capture_readiness.mounted_autonomy_step('car',modeled_autonomy.remaining,dt,delta)
            if remaining==nil then return nil,why end
            modeled_autonomy={remaining=remaining,index=index}
            return modeled_autonomy_status()
        end
        -- Explicitly prepared Gimbalina state, separate from native hazards
        -- and from the independent autonomy clock. Only this lease owns it.
        -- Original CityEverydayEncounters recovery uses NearCityUnload;
        -- the original city update uses abs(activeSpeed)<0.1 for rest and
        -- marks locomotion fled if the stabilizer leaves for safety.
        local modeled_gimbalina
        local function modeled_gimbalina_status()
            if not same() then return nil,'field_host_changed' end
            if not modeled_gimbalina then return nil,'modeled_gimbalina_not_started' end
            local state=GSA.gimbalinaRecovery.restore(modeled_gimbalina.state)
            return {source='prepared_modeled_gimbalina_not_native_hazard_or_inventory',state=state,
                event_index=modeled_gimbalina.index,gimbalina_fled=modeled_gimbalina.mechanical,
                gimbalina_has_fled_to_safety=state.fled}
        end
        local function modeled_gimbalina_start(course_guard)
            if not same() or type(course_guard)~='function' or course_guard()~=true then
                return nil,'field_host_changed'
            end
            if modeled_gimbalina or modeled_busy or transfer_busy or unresolved_transfer then
                return nil,'modeled_gimbalina_already_started_or_busy'
            end
            local marks=field.watermarks()
            if not marks or marks.last_scheduler_tick~=-1 or field.buffer.count()~=0 then
                return nil,'modeled_gimbalina_requires_fresh_admission'
            end
            modeled_gimbalina={index=0,mechanical=false,state={stress=0,cooldown_s=0,max_hold_s=0,
                fled=false,retreat_count=0,injured=false}}
            return modeled_gimbalina_status()
        end
        local function modeled_gimbalina_event(index,event,course_guard)
            if not same() or type(course_guard)~='function' or course_guard()~=true then
                return nil,'field_host_changed'
            end
            if not modeled_gimbalina then return nil,'modeled_gimbalina_not_started' end
            if modeled_busy then return nil,'modeled_provider_busy' end
            if transfer_busy or unresolved_transfer then return nil,'resolve_prior_offload' end
            local prior=modeled_gimbalina
            if index~=prior.index+1 or type(event)~='table' then
                return nil,'invalid_prepared_gimbalina_event_index'
            end
            -- Classifications and already authorized corn actions are
            -- prepared inputs. Never spend real inventory or invent a bark.
            local prepared
            if event.op=='startle' then
                prepared={op='startle',kind=event.kind}
            elseif event.op=='tick' then
                local speed=event.active_speed_mps
                if type(speed)~='number' or speed~=speed or math.abs(speed)==math.huge then
                    return nil,'invalid_prepared_gimbalina_speed'
                end
                prepared={op='tick',elapsed_s=event.elapsed_s,resting=math.abs(speed)<0.1}
            elseif event.op=='corn' then
                prepared={op='corn'}
            elseif event.op=='office' then
                local location,why=upload_location()
                if not location or not location.near then return nil,why or 'upload_location' end
                if not same() or course_guard()~=true then return nil,'field_host_changed' end
                prepared={op='office'}
            else
                return nil,'invalid_gimbalina_event'
            end
            local state,why,fed=GSA.gimbalinaRecovery.apply(prior.state,prepared)
            if not state then return nil,why end
            state,why=GSA.gimbalinaRecovery.restore(state)
            if not state then return nil,why end
            local mechanical=prior.mechanical
            if prepared.op=='tick' and state.fled then mechanical=true
            elseif prepared.op=='office' then mechanical=false end
            if not same() or course_guard()~=true or modeled_gimbalina~=prior or modeled_busy
                or transfer_busy or unresolved_transfer then return nil,'field_host_changed' end
            modeled_gimbalina={index=index,state=state,mechanical=mechanical}
            local status=modeled_gimbalina_status()
            status.fed=fed
            return status
        end
        -- Opt-in prepared received-event ledger. The owner may not inject
        -- a different lens obstruction at admission or during transfer.
        local modeled_lens
        local function modeled_lens_status()
            if not same() then return nil,'field_host_changed' end
            if not modeled_lens then return nil,'modeled_lens_not_started' end
            local state=modeled_lens.state
            return {source='prepared_modeled_city_lens_not_native_hazard_or_input',
                event_index=modeled_lens.index,obstruction=state.obstruction,
                cleaning_seconds=state.cleaning_seconds,requested=state.requested}
        end
        local function modeled_lens_start(course_guard)
            if not same() or type(course_guard)~='function' or course_guard()~=true then
                return nil,'field_host_changed'
            end
            if modeled_lens or modeled_busy or transfer_busy or unresolved_transfer then
                return nil,'modeled_lens_already_started_or_busy'
            end
            local marks=field.watermarks()
            if not marks or marks.last_scheduler_tick~=-1 or field.buffer.count()~=0 then
                return nil,'modeled_lens_requires_fresh_admission'
            end
            modeled_lens={index=0,state=GSA.originalCityLensCleaningReference.initial(0)}
            return modeled_lens_status()
        end
        local function modeled_lens_event(index,event,course_guard)
            if not same() or type(course_guard)~='function' or course_guard()~=true then
                return nil,'field_host_changed'
            end
            if not modeled_lens then return nil,'modeled_lens_not_started' end
            if modeled_busy then return nil,'modeled_provider_busy' end
            if transfer_busy or unresolved_transfer then return nil,'resolve_prior_offload' end
            local prior=modeled_lens
            if index~=prior.index+1 then return nil,'invalid_prepared_lens_event_index' end
            local next_state,cleaned=GSA.originalCityLensCleaningReference.apply(prior.state,event)
            if not next_state then return nil,'invalid_prepared_lens_event' end
            if not same() or course_guard()~=true or modeled_lens~=prior or modeled_busy
                or transfer_busy or unresolved_transfer then return nil,'field_host_changed' end
            modeled_lens={index=index,state=next_state}
            local status=modeled_lens_status()
            status.cleaned=cleaned
            return status
        end
        local function owned_lens_environment(environment)
            -- Weather and speed are explicitly prepared here, not native.
            -- The ordinary HIST-05 capture window is daylight. All six
            -- faces use the same original city environment wiring.
            if type(environment)~='table' then return nil end
            for key in pairs(environment) do
                if key~='is_raining' and key~='rain_intensity' and key~='speed_mps' then return nil end
            end
            local resolved=GSA.originalCityCameraEnvironmentReference.evaluate({
                is_night=false,is_raining=environment.is_raining,rain_intensity=environment.rain_intensity,
                speed_mps=environment.speed_mps,persistent_obstruction_fraction=modeled_lens.state.obstruction})
            if not resolved then return nil end
            local faces={}
            for _,face in ipairs({'front','right','back','left','up','down'}) do
                faces['camera-360-'..face]={sun_angle_rad=resolved.sun_angle_radians,
                    base_clipping_fraction=resolved.base_clipping_fraction,
                    lens_obstruction_fraction=resolved.effective_obstruction_fraction}
            end
            return faces
        end
        -- Read only: expose the private retry identity to its trusted
        -- owner lease, never infer a successful write or custody receipt.
        local function modeled_transfer_status()
            if not same() then return nil,'field_host_changed' end
            local state=transfer_busy and 'in_flight' or (unresolved_transfer and 'retry_required' or 'idle')
            return {source='private_modeled_transfer_state_not_receipt',state=state,
                pending_count=field.buffer.count(),retry_batch_id=unresolved_transfer and unresolved_transfer.batch_id}
        end
        local function modeled_offload(batch_id,resources,done,course_guard)
            if type(done)~='function' then return false end
            local answered=false
            local function reply(result,why)
                if answered then return end
                answered=true;transfer_busy=false
                local _,blocked=field.buffer.inspect_pending_loss()
                if result or blocked~='resolve_prior_offload' then unresolved_transfer=nil end
                done(result,why)
            end
            if transfer_busy then done(nil,'field_transfer_busy');return false end
            local function bound_course()
                if not same() then return false end
                if course_guard==nil then return true end
                local ok,valid=pcall(course_guard)
                return ok and valid==true
            end
            if not bound_course() then done(nil,'field_host_changed');return false end
            if type(batch_id)~='string' or not batch_id:match('^[%w_-]+$') or #batch_id>64
                or type(resources)~='table' or type(resources.remaining_autonomy_s)~='number'
                or resources.remaining_autonomy_s~=resources.remaining_autonomy_s
                or resources.remaining_autonomy_s<0 or resources.remaining_autonomy_s>=math.huge
                or type(resources.gimbalina_fled)~='boolean'
                or type(resources.gimbalina_has_fled_to_safety)~='boolean' then
                done(nil,'invalid_modeled_offload_resources');return false
            end
            if modeled_autonomy and resources.remaining_autonomy_s~=modeled_autonomy.remaining then
                done(nil,'invalid_modeled_autonomy_balance');return false
            end
            if modeled_gimbalina and (resources.gimbalina_fled~=modeled_gimbalina.mechanical
                or resources.gimbalina_has_fled_to_safety~=modeled_gimbalina.state.fled) then
                done(nil,'invalid_modeled_gimbalina_flags');return false
            end
            local current,reason=sample()
            if not current then done(nil,reason);return false end
            local location,why=upload_location()
            if not location or not location.near then done(nil,why or 'upload_location');return false end
            if field.buffer.count()==0 then done(nil,'nothing_to_upload');return false end
            local J=GSA.codec
            local pending=field.buffer.pending_ids()
            local ledger=protection.inspect()
            if not ledger or not bound_course() then done(nil,'field_host_changed');return false end
            local prior=unresolved_transfer
            if prior and (prior.batch_id~=batch_id or J.encode(prior.pending)~=J.encode(pending)) then
                done(nil,'resolve_prior_offload');return false
            end
            if not prior then
                prior={batch_id=batch_id,pending=pending,protected=ledger.protected_sample_ids}
            end
            local protected_after={}
            for _,sample_id in ipairs(prior.protected) do protected_after[#protected_after+1]=sample_id end
            for _,sample_id in ipairs(prior.pending) do protected_after[#protected_after+1]=sample_id end
            local prefix=J.encode(prior.protected)
            local complete=J.encode(protected_after)
            local function registry_matches(value)
                if not value then return false end
                local encoded=J.encode(value.protected_sample_ids)
                -- A callback can fail after successfully registering the
                -- exact batch. Keep its pre-transfer prefix for the retry;
                -- register() still rechecks the existing manifest/identity.
                if encoded==prefix then return true end
                local last=value.batches and value.batches[#value.batches]
                return unresolved_transfer==prior and encoded==complete and last~=nil
                    and last.id==tostring(#id)..'-'..id..'-'..batch_id
                    and J.encode(last.sample_ids)==J.encode(prior.pending)
            end
            if not registry_matches(ledger) then done(nil,'field_protection_changed');return false end
            local prepared={remaining_autonomy_s=resources.remaining_autonomy_s,
                gimbalina_fled=resources.gimbalina_fled,
                gimbalina_has_fled_to_safety=resources.gimbalina_has_fled_to_safety}
            local function snapshot()
                local here=upload_location()
                local live=assignment.current_assignment(player,owner)
                local registered=protection.inspect()
                if not here or not here.near or not live or live.expired or live.id~=id
                    or not bound_course() or not registry_matches(registered)
                    or here.calendar_s~=live.calendar_s or J.encode(field.buffer.pending_ids())~=J.encode(prior.pending) then
                    return nil
                end
                return {active_contract=true,state_after_clock=live.state_after_clock,
                    position_enu=here.reference_enu_m,anchors=GSA.bus_photo_offload.original_anchors(),
                    pending_sample_ids=field.buffer.pending_ids(),protected_sample_ids=prior.protected,
                    storage_units_used=field.buffer.count(),remaining_autonomy_s=prepared.remaining_autonomy_s,
                    gimbalina_fled=prepared.gimbalina_fled,gimbalina_has_fled_to_safety=prepared.gimbalina_has_fled_to_safety}
            end
            transfer_busy=true
            unresolved_transfer=prior
            local host={store=store,owner=function()return {career_id=career,assignment_id=id} end,
                valid=bound_course,snapshot=snapshot,hash=function(bytes)return hash('sha256',bytes) end,
                register=function(receipt)
                    if not bound_course() then return nil end
                    return protection.register(receipt)
                end}
            local ok,started=pcall(field.offload,field,batch_id,location.calendar_s,host,reply)
            if not ok or (not started and not answered) then reply(nil,'field_transfer_failed');return false end
            return started==true
        end
        local function close()
            -- Never erase a nonempty buffer; a future host must reconcile
            -- it before releasing the lease, even if vehicle/account changed.
            if field.buffer.count()~=0 then return false end
            return release()
        end
        local function motion_sample()
            local current,why=sample()
            if not current then return nil,why end
            if route==nil then return nil,'route_declaration_required' end
            local witness,error=routes.motion(route,vehicle,current.calendar_s)
            if not witness or not same() then return nil,error or 'field_host_changed' end
            if not routes.same_position(witness.route.native_position_m,current.route.native_position_m)
                or witness.route.in_lane~=current.route.in_lane
                or witness.route.place_and_time_pass~=current.route.place_and_time_pass
                or witness.route.reason~=current.route.reason then return nil,'native_pose_changed' end
            current.physical_pose=witness.physical_pose
            current.pose_source=witness.source
            current.native_tick_window=witness.native_tick_window
            return current
        end
        -- Only a new trusted native clock sample may extend the short-lived
        -- physical witness. No synthetic 100 Hz IMU or camera epochs.
        local previous_tick, elapsed_ms, previous_pose=nil,0,nil
        local function read_timed_motion()
            local current,why=motion_sample()
            if not current then return nil,why end
            local window=current.native_tick_window
            local delta
            if previous_tick~=nil then
                local gap,error=routes.native_tick_delta(previous_tick,window.begin_ms)
                if gap==nil then return nil,error end
                delta,error=routes.native_tick_delta(previous_tick,window.end_ms)
                if delta==nil then return nil,error end
                if delta==0 then return nil,'duplicate_native_tick' end
                elapsed_ms=elapsed_ms+delta
            end
            previous_tick=window.end_ms
            current.physical_clock={elapsed_ms=elapsed_ms,delta_ms=delta,
                source='native_server_tick_not_sensor_epoch'}
            local pose=current.physical_pose
            if previous_pose then
                local interval,why=GSA.bus_inertial_truth.interval(previous_pose,pose,delta)
                current.kinematic_interval=interval
                current.kinematic_status=interval and 'interval_model_only' or why
            else
                current.kinematic_status='first_physical_sample'
            end
            -- A caller's result must not rewrite the next derivative.
            previous_pose={velocity_enu_mps={pose.velocity_enu_mps[1],pose.velocity_enu_mps[2],pose.velocity_enu_mps[3]},
                body_to_map_xyzw={pose.body_to_map_xyzw[1],pose.body_to_map_xyzw[2],pose.body_to_map_xyzw[3],pose.body_to_map_xyzw[4]}}
            return current
        end
        -- Opt in at the start of a lease; a consumer must not interleave
        -- physical-clock readings with a separate virtual epoch stream.
        -- The actual clock continues to describe physical witness intervals.
        local timed_mode,virtual_resampler,virtual_failure
        local function timed_motion_sample()
            if timed_mode=='virtual' then return nil,'virtual_clock_mode_active' end
            if timed_mode=='modeled' then return nil,'modeled_clock_mode_active' end
            local current,why=read_timed_motion()
            if current then timed_mode='physical' end
            return current,why
        end
        local function read_virtual_truth(mode)
            if not same() then return nil,'field_host_changed' end
            if timed_mode=='physical' then return nil,'physical_clock_mode_active' end
            if timed_mode and timed_mode~=mode then return nil,timed_mode..'_clock_mode_active' end
            if virtual_failure then return nil,virtual_failure end
            local current,why=read_timed_motion()
            if not current then return nil,why end
            timed_mode=mode
            local epochs={}
            if not virtual_resampler then
                virtual_resampler,why=GSA.bus_truth_resampler.new(current)
                if not virtual_resampler then
                    virtual_failure=why;return nil,why
                end
            else
                epochs,why=virtual_resampler.advance(current)
                if not epochs then
                    -- A consumed physical gap cannot be patched by a later
                    -- invented witness. End only the virtual stream; the
                    -- private route and independent calendar remain valid.
                    virtual_failure=why;return nil,why
                end
            end
            current.virtual_truth_epochs=epochs
            current.virtual_truth_source='original_bounded_virtual_truth_interpolation_not_observation'
            return current
        end
        local function virtual_truth_sample()return read_virtual_truth('virtual') end
        -- Trusted server-side prepared draws only. A provider receives a
        -- detached epoch schedule, never the mutable ideal truth or buffer.
        -- Once a physical interval is consumed, keep at most that one batch
        -- for retry; do not silently skip it or re-read the native clock.
        local function modeled_navigation_sample(initial,provider)
            if modeled_busy then return nil,'modeled_provider_busy' end
            if not same() then return nil,'field_host_changed' end
            if timed_mode and timed_mode~='modeled' then return nil,timed_mode..'_clock_mode_active' end
            if type(provider)~='function' then return nil,'prepared_draw_provider_required' end
            if modeled_stream and initial~=nil then return nil,'modeled_stream_already_initialized' end
            local stream=modeled_stream
            if not stream then
                local why
                stream,why=GSA.bus_modeled_nav_replay.stream(initial)
                if not stream then return nil,why end
            end
            local retry=modeled_pending~=nil
            if not retry then
                local current,why=read_virtual_truth('modeled')
                if not current then return nil,why end
                modeled_stream=stream
                modeled_pending={epochs=current.virtual_truth_epochs,clock=current.physical_clock,
                    calendar_start=last_modeled_calendar,calendar_end=current.calendar_s}
                last_modeled_calendar=current.calendar_s
            else
                local live,why=sample()
                if not live then return nil,why end
            end
            local batch=modeled_pending
            local draws={}
            if #batch.epochs>0 then
                local schedule={}
                for i,row in ipairs(batch.epochs) do
                    schedule[i]={tick=row.tick,time_s=row.time_s,gnss_due=row.gnss_due,dmi_due=row.dmi_due}
                end
                modeled_busy=true
                local ok,value=pcall(provider,schedule)
                modeled_busy=false
                -- An arbitrary server callback can revoke the lease or
                -- advance the calendar. Recheck before consuming anything.
                local live,why=sample()
                if not live then return nil,why end
                if not ok then return nil,'prepared_draw_provider_failed' end
                draws=value
            end
            local result,why=modeled_stream.advance(batch.epochs,draws)
            if not result then return nil,why end
            -- A 2 Hz panorama is at every 50th 100 Hz virtual tick.
            -- Keep at most the exact eligible pose pair in this committed
            -- batch. The returned navigation result must not alias it.
            modeled_reference=nil
            for _,row in ipairs(batch.epochs) do
                if row.tick%50==0 then
                    for _,estimate in ipairs(result.estimates) do
                        if estimate.time_s==row.time_s then
                            local function copy(v)local out={};for i,x in ipairs(v) do out[i]=x end;return out end
                            modeled_reference={tick=row.tick,physical={time_s=row.time_s,
                                position_enu_m=copy(row.position_enu_m),velocity_enu_mps=copy(row.velocity_enu_mps),
                                body_to_map_xyzw=copy(row.body_to_map_xyzw)},
                                estimate={time_s=estimate.time_s,position_enu_m=copy(estimate.position_enu_m),
                                    body_to_map_xyzw=copy(estimate.body_to_map_xyzw),
                                    position_sigma_m=estimate.position_sigma_m,last_gnss_age_s=estimate.last_gnss_age_s},
                                calendar_start=batch.calendar_start,calendar_end=batch.calendar_end}
                        end
                    end
                end
            end
            modeled_pending=nil
            return {source='prepared_modeled_field_navigation_not_native_sensor',
                modeled_navigation=result,batch_physical_clock=batch.clock,retried_batch=retry}
        end
        -- Read-only original-map preview, never a shutter admission.
        -- A batch spanning calendar closure/opening is ambiguous: do not
        -- interpolate a historical calendar stamp or borrow the live clock.
        local function project_modeled_reference(tick,occluded,environment,attempt,resources,states,owned_preview,commit_owned,course_guard)
            if modeled_busy then return nil,'modeled_provider_busy' end
            if not same() then return nil,'field_host_changed' end
            if timed_mode~='modeled' then return nil,'modeled_clock_mode_required' end
            if virtual_failure then return nil,virtual_failure end
            if modeled_pending or not modeled_reference or modeled_reference.tick~=tick then
                return nil,'missing_committed_reference_epoch'
            end
            local ref=modeled_reference
            if type(occluded)~='function' or type(environment)~='table' then return nil,'prepared_reference_inputs_required' end
            local live,why=sample()
            if not live then return nil,why end
            local start,finish=ref.calendar_start,ref.calendar_end
            local function current_window(state)
                -- An open clock on the next day is not the same survey
                -- window. Never re-admit the old committed virtual epoch.
                return start and math.floor(start/86400)==math.floor(finish/86400)
                    and GSA.bus_lane.is_open(start%86400) and GSA.bus_lane.is_open(finish%86400)
                    and state.lane_open and state.calendar_s>=finish
                    and math.floor(state.calendar_s/86400)==math.floor(finish/86400)
            end
            if not current_window(live) then return nil,'reference_calendar_not_open' end
            if commit_owned then
                if type(course_guard)~='function' or course_guard()~=true then return nil,'field_host_changed' end
                if transfer_busy or unresolved_transfer then return nil,'resolve_prior_offload' end
                if route==nil or not routes.upload_reference(route,live.route.reference_enu_m) then
                    return nil,'upload_anchors_not_declared'
                end
                -- The private buffer is the only storage authority here.
                -- Remaining autonomy, hazard and queues are still prepared
                -- modeled inputs, not observed native sensor state.
                if type(resources)~='table' or resources.used_storage_units~=field.buffer.count() then
                    return nil,'invalid_owned_storage_count'
                end
                if modeled_autonomy and resources.remaining_autonomy_s~=modeled_autonomy.remaining then
                    return nil,'invalid_modeled_autonomy_balance'
                end
                if modeled_gimbalina and resources.gimbalina_fled~=modeled_gimbalina.mechanical then
                    return nil,'invalid_modeled_gimbalina_flags'
                end
            end
            if modeled_lens then
                environment=owned_lens_environment(environment)
                if not environment then return nil,'invalid_owned_lens_environment' end
            end
            modeled_busy=true
            local ok,projection,error
            local scheduler_tick
            if attempt then
                -- Original camera scheduler is 60 Hz, with panoramas
                -- every 30 ticks; this pose is the exact 100 Hz tick 50n.
                scheduler_tick=(ref.tick/50)*30
                if owned_preview then
                    local function guard()
                        if not same() then return false end
                        local state=assignment.current_assignment(player,owner)
                        return state and not state.expired and state.id==id and same() and current_window(state)
                            and (not commit_owned or (not transfer_busy and not unresolved_transfer and course_guard()==true))
                    end
                    local operation=commit_owned and field.admit_committed or field.preview_committed
                    ok,projection,error=pcall(operation,field,ref.estimate,'car',ref.physical,
                        finish,scheduler_tick,resources,states,occluded,environment,guard)
                else
                    ok,projection,error=pcall(GSA.bus_observation_clock._reference_attempt_from_estimate,'car',
                        ref.physical,ref.estimate,finish%86400,scheduler_tick,resources,states,occluded,environment)
                end
            else
                ok,projection,error=pcall(GSA.bus_reference_sweep.observe_at_calendar,'car',
                    ref.physical,ref.estimate,finish%86400,occluded,environment)
            end
            modeled_busy=false
            if commit_owned then
                if not ok then return nil,'field_admission_failed' end
                if not projection then return nil,error end
                -- The private coordinator already checked the exact lease
                -- immediately before mutation. Do not make another clock
                -- write that could hide a successfully committed result.
                return {source='committed_modeled_capture_not_native_image_or_receipt',virtual_tick=tick,
                    scheduler_tick=scheduler_tick,calendar_bracket_s={start,finish},admitted=projection,
                    navigation_quality={position_sigma_m=ref.estimate.position_sigma_m,last_gnss_age_s=ref.estimate.last_gnss_age_s}}
            end
            live,why=sample()
            if not live then return nil,why end
            if not current_window(live) then return nil,'reference_calendar_not_open' end
            if not ok then return nil,'prepared_visibility_adapter_failed' end
            if not projection then return nil,error end
            local result={source=owned_preview and 'committed_owned_sequence_prepared_resources_not_shutter_or_receipt'
                    or (attempt and 'committed_prepared_reference_attempt_not_shutter_or_receipt'
                    or 'committed_modeled_reference_not_shutter_or_receipt'),virtual_tick=tick,
                calendar_bracket_s={start,finish},reference=projection,
                navigation_quality={position_sigma_m=ref.estimate.position_sigma_m,last_gnss_age_s=ref.estimate.last_gnss_age_s}}
            if attempt then result.scheduler_tick=scheduler_tick end
            return result
        end
        local function modeled_reference_sweep(tick,occluded,environment)
            return project_modeled_reference(tick,occluded,environment,false)
        end
        local function modeled_reference_attempt(tick,resources,states,occluded,environment)
            return project_modeled_reference(tick,occluded,environment,true,resources,states)
        end
        -- The same private admission gate uses its own per-face sequence
        -- watermarks and actual pending-count floor. Supplied resource and
        -- queue values remain explicitly prepared, not native observations.
        local function modeled_owned_attempt(tick,resources,queues,occluded,environment)
            return project_modeled_reference(tick,occluded,environment,true,resources,queues,true)
        end
        local function modeled_owned_admit(tick,resources,queues,occluded,environment,course_guard)
            return project_modeled_reference(tick,occluded,environment,true,resources,queues,true,true,course_guard)
        end
        local function modeled_packet_preview(tick,resources,states,occluded,environment)
            local committed,why=modeled_reference_attempt(tick,resources,states,occluded,environment)
            if not committed then return nil,why end
            local packet,error=GSA.bus_reference_packet.preview(committed.reference,
                committed.calendar_bracket_s[2],committed.scheduler_tick/30)
            if not packet then return nil,error end
            -- No packet rows, sequence allocation, photo IDs or buffer writes.
            return {source='committed_modeled_packet_preview_not_photo_or_receipt',
                virtual_tick=tick,scheduler_tick=committed.scheduler_tick,
                calendar_bracket_s=committed.calendar_bracket_s,
                navigation_quality=committed.navigation_quality,packet=packet}
        end
        -- Read the exclusive owned coordinator without advancing the
        -- assignment or consuming a modeled epoch. The committed calendar
        -- is distinct from the last admitted camera epoch.
        local function admission_watermarks()
            if modeled_busy then return nil,'modeled_provider_busy' end
            local current,why=peek()
            if not current then return nil,why end
            local marks,error=field.watermarks()
            if not marks or not same() then return nil,error or 'field_host_changed' end
            local final=assignment.current_assignment(player,owner)
            if not final or final.expired or final.id~=id or final.calendar_s~=current.calendar_s
                or final.status~=current.status or not same() then return nil,'field_host_changed' end
            marks.career_id=career
            marks.assignment_id=id
            marks.committed_calendar_s=current.calendar_s
            return marks
        end
        finish({sample=sample,peek=peek,admission_watermarks=admission_watermarks,upload_location=upload_location,modeled_offload=modeled_offload,modeled_transfer_status=modeled_transfer_status,modeled_autonomy_status=modeled_autonomy_status,modeled_autonomy_start=modeled_autonomy_start,modeled_autonomy_step=modeled_autonomy_step,modeled_gimbalina_start=modeled_gimbalina_start,modeled_gimbalina_event=modeled_gimbalina_event,modeled_gimbalina_status=modeled_gimbalina_status,modeled_lens_start=modeled_lens_start,modeled_lens_event=modeled_lens_event,modeled_lens_status=modeled_lens_status,motion_sample=motion_sample,timed_motion_sample=timed_motion_sample,
            virtual_truth_sample=virtual_truth_sample,modeled_navigation_sample=modeled_navigation_sample,
            modeled_reference_sweep=modeled_reference_sweep,modeled_reference_attempt=modeled_reference_attempt,modeled_owned_attempt=modeled_owned_attempt,modeled_owned_admit=modeled_owned_admit,modeled_packet_preview=modeled_packet_preview,close=close})
    end)
    if not started and not finished then finish(nil,'invalid_recovery_scope') end
    return started==true
end
return M
