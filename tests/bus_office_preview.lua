-- Server API double: private command selects only the verified current host.
local owner,p,other={name='qa'},{kind='player'},{kind='player'}
local db={kind='db'}
local stage_db={kind='db'}
local stage_opens,stage_closes,stage_discards,stage_checks=0,0,0,0
local stage_fail,stage_discard_fail=false,false
local stage_ids={}
local commands,events,messages,queue={}, {}, {}, {}
local opens,closes,reviews,geometry_reviews,privacy_reviews=0,0,0,0,0
local on_destroy
local state={id='bus_1',revision=1,contract='HIST-05',expired=false}
local current_owner=owner
local handle={current_assignment=function()return state end}
local active=true
local has_batches=true
local batch_ids={"A","B"}
local ledger_available=true
local result_fail=nil
GSA={bus_calendar_session={handle=function(who)return active and who==p and handle or nil end}}
dofile('resources/gsa/core/codec.lua')
root={}
function isElement(e)return type(e)=='table' and e.kind~=nil end
function getElementType(e)return e.kind end
function getPlayerAccount(who)return who==p and current_owner or nil end
function isGuestAccount(a)return false end
function getAccountName(a)return a.name end
function addCommandHandler(name,fn)commands[name]=fn end
function setTimer(fn,delay,repeats)assert(delay==1 and repeats==1);queue[#queue+1]=fn;return true end
function addEventHandler(name,_,fn)events[name]=fn end
function outputChatBox(s,who)assert(who==p);messages[#messages+1]=s end
function destroyElement(e)
 if e==stage_db then stage_closes=stage_closes+1;return end
 assert(e==db);closes=closes+1;if on_destroy then on_destroy() end
end
function getRealTime()return {timestamp=1000}end
function getTickCount()return 100 end
function hash(_,bytes)
 local n=0;for i=1,#bytes do n=(n*31+bytes:byte(i))%2147483647 end
 return string.rep(string.format('%08x',n),8)
end
GSA.bus_photo_store={open=function(done)
    opens=opens+1;queue[#queue+1]=function()done(true,function(career)assert(career=='qa');return {} end,db)end
end}
GSA.bus_derived_stage_store={open=function(done)
 stage_opens=stage_opens+1
 queue[#queue+1]=function()
  done(true,function(c,a)
   assert(c=='qa' and a==state.id)
   return {discard=function(id,callback)
    assert(stage_ids[id]);stage_discards=stage_discards+1
    queue[#queue+1]=function()callback(not stage_discard_fail);callback(not stage_discard_fail)end
   end}
  end,stage_db)
 end
end}
GSA.bus_campaign_protection={bind=function(who,id,read)
    assert(who==p and id==state.id and read==handle.current_assignment)
    local function fraction(store,prune,done)
            reviews=reviews+1
            queue[#queue+1]=function()
                if result_fail then done(nil,result_fail);return end
                local selected,eligible={},{}
                for i=1,prune and 13 or 15 do selected[i]=i end
                for i=1,prune and 9 or 11 do eligible[i]=i end
                done({full_selected_sweep_ids=selected,fraction_face_ids=eligible,
                    valid_face_count=9,valid_image_fraction=9/#eligible})
            end
        end
    return {inspect=function()
        if not ledger_available then return nil end
        local rows={}
        if has_batches then for i,id in ipairs(batch_ids) do rows[i]={id=id} end end
        return {batches=rows}
    end,
        office_fraction=fraction,
        office_privacy=function(store,prune,mode,confirmed,schedule,done,current)
            assert(mode=='Technical' and confirmed==false)
            privacy_reviews=privacy_reviews+1
            schedule(function()
                if not current() then done(nil,'privacy_selection_changed');return end
                schedule(function()
                    if not current() then done(nil,'privacy_selection_changed');return end
                    if result_fail then done(nil,result_fail);return end
                    done({privacy={total_sensitive_regions=prune and 2 or 3,applied_mask_count=1,
                        pending_unmasked_target_ids=prune and {'private-secret-sample'} or {'private-secret-sample','other-private-target'}},
                        private_pixels='must-never-show'})
                end)
            end)
        end,
        office_private_stage=function(store,prune,mode,confirmed,schedule,staging,id,done,current)
            assert(mode=='Technical' and confirmed==false and not stage_ids[id]);stage_ids[id]=true
            stage_checks=stage_checks+1
            schedule(function()
                if not current() then done(nil,'product_selection_changed');return end
                if stage_fail then done(nil,'invalid_or_pending_derivative');return end
                done({stage=id,manifest={sample_records=prune and {'one'} or {'one','two'}},
                    secret='no-private-data-in-chat'})
            end)
        end,
        office_review=function(store,prune,done)
            geometry_reviews=geometry_reviews+1
            fraction(store,prune,function(scope,why)
                if not scope then done(nil,why);return end
                local rows={}
                for i,id in ipairs({'bus_stop_port_01','bus_stop_port_02','bus_stop_port_03',
                    'bus_stop_waterfront_01','bus_stop_waterfront_02','bus_stop_waterfront_03'}) do
                    rows[i]={target_id=id}
                    if i~=6 then
                        rows[i].sample_ids={'a','b'}
                        rows[i].convergence_rad=math.rad(5+i)
                        rows[i].ray_separation_m=.013
                    end
                end
                done({scope=scope,geometry=rows})
            end)
        end}
end}
local function flush()while #queue>0 do table.remove(queue,1)()end end
dofile('resources/gsa/server/bus_office_preview.lua')
local run=assert(commands.gsabusoffice)
local function cmd(...)run(p,'gsabusoffice',...)end
local function contains(s,last)return messages[#messages-(last or 0)]:find(s,1,true)~=nil end
active=false;cmd();assert(contains('No active') and opens==0)
active=true;has_batches=false;cmd();assert(contains('Upload') and opens==0)
has_batches=true;cmd('garbage');assert(contains('Use') and opens==0)
cmd();cmd('prune-rejected');assert(contains('already running'));flush()
assert(contains('15 selected faces; 9/11',1) and contains('not native camera') and closes==1 and reviews==1)
cmd('prune-rejected','pt');flush();assert(contains('13 faces selecionadas; 9/9',1) and closes==2 and reviews==2)
cmd();current_owner={name='new'};local n=#messages;flush();assert(#messages==n and reviews==2 and closes==3)
current_owner=owner;cmd();table.remove(queue,1)();state.revision=2;n=#messages;flush();assert(#messages==n and reviews==3 and closes==4)
cmd();table.remove(queue,1)();source=p;events.onPlayerLogout();n=#messages;flush();assert(#messages==n and closes==5)
result_fail='unverified_office_batch';cmd();flush();assert(contains('unavailable') and closes==6)
assert(opens==6 and reviews==5)
print('GSA_MTA_BUS_OFFICE_PRIVATE_PREVIEW_PASS 9')
local function geom(...)commands.gsabusofficegeometry(p,'gsabusofficegeometry',...)end
result_fail=nil
geom('all','en');cmd();assert(contains('already running'));flush()
assert(geometry_reviews==1 and contains('15 selected faces; 9/11',9))
assert(contains('5/6 stops',8) and contains('bus_stop_port_01: 6.0 degrees, 0.013 m',7))
assert(contains('bus_stop_waterfront_03: no qualifying pair',2))
assert(contains('independent checkpoints',1) and contains('not native camera'))
geom('prune-rejected','pt');flush()
assert(geometry_reviews==2 and contains('13 faces selecionadas; 9/9',9))
assert(contains('5/6 paradas',8) and contains('sem par válido',2) and contains('verificação independentes',1))
geom();table.remove(queue,1)();state.revision=3;n=#messages;flush()
assert(#messages==n and geometry_reviews==3)
geom();table.remove(queue,1)();on_destroy=function()current_owner={name='new'}end;n=#messages;flush()
assert(#messages==n and geometry_reviews==4)
on_destroy=nil;current_owner=owner
geom();table.remove(queue,1)();on_destroy=function()source=p;events.onPlayerLogout()end;n=#messages;flush()
assert(#messages==n and geometry_reviews==5);on_destroy=nil
result_fail='unverified_office_batch';geom();flush();assert(contains('unavailable') and geometry_reviews==6)
assert(opens==12 and closes==12 and reviews==11)
print('GSA_MTA_BUS_OFFICE_GEOMETRY_PREVIEW_PASS 6')

-- A fresh retake replaces the protected selection while the ordinary
-- assignment revision remains identical. Do not display the old preview.
result_fail=nil
local unchanged_revision=state.revision
geom();n=#messages;batch_ids={"A","B","C"};flush()
assert(#messages==n+1 and contains("Protected photos changed") and geometry_reviews==6 and closes==13)
assert(state.revision==unchanged_revision)
geom();table.remove(queue,1)();n=#messages;batch_ids={"A","D","C"};flush()
assert(#messages==n+1 and contains("Protected photos changed") and geometry_reviews==7 and closes==14)
cmd();table.remove(queue,1)();n=#messages;on_destroy=function()batch_ids={"A","D","E"}end;flush()
assert(#messages==n+1 and contains("Protected photos changed") and reviews==13 and closes==15)
on_destroy=nil
cmd();table.remove(queue,1)();n=#messages;ledger_available=false;flush()
assert(#messages==n+1 and contains("became unavailable") and reviews==14 and closes==16)
ledger_available=true
-- A fresh invocation sees the new registered set; it is not blocked.
geom('all','en');flush();assert(contains('5/6 stops',8) and contains('not native camera'))
assert(geometry_reviews==8 and reviews==15 and opens==17 and closes==17)
print('GSA_MTA_BUS_OFFICE_FRESHNESS_PASS 5')

local function priv(...)commands.gsabusofficeprivacy(p,'gsabusofficeprivacy',...)end
priv('all','en');cmd();assert(contains('already running'));flush()
assert(contains('3 sensitive regions; 1 already masked; 2 distinct',1) and contains('No confirmation'))
priv('prune-rejected','pt');flush()
assert(contains('regiões sensíveis: 2; já mascaradas: 1; pares amostra/alvo pendentes: 1',1) and contains('Nenhuma confirmação'))
for _,m in ipairs(messages) do assert(not m:find('private-secret',1,true) and not m:find('must-never-show',1,true))end
priv('all','en');table.remove(queue,1)();table.remove(queue,1)();n=#messages
batch_ids={"A","D","F"};flush();assert(#messages==n+1 and contains('Protected photos changed'))
priv('all','en');table.remove(queue,1)();n=#messages;source=p;events.onPlayerLogout();flush();assert(#messages==n)
priv('all','en');flush();assert(contains('3 sensitive regions',1) and privacy_reviews==5)
assert(opens==22 and closes==22)
print('GSA_MTA_BUS_OFFICE_PRIVACY_PREVIEW_PASS 5')

local function fmt(...)commands.gsabusofficeformat(p,'gsabusofficeformat',...)end
fmt('all','en');cmd();assert(contains('already running'));flush()
assert(contains('2 derived photos verified',1) and contains('No product published'))
fmt('prune-rejected','pt');flush()
assert(contains('fotos derivadas verificadas: 1',1) and contains('Nenhum produto publicado'))
stage_fail=true;fmt();flush();assert(contains('privacy needs explicit confirmation'));stage_fail=false
stage_discard_fail=true;fmt();flush();assert(contains('cleanup could not be verified'));stage_discard_fail=false
fmt();table.remove(queue,1)();table.remove(queue,1)();table.remove(queue,1)()
-- A completed private stage must be discarded even after the user logs out.
n=#messages;source=p;events.onPlayerLogout();flush();assert(#messages==n)
fmt();table.remove(queue,1)();table.remove(queue,1)();n=#messages
batch_ids={'A','E','F'};flush();assert(#messages==n+1 and contains('Protected photos changed'))
fmt();flush();assert(contains('2 derived photos verified',1))
for _,m in ipairs(messages) do assert(not m:find('no-private-data',1,true) and not m:find('preview-',1,true))end
assert(stage_checks==7 and stage_opens==7 and stage_closes==7 and stage_discards==5)
assert(opens==29 and closes==29)
print('GSA_MTA_BUS_OFFICE_PRIVATE_FORMAT_PASS 7')
