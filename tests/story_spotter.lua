-- Actual resource command handlers and measured server API doubles.
local root_path=assert(arg[1])
local fixture=assert(arg[2])
for _,m in ipairs({'codec','science','camera','platform','quality','facades','progression','story_images','story_survey','story_bundle',
    'story_photo_custody','drainage','drainage_story_custody','sidewalk','sidewalk_story_custody','signs','signs_story_custody',
    'original_early_spotter','original_mud_puddles','original_early_alley_dogs','original_pigeon_proximity','original_marathon_proximity','original_trio_proximity','original_city_lens_cleaning_reference'}) do dofile(root_path..'/core/'..m..'.lua') end
local J,A,M=GSA.codec,GSA.story_survey,GSA.originalEarlySpotter
local f=assert(io.open(fixture,'rb'));local trace=J.decode(f:read('*a'));f:close()
local function same(a,b) return J.encode(a)==J.encode(b)end
local function close(a,b) assert(math.abs(a-b)<1e-8,tostring(a)..' differs from '..tostring(b))end
local count=0
for _,seq in ipairs(trace.sequences) do
    local state=M.new()
    for _,row in ipairs(seq.steps) do
        local events
        state,events=M.step(state,{position=row.position_enu,dt_s=row.dt_s,collecting=row.collecting,protected=row.protected},M.positions())
        assert(state)
        close(state.attention,row.expected[1]);close(state.cooldown,row.expected[2]);assert(state.warning==row.expected[3])
        assert((state.active or J.null)==row.expected[4] and events.warning==row.expected[5] and events.flyer==row.expected[6])
        count=count+1
    end
end
assert(count==16)
print('GSA_MTA_ORIGINAL_EARLY_SPOTTER_PASS '..count)

local commands,events,chat,blips,visual={}, {}, {}, {}, {}
local tick,clock,fail_write,inject_position=0,0,false,nil
local globals_timer
root={type='root'};resourceRoot={type='resource'}
function isElement(el)return type(el)=='table' and not el.destroyed end
function getElementType(el)return el.type end
function getPlayerAccount(p)return p.account end
function isGuestAccount(a)return a.guest==true end
function getAccountData(a,k)return a[k] or false end
function setAccountData(a,k,v)
    if fail_write then return true end -- deliberately false success acknowledgement
    a[k]=v;return true
end
function getElementPosition(p)
    if inject_position then local q=inject_position;inject_position=nil;q(p) end
    return p.x,p.y,p.z
