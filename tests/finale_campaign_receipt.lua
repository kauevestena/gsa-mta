local root=assert(arg[1])
for _,name in ipairs({'codec','finale_sector_geometry','finale_sector_cloud_grid','finale_sector_review','finale_campaign_receipt'}) do
    dofile(root..'/core/'..name..'.lua')
end
local P,J=GSA.finale_campaign_receipt,GSA.codec
local function copy(x) return J.decode(J.encode(x)) end
local expected={id='batch-a',assignment_id='episode-4',sector='final_sector_old_center',
    return_count=23,slice_count=3,storage_units=1,sha256=string.rep('a',64)}
local stored=copy(expected); stored.durable,stored.stored_at=true,20
local function fake_hash(bytes)
    if hash then return hash('sha256',bytes):lower() end
    local n=0
    for i=1,#bytes do n=(n*31+bytes:byte(i))%2147483647 end
    return string.rep(string.format('%08x',n),8)
end

local account,reads,writes,queued,active,save_mode={},0,0,nil,true,'normal'
local function owns(assignment) return active and assignment==expected.assignment_id end
local function get(k) return account[k] end
local function set(k,v)
    writes=writes+1
    if save_mode=='reject' then return false end
    if save_mode=='pretend' then return true end
    account[k]=v
    if save_mode=='switch' then active=false end
    return true
end
local function read(career,identity,current,done)
    assert(career=='career-1' and J.encode(identity)==J.encode(expected) and current())
    assert(queued==nil)
    reads=reads+1
    queued=done
    identity.id='maliciously-retargeted'
end
local mark=assert(P.bind('career-1',owns,read,get,set,fake_hash))
local function complete(x)
    local cb=assert(queued)
    queued=nil
    cb(x)
    cb(stored)
end
local function begin(input)
    local t={n=0}
    mark(input,function(v,why)
        t.n=t.n+1; t.reply=v; t.reason=why
    end)
    return t
