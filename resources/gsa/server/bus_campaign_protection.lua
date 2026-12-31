-- Server-only independent HIST-05 campaign registration marker.
-- Call only from the scoped field host after exact durable store readback.
-- This is not a mission accept, client event or reward/settlement operation.
local M={}
GSA.bus_campaign_protection=M
local J=GSA.codec
local function key(s)return type(s)=='string' and #s>0 and #s<=96 and not not s:match('^[%w_-]+$') end
local function digest(s)return type(s)=='string' and #s==64 and not s:find('[^0-9a-f]') end
local function stamp(s)return type(s)=='number' and s==s and s>=0 and s<math.huge end
local function array(a)
    if type(a)~='table' or a==J.null or a==J.empty_object then return false end
    for k in pairs(a) do if type(k)~='number' or k%1~=0 or k<1 or k>#a then return false end end
    for i=1,#a do if a[i]==nil then return false end end
    return true
end
local function ids(a)
    if not array(a) then return false end
    local seen={}
    for _,id in ipairs(a) do if not key(id) or seen[id] then return false end;seen[id]=true end
    return true
end
local function account(player)
    if not isElement(player) or getElementType(player)~='player' then return nil end
    local a=getPlayerAccount(player)
    return a and not isGuestAccount(a) and a or nil
end
local eligible={Aceito=true,Coletando=true,Retrabalho=true}
function M.bind(player,assignment,current_assignment,loss_assignment)
    if not key(assignment) or type(current_assignment)~='function'
        or (loss_assignment~=nil and type(loss_assignment)~='function') then return nil end
    local owner=account(player)
    local career=owner and getAccountName(owner)
    if not key(career) then return nil end
    local prefix=tostring(#assignment)..'-'..assignment..'-'
    local assignment_hash=hash('sha256',assignment)
    if not digest(assignment_hash) then return nil end
    local storage_key='gsa.hist05.protection.'..assignment_hash
    local function active()
        if account(player)~=owner or getAccountName(owner)~=career then return false end
        local ok,a=pcall(current_assignment,player,owner)
        if ok and type(a)=='table' and a.id==assignment and a.contract=='HIST-05'
            and eligible[a.state_after_clock]==true and a.expired==false then return a end
        return false
    end
    -- Custody survives expiry. This separate read guard is available only
    -- for an exact, still-confirmed native vehicle-loss ordinal. Ordinary
    -- Office reads, registration and reconnect admission keep active().
    local function loss_active(vehicle,serial)
        if not stamp(serial) or serial<1 or serial%1~=0
            or account(player)~=owner or getAccountName(owner)~=career then return false end
        local vehicles=GSA.story_vehicles
        if not vehicles or type(vehicles.isConfirmedVehicleLoss)~='function' then return false end
        local function confirmed()
            local ok,valid,ordinal=pcall(vehicles.isConfirmedVehicleLoss,player,'car',vehicle)
            return ok and valid==true and ordinal==serial
        end
        if not confirmed() then return false end
        local ok,a=pcall(loss_assignment or current_assignment,player,owner)
        if ok and type(a)=='table' and a.id==assignment and a.contract=='HIST-05'
            and a.variant=='ordinary' and eligible[a.state_after_clock]==true and type(a.expired)=='boolean'
            and account(player)==owner and getAccountName(owner)==career and confirmed() then return a end
        return false
    end
    local function read()
        local bytes=getAccountData(owner,storage_key)
        if bytes==false or bytes==nil then return {schema=1,career=career,assignment=assignment,batches={},protected_sample_ids={}},bytes end
        if type(bytes)~='string' then return nil end
        local ok,value=pcall(J.decode,bytes,true)
        if not ok or type(value)~='table' or value.schema~=1 or value.career~=career or value.assignment~=assignment
            or not array(value.batches) or not ids(value.protected_sample_ids) or J.encode(value)~=bytes then return nil end
        local combined,batch_ids={},{}
        for _,batch in ipairs(value.batches) do
            if type(batch)~='table' or not key(batch.id) or batch.id:sub(1,#prefix)~=prefix or batch_ids[batch.id]
                or not digest(batch.sha256) or not stamp(batch.protected_at_s) or not ids(batch.sample_ids) or #batch.sample_ids==0 then return nil end
            batch_ids[batch.id]=true
            for _,s in ipairs(batch.sample_ids) do combined[#combined+1]=s end
        end
        if J.encode(combined)~=J.encode(value.protected_sample_ids) then return nil end
        return value,bytes
    end
    local function result(r)
        return {id=r.id,contract='HIST-05',sha256=r.sha256,protected_at_s=r.protected_at_s,
            protected_sample_ids=J.decode(J.encode(r.transition.protected_sample_ids),true)}
    end
    local function register(r)
        if not active() or type(r)~='table' or r.contract~='HIST-05' or not key(r.id) or r.id:sub(1,#prefix)~=prefix
            or not digest(r.sha256) or not stamp(r.protected_at_s) or type(r.transition)~='table'
            or r.transition.pending_transfer_completed~=true or not ids(r.transition.protected_sample_ids)
            or not ids(r.transition.pending_sample_ids) or #r.transition.pending_sample_ids~=0 or r.transition.storage_units_used~=0 then return nil end
        local ledger,before=read()
        if not ledger then return nil end
        for _,batch in ipairs(ledger.batches) do
            if batch.id==r.id then
                if batch.sha256==r.sha256 and batch.protected_at_s==r.protected_at_s
                    and J.encode(ledger.protected_sample_ids)==J.encode(r.transition.protected_sample_ids) and active() then return result(r) end
                return nil
            end
        end
        local proposed=r.transition.protected_sample_ids
        local seen=ledger.protected_sample_ids
        if #proposed<=#seen then return nil end
        for i,id in ipairs(seen) do if proposed[i]~=id then return nil end end
        local new={}
        for i=#seen+1,#proposed do new[#new+1]=proposed[i] end
        ledger.batches[#ledger.batches+1]={id=r.id,sha256=r.sha256,protected_at_s=r.protected_at_s,sample_ids=new}
        ledger.protected_sample_ids=proposed
        local raw=J.encode(ledger)
        if not active() or getAccountData(owner,storage_key)~=before then return nil end
        -- Never accept a boolean write ACK; read the same exact bytes back.
        pcall(setAccountData,owner,storage_key,raw)
        if not active() or getAccountData(owner,storage_key)~=raw then return nil end
        return result(r)
    end
    -- Office is read-only: every account-marked batch needs matching
    -- durable payload, separate manifest, receipt time and ordered samples.
    -- A changed account/assignment or ledger invalidates the entire request.
    local function office_read(store,prune,done,resolve,with_sequences,scope,async_resolve)
        scope=scope or active
        if type(done)~='function' then return false end
        local finished=false
        local function finish(value,why)
            if finished then return end
            finished=true;done(value,why)
        end
        if type(store)~='table' or type(store.career_scope)~='function' or store.career_scope()~=career
            or type(store.read)~='function' or type(store.read_manifest)~='function' or type(prune)~='boolean' then
            finish(nil,'invalid_office_scope');return false
        end
        local initial=scope()
        if not initial then finish(nil,'invalid_office_scope');return false end
        local ledger,bytes=read()
        if not ledger then finish(nil,'invalid_office_scope');return false end
        local state,revision=initial.state_after_clock,initial.revision
        local function unchanged()
            local a=scope()
            return not finished and a and a.state_after_clock==state and a.revision==revision
                and store.career_scope()==career and getAccountData(owner,storage_key)==bytes
        end
        local rows,machine,identities={},{},{}
        local function checksum(payload)return hash('sha256',payload) end
        local function step(i)
            if not unchanged() then return finish(nil,'office_scope_changed') end
            local entry=ledger.batches[i]
            if not entry then
                if async_resolve then
                    return resolve(rows,machine,prune,checksum,unchanged,function(value,why,discard)
                        if why=='staged_derivative_cleanup_failed' then return finish(nil,why) end
                        if not unchanged() then
                            if value and type(discard)=='function' then
                                return discard(function(ok)
                                    finish(nil,ok==true and 'office_scope_changed' or 'staged_derivative_cleanup_failed')
                                end)
                            end
                            return finish(nil,'office_scope_changed')
                        end
                        finish(value,why)
                    end)
                end
                local recipe,why=resolve(rows,machine,prune,checksum,identities)
                if not unchanged() then return finish(nil,'office_scope_changed') end
                return finish(recipe,why)
            end
            store.read(entry.id,function(ok,row)
                if not unchanged() then return finish(nil,'office_scope_changed') end
                if not ok or not row or row.id~=entry.id or row.contract~='HIST-05' or row.stage~='protected'
                    or row.sha256~=entry.sha256 or row.saved_at_s~=entry.protected_at_s then
                    return finish(nil,'unverified_office_batch')
                end
                store.read_manifest(entry.id,function(good,manifest)
                    if not unchanged() then return finish(nil,'office_scope_changed') end
                    if not good or not manifest or manifest.id~=entry.id or manifest.contract~='HIST-05'
                        or manifest.sha256~=entry.sha256 or manifest.committed_at_s~=entry.protected_at_s then
                        return finish(nil,'unverified_office_batch')
                    end
                    local recovered=GSA.bus_photo_recovery.reopen_prepared(row,manifest,checksum)
                    if not recovered or recovered.stage~='Protected' or #recovered.photos~=#entry.sample_ids then
                        return finish(nil,'unverified_office_batch')
                    end
                    for j,photo in ipairs(recovered.photos) do
                        if photo.sample_id~=entry.sample_ids[j] then return finish(nil,'unverified_office_batch') end
                        -- Only modeled reference packets share the absolute
                        -- calendar with this receipt. Generic physical-clock
                        -- batch timestamps are deliberately not compared here.
                        if photo.source=='original_reference_simulation' and photo.timestamp_s>entry.protected_at_s then
                            return finish(nil,'field_receipt_precedes_capture')
                        end
                        if with_sequences then
                            identities[#identities+1]={sample_id=photo.sample_id,sensor_id=photo.sensor_id,sequence=photo.sequence,timestamp_s=photo.timestamp_s}
                        end
                    end
                    rows[#rows+1]={row=row,manifest=manifest};machine[#machine+1]=entry.id
                    step(i+1)
                end)
            end)
        end
        step(1);return true
    end
    -- A reconnect must not infer an empty buffer from a protected-only
    -- query. Discover every durable batch in this assignment, compare it
    -- to the independent account registry, verify exact payload/manifest
    -- and then rediscover the inventory before returning a read-only seed.
    -- Any staged, orphaned or unregistered batch requires reconciliation.
    local function recovery_scope(store,done,scope)
        local loss_only=scope~=nil
        scope=scope or active
        if type(done)~='function' then return false end
        local finished=false
        local function finish(value,why,guard)
            if finished then return end
            finished=true
            if loss_only and value and guard then
                -- The exact final inventory was just verified. Restrict
                -- this synchronous commit witness to the callback stack;
                -- it cannot authorize a later timer or client event.
                local live=true
                local ok,err=pcall(done,value,why,function()return live and guard() end)
                live=false
                if not ok then error(err) end
            else done(value,why) end
        end
        if type(store)~='table' or type(store.career_scope)~='function' or store.career_scope()~=career
            or type(store.list_assignment)~='function' or type(store.read)~='function'
            or type(store.read_manifest)~='function' then
            finish(nil,'invalid_recovery_scope');return false
        end
        local initial=scope()
        local ledger,bytes=read()
        if not initial or not ledger then finish(nil,'invalid_recovery_scope');return false end
        local phase,revision=initial.state_after_clock,initial.revision
        local function still_bound()
            local a=scope()
            return a and a.state_after_clock==phase and a.revision==revision
                and store.career_scope()==career and getAccountData(owner,storage_key)==bytes
        end
        local function unchanged() return not finished and still_bound() end
        local function inventory(rows)
            if not array(rows) then return nil,'unverified_recovery_inventory' end
            local expected,seen={},{}
            for _,batch in ipairs(ledger.batches) do expected[batch.id]=true end
            for _,row in ipairs(rows) do
                if type(row)~='table' or not key(row.id) or row.id:sub(1,#prefix)~=prefix or #row.id==#prefix
                    or type(row.has_payload)~='boolean' or type(row.has_manifest)~='boolean' or seen[row.id] then
                    return nil,'unverified_recovery_inventory'
                end
                seen[row.id]=true
                if not expected[row.id] or not row.has_payload or not row.has_manifest then
                    return nil,'unresolved_photo_custody'
                end
            end
            for id in pairs(expected) do if not seen[id] then return nil,'unverified_recovery_inventory' end end
            return J.encode(rows)
        end
        store.list_assignment(assignment,function(ok,rows)
            if not unchanged() then return finish(nil,'recovery_scope_changed') end
            if not ok then return finish(nil,'unverified_recovery_inventory') end
            local before,why=inventory(rows)
            if not before then return finish(nil,why) end
            -- Use the same strict registered row+manifest+ordered-photo
            -- checks as Office; no quality selection or campaign mutation.
            office_read(store,false,function(result,reason)
                if not unchanged() then return finish(nil,'recovery_scope_changed') end
                if not result then return finish(nil,reason) end
                store.list_assignment(assignment,function(good,again)
                    if not unchanged() then return finish(nil,'recovery_scope_changed') end
                    if not good then return finish(nil,'unverified_recovery_inventory') end
                    local after,error=inventory(again)
                    if not after then return finish(nil,error) end
                    if before~=after then return finish(nil,'recovery_scope_changed') end
                    finish(result,nil,still_bound)
                end)
            end,function(_,machine,_,_,identities)
                local sequences,calendar_floor=GSA.bus_field_admission.recovery_watermarks(ledger.protected_sample_ids,identities)
                if not sequences then return nil,'invalid_protected_sequence' end
                return {assignment_id=assignment,career_id=career,batch_ids=machine,
                    protected_sample_ids=J.decode(J.encode(ledger.protected_sample_ids),true),next_sequence=sequences,
                    protected_photo_identities=identities,last_protected_calendar_s=calendar_floor}
            end,true,scope)
        end)
        return true
    end
    return {register=register,recovery_scope=function(store,done)
        return recovery_scope(store,done)
    end,loss_recovery_scope=function(store,vehicle,serial,done)
        return recovery_scope(store,done,function()return loss_active(vehicle,serial)end)
    end,office_recipe=function(store,prune,done)
        return office_read(store,prune,done,GSA.bus_photo_office_selection.from_prepared)
    end,office_review=function(store,prune,done)
        return office_read(store,prune,done,GSA.bus_photo_office_scope.review_prepared)
    end,office_privacy=function(store,prune,mode,confirmed,schedule,done,caller_current)
        -- A private calculation over authoritative protected records only.
        -- The current account, assignment revision and ledger are checked
        -- during each callback, not just at the initial database read.
        if type(done)~='function' then return false end
        if (mode~='Arcade' and mode~='Technical') or type(confirmed)~='boolean'
            or type(schedule)~='function' or (caller_current~=nil and type(caller_current)~='function')
            then done(nil,'invalid_privacy_scope');return false end
        return office_read(store,prune,done,function(rows,machine,selection,checksum,current,finish)
            local function guarded()return current() and (caller_current==nil or caller_current()==true) end
            if not guarded() then return finish(nil,'privacy_selection_changed') end
            local summaries,why=GSA.bus_photo_office_selection.inspect_prepared(rows,machine,checksum)
            if not summaries then return finish(nil,why) end
            return GSA.bus_photo_privacy_product.start({contract_id='HIST-05',prune_rejected=selection,
                mode=mode,privacy_masks_applied=confirmed,artifacts=summaries},checksum,schedule,guarded,
                function(ok,result)
                    if not guarded() then return finish(nil,'privacy_selection_changed') end
                    if ok then finish(result) else finish(nil,result) end
                end)
        end,false,nil,true)
    end,office_private_stage=function(store,prune,mode,confirmed,schedule,staging,stage_id,done,caller_current)
        -- Store bound to the same verified career and assignment. Stage IDs
        -- are chosen by a trusted server caller, never by a client event.
        if type(done)~='function' then return false end
        if (mode~='Arcade' and mode~='Technical') or type(confirmed)~='boolean' or type(schedule)~='function'
            or type(caller_current)~='function' or type(staging)~='table' or type(staging.scope)~='function'
            or type(staging.discard)~='function' or not key(stage_id) then
            done(nil,'invalid_stage_scope');return false end
        local function bound()
            local ok,c,a=pcall(staging.scope)
            local current,allowed=pcall(caller_current)
            return ok and c==career and a==assignment and current and allowed==true
        end
        if not bound() then done(nil,'invalid_stage_scope');return false end
        local function discard(callback)
            local called=false
            local function once(ok)if not called then called=true;callback(ok==true) end end
            local ok=pcall(staging.discard,stage_id,once)
            if not ok then once(false) end
        end
        return office_read(store,prune,done,function(rows,machine,selection,checksum,current,finish)
            local function guarded()return current() and bound() end
            if not guarded() then return finish(nil,'product_selection_changed') end
            local summaries,why=GSA.bus_photo_office_selection.inspect_prepared(rows,machine,checksum)
            if not summaries then return finish(nil,why) end
            return GSA.bus_derived_product_async.start({contract_id='HIST-05',prune_rejected=selection,
                mode=mode,privacy_masks_applied=confirmed,artifacts=summaries},checksum,schedule,guarded,staging,stage_id,
                function(ok,result)
                    if not ok then return finish(nil,result) end
                    if not guarded() then
                        return discard(function(cleared)
                            finish(nil,cleared and 'product_selection_changed' or 'staged_derivative_cleanup_failed')
                        end)
                    end
                    -- The stage remains isolated and its caller owns its
                    -- eventual disposal. No acceptance or publication.
                    finish(result,nil,discard)
                end)
        end,false,nil,true)
    end,office_fraction=function(store,prune,done)
        -- A selected-face count does not need detached ray reconstruction.
        -- Keep the same verified custody read and original recipe resolver.
        return office_read(store,prune,done,function(rows,machine,selection,checksum)
            return GSA.bus_photo_office_scope.from_prepared(rows,machine,selection,'Technical',false,checksum)
        end)
    end,inspect=function()
        if not active() then return nil end
        local value=read()
        if not active() then return nil end
        return value
    end}
end
return M