end
function getElementVelocity(p)return p.vx or 0,p.vy or 0,p.vz or 0 end
function getElementDimension(p)return p.dimension or 0 end
function getElementInterior(p)return p.interior or 0 end
function isPedDead(p)return p.dead end
function getPedOccupiedVehicle(p)return p.vehicle end
function addCommandHandler(n,fn)commands[n]=fn end
function addEventHandler(n,_,fn)events[n]=fn end
function addEvent(n,remote)assert(n=='gsa:spotterVisualRequest' and remote) end
function triggerClientEvent(p,name,origin,value)
    assert(p and p.type=='player' and name=='gsa:spotterVisualSites' and origin==resourceRoot)
    visual[#visual+1]={recipient=p,payload=J.decode(J.encode(value))}
    return true
end
function outputChatBox(message,recipient)chat[#chat+1]={message=message,recipient=recipient}end
function hash(kind,bytes)
    assert(kind=='sha256')
    local n=0
    for i=1,#bytes do n=(131*n+bytes:byte(i))%2147483647 end
    return string.rep(string.format('%08x',n),8)
end
function createBlip(x,y,z,icon,size,r,g,b,a,order,distance,visible)
    assert(visible and visible.type=='player' and distance==100 and ((r==255 and g==136) or (r==127 and g==85) or (r==158 and g==100) or (r==66 and g==162) or (r==83 and g==189) or (r==232 and g==190)))
    local b={type='blip',x=x,y=y,z=z,owner=visible,color=r};blips[#blips+1]=b;return b
end
function setElementDimension(b,d)b.dimension=d;return true end
function setElementPosition(b,x,y,z)b.x=x;b.y=y;b.z=z;return true end
function destroyElement(b)b.destroyed=true;return true end
function getTickCount()return tick end
function setTimer(fn,period,n)
    assert(period==250 and n==0);globals_timer={fn=fn};return globals_timer
end
function isTimer(t)return t==globals_timer end
local function fire(event,p)source=p;events[event]();source=nil end
local function advance(n)
    for i=1,n do tick=tick+250;globals_timer.fn() end
end
local function message(p,part,start)
    local count=0
    for i=(start or 0)+1,#chat do
        if chat[i].recipient==p and chat[i].message:find(part,1,true) then count=count+1 end
    end
    return count
end
local function player(x,y,d)
    return {type='player',account={},x=x,y=y,z=3,dimension=d or 0}
end
dofile(root_path..'/server/story.lua');dofile(root_path..'/server/story_spotter.lua')
local Story=GSA.story
local key,ck='gsa.story.hist01.survey.v1','gsa.story.hist01.v1'
local function record(p)return A.restore(J.decode(p.account[key]))end
local p=player(100,200,4)
local calm=player(100,200,4)
assert(Story.start(p,'ordinary')=='started')
assert(Story.start(calm,'calm')=='started')
commands.gsastorysite(p);commands.gsastorysite(calm)
assert(record(p).spotter_challenge and record(p).schema_version==2 and record(p).lens_obstruction==0 and record(calm).schema_version==1 and record(calm).spotter_challenge==nil)
assert(#blips==2 and blips[1].owner==p and blips[1].dimension==4 and blips[2].owner==p)
close(blips[1].x,138);close(blips[1].y,209.6);close(blips[2].x,232);close(blips[2].y,209.6)
assert(#visual==1 and visual[1].recipient==p and visual[1].payload.active and visual[1].payload.dimension==4)
assert(visual[1].payload.sites[1].position[1]==138 and visual[1].payload.sites[2].position[1]==232)
-- Spoofed source or guest does not expose another player's route.
source=p;client=calm;events['gsa:spotterVisualRequest']();assert(#visual==1)
source=resourceRoot;client=calm;events['gsa:spotterVisualRequest']();assert(#visual==2 and visual[2].recipient==calm and not visual[2].payload.active)
client=p;events['gsa:spotterVisualRequest']();assert(#visual==3 and visual[3].recipient==p and visual[3].payload.active)
events['gsa:spotterVisualRequest']();assert(#visual==3)
source=nil;client=nil

commands.gsastorycapture(p)
assert(A.inspect(record(p)).valid_images==1)
commands.gsastoryoffload(p)
local receipt=record(p).protection
assert(receipt and GSA.story_photo_custody.open(record(p),receipt,function(b)return hash('sha256',b)end))
local baseline=J.encode(record(p).exposures[1])
-- Existing ordinary save starts from actual position and time. First
-- sample starts at zero; leaving after the warning avoids a flyer.
local oldchat=#chat
p.x=140;calm.x=140
advance(5)
assert(message(p,'spotter is warning',oldchat)==1 and message(calm,'spotter is warning',oldchat)==0)
advance(11)
assert(record(p).lens_obstruction==0)
p.x=100;advance(12)
assert(record(p).lens_obstruction==0)
p.x=140;advance(18)
assert(record(p).lens_obstruction==.35 and message(p,'obstructed your lens',oldchat)==1)
local field=record(p)
assert(J.encode(field.exposures[1])==baseline and same(field.protection,receipt))
-- Live capture gets a persisted unusable shutter, not a denied command
-- that could be omitted from reviewed-image fraction or reinterpreted.
commands.gsastorycapture(p)
field=record(p)
assert(#field.exposures==2 and field.exposures[2].lens_obstruction==.35)
assert(A.inspect(field).valid_images==1 and A.inspect(field).valid_image_fraction==.5)
assert(message(p,'Lens obstruction exceeds 20%',oldchat)==1)
assert(same(field.protection,receipt) and GSA.story_photo_custody.open(field,receipt,function(b)return hash('sha256',b)end))
local bad=J.encode(field.exposures[2])
-- Cleaning while moving doesn't count; stop again for a full three
-- observed seconds. Use trusted velocity; command has no duration argument.
commands.gsastoryspotters(p,nil,'clean','en')
advance(7)
p.vx=.003 -- .15 m/s
advance(20)
assert(record(p).lens_obstruction==.35)
p.vx=0
advance(12) -- first stopped sample excluded
assert(record(p).lens_obstruction==.35)
advance(1)
assert(record(p).lens_obstruction==0 and message(p,'Lens cleaned.',oldchat)==1)
commands.gsastorycapture(p)
field=record(p)
assert(#field.exposures==3 and A.inspect(field).valid_images==2 and J.encode(field.exposures[2])==bad)
assert(J.encode(field.exposures[1])==baseline and same(field.protection,receipt))
-- Repeated offload protects the contaminated acquisition unchanged, and
-- explicit Office pruning changes the denominator, not the raw receipt.
p.x=100;commands.gsastoryoffload(p);field=record(p)
local refreshed=field.protection
assert(refreshed and not same(refreshed,receipt) and J.encode(field.exposures[2])==bad)
local dig=function(b)return hash('sha256',b)end
local kept=assert(GSA.story_photo_custody.review(field,refreshed,dig,false))
local pruned=assert(GSA.story_photo_custody.review(field,refreshed,dig,true))
assert(kept.report.images==3 and kept.report.valid_images==2 and pruned.report.images==2 and pruned.pruned_count==1)
receipt=refreshed;p.x=140
-- Calm path: actual same position and duration, no blips, no writes or
-- contamination. Original quality and delivery logic remain intact.
local calmraw=calm.account[key]
advance(40)
assert(calm.account[key]==calmraw and message(calm,'obstructed your lens',0)==0)
commands.gsastorycapture(calm)
assert(A.inspect(record(calm)).valid_images==1 and record(calm).lens_obstruction==nil)
commands.gsastoryspotters(calm,nil,'on','pt')
assert(calm.account[key]~=nil and record(calm).spotter_challenge==nil and message(calm,'Cidade Calma',0)==1)
-- Keep the cooldown and progress detached on vehicle/dimension changes.
local before_blips=#blips
p.dimension=5;fire('onElementDimensionChange',p)
assert(visual[#visual].recipient==p and not visual[#visual].payload.active)
assert(blips[1].destroyed and blips[2].destroyed)
advance(8)
p.dimension=4;fire('onElementDimensionChange',p)
assert(#blips==before_blips+2 and blips[#blips].owner==p)
assert(visual[#visual].recipient==p and visual[#visual].payload.active)
-- No cross-account writes when a native position read changes owner.
local old=p.account;local replacement={}
local before=old[key]
inject_position=function(person)assert(person==p);person.account=replacement end
advance(1)
assert(old[key]==before and next(replacement)==nil)
p.account=old;fire('onPlayerLogin',p)
-- Reload preserves shutter-time obstruction; invalid imports fail rather
-- than silently treating a malformed lens fraction as clear.
assert(J.encode(record(p).exposures[2])==bad and same(record(p).protection,receipt))
local invalid=record(p);invalid.lens_obstruction=-1
assert(not pcall(A.restore,invalid))
invalid=record(p);invalid.schema_version=1;assert(not pcall(A.restore,invalid))
invalid=record(p);invalid.exposures[1].lens_obstruction=2
assert(not pcall(A.restore,invalid))
-- Exact 20% remains usable. Above it is rejected while custody stays read-only.
local demo=A.new({0,0,0},0,0)
assert(A.capture(demo,{0,0,0},{0,0,0},.2).pixel)
assert(A.capture(demo,{0,0,0},{0,0,0},.200001).reason=='lens_obstruction')
assert(demo.schema_version==2)
-- A false-success save is not an interruption or cleaned receipt.
local v=player(0,0,1);assert(Story.start(v,'ordinary')=='started');commands.gsastorysite(v);v.x=40;advance(17)
local raw=v.account[key];local chats=#chat
fail_write=true;advance(1);fail_write=false
assert(v.account[key]==raw and message(v,'obstructed your lens',chats)==0)
-- Resume a failed encounter from verified state; a later successful flyer
-- remains obstructed across disposal/recreation of the live session.
commands.gsastoryspotters(v,nil,'status','en');advance(18)
assert(record(v).lens_obstruction==.35)
local dirty_state=v.account[key]
fire('onPlayerLogout',v);fire('onPlayerLogin',v)
assert(v.account[key]==dirty_state)
commands.gsastorycapture(v)
assert(record(v).exposures[1].lens_obstruction==.35 and A.inspect(record(v)).valid_images==0)
-- Explicit opt-in for a legacy save without silently changing its bytes.
local legacy=player(0,0,2);assert(Story.start(legacy,'ordinary')=='started')
legacy.account[key]=J.encode(A.new({0,0,3},2,0))
commands.gsastorycapture(legacy);commands.gsastoryoffload(legacy)
local original=record(legacy);local legacy_receipt=original.protection
assert(original.schema_version==1 and legacy_receipt)
commands.gsastoryspotters(legacy,nil,'status','en');assert(record(legacy).spotter_challenge==nil)
commands.gsastoryspotters(legacy,nil,'on','en');local upgraded=record(legacy)
assert(upgraded.schema_version==2 and upgraded.spotter_challenge and upgraded.lens_obstruction==0)
assert(same(upgraded.protection,legacy_receipt) and same(upgraded.exposures,original.exposures))
assert(GSA.story_photo_custody.open(upgraded,legacy_receipt,function(b)return hash('sha256',b)end))
print('GSA_MTA_LIVE_SPOTTER_CUSTODY_PASS 2')
print('GSA_MTA_PRIVATE_SPOTTER_VISUAL_SCOPE_PASS 2')

-- Dry portable handcart opt-in uses real position/speed, not client-supplied
-- contact or duration. Previous raw/protected custody remains immutable.
local m=player(400,500,6)
assert(Story.start(m,'ordinary')=='started');commands.gsastorysite(m)
commands.gsastorycapture(m);commands.gsastoryoffload(m)
local clean=J.encode(record(m).exposures[1]);local proof=record(m).protection
local mud_blips=#blips
commands.gsastorymud(m,nil,'on','en')
assert(#blips==mud_blips+2 and blips[#blips].owner==m and blips[#blips].dimension==6)
close(blips[mud_blips+1].x,428);close(blips[mud_blips+1].y,503)
m.x=428;m.y=503;m.vx=.02498 -- 1.249 m/s, below the handcart gate
advance(1);assert(record(m).lens_obstruction==0)
m.vx=.025 -- 1.25 m/s
advance(1);assert(record(m).lens_obstruction==.28)
local polluted=record(m);assert(J.encode(polluted.exposures[1])==clean and same(polluted.protection,proof))
assert(message(m,'Mud splashed your lens',0)==1)
m.x=508;m.y=502.5;advance(31);assert(record(m).lens_obstruction==.28)
advance(1);assert(record(m).lens_obstruction==.56 and message(m,'Mud splashed your lens',0)==2)
commands.gsastorymud(m,nil,'off','en');assert(record(m).lens_obstruction==.56)
assert(blips[mud_blips+1].destroyed and blips[mud_blips+2].destroyed)
m.vx=0;commands.gsastorycapture(m)
local contaminated=record(m)
assert(#contaminated.exposures==2 and contaminated.exposures[2].lens_obstruction==.56)
local raw_mud=J.encode(contaminated.exposures[2])
commands.gsastoryspotters(m,nil,'clean','en');advance(13)
assert(record(m).lens_obstruction==0 and J.encode(record(m).exposures[2])==raw_mud)
assert(same(record(m).protection,proof) and J.encode(record(m).exposures[1])==clean)
commands.gsastorymud(m,nil,'on','en');local new_mud_count=#blips
m.dimension=8;fire('onElementDimensionChange',m)
assert(blips[new_mud_count].destroyed and blips[new_mud_count-1].destroyed)
commands.gsastorymud(calm,nil,'on','en')
assert(record(calm).lens_obstruction==nil)
local unverified=player(700,800,7);assert(Story.start(unverified,'ordinary')=='started');commands.gsastorysite(unverified)
commands.gsastorymud(unverified,nil,'on','en');unverified.x=728;unverified.y=803;unverified.vx=.025
local prior_mud=unverified.account[key];local msg_start=#chat
fail_write=true;advance(1);fail_write=false
assert(unverified.account[key]==prior_mud and message(unverified,'Mud splashed your lens',msg_start)==0)
print('GSA_MTA_LIVE_DRY_MUD_CUSTODY_PASS 2')

-- Original Commerce dog's private moving marker and actual sampled player
-- approach, pre-movement contact and protected-state cancellation.
local d=player(900,1000,9)
assert(Story.start(d,'ordinary')=='started');commands.gsastorysite(d)
commands.gsastorycapture(d);commands.gsastoryoffload(d)
local prior_dog=d.account[key];local prior_campaign=d.account[ck]
local before_dog=#blips
commands.gsastorydog(d,nil,'on','en')
assert(#blips==before_dog+1)
local dog=blips[#blips]
assert(dog.owner==d and dog.dimension==9 and dog.color==158)
close(dog.x,976);close(dog.y,1009)
local dchat=#chat
d.x=977.7;d.y=1009
advance(1)
assert(message(d,'Street dog warning',dchat)==1 and message(d,'Street dog contact',dchat)==0)
advance(9);close(dog.x,976)
advance(1);close(dog.x,976.65)
assert(message(d,'Street dog contact',dchat)==0)
advance(1);close(dog.x,977.3)
assert(message(d,'Street dog contact',dchat)==1)
advance(2);assert(message(d,'Street dog contact',dchat)==1)
assert(d.account[key]==prior_dog and d.account[ck]==prior_campaign)
-- Leaving the permitted scene cancels the chase immediately, hides
-- the private marker, and reentry creates a clean home-position marker.
d.dimension=10;fire('onElementDimensionChange',d)
assert(dog.destroyed)
advance(1);d.dimension=9;fire('onElementDimensionChange',d)
dog=blips[#blips];assert(dog.owner==d and dog.color==158);close(dog.x,976)
local total=#blips
commands.gsastorydog(d,nil,'off','en');assert(dog.destroyed)
advance(20);assert(#blips==total and d.account[key]==prior_dog)
commands.gsastorydog(calm,nil,'on','en');assert(#blips==total)
-- A gap in server sampling cannot manufacture contact or continue a
-- stale chase. Unobserved interval resets the coherent encounter.
commands.gsastorydog(d,nil,'on','en')
dchat=#chat;advance(2);assert(message(d,'Street dog warning',dchat)==1)
tick=tick+1000;globals_timer.fn()
assert(message(d,'Street dog contact',dchat)==0)
dog=blips[#blips];close(dog.x,976)
-- Account switch cannot carry a private marker or a saved receipt to the new owner.
local saved=d.account;d.account={};local replaced=d.account
advance(1);assert(dog.destroyed and next(replaced)==nil and saved[key]==prior_dog)
print('GSA_MTA_PRIVATE_EARLY_ALLEY_DOG_PASS 1 1 2')

-- Original active-only recovery is a free direct interaction; the
-- private Commerce marker returns home with a full 35 s cooldown.
local t=player(1100,1200,11)
assert(Story.start(t,'ordinary')=='started');commands.gsastorysite(t)
commands.gsastorycapture(t);commands.gsastoryoffload(t)
local protected_t=t.account[key];local career_t=t.account[ck]
commands.gsastorydog(t,nil,'on','en');local marker=blips[#blips]
local nchat=#chat
commands.gsastorydog(t,nil,'treat','en')
assert(message(t,'No active street dog to calm.',nchat)==1)
t.x=1177.7;t.y=1209;advance(1)
assert(message(t,'Street dog warning',nchat)==1)
commands.gsastorydog(t,nil,'treat','en')
assert(message(t,'Dog calmed;',nchat)==1);close(marker.x,1176);close(marker.y,1209)
commands.gsastorydog(t,nil,'status','en')
assert(message(t,'cooldown 35.0 s',nchat)==1)
advance(139);assert(message(t,'Street dog warning',nchat)==1 and message(t,'Street dog contact',nchat)==0)
advance(1);assert(message(t,'Street dog warning',nchat)==2)
for i=1,11 do advance(1) end
assert(message(t,'Street dog contact',nchat)==1)
commands.gsastorydog(t,nil,'treat','en')
assert(message(t,'Dog calmed;',nchat)==2);close(marker.x,1176)
assert(t.account[key]==protected_t and t.account[ck]==career_t)
commands.gsastorydog(calm,nil,'treat','en')
assert(message(calm,'Dog calmed;',nchat)==0)
print('GSA_MTA_PRIVATE_EARLY_DOG_TREAT_PASS 2 1 1')

-- Private source-relative pigeon rehearsal. The native player's positions
-- drive the marker and observed dwell; stock map birds are not claimed.
local bird=player(2000,2100,12)
assert(Story.start(bird,'ordinary')=='started');commands.gsastorysite(bird)
commands.gsastorycapture(bird);commands.gsastoryoffload(bird)
local bird_before=record(bird)
local bird_photo=J.encode(bird_before.exposures[1]);local bird_receipt=bird_before.protection
local bird_career=bird.account[ck]
local before_birds=#blips
bird.x=2070;bird.y=2103
commands.gsastorypigeons(bird,nil,'start','en')
assert(#blips==before_birds+1)
local flock=blips[#blips];assert(flock.owner==bird and flock.dimension==12 and flock.color==66)
close(flock.x,2070);close(flock.y,2103);close(flock.z,5.6)
local bird_chat=#chat
commands.gsastorypigeons(bird,nil,'start','en')
assert(message(bird,'already active',bird_chat)==1)
advance(7);assert(record(bird).lens_obstruction==0)
advance(1);assert(record(bird).lens_obstruction==.16)
assert(message(bird,'Pigeons splattered your lens',bird_chat)==1)
assert(J.encode(record(bird).exposures[1])==bird_photo and same(record(bird).protection,bird_receipt))
commands.gsastorycapture(bird)
local first_bird_photo=J.encode(record(bird).exposures[2])
assert(record(bird).exposures[2].lens_obstruction==.16)
bird.x=2080;advance(1);close(flock.x,2080)
advance(98);assert(record(bird).lens_obstruction==.16)
advance(6);assert(record(bird).lens_obstruction==.16)
advance(1);assert(record(bird).lens_obstruction==.32 and message(bird,'Pigeons splattered your lens',bird_chat)==2)
commands.gsastorycapture(bird)
assert(record(bird).exposures[3].lens_obstruction==.32 and J.encode(record(bird).exposures[2])==first_bird_photo)
local second_bird_photo=J.encode(record(bird).exposures[3])
advance(35);assert(flock.destroyed)
commands.gsastorypigeons(bird,nil,'status','en')
assert(message(bird,'0.0 s remaining',bird_chat)==1)
commands.gsastoryspotters(bird,nil,'clean','en');advance(13)
assert(record(bird).lens_obstruction==0)
assert(J.encode(record(bird).exposures[1])==bird_photo and J.encode(record(bird).exposures[2])==first_bird_photo and J.encode(record(bird).exposures[3])==second_bird_photo)
assert(same(record(bird).protection,bird_receipt) and bird.account[ck]==bird_career)
-- Calm, disconnect, false acknowledgment and skipped time cannot create
-- a splatter or a public marker.
local before_calm=#blips
commands.gsastorypigeons(calm,nil,'start','en');assert(#blips==before_calm and record(calm).lens_obstruction==nil)
local skipped=player(2300,2400,13);assert(Story.start(skipped,'ordinary')=='started');commands.gsastorysite(skipped)
skipped.x=2370;skipped.y=2403;commands.gsastorypigeons(skipped,nil,'start','en');local skipped_marker=blips[#blips]
advance(5);tick=tick+1000;globals_timer.fn()
assert(skipped_marker.destroyed and record(skipped).lens_obstruction==0)
commands.gsastorypigeons(skipped,nil,'start','en');advance(7)
local saved_bird=skipped.account[key];local bird_msg=#chat
fail_write=true;advance(1);fail_write=false
assert(skipped.account[key]==saved_bird and message(skipped,'Pigeons splattered your lens',bird_msg)==0)
print('GSA_MTA_PRIVATE_PIGEON_CUSTODY_PASS 2 1 1')

-- Original moving marathon center and preceding sampled input advisory.
-- No native controls, photos, or campaign bytes are written.
local runner=player(2600,2700,15)
assert(Story.start(runner,'ordinary')=='started');commands.gsastorysite(runner)
commands.gsastorycapture(runner);commands.gsastoryoffload(runner)
local run_raw,run_career=runner.account[key],runner.account[ck]
runner.x=2762;runner.y=2700.5
local start_blips=#blips
commands.gsastorymarathon(runner,nil,'start','en')
assert(#blips==start_blips+1)
local pack=blips[#blips];assert(pack.owner==runner and pack.dimension==15 and pack.color==83)
close(pack.x,2762);close(pack.y,2700.5)
local run_chat=#chat
advance(1)
assert(message(runner,'original portable throttle cap 35%',run_chat)==1)
commands.gsastorymarathon(runner,nil,'status','en')
assert(message(runner,'35%',run_chat)==2)
advance(1)
close(pack.x,2700+math.cos(15*.018)*62)
-- Old centre supplied the advisory before the new marker was placed.
runner.x=2600;advance(1)
commands.gsastorymarathon(runner,nil,'status','en');assert(message(runner,'100%',run_chat)==1)
assert(runner.account[key]==run_raw and runner.account[ck]==run_career)
-- Ordinary private practice expires and cannot leak outside its scope.
advance(138);assert(pack.destroyed)
commands.gsastorymarathon(runner,nil,'status','en');assert(message(runner,'0.0 s remaining',run_chat)==1)
local calm_before=#blips
commands.gsastorymarathon(calm,nil,'start','en');assert(#blips==calm_before)
commands.gsastorymarathon(runner,nil,'start','en');local again=blips[#blips]
advance(1);runner.dimension=16;fire('onElementDimensionChange',runner);assert(again.destroyed)
runner.dimension=15;fire('onElementDimensionChange',runner)
commands.gsastorymarathon(runner,nil,'start','en');local gap_marker=blips[#blips]
tick=tick+1000;globals_timer.fn();assert(gap_marker.destroyed)
assert(runner.account[key]==run_raw and runner.account[ck]==run_career)
print('GSA_MTA_PRIVATE_MARATHON_ADVISORY_PASS 1 1 2')

-- Actual host samples drive a private moving Trio marker. Its horn and
-- stress are a rehearsal only, with no write to the protected photo roll.
local trio=player(2800,2900,17)
assert(Story.start(trio,'ordinary')=='started');commands.gsastorysite(trio)
commands.gsastorycapture(trio);commands.gsastoryoffload(trio)
local trio_raw,trio_career=trio.account[key],trio.account[ck]
trio.x=2898;trio.y=2896.5
local old_blips=#blips
commands.gsastorytrio(trio,nil,'start','en')
assert(#blips==old_blips+1)
local truck=blips[#blips];assert(truck.owner==trio and truck.dimension==17 and truck.color==232)
close(truck.x,2898);close(truck.y,2896.5)
local trio_chat=#chat
advance(1)
assert(message(trio,'modeled Gimbalina stress 10/100',trio_chat)==1)
advance(1);close(truck.x,2898+math.sin(15*.015)*68)
commands.gsastorytrio(trio,nil,'status','en')
assert(message(trio,'modeled stress 10/100',trio_chat)==1)
-- Stop/restart does not reset the model's horn cooldown or stress.
commands.gsastorytrio(trio,nil,'off','en');assert(truck.destroyed)
commands.gsastorytrio(trio,nil,'start','en');truck=blips[#blips]
advance(1);assert(message(trio,'modeled Gimbalina stress 20/100',trio_chat)==0)
advance(15)
commands.gsastorytrio(trio,nil,'off','en');commands.gsastorytrio(trio,nil,'start','en')
advance(1);assert(message(trio,'modeled Gimbalina stress 20/100',trio_chat)==1)
assert(trio.account[key]==trio_raw and trio.account[ck]==trio_career)
local trio_calm=#blips;commands.gsastorytrio(calm,nil,'start','en');assert(#blips==trio_calm)
local last_truck=blips[#blips];tick=tick+1000;globals_timer.fn();assert(last_truck.destroyed)
assert(trio.account[key]==trio_raw and trio.account[ck]==trio_career)
print('GSA_MTA_PRIVATE_TRIO_HORN_REHEARSAL_PASS 2 1')