end
local changed=copy(expected); changed.sector='foreign'
local invalid=begin(changed)
assert(invalid.n==1 and not invalid.reply and invalid.reason=='invalid_package' and reads==0)
local bad=copy(stored); bad.sha256=string.rep('b',64)
local fail=begin(expected)
complete(bad)
assert(fail.n==1 and fail.reason=='storage_unverified' and writes==0)
local stale=begin(expected)
active=false
complete(stored)
assert(stale.n==1 and stale.reason=='stale_assignment' and writes==0)
active=true
save_mode='reject'
local rejected=begin(expected); complete(stored)
assert(rejected.n==1 and rejected.reason=='not_persisted' and writes==1 and next(account)==nil)
save_mode='pretend'
local pretend=begin(expected); complete(stored)
assert(pretend.n==1 and pretend.reason=='campaign_unverified' and writes==2 and next(account)==nil)
save_mode='switch'
local switched=begin(expected); complete(stored)
assert(switched.n==1 and switched.reason=='campaign_unverified' and writes==3)
local slot,raw=next(account)
assert(slot:match('^gsa%.story%.hist11%.protected%.v1%.') and #raw<512)
active=true
save_mode='normal'
local input=copy(expected); local retry=begin(input)
input.id='modified-after-read'
complete(stored)
assert(retry.n==1 and retry.reply.id==expected.id and retry.reply.protected and not retry.reply.durable
    and retry.reply.sha256==expected.sha256 and writes==3 and account[slot]==raw)
account[slot]='foreign-package'
local conflict=begin(expected); complete(stored)
assert(conflict.reason=='different_campaign_receipt' and not conflict.reply and writes==3)
print('GSA_MTA_FINALE_CAMPAIGN_RECEIPT_PASS durable match, account readback, stale rejection')

-- The Office selector has no write or release path. Replace the MTA
-- account getters with explicit selection transitions for conformance.
dofile(root..'/server/finale_campaign_protection.lua')
local player,owner,other={},{},{}
local player_account=owner
local selection={id=expected.assignment_id,contract='HIST-11',area='sao_datum_final_corridors',
    product='pavement_profile',mode='van',state='collecting',expired=false,office_revision='office-a'}
function isElement(x) return x==player end
function getElementType(x) assert(x==player); return 'player' end
function getPlayerAccount(x) assert(x==player); return player_account end
function isGuestAccount(_) return false end
function getAccountName(a) return a==owner and 'career-1' or 'career-2' end
function getAccountData(a,k) return a==owner and account[k] or false end
local pure_hash=fake_hash
hash=function(_,bytes)
    local n=0
    for i=1,#bytes do n=(n*31+bytes:byte(i))%2147483647 end
    return string.rep(string.format('%08x',n),8)
end
local _,marker_key,marker_data=P.protected_marker(expected,pure_hash)
account={}
local visits,callback,scope=0
local function stream(career,binding,current,done)
    assert(career=='career-1' and J.encode(binding)==J.encode(expected) and current())
    visits,callback,scope=visits+1,done,current
end
local function read_selection()
    local report={}
    GSA.finale_campaign_protection.open_office(player,stream,function(p,a)
        assert(p==player and a==owner); return selection
    end,copy(expected),'office-a',function(value,reason) report.value,report.reason=value,reason end)
    return report
end
assert(read_selection().reason=='selection_changed' and visits==0)
account[marker_key]=marker_data
local wrong_revision=read_selection()
assert(visits==1 and scope())
selection.office_revision='office-b'
assert(not scope())
callback({read_next=true})
assert(wrong_revision.reason=='selection_changed' and wrong_revision.value==nil)
selection.office_revision='office-a'
local replaced=read_selection()
assert(visits==2 and scope())
player_account=other
assert(not scope())
callback({read_next=true})
assert(replaced.reason=='selection_changed' and replaced.value==nil)
player_account=owner
local result=read_selection()
local handle={read_next=function() end}
callback(handle)
assert(result.value==handle and scope())
account[marker_key]=false
assert(not scope())
print('GSA_MTA_FINALE_OFFICE_SCOPE_PASS marker, revision and account rechecked')

-- SQLite's digest is not itself an independent campaign confirmation.
-- Only this account's exact canonical marker may supply the batch fields.
local Adapter=GSA.finale_campaign_protection
local function assignment(p,a)
    return p==player and (a==owner or a==other) and selection or nil
end
local candidate={batch=expected.id,sha256=expected.sha256,registered_at=5,stored_at=9,revision='4'}
local function inspect(probe,revision)
    return Adapter.inspect_office_candidate(player,assignment,expected.assignment_id,revision or 'office-a',probe or candidate)
end
local absent,why=inspect()
assert(absent==false and why==nil)
account[marker_key]=marker_data
assert(J.encode(assert(inspect()))==J.encode(expected))
local foreign=copy(candidate); foreign.sha256=string.rep('f',64)
local hit,reason=inspect(foreign)
assert(hit==nil and reason=='different_campaign_receipt')
foreign.batch='other-batch'
assert(inspect(foreign)==false)
local raw_expected=marker_data
account[marker_key]=raw_expected .. ' '
hit,reason=inspect()
assert(hit==nil and reason=='invalid_campaign_receipt')
account[marker_key]=string.rep('x',513)
hit,reason=inspect()
assert(hit==nil and reason=='invalid_campaign_receipt')
account[marker_key]=raw_expected
hit,reason=inspect(nil,'wrong-revision')
assert(hit==nil and reason=='selection_changed')
player_account=other
assert(inspect()==false)
player_account=owner
local getter=getAccountData
getAccountData=function(a,k)
    local old=getter(a,k)
    selection.office_revision='office-b'
    return old
end
hit,reason=inspect()
assert(hit==nil and reason=='selection_changed')
getAccountData=getter
selection.office_revision='office-a'
assert(J.encode(assert(inspect()))==J.encode(expected))
print('GSA_MTA_FINALE_OFFICE_ACCOUNT_CANDIDATE_PASS canonical independent account protection scoped to durable candidate')

-- The storage cursor lists durable candidates, not protected evidence.
-- Keep the original registration order across all four sectors, and
-- verify the storage generation again after the final page.
local a=copy(expected);a.id='A';a.sector='final_sector_port'
local z=copy(expected);z.id='z';z.sector='final_sector_serra'
local missing=copy(expected);missing.id='missing'
local function put_identity(row)
    local _,slot,data=P.protected_marker(row,pure_hash);account[slot]=data
end
put_identity(a);put_identity(z)
local function row(identity,stamp,generation)
    return {batch=identity.id,sha256=identity.sha256,registered_at=stamp,stored_at=9,revision=generation or '7'}
end
local good={row(a,1),row(expected,1),row(missing,2),row(z,2),{complete=true,revision='7'}}
local checked=0
local function collect(rows,mode)
    selection.office_revision='office-a';player_account=owner
    local queue,result,why,count,verify_count={},nil,nil,0,0
    local called=0
    local function later(fn) queue[#queue+1]=fn end
    local storage={
        snapshot=function(career,assignment_id,cursor,current,done)
            assert(career=='career-1' and assignment_id==expected.assignment_id and current())
            count=count+1;local page=count
            if page==1 then assert(cursor==nil)
            else
                assert(cursor.batch==rows[page-1].batch and cursor.registered_at==rows[page-1].registered_at
                    and cursor.revision==rows[page-1].revision)
            end
            later(function()
                if mode=='swap' and page==2 then player_account=other end
                if mode=='registration-gap' and page==1 then
                    done(nil,'registration_gap')
                else done(rows[page]);done(rows[page]) end
            end)
        end,
        verify_revision=function(career,assignment_id,revision,current,done)
            assert(career=='career-1' and assignment_id==expected.assignment_id and revision=='7' and current())
            verify_count=verify_count+1
            later(function()
                if mode=='host-changed' then selection.office_revision='office-b' end
                if mode=='late-insert' then done(nil,'selection_changed') else done(true) end
                done(true)
            end)
        end,
    }
    local function finish(value,reason) called=called+1;result,why=value,reason end
    Adapter.collect_office_snapshot(player,storage,assignment,expected.assignment_id,'office-a',
        expected.sector,later,finish)
    while #queue>0 do table.remove(queue,1)() end
    assert(called==1);checked=checked+1
    return result,why,verify_count,count
end
local snapshot,reason,verified,pages=collect(good)
assert(snapshot and not reason and verified==1 and pages==5 and snapshot.owner==owner
    and snapshot.storage_revision=='7' and snapshot.revision=='office-a'
    and snapshot.assignment_id==expected.assignment_id and snapshot.sector==expected.sector
    and snapshot.sector_count==1 and #snapshot.manifest==3 and snapshot.manifest[1].id=='A'
    and snapshot.manifest[2].id==expected.id and snapshot.manifest[3].id=='z')
snapshot,reason,verified=collect(good,'late-insert')
assert(not snapshot and reason=='selection_changed' and verified==1)
snapshot,reason,verified=collect(good,'host-changed')
assert(not snapshot and reason=='selection_changed' and verified==1)
snapshot,reason,verified=collect(good,'swap')
assert(not snapshot and reason=='selection_changed' and verified==0)
local wrong=copy(good);wrong[2].revision='8'
snapshot,reason,verified=collect(wrong)
assert(not snapshot and reason=='selection_changed' and verified==0)
wrong=copy(good);wrong[1],wrong[2]=wrong[2],wrong[1]
snapshot,reason,verified=collect(wrong)
assert(not snapshot and reason=='invalid_snapshot' and verified==0)
wrong=copy(good);wrong[2]=copy(wrong[1])
snapshot,reason=collect(wrong)
assert(not snapshot and reason=='invalid_snapshot')
wrong=copy(good);wrong[2].sha256=string.rep('f',64)
snapshot,reason=collect(wrong)
assert(not snapshot and reason=='different_campaign_receipt')
snapshot,reason=collect(good,'registration-gap')
assert(not snapshot and reason=='registration_gap')
wrong=copy(good);wrong[1].revision='07'
snapshot,reason=collect(wrong)
assert(not snapshot and reason=='invalid_snapshot')
snapshot,reason=collect({{complete=true,revision='7'}})
assert(snapshot and not reason and #snapshot.manifest==0 and snapshot.sector_count==0)
print('GSA_MTA_FINALE_OFFICE_MANIFEST_SNAPSHOT_PASS '..checked)

-- Compose an authentic collection with a scheduled replay API double.
-- The exact manifest worker is independently covered by sector replay tests.
local original_review=Adapter.review_sector
local host_cases=0
local function host_case(mode)
    selection.office_revision='office-a';player_account=owner
    local queue,result,why,calls,reads,verifications,reviews={},nil,nil,0,0,0,0
    local function later(fn) queue[#queue+1]=fn end
    local storage={
        snapshot=function(career,assignment_id,cursor,current,done)
            assert(career=='career-1' and assignment_id==expected.assignment_id and current())
            reads=reads+1;local page=reads
            later(function()
                if mode=='invalid-manifest' then done(nil,'registration_gap')
                else done(good[page]);done(good[page]) end
            end)
        end,
        verify_revision=function(career,assignment_id,revision,current,done)
            assert(career=='career-1' and assignment_id==expected.assignment_id and revision=='7' and current())
            verifications=verifications+1;local check=verifications
            later(function()
                if check==2 and mode=='storage-changed' then done(nil,'selection_changed')
                else
                    if check==2 and mode=='account-changed' then player_account=other end
                    done(true)
                end
                done(true)
            end)
        end,
    }
    local function open_stream() error('replay API double owns stream') end
    Adapter.review_sector=function(who,stream,read,snapshot,schedule,done)
        assert(who==player and stream==open_stream and read==assignment and #snapshot.manifest==3)
        assert(snapshot.owner==owner and snapshot.storage_revision=='7')
        reviews=reviews+1
        schedule(function()
            if mode=='host-changed' then selection.office_revision='office-b' end
            if mode=='worker-failed' then done(nil,'invalid_stream');return end
            local report={scope='protected_sector_only',assignment_id=snapshot.assignment_id,
                revision=snapshot.revision,sector=snapshot.sector,batch_count=mode=='bad-count' and 2 or 1,
                review={cloud_pass=false,pavement_pass=true},storage_revision='untrusted'}
            done(report);done(report)
        end)
    end
    Adapter.review_current_sector(player,storage,open_stream,assignment,expected.assignment_id,
        'office-a',expected.sector,later,function(value,reason) calls=calls+1; result,why=value,reason end)
    while #queue>0 do table.remove(queue,1)() end
    Adapter.review_sector=original_review
    assert(calls==1);host_cases=host_cases+1
    return result,why,reviews,verifications
end
local verdict,err,replayed,checked=host_case('valid')
assert(verdict and not err and replayed==1 and checked==2 and verdict.review.cloud_pass==false
    and verdict.review.pavement_pass==true and verdict.batch_count==1
    and verdict.storage_revision=='7')
verdict,err,replayed,checked=host_case('storage-changed')
assert(not verdict and err=='selection_changed' and replayed==1 and checked==2)
verdict,err,replayed,checked=host_case('account-changed')
assert(not verdict and err=='selection_changed' and replayed==1 and checked==2)
verdict,err,replayed,checked=host_case('host-changed')
assert(not verdict and err=='selection_changed' and checked==1)
verdict,err,replayed,checked=host_case('worker-failed')
assert(not verdict and err=='invalid_stream' and checked==1)
verdict,err,replayed,checked=host_case('bad-count')
assert(not verdict and err=='invalid_office_report' and checked==1)
verdict,err,replayed,checked=host_case('invalid-manifest')
assert(not verdict and err=='registration_gap' and replayed==0 and checked==0)
print('GSA_MTA_FINALE_OFFICE_CURRENT_SECTOR_PASS '..host_cases)

-- A private native host owns its DB and scheduled work. The MTA API is
-- doubled; this is not a live client/server or a player-facing command.
local old_is_element=isElement
local old_review_current=Adapter.review_current_sector
local native_cases=0
local function native_host(mode)
    selection.office_revision='office-a';player_account=owner
    local db,alive,queue,session={},true,{},true
    local opens,closes,cancelled,completed,reviews=0,0,0,0,0
    local output,why
    isElement=function(x) return (x==db and alive) or old_is_element(x) end
    function destroyElement(x)
        assert(x==db and alive);alive=false;closes=closes+1
        if mode=='teardown-switch' then player_account=other end
    end
    GSA.viaduct_office_read={native_schedule=function(on_fail)
        local function schedule(fn)
            if not session then return end
            if mode=='scheduler-fail' then on_fail('office_schedule_unavailable');return end
            queue[#queue+1]=function() if session then fn() end end
        end
        return schedule,function() assert(session);session=false;cancelled=cancelled+1 end
    end}
    GSA.finale_chunk_staging={open=function(done)
        opens=opens+1
        queue[#queue+1]=function()
            if mode=='open-stale' then player_account=other end
            if mode=='database-fail' then alive=false;done(false);return end
            local function stream() end
            local registrations={}
            done(true,function()end,db,function()end,function()end,stream,registrations)
            done(true,function()end,db,function()end,function()end,stream,registrations)
        end
    end}
    Adapter.review_current_sector=function(who,registrations,stream,read,a,r,s,schedule,done)
        assert(who==player and type(registrations)=='table' and type(stream)=='function' and read==assignment
            and a==expected.assignment_id and r=='office-a' and s==expected.sector and alive)
        reviews=reviews+1
        schedule(function()
            if mode=='review-stale' then selection.office_revision='office-b' end
            if mode=='review-fail' then done(nil,'invalid_stream');return end
            done({scope='protected_sector_only',review={cloud_pass=false,pavement_pass=true}})
            done({scope='protected_sector_only'})
        end)
    end
    if mode=='not-active' then selection.office_revision='office-b' end
    Adapter.review_current_sector_native(player,assignment,expected.assignment_id,'office-a',expected.sector,
        function(value,reason) completed=completed+1;output,why=value,reason end)
    while #queue>0 do table.remove(queue,1)() end
    Adapter.review_current_sector=old_review_current
    isElement=old_is_element
    assert(completed==1)
    if mode=='not-active' then assert(opens==0 and cancelled==0 and closes==0 and reviews==0)
    elseif mode=='database-fail' then assert(opens==1 and cancelled==1 and closes==0 and reviews==0)
    else assert(opens==1 and cancelled==1 and closes==1) end
    native_cases=native_cases+1
    return output,why,reviews
end
local native,reason,reviews=native_host('valid')
assert(native and not reason and native.review.pavement_pass==true and reviews==1)
native,reason,reviews=native_host('open-stale');assert(not native and reason=='selection_changed' and reviews==0)
native,reason,reviews=native_host('review-stale');assert(not native and reason=='selection_changed' and reviews==1)
native,reason,reviews=native_host('teardown-switch');assert(not native and reason=='selection_changed' and reviews==1)
native,reason,reviews=native_host('review-fail');assert(not native and reason=='invalid_stream' and reviews==1)
native,reason,reviews=native_host('scheduler-fail');assert(not native and reason=='office_schedule_unavailable' and reviews==0)
native,reason,reviews=native_host('database-fail');assert(not native and reason=='database' and reviews==0)
native,reason,reviews=native_host('not-active');assert(not native and reason=='selection_changed' and reviews==0)
print('GSA_MTA_FINALE_OFFICE_NATIVE_HOST_PASS '..native_cases)


-- Failed or stale reads never expose a partial city report.
-- Double the one-sector API; its complete manifests and worker have
-- independent tests above. One scheduler turn and one sector at a time.
local cases=0
local ordered=GSA.finale_sector_geometry.sector_ids()
local function metric_review(sector,n)
    local good=n>1
    local refs=GSA.finale_sector_geometry.cloud_check_patches(sector)
    local patches={{id=refs[1].id,sample_count=10,passed=true,rmse_m=.02},
        {id=refs[2].id,sample_count=good and 10 or 0,passed=good,rmse_m=good and .03 or nil}}
    local recollect=good and {} or {[refs[2].id]='cq.failure.plane_no_samples'}
    local road={recollect_sections=good and {} or {sector..'_strip_0_st_000'},coverage=good and .96 or 0,rmse=good and {.01,.003,1,.2} or nil,
        failure_keys=good and {} or {'cq.failure.pavement_coverage','cq.failure.pavement_elevation_rmse',
            'cq.failure.pavement_cross_slope','cq.failure.pavement_rut_depth','cq.failure.pavement_iri_roughness'}}
    return {id=sector,uploaded=good,passes=false,
        cloud={grid={coverage=good and .95 or 0,mean_density=good and 20 or 0,
            coverage_pass=good,density_pass=good,sparse_cells=good and {} or {
                {east_index=0,north_index=1,reason='cq.failure.lidar_density'}}},
            reasons=good and {} or {'cq.failure.lidar_density','cq.failure.plane_no_samples'},
            planes={passes=good,patches=patches,recollect=recollect}},
        pavement={pavement=road}}
end

local function all_host(mode,count_case)
    selection.office_revision='office-a';player_account=owner
    local queue,output,why,calls,checked,reviewed={},nil,nil,0,0,0
    local function later(fn) queue[#queue+1]=fn end
    local registrations={verify_revision=function(career,a,r,current,done)
        assert(career=='career-1' and a==expected.assignment_id and r=='7' and current())
        checked=checked+1
        later(function()
            if mode=='late-account' then player_account=other end
            if mode=='late-insert' then done(nil,'selection_changed') else done(true) end
            done(true)
        end)
    end}
    local function stream() error('sector API double owns reads') end
    local stored=Adapter.review_current_sector
    Adapter.review_current_sector=function(who,reg,open,read,a,r,sector,schedule,done)
        assert(who==player and reg==registrations and open==stream and read==assignment
            and a==expected.assignment_id and r=='office-a')
        reviewed=reviewed+1
        local n=reviewed
        assert(n<=4 and ordered[n]==sector)
        schedule(function()
            if n==3 and mode=='selection' then selection.office_revision='office-b' end
            if n==2 and mode=='worker' then done(nil,'invalid_stream');return end
            local record={scope='protected_sector_only',assignment_id=a,revision=r,sector=sector,
                storage_revision=n==2 and mode=='mixed-generation' and '8' or '7',
                batch_count=n-1,review=metric_review(sector,n)}
            if n==2 and mode=='wrong-sector' then record.review.id=ordered[1] end
            if n==2 and mode=='bad-metrics' then record.review.cloud.grid.coverage=nil end
            if n==2 and mode=='bad-guidance' then record.review.cloud.grid.sparse_cells={{east_index=32,north_index=0,reason='cq.failure.lidar_density'}} end
            if n==2 and mode=='wrong-count' then record.batch_count=math.huge end
            if n==2 and mode=='bad-revision' then record.storage_revision='07' end
            done(record);done({scope='protected_sector_only'})
        end)
    end
    if mode=='not-active' then selection.office_revision='office-b' end
    Adapter.review_current_sectors(player,registrations,stream,assignment,expected.assignment_id,'office-a',
        later,function(value,reason) calls=calls+1;output,why=value,reason end)
    while #queue>0 do table.remove(queue,1)() end
    Adapter.review_current_sector=stored
    assert(calls==1);if count_case~=false then cases=cases+1 end
    return output,why,reviewed,checked
end
local all,why,viewed,checked=all_host('valid')
assert(all and not why and viewed==4 and checked==1 and all.scope=='protected_sectors_only'
    and all.assignment_id==expected.assignment_id and all.revision=='office-a' and all.storage_revision=='7')
for n,report in ipairs(all.reports) do
    assert(report.sector==ordered[n] and report.batch_count==n-1 and report.review.id==ordered[n]
        and report.review.uploaded==(n>1) and report.review.passes==false)
end
assert(#all.reports==4 and all.approved==nil and all.payment==nil)
assert(#all.scientific_metrics==8 and all.scientific_metrics[3].unbounded==true
    and all.scientific_metrics[3].status=='failed' and all.scientific_metrics[3].value==nil
    and all.scientific_metrics[8].status=='insufficient_data' and all.scientific_metrics[8].unbounded==nil)
local malformed,metric_reason,metric_seen,metric_checked=all_host('bad-metrics',false)
assert(not malformed and metric_reason=='invalid_office_report' and metric_seen==4 and metric_checked==1)
print('GSA_MTA_FINALE_PROTECTED_METRIC_HOST_PASS 1')
assert(#all.scientific_guidance.areas==3
    and all.scientific_guidance.areas[1].area_id=='old_center_ring_surface:c_0_1'
    and all.scientific_guidance.reasons[#all.scientific_guidance.reasons]=='city.finale.upload_required')
local bad_guidance,guide_reason,guide_seen,guide_checked=all_host('bad-guidance',false)
assert(not bad_guidance and guide_reason=='invalid_office_report' and guide_seen==4 and guide_checked==1)
print('GSA_MTA_FINALE_PROTECTED_GUIDANCE_HOST_PASS 1')

for _,mode in ipairs({'mixed-generation','wrong-sector','wrong-count','bad-revision','worker','selection','late-account','late-insert','not-active'}) do
    local value,reason,review_count,check_count=all_host(mode)
    assert(not value)
    if mode=='worker' then assert(reason=='invalid_stream' and review_count==2 and check_count==0)
    elseif mode=='selection' then assert(reason=='selection_changed' and review_count==3 and check_count==0)
    elseif mode=='not-active' then assert(reason=='selection_changed' and review_count==0 and check_count==0)
    elseif mode=='late-account' or mode=='late-insert' then assert(reason=='selection_changed' and review_count==4 and check_count==1)
    elseif mode=='mixed-generation' then assert(reason=='selection_changed' and review_count==2 and check_count==0)
    else assert(reason=='invalid_office_report' and review_count==2 and check_count==0) end
end
print('GSA_MTA_FINALE_OFFICE_FOUR_SECTORS_PASS '..cases)


-- Real all-sector composition under one native-schedule/database API
-- double. The existing one-sector doubles verify its replay worker.
local all_native_cases=0
local function native_all(mode)
    selection.office_revision='office-a';player_account=owner
    local db,alive,queue,session={},true,{},true
    local opens,closes,cancelled,completed,reviewed,verified=0,0,0,0,0,0
    local output,why
    local function later(fn) queue[#queue+1]=fn end
    isElement=function(x) return (x==db and alive) or old_is_element(x) end
    function destroyElement(x)
        assert(x==db and alive);alive=false;closes=closes+1
        if mode=='teardown-switch' then player_account=other end
    end
    GSA.viaduct_office_read={native_schedule=function(on_fail)
        return function(fn)
            if not session then return end
            if mode=='scheduler-fail' and reviewed==2 then on_fail('office_schedule_unavailable');return end
            later(function() if session then fn() end end)
        end,function() assert(session);session=false;cancelled=cancelled+1 end
    end}
    local function stream() error('sector API double owns streams') end
    local registrations={verify_revision=function(career,a,r,current,reply)
        assert(career=='career-1' and a==expected.assignment_id and r=='7' and current() and alive)
        verified=verified+1
        later(function()
            if mode=='late-insertion' then reply(nil,'selection_changed') else reply(true) end
            reply(true)
        end)
    end}
    GSA.finale_chunk_staging={open=function(done)
        opens=opens+1
        later(function()
            if mode=='open-stale' then player_account=other end
            if mode=='database-fail' then alive=false;done(false);return end
            done(true,function()end,db,function()end,function()end,stream,registrations)
            done(true,function()end,db,function()end,function()end,stream,registrations)
        end)
    end}
    local stored=Adapter.review_current_sector
    Adapter.review_current_sector=function(who,reg,open,read,a,r,sector,schedule,reply)
        assert(who==player and reg==registrations and open==stream and read==assignment and alive)
        assert(a==expected.assignment_id and r=='office-a')
        reviewed=reviewed+1
        local n=reviewed
        assert(sector==ordered[n])
        -- As with asynchronous native storage, the reply arrives later.
        later(function()
            if mode=='worker' and n==2 then reply(nil,'invalid_stream');return end
            local generation=mode=='mixed-generation' and n==3 and '9' or '7'
            reply({scope='protected_sector_only',assignment_id=a,revision=r,sector=sector,
                storage_revision=generation,batch_count=n,review=metric_review(sector,n)})
            reply({scope='protected_sector_only'})
        end)
    end
    if mode=='not-active' then selection.office_revision='office-b' end
    Adapter.review_current_sectors_native(player,assignment,expected.assignment_id,'office-a',
        function(value,reason)
            assert(not session and not alive or mode=='not-active')
            completed=completed+1;output,why=value,reason
        end)
    while #queue>0 do table.remove(queue,1)() end
    Adapter.review_current_sector=stored
    isElement=old_is_element
    assert(completed==1)
    if mode=='not-active' then assert(opens==0 and closes==0 and cancelled==0)
    elseif mode=='database-fail' then assert(opens==1 and closes==0 and cancelled==1)
    else assert(opens==1 and closes==1 and cancelled==1) end
    all_native_cases=all_native_cases+1
    return output,why,reviewed,verified
end
local value,why,seen,verified=native_all('valid')
assert(value and not why and seen==4 and verified==1 and value.scope=='protected_sectors_only'
    and #value.reports==4 and value.storage_revision=='7' and #value.scientific_metrics==8
    and value.scientific_metrics[3].unbounded==true and #value.scientific_guidance.areas==3)
for _,mode in ipairs({'mixed-generation','worker','scheduler-fail','late-insertion','teardown-switch','open-stale','database-fail','not-active'}) do
    value,why,seen,verified=native_all(mode)
    assert(not value)
    if mode=='mixed-generation' then assert(why=='selection_changed' and seen==3 and verified==0)
    elseif mode=='worker' then assert(why=='invalid_stream' and seen==2 and verified==0)
    elseif mode=='scheduler-fail' then assert(why=='office_schedule_unavailable' and seen==2 and verified==0)
    elseif mode=='late-insertion' or mode=='teardown-switch' then assert(why=='selection_changed' and seen==4 and verified==1)
    elseif mode=='database-fail' then assert(why=='database' and seen==0)
    else assert(why=='selection_changed' and seen==0 and verified==0) end
end
print('GSA_MTA_FINALE_OFFICE_FOUR_SECTOR_NATIVE_HOST_PASS '..all_native_cases)
