-- MTA API doubles for account ownership and write failures.
local resource = assert(arg[1])
dofile(resource .. '/core/codec.lua')
for _, module in ipairs({'science', 'camera', 'platform', 'quality', 'facades',
    'progression', 'story_images', 'story_survey', 'story_bundle', 'story_photo_custody', 'drainage', 'drainage_story_custody', 'sidewalk', 'sidewalk_story_custody', 'signs', 'signs_story_custody'}) do
    dofile(resource .. '/core/' .. module .. '.lua')
end
local commands, chat = {}, {}
local player = {account = {['gsa.facade.training.v1'] = 'training', ['gsa.fleet.v1'] = 'fleet'}}
local guest = {account = {guest = true}}
local another = {account = {}}
local key = 'gsa.story.hist01.v1'
local fail_write = false
local writes = 0
local false_ack, conflict = nil,nil
-- Run each approved route with an independently cloned account. Faults may
-- change the login/field after the first read or during campaign receipt IO.
GSA._delivery_snapshot_failures=0
function GSA._verify_delivery_snapshot(person,field_key,campaign_key,handler)
    local read=getAccountData
    local original=GSA.codec.encode(person.account)
    for fault=1,4 do
        local old=GSA.codec.decode(original)
        local other=GSA.codec.decode(original)
        other[field_key]=nil
        local fresh={account=old,x=person.x,y=person.y,z=person.z,
            dimension=person.dimension,interior=person.interior}
        local other_before=GSA.codec.encode(other)
        local prior_campaign=old[campaign_key]
        local prior_field=old[field_key]
        local changed=GSA.codec.decode(prior_field)
        changed.redacted_through=0
        local replacement=GSA.codec.encode(changed)
        assert(replacement~=prior_field)
        local field_reads,campaign_reads=0,0
        local write_before=writes
        getAccountData=function(a,k)
            local value=read(a,k)
            if a==old and k==field_key then
                field_reads=field_reads+1
                if field_reads==1 then
                    if fault==1 then fresh.account=other
                    elseif fault==2 then old[field_key]=replacement end
                end
            elseif a==old and k==campaign_key then
                campaign_reads=campaign_reads+1
                if (fault==3 and campaign_reads==3) or (fault==4 and campaign_reads==4) then
                    fresh.account=other
                end
            end
            return value
        end
        handler(fresh)
        getAccountData=read
        local message=chat[#chat].message
        local ok=GSA.codec.encode(other)==other_before and message:find('Delivery save failed',1,true)
        if fault==4 then
            -- The old account's write really committed, but it is no longer
            -- the current player's verified receipt. Never award the new one.
            ok=ok and writes==write_before+1
                and GSA.progression.restore(old[campaign_key]).state=='completed'
                and old[field_key]==prior_field
        else
            ok=ok and writes==write_before and old[campaign_key]==prior_campaign
                and old[field_key]==(fault==2 and replacement or prior_field)
        end
        if not ok then
            GSA._delivery_snapshot_failures=GSA._delivery_snapshot_failures+1
            print('DELIVERY_SNAPSHOT_FAIL '..campaign_key..' '..fault..' '..message)
        end
        writes=write_before
    end
    assert(GSA.codec.encode(person.account)==original)
end
function GSA._verify_capture_commit(person,field_key,vehicle,handler,core,fragment)
    fragment=fragment or "Capture save failed"
    local account=person.account
    local prior=account[field_key]
    local count=writes
    local pending=GSA.codec.decode(prior)
    local capture=assert(core.capture(pending,{getElementPosition(vehicle)},{0,0,0}))
    local newer=GSA.codec.encode(pending)
    assert(newer~=prior and capture.feature_id)
    false_ack={account=account,key=field_key}
    handler(person)
    false_ack=nil
    assert(chat[#chat].message:find(fragment,1,true) and account[field_key]==prior and writes==count,
        'false capture acknowledgement: '..chat[#chat].message)
    local velocity=getElementVelocity
    getElementVelocity=function(element)
        if element==vehicle then account[field_key]=newer end
        return velocity(element)
    end
    handler(person)
    getElementVelocity=velocity
    assert(chat[#chat].message:find(fragment,1,true) and account[field_key]==newer and writes==count,
        'stale capture overwrite: '..chat[#chat].message)
    account[field_key]=prior
    local other={}
    getElementVelocity=function(element)
        if element==vehicle then person.account=other end
        return velocity(element)
    end
    handler(person)
    getElementVelocity=velocity
    assert(chat[#chat].message:find(fragment,1,true) and account[field_key]==prior and next(other)==nil and writes==count,
        'capture accepted after account change: '..chat[#chat].message)
    person.account=account
    -- Account changes during the expected-byte read must also fail.
    local read=getAccountData
    local reads=0
    getAccountData=function(a,k)
        local value=read(a,k)
        if a==account and k==field_key then
            reads=reads+1
            if reads==2 then person.account=other end
        end
        return value
    end
    handler(person)
    getAccountData=read
    assert(chat[#chat].message:find(fragment,1,true) and account[field_key]==prior and next(other)==nil and writes==count)
    person.account=account
end
function GSA._verify_reset_commit(person,field_key,handler)
    local account=person.account
    local prior=account[field_key]
    local count=writes
    local pending=GSA.codec.decode(prior)
    assert(pending.protection and pending.redacted_through and #pending.exposures>0)
    local anchor=GSA.codec.encode(pending.anchor)
    local other={}
    local full=GSA.codec.encode(account)
    handler(person,'reset')
    assert(account[field_key]==prior and writes==count)
    false_ack={account=account,key=field_key}
    handler(person,'reset','confirm')
    false_ack=nil
    assert(chat[#chat].message:find('Reset not verified',1,true) and account[field_key]==prior and writes==count,
        'false reset acknowledgement: '..chat[#chat].message)
    -- A valid newer exposure must never be erased by a stale reset.
    pending.exposures[#pending.exposures+1]=GSA.codec.decode(GSA.codec.encode(pending.exposures[#pending.exposures]))
    local newer=GSA.codec.encode(pending)
    conflict={account=account,key=field_key,reads=0,replacement=newer}
    handler(person,'reset','confirm')
    conflict=nil
    assert(chat[#chat].message:find('Reset not verified',1,true) and account[field_key]==newer and writes==count)
    account[field_key]=prior
    local read=getAccountData
    for transition=1,2 do
        local reads=0
        getAccountData=function(a,k)
            local value=read(a,k)
            if a==account and k==field_key then
                reads=reads+1
                if reads==transition then person.account=other end
            end
            return value
        end
        handler(person,'reset','confirm')
        getAccountData=read
        assert(chat[#chat].message:find('Reset not verified',1,true) and account[field_key]==prior
            and next(other)==nil and writes==count)
        person.account=account
    end
    assert(GSA.codec.encode(account)==full)
    -- Reset an independent copy only: exactly one write, same survey site,
    -- no privacy receipt or raw exposure remains, other career keys unchanged.
    local clone={account=GSA.codec.decode(full)}
    handler(clone,'reset','confirm')
    local cleared=GSA.codec.decode(clone.account[field_key])
    assert(chat[#chat].message:find('Exposures cleared',1,true) and writes==count+1
        and #cleared.exposures==0 and not cleared.protection and not cleared.redacted_through
        and GSA.codec.encode(cleared.anchor)==anchor)
    clone.account[field_key]=prior
    assert(GSA.codec.encode(clone.account)==full and GSA.codec.encode(account)==full)
end
function GSA._verify_site_commit(person,field_key,handler)
    -- Use an independent account and a valid outdoor site so the actual
    -- field log, career state and live vehicle are not displaced by this test.
    local account=GSA.codec.decode(GSA.codec.encode(person.account))
    local prior=account[field_key]
    local raw=GSA.codec.decode(prior)
    assert(raw.protection and raw.redacted_through and #raw.exposures>0)
    local clone={account=account,x=raw.anchor[1]+11,y=raw.anchor[2],z=raw.anchor[3],dimension=raw.dimension,interior=raw.interior}
    local count=writes
    handler(clone,'site')
    assert(chat[#chat].message:find('Site already set',1,true) and account[field_key]==prior and writes==count)
    false_ack={account=account,key=field_key}
    handler(clone,'site','relocate')
    false_ack=nil
    assert(chat[#chat].message:find('Site save not verified',1,true) and account[field_key]==prior and writes==count,
        'false relocate acknowledgement: '..chat[#chat].message)
    raw.exposures[#raw.exposures+1]=GSA.codec.decode(GSA.codec.encode(raw.exposures[#raw.exposures]))
    local newer=GSA.codec.encode(raw)
    conflict={account=account,key=field_key,reads=0,replacement=newer}
    handler(clone,'site','relocate')
    conflict=nil
    assert(chat[#chat].message:find('Site save not verified',1,true) and account[field_key]==newer and writes==count)
    account[field_key]=prior
    local other={}
    local position=getElementPosition
    getElementPosition=function(element)
        if element==clone then clone.account=other end
        return position(element)
    end
    handler(clone,'site','relocate')
    getElementPosition=position
    assert(chat[#chat].message:find('Site save not verified',1,true) and account[field_key]==prior and next(other)==nil and writes==count)
    clone.account=account
    local read=getAccountData
    local reads=0
    getAccountData=function(a,k)
        local value=read(a,k)
        if a==account and k==field_key then
            reads=reads+1
            if reads==2 then clone.account=other end
        end
        return value
    end
    handler(clone,'site','relocate')
    getAccountData=read
    assert(chat[#chat].message:find('Site save not verified',1,true) and account[field_key]==prior and next(other)==nil and writes==count)
    clone.account=account
    local original=GSA.codec.encode(account)
    handler(clone,'site','relocate')
    local moved=GSA.codec.decode(account[field_key])
    assert(writes==count+1 and moved.anchor[1]==clone.x and moved.anchor[2]==clone.y and moved.anchor[3]==clone.z
        and #moved.exposures==0 and not moved.protection and not moved.redacted_through)
    account[field_key]=prior
    assert(GSA.codec.encode(account)==original)
    -- An absent site may be initialized only after a verified write.
    account[field_key]=nil
    count=writes
    false_ack={account=account,key=field_key}
    handler(clone,'site')
    false_ack=nil
    assert(chat[#chat].message:find('Site save not verified',1,true) and not account[field_key] and writes==count,
        'false initial site acknowledgement: '..chat[#chat].message)
    handler(clone,'site')
    local created=GSA.codec.decode(account[field_key])
    assert(writes==count+1 and GSA.codec.encode(created)==GSA.codec.encode(moved))
    account[field_key]=prior
    assert(GSA.codec.encode(account)==original and person.account[field_key]==prior)
end
local function verify_mask_commit_failure(person,field_key,handler,fragment)
    local prior=person.account[field_key]
    local count=writes
    false_ack={account=person.account,key=field_key}
    handler(person)
    false_ack=nil
    assert(chat[#chat].message:find(fragment,1,true) and person.account[field_key]==prior and writes==count)
    -- Simulate a later pending shutter appearing after the recipe loaded
    -- its protected receipt and before commit. The verified prefix remains
    -- untouched; the older review must not overwrite the newer field roll.
    local pending=GSA.codec.decode(prior)
    pending.exposures[#pending.exposures+1]=GSA.codec.decode(GSA.codec.encode(pending.exposures[#pending.exposures]))
    local newer=GSA.codec.encode(pending)
    conflict={account=person.account,key=field_key,reads=0,replacement=newer}
    handler(person)
    conflict=nil
    assert(chat[#chat].message:find(fragment,1,true) and person.account[field_key]==newer and writes==count)
    person.account[field_key]=prior
    local account, other = person.account, {}
    local read=getAccountData
    -- Switch account during the expected-byte read, after the first
    -- owner check. Never write to the old account in this boundary.
    local function check_switch(index)
        local reads=0
        getAccountData=function(a,k)
            local value=read(a,k)
            if a==account and k==field_key then
                reads=reads+1
                if reads==index then person.account=other end
            end
            return value
        end
        handler(person)
        getAccountData=read
        assert(chat[#chat].message:find(fragment,1,true) and person.account==other and next(other)==nil,
            'privacy account switch accepted: '..chat[#chat].message)
        person.account=account
    end
    check_switch(2)
    assert(account[field_key]==prior and writes==count)
    -- An account change during read-back may leave the old-account write
    -- committed; report it as unverified rather than claiming success.
    check_switch(3)
    assert(writes==count+1 and account[field_key]~=prior)
    local reviewed=account[field_key]
    local r=GSA.codec.decode(reviewed)
    local before=GSA.codec.decode(prior)
    assert(r.redacted_through>=(before.redacted_through or 0))
    r.redacted_through=before.redacted_through
    assert(GSA.codec.encode(r)==prior)
    -- The idempotent 'already reviewed' path also requires the exact
    -- current field snapshot and matching account before speaking.
    local extra=GSA.codec.decode(reviewed)
    extra.exposures[#extra.exposures+1]=GSA.codec.decode(GSA.codec.encode(extra.exposures[#extra.exposures]))
    local newer_reviewed=GSA.codec.encode(extra)
    conflict={account=account,key=field_key,reads=0,replacement=newer_reviewed}
    handler(person)
    conflict=nil
    assert(chat[#chat].message:find(fragment,1,true) and account[field_key]==newer_reviewed and writes==count+1)
    account[field_key]=reviewed
    check_switch(2)
    assert(account[field_key]==reviewed and writes==count+1)
    account[field_key]=prior
end
local function verify_offload_commit_failure(person,field_key,handler)
    local prior=person.account[field_key]
    local count=writes
    local pending=GSA.codec.decode(prior)
    pending.exposures[#pending.exposures+1]=GSA.codec.decode(GSA.codec.encode(pending.exposures[#pending.exposures]))
    local newer=GSA.codec.encode(pending)
    -- The loaded field snapshot is older than the second read: a later
    -- shutter must not be silently overwritten by the sealed older field.
    conflict={account=person.account,key=field_key,reads=0,replacement=newer}
    handler(person)
    conflict=nil
    assert(chat[#chat].message:find('Offload save not verified',1,true) and person.account[field_key]==newer and writes==count)
    person.account[field_key]=prior
    false_ack={account=person.account,key=field_key}
    handler(person)
    false_ack=nil
    assert(chat[#chat].message:find('Offload save not verified',1,true) and person.account[field_key]==prior and writes==count)
    local original_account,other = person.account,{}
    local read_account = getAccountData
    getAccountData = function(account,name)
        local value=read_account(account,name)
        if account==original_account and name==field_key then person.account=other end
        return value
    end
    handler(person)
    getAccountData=read_account
    assert(chat[#chat].message:find('Offload save not verified',1,true) and person.account==other
        and original_account[field_key]==prior and next(other)==nil and writes==count)
    person.account=original_account
    -- The original owner must still be in session after the expected
    -- bytes are read, and when the successful write is read back.
    for transition=2,3 do
        local reads=0
        getAccountData=function(account,name)
            local value=read_account(account,name)
            if account==original_account and name==field_key then
                reads=reads+1
                if reads==transition then person.account=other end
            end
            return value
        end
        handler(person)
        getAccountData=read_account
        assert(chat[#chat].message:find('Offload save not verified',1,true) and person.account==other and next(other)==nil,
            'offload account switch accepted: '..chat[#chat].message)
        person.account=original_account
        if transition==2 then
            assert(original_account[field_key]==prior and writes==count)
        else
            assert(writes==count+1 and original_account[field_key]~=prior)
            local sealed=GSA.codec.decode(original_account[field_key])
            local original=GSA.codec.decode(prior)
            assert(sealed.protection)
            sealed.protection=original.protection
            assert(GSA.codec.encode(sealed)==prior)
            original_account[field_key]=prior
        end
    end
end
local function verify_idempotent_offload_snapshot(person,field_key,handler)
    local prior=person.account[field_key]
    local count=writes
    local pending=GSA.codec.decode(prior)
    assert(pending.protection)
    pending.exposures[#pending.exposures+1]=GSA.codec.decode(GSA.codec.encode(pending.exposures[#pending.exposures]))
    local newer=GSA.codec.encode(pending)
    conflict={account=person.account,key=field_key,reads=0,replacement=newer}
    handler(person)
    conflict=nil
    assert(chat[#chat].message:find('Offload save not verified',1,true) and person.account[field_key]==newer and writes==count)
    person.account[field_key]=prior
    local account,other=person.account,{}
    local read=getAccountData
    local reads=0
    getAccountData=function(a,k)
        local value=read(a,k)
        if a==account and k==field_key then
            reads=reads+1
            if reads==2 then person.account=other end
        end
        return value
    end
    handler(person)
    getAccountData=read
    assert(chat[#chat].message:find('Offload save not verified',1,true) and person.account==other
        and account[field_key]==prior and next(other)==nil and writes==count)
    person.account=account
end
local report = {
    delivery_format = 'gsa_bundle_v1', format_valid = true, privacy_redacted = true,
    cell_size_m = 2, area_coverage = 0.90, valid_image_fraction = 0.80, feature_ids = {}
}
for index = 1, 20 do report.feature_ids[index] = string.format('facade_%02d', index) end

function addCommandHandler(name, handler) commands[name] = handler end
function isElement(element) return type(element) == 'table' end
function getElementType() return 'player' end
function getPlayerAccount(element) return element.account end
function isGuestAccount(account) return account.guest == true end
function getAccountData(account, name)
    if conflict and account==conflict.account and name==conflict.key then
        conflict.reads=conflict.reads+1
        if conflict.reads==2 then account[name]=conflict.replacement end
    end
    return account[name] or false
end
function setAccountData(account, name, value)
    if fail_write then return false end
    if false_ack and account==false_ack.account and name==false_ack.key then return true end
    account[name] = value
    writes = writes + 1
    return true
end
function outputChatBox(message, recipient)
    chat[#chat + 1] = {message = message, recipient = recipient}
end
function getElementPosition(element) return element.x or 0, element.y or 0, element.z or 0 end
function getElementDimension(element) return element.dimension or 0 end
function getElementInterior(element) return element.interior or 0 end
function isPedDead(element) return element.dead end
function getPedOccupiedVehicle(element) return element.vehicle end
function getElementVelocity(element) return element.vx or 0, element.vy or 0, element.vz or 0 end

function hash(kind,bytes)
    assert(kind=='sha256')
    local n=0
    for j=1,#bytes do n=(131*n+bytes:byte(j))%2147483647 end
    return string.rep(string.format('%08x',n),8)
end
dofile(resource .. '/server/story.lua')
dofile(resource .. '/server/drainage.lua')
dofile(resource .. '/server/optional_sidewalk.lua')
dofile(resource .. '/server/university_commission.lua')
GSA.drainage_commission={earned=function() return {coords=0} end}
dofile(resource .. '/core/original_fleet_quotes.lua')
dofile(resource .. '/server/story_shop.lua')
local Story, P = GSA.story, GSA.progression
local drainage_key = 'gsa.story.hist02.v1'

-- Read-only commissioner query, exact original client and lead assignments.
do
    local raw = assert(io.open(resource .. '/../../tests/fixtures/original-campaign-commissioners.json','rb'))
    local catalog = GSA.codec.decode(raw:read('*a')); raw:close()
    assert(catalog.scope == 'original_playable_city_commissioner_and_authored_speaker_reference_only' and #catalog.missions == 11)
    local clients = {city_hall={en='City Hall',pt='Prefeitura'},university={en='University',pt='Universidade'}}
    local speakers = {dona_clara={en='Dona Clara',pt='Dona Clara'},eng_arnaldo={en='Engineer Arnaldo',pt='Engenheiro Arnaldo'},
        inspetora_bia={en='Inspector Bia',pt='Inspetora Bia'},mestre_bastos={en='Mestre Bastos',pt='Mestre Bastos'}}
    local original_get = getPlayerAccount
    getPlayerAccount = function() error('Commissioner reading must not access the account') end
    local before_writes = writes
    for _, row in ipairs(catalog.missions) do
        for _, lang in ipairs({'en','pt'}) do
            chat = {}
            local actor = lang == 'en' and player or guest
            commands.gsastory(actor,'gsastory',row.mission_id,'commissioner',lang)
            assert(#chat == 3)
            for _, line in ipairs(chat) do assert(line.recipient == actor) end
            assert(chat[1].message:find(clients[row.client_id][lang],1,true))
            assert(chat[2].message:find(speakers[row.proposal_speaker_id][lang],1,true))
            assert(chat[3].message:find(lang == 'en' and 'does not accept a mission' or 'não aceita missão',1,true))
        end
    end
    chat = {}
    commands.gsastory(player,'gsastory','hist-99','commissioner','en')
    assert(#chat == 1 and chat[1].message:find('Usage:',1,true))
    chat = {}
    getPlayerAccount = original_get
    assert(writes == before_writes)
    print('GSA_MTA_ORIGINAL_CAMPAIGN_COMMISSIONERS_PASS 11 22')
end

-- The same authored recording preview is accessible without any campaign read or write.
do
    local before_chat, old_writes=chat,writes
    chat={}
    local f=assert(io.open(resource..'/../../tests/fixtures/original-campaign-response-voices.json','rb'))
    local fixture=GSA.codec.decode(f:read('*a')); f:close()
    assert(fixture.version=='0.1.1'
        and fixture.scope=='original_recording_cues_not_live_failure_or_variant_state'
        and fixture.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4'
        and #fixture.missions==11)
    local speakers={inspetora_bia={en='Inspector Bia',pt='Inspetora Bia'},
        eng_arnaldo={en='Engineer Arnaldo',pt='Engenheiro Arnaldo'},dona_clara={en='Dona Clara',pt='Dona Clara'}}
    local old_get,old_account=getAccountData,getPlayerAccount
    getAccountData=function() error('preview must not read campaign') end
    getPlayerAccount=function() error('preview must not access account') end
    for _,person in ipairs({player,guest}) do
        for _,row in ipairs(fixture.missions) do
            for _,cue in ipairs(row.cues) do
                local slug=row.mission_id:lower():gsub('-','_')
                local expected_id=cue.kind=='calm_intro' and slug..'_calm_calm_intro'
                    or slug..'_on_'..(cue.kind=='failure' and 'fail' or 'rework')..'_'..slug
                assert(cue.id==expected_id)
                for _,lang in ipairs({'en','pt'}) do
                    local before=#chat
                    commands.gsastorycue(person,'gsastorycue',row.mission_id,cue.kind,lang)
                    assert(#chat==before+2 and chat[before+1].recipient==person and chat[before+2].recipient==person)
                    assert(chat[before+1].message:find(lang=='en' and 'not the current mission state' or 'não é o estado atual',1,true))
                    local expected='[GSA Story] '..speakers[cue.speaker_id][lang]..': '..cue.text[lang=='en' and 'en-US' or 'pt-BR']
                    assert(chat[before+2].message==expected and #expected<200)
                end
            end
        end
    end
    local cf=assert(io.open(resource..'/../../tests/fixtures/original-campaign-cutscenes.json','rb'))
    local chapters=GSA.codec.decode(cf:read('*a')); cf:close()
    assert(chapters.scope=='original_cutscene_recording_metadata_not_live_completion'
        and chapters.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4'
        and #chapters.missions==11)
    for _,person in ipairs({player,guest}) do
        for _,row in ipairs(chapters.missions) do
            for _,lang in ipairs({'en','pt'}) do
                local before=#chat
                commands.gsastorycue(person,'gsastorycue',row.mission_id:lower(),'cutscene',lang)
                assert(#chat==before+3 and row.skippable and row.id=='cut_'..row.mission_id:lower():gsub('-','_'))
                assert(chat[before+1].message:find(lang=='en' and 'not the current mission state' or 'não é o estado atual',1,true))
                local expected='[GSA Story] '..(lang=='en' and 'Narrator' or 'Narrador')..': '..row.text[lang=='en' and 'en-US' or 'pt-BR']
                assert(chat[before+2].message==expected)
                assert(chat[before+3].message:find(tostring(row.fallback_seconds)..' s',1,true)
                    and chat[before+3].message:find(lang=='en' and 'no wait or award' or 'sem espera ou recompensa',1,true))
                for j=before+1,before+3 do assert(chat[j].recipient==person and #chat[j].message<200) end
            end
        end
    end
    for _,bad in ipairs({{'HIST-00','en'},{'HIST-12','pt'},{'HIST-01','es'},{'HIST-01','en','extra'}}) do
        local before=#chat
        commands.gsastorycue(player,'gsastorycue',bad[1],'cutscene',bad[2],bad[3])
        assert(#chat==before+1 and chat[#chat].message:find('Use /gsastorycue',1,true))
    end
    print('GSA_MTA_ORIGINAL_CHAPTER_CUTSCENE_PREVIEW_PASS 11 2')
    commands.gsastorycue(player,'gsastorycue','HIST-12','failure','en')
    assert(chat[#chat].message:find('Use /gsastorycue',1,true))
    commands.gsastorycue(player,'gsastorycue','HIST-01','failure','en','extra')
    assert(chat[#chat].message:find('Use /gsastorycue',1,true))
    local prev=#chat
    commands.gsastorycue(false,'gsastorycue','HIST-01','failure','en')
    assert(#chat==prev and writes==old_writes)
    getAccountData,getPlayerAccount=old_get,old_account
    chat=before_chat
    print('GSA_MTA_ORIGINAL_CAMPAIGN_RESPONSES_PASS 33 2')
    print('GSA_MTA_ORIGINAL_CAMPAIGN_RECORDING_IDS_PASS 33')
end

do
    local saved_chat = chat
    chat = {}
    local file = assert(io.open(resource .. '/../../tests/fixtures/hist09-original-briefing.json', 'rb'))
    local card = assert(GSA.codec.decode(file:read('*a')))
    file:close()
    assert(card.mission == 'HIST-09' and card.scope == 'original_localized_briefing_only')
    assert(card.original_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
    local old_writes = writes
    for _, person in ipairs({player, guest}) do
        local snapshot = GSA.codec.encode(person.account)
        for _, item in ipairs({{'en-US'}, {'pt-BR', 'PT'}, {'en-US', 'en'}}) do
            local first = #chat
            commands.gsastory(person, 'gsastory', 'HIST-09', 'SuMmArY', item[2])
            local authored = card.locales[item[1]]
            assert(#chat == first + 3)
            assert(chat[first + 1].message == '[GSA Story] HIST-09 · ' .. authored.title .. ' · ' .. authored.survey_subtitle)
            assert(chat[first + 2].message == '[GSA Story] ' .. authored.summary)
            assert(chat[first + 3].message:find(item[2] == 'PT' and 'não é jogável' or 'not playable', 1, true))
            for i = first + 1, #chat do assert(chat[i].recipient == person and #chat[i].message < 200) end
        end
        local first = #chat
        commands.gsastory(person, 'gsastory', 'hist-09', 'summary', 'es')
        assert(#chat == first + 1 and chat[#chat].recipient == person
            and chat[#chat].message == '[GSA Story] Usage: /gsastory hist-09 summary [en|pt]')
        commands.gsastorystart(person, 'gsastorystart', 'hist-09', 'ordinary')
        assert(#chat == first + 2 and chat[#chat].recipient == person
            and chat[#chat].message == '[GSA Story] HIST-09: Grilleiros in the Rearview · Serra Boundary Survey is not playable in MTA yet.')
        assert(GSA.codec.encode(person.account) == snapshot and writes == old_writes)
    end
    local first = #chat
    commands.gsastory(false, 'gsastory', 'hist-09', 'summary', 'pt')
    assert(#chat == first and writes == old_writes)
    chat = saved_chat
    print('GSA_MTA_ORIGINAL_SERRA_BRIEFING_PASS 2')
end

do
    local saved_chat = chat
    chat = {}
    local file = assert(io.open(resource .. '/../../tests/fixtures/hist02-original-briefing.json', 'rb'))
    local brief = assert(GSA.codec.decode(file:read('*a')))
    file:close()
    assert(brief.mission == 'HIST-02' and brief.scope == 'original_localized_briefing_only')
    assert(brief.original_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
    local first = P.new('ordinary', 'HIST-01')
    assert(P.start(first) == 'started' and P.deliver(first, 'contract_hist_01', true) == 'settled')
    local predecessor = GSA.codec.encode(first)
    local available = {account = {[key] = predecessor}}
    local running = P.new('ordinary', 'HIST-02')
    assert(P.start(running, first) == 'started')
    running.drainage_calendar = {version = 2, accepted_game_seconds = 22 * 3600,
        elapsed = {version = 1, real_online_ms = 0, minute_ms = 1000}}
    local accepted = {account = {[key] = predecessor, [drainage_key] = GSA.codec.encode(running)}}
    local unreadable = {account = {[key] = predecessor, [drainage_key] = 'invalid save'}}
    local old_writes = writes
    for _, person in ipairs({available, accepted}) do
        local snapshot = GSA.codec.encode(person.account)
        for _, row in ipairs({{'en-US'}, {'pt-BR', 'PT'}, {'en-US', 'en'}}) do
            local start = #chat
            commands.gsastory(person, 'gsastory', 'HIST-02', 'SuMmArY', row[2])
            local original = brief.locales[row[1]]
            assert(#chat == start + 3)
            assert(chat[start + 1].message == '[GSA Story] HIST-02 · ' .. original.title)
            assert(chat[start + 2].message == '[GSA Story] ' .. original.summary)
            assert(chat[start + 3].message:find(row[2] == 'PT' and 'não inicia a chuva' or 'does not start rain', 1, true))
            for i = start + 1, #chat do assert(chat[i].recipient == person and #chat[i].message < 200) end
            assert(GSA.codec.encode(person.account) == snapshot and writes == old_writes)
        end
    end
    for _, row in ipairs({
        {{account = {}}, 'en', 'Deliver HIST-01'},
        {guest, 'pt', 'Log in'},
        {unreadable, 'en', 'Campaign save could not be loaded.'},
        {available, 'es', 'Usage: /gsastory hist-02 summary [en|pt]'},
    }) do
        local start, snapshot = #chat, GSA.codec.encode(row[1].account)
        commands.gsastory(row[1], 'gsastory', 'hist-02', 'summary', row[2])
        assert(#chat == start + 1 and chat[#chat].recipient == row[1]
            and chat[#chat].message:find(row[3], 1, true))
        assert(GSA.codec.encode(row[1].account) == snapshot and writes == old_writes)
    end
    local start = #chat
    commands.gsastory(false, 'gsastory', 'hist-02', 'summary', 'pt')
    assert(#chat == start and writes == old_writes)
    chat = saved_chat
    print('GSA_MTA_ORIGINAL_DRAINAGE_BRIEFING_PASS 2')
end
local function no_clara_since(before)
    for i = before + 1, #chat do
        assert(not chat[i].message:find('Dona Clara', 1, true), 'Office proposal outside its gate')
    end
end
assert(commands.gsastory and commands.gsastorystart)
local function landmark_catalog(player_arg,region,...)
    local old_chat,old_writes=#chat,writes
    commands.gsalandmarks(player_arg,'gsalandmarks',region)
    local expected={...}
    assert(#chat==old_chat+#expected)
    for i,line in ipairs(expected) do
        local sent=chat[old_chat+i]
        assert(sent.recipient==player_arg and #sent.message<200 and sent.message:find(line,1,true),sent.message)
    end
    assert(writes==old_writes)
end
local catalog_notice='No site, reward or survey control'
local saved_catalog_account=GSA.codec.encode(guest.account)
landmark_catalog(false,'port')
landmark_catalog(player,nil,'/gsalandmarks old-center, port, waterfront or serra')
landmark_catalog(guest,'old-center',catalog_notice,'Zero Stone of São Datum / Marco Zero de São Datum',
    'origin pillar anchors local control traverses','Old Commerce Clock Bench / Referência do Relógio do Comércio',
    'early railway leveling to drainage on Commerce Street')
landmark_catalog(guest,'PORT',catalog_notice,'Customs Wharf Pillar / Pilar da Alfândega do Porto',
    'Harbor Breakwater Mark / Marco do Quebra-Mar Portuário')
landmark_catalog(guest,'waterfront',catalog_notice,'Waterfront Tide Gauge Reference / Referência do Marégrafo da Orla',
    'Promenade Geodetic Obelisk / Obelisco Geodésico do Calçadão')
landmark_catalog(guest,'serra',catalog_notice,'Serra Triangulation Beacon / Farol de Triangulação da Serra',
    'Viaduct Control Monolith / Monólito de Controle do Viaduto')
if arg[2] then
    local file = assert(io.open(arg[2], 'rb'))
    local catalog = GSA.codec.decode(file:read('*a'))
    file:close()
    assert(catalog.schema_version == '0.1.0' and catalog.scope == 'survey_landmark_names_and_history')
    local aliases = {{'old_center', 'old-center'}, {'porto', 'port'},
        {'orla', 'waterfront'}, {'serra', 'serra'}}
    assert(#catalog.landmarks == 8)
    for _, region in ipairs(aliases) do
        local before, old_writes, offset, count = #chat, writes, 2, 0
        commands.gsalandmarks(guest, 'gsalandmarks', region[2])
        for _, item in ipairs(catalog.landmarks) do
            if item.region == region[1] then
                local expected = '[GSA Story] ' .. item.name['en-US'] .. ' / ' .. item.name['pt-BR']
                local actual = chat[before + offset]
                assert(actual and actual.recipient == guest and actual.message == expected, expected)
                count = count + 1
                offset = offset + 1
                if item.historical_context then offset = offset + 1 end
            end
        end
        assert(count == 2 and #chat == before + offset - 1 and writes == old_writes, region[2])
    end
    print('GSA_MTA_SHARED_SURVEY_LANDMARK_CATALOG_PASS')
end
assert(GSA.codec.encode(guest.account)==saved_catalog_account)
chat={}
print('GSA_MTA_SURVEY_LANDMARK_CATALOG_PASS')

local before_bus = writes
local original_account = GSA.codec.encode(player.account)
local before = #chat
local guest_account_before = GSA.codec.encode(guest.account)
commands.gsastory(false, 'gsastory', 'hist-05')
commands.gsastorystart(false, 'gsastorystart', 'hist-05')
assert(#chat == before)
commands.gsastory(player, 'gsastory', 'hist-05')
assert(#chat == before + 6)
assert(chat[before + 1].message == '[GSA Story] HIST-05: Bus Corridor 360° is not playable in MTA yet.'
    and chat[before + 2].message:find('Mestre Bastos: Original City Hall assignment', 1, true)
    and chat[before + 2].message:find('six blue bus-stop signs', 1, true)
    and chat[before + 2].message:find('Port and Waterfront', 1, true)
    and chat[before + 3].message:find('Dona Clara: Initialize navigation', 1, true)
    and chat[before + 3].message:find('10:00 and before 16:00', 1, true)
    and chat[before + 4].message:find('Arnaldo: Collect six-face panoramas from separated positions', 1, true)
    and chat[before + 5].message:find('Inspector Bia: The intermediate Office inventory', 1, true)
    and chat[before + 5].message:find('90% usable stop photos', 1, true)
    and chat[before + 5].message:find('6 m RMSE', 1, true)
    and chat[before + 5].message:find('privacy redaction and valid format', 1, true)
    and chat[before + 6].message:find('Mestre Bastos: Original approval opens Kombi purchase at 20 City Hall reputation', 1, true)
    and chat[before + 6].message:find('not a playable route or the full corridor delivery', 1, true))
for i = before + 1, #chat do assert(chat[i].recipient == player and #chat[i].message < 200) end
commands.gsastory(guest, 'gsastory', 'HIST-05')
assert(#chat == before + 12 and chat[before + 7].recipient == guest)
for i = 1, 6 do
    assert(chat[before + 6 + i].message == chat[before + i].message
        and chat[before + 6 + i].recipient == guest)
end
commands.gsastorystart(guest, 'gsastorystart', 'HIST-05', 'calm')
assert(#chat == before + 13 and chat[#chat].recipient == guest
    and chat[#chat].message == chat[before + 1].message)
assert(GSA.codec.encode(guest.account) == guest_account_before)
chat = {}
commands.gsastory(player, 'gsastory', 'bus-corridor')
assert(#chat == 3 and chat[1].recipient == player and chat[1].message:find('HIST-01', 1, true))
commands.gsastorystart(player, 'gsastorystart', 'bus-corridor')
assert(#chat == 4 and chat[4].recipient == player and chat[4].message:find('Usage:', 1, true))
assert(writes == before_bus and GSA.codec.encode(player.account) == original_account and not guest.account[key])
chat = {}
print('GSA_MTA_HIST05_STORY_VOICES_PASS 4')
print('GSA_MTA_BUS_BRIEFING_PASS: original City Hall assignment, private briefing, no mission start or writes')

local before_tunnel_writes = writes
local tunnel_player_bytes = GSA.codec.encode(player.account)
local tunnel_guest_bytes = GSA.codec.encode(guest.account)
local before_tunnel = #chat
commands.gsastory(false, 'gsastory', 'hist-06')
assert(#chat == before_tunnel)
commands.gsastory(player, 'gsastory', 'hist-06')
assert(#chat == before_tunnel + 8
    and chat[before_tunnel+1].message == '[GSA Story] HIST-06: The Harbor Tunnel is not playable in MTA yet.'
    and chat[before_tunnel+2].message:find('The University commissions the survey', 1, true)
    and chat[before_tunnel+2].message:find('Dona Clara leads the proposal, preparation and delivery', 1, true)
    and chat[before_tunnel+2].message:find('Arnaldo handles the discovery', 1, true)
    and chat[before_tunnel+2].message:find('Inspector Bia the correction', 1, true)
    and chat[before_tunnel+3].message:find('200 m Port tunnel with Kombi LiDAR', 1, true)
    and chat[before_tunnel+3].message:find('no GNSS fixes under the roof', 1, true)
    and chat[before_tunnel+4].message:find('zero-velocity update at each portal', 1, true)
    and chat[before_tunnel+4].message:find('protected LiDAR', 1, true)
    and chat[before_tunnel+5].message:find('90%', 1, true)
    and chat[before_tunnel+5].message:find('mean density at least 5', 1, true)
    and chat[before_tunnel+6].message:find('three independent check plates', 1, true)
    and chat[before_tunnel+6].message:find('vertical RMSE at most 0.20 m', 1, true)
    and chat[before_tunnel+6].message:find('height-difference RMSE must be at most 0.10 m', 1, true)
    and chat[before_tunnel+7].message:find('west orange platform', 1, true)
    and chat[before_tunnel+7].message:find('about 3 m/s', 1, true)
    and chat[before_tunnel+7].message:find('both orange portal platforms', 1, true)
    and chat[before_tunnel+8].message:find('either portal or the blue midpoint platform', 1, true)
    and chat[before_tunnel+8].message:find('does not count as a portal stop or approve', 1, true))
for i = before_tunnel+1, #chat do assert(chat[i].recipient == player and #chat[i].message < 200) end
commands.gsastorystart(guest, 'gsastorystart', 'HIST-06', 'calm')
assert(#chat == before_tunnel + 9 and chat[#chat].recipient == guest
    and chat[#chat].message == chat[before_tunnel+1].message)
assert(writes == before_tunnel_writes and GSA.codec.encode(player.account) == tunnel_player_bytes
    and GSA.codec.encode(guest.account) == tunnel_guest_bytes)
print('PASS HIST-06: original tunnel rules, private unavailable notice, no alias or writes')
print('GSA_MTA_HIST06_FIELD_GUIDE_PASS')
print('GSA_MTA_HIST06_ORIGINAL_SPEAKERS_PASS 3')
chat = {}

local before_viaduct_writes = writes
local viaduct_account = GSA.codec.encode(player.account)
local viaduct_guest = GSA.codec.encode(guest.account)
commands.gsastory(player, 'gsastory', 'hist-07')
assert(#chat == 9 and chat[1].message:find('Viaduct Inspection is not playable in MTA yet', 1, true)
    and chat[2].message:find('100 m below the Port viaduct deck', 1, true) and chat[2].message:find('Kombi', 1, true)
    and chat[3].message:find('The University commissions the survey. Arnaldo leads the proposal and delivery.', 1, true)
    and chat[4].message:find('cloud check panels separate', 1, true) and chat[4].message:find('V01–V03', 1, true)
    and chat[5].message:find('H = h - N_g', 1, true) and chat[5].message:find('0.02 m', 1, true)
    and chat[5].message:find('Calm City', 1, true)
    and chat[6].message:find('same protected upload', 1, true) and chat[6].message:find('cannot approve an incomplete cloud', 1, true)
    and chat[7].message:find('either viaduct pad', 1, true) and chat[7].message:find('8 m in 3D', 1, true)
    and chat[7].message:find('Pending LiDAR does not count', 1, true)
    and chat[7].message:find('does not mean approval', 1, true)
    and chat[8].message:find('unlocks Serra and pickup purchase eligibility', 1, true)
    and chat[8].message:find('40 global reputation', 1, true)
    and chat[9].message:find('/gsaviaductpractice office', 1, true)
    and chat[9].message:find('/gsaheightpractice', 1, true)
    and chat[9].message:find('Neither starts the mission', 1, true))
for _, line in ipairs(chat) do assert(line.recipient == player and #line.message < 200) end
commands.gsastorystart(guest, 'gsastorystart', 'HIST-07', 'calm')
assert(#chat == 10 and chat[10].recipient == guest and chat[10].message == chat[1].message)
assert(writes == before_viaduct_writes and GSA.codec.encode(player.account) == viaduct_account
    and GSA.codec.encode(guest.account) == viaduct_guest)
print('GSA_MTA_HIST07_REFERENCE_BRIEF_PASS original viaduct form recovery and no mission writes')
print('GSA_MTA_HIST07_OFFLOAD_BRIEF_PASS')
chat = {}

local before_rain_writes = writes
local rain_account = GSA.codec.encode(player.account)
local rain_guest = GSA.codec.encode(guest.account)
commands.gsastory(player, 'gsastory', 'hist-08')
assert(#chat == 5 and chat[1].message:find('Night of Rain is not playable in MTA yet', 1, true)
    and chat[2].message:find('City Hall', 1, true) and chat[2].message:find('Inspector Bia', 1, true)
    and chat[2].message:find('21:00 in rain', 1, true) and chat[2].message:find('pickup', 1, true)
    and chat[3].message:find('Calm City removes hostile interruptions, not the rain', 1, true)
    and chat[4].message:find('protected observations', 1, true) and chat[4].message:find('not hidden weather labels', 1, true)
    and chat[5].message:find('reprocess the same upload', 1, true) and chat[5].message:find('recollect', 1, true)
    and chat[5].message:find('/gsarainpractice', 1, true))
for _, line in ipairs(chat) do assert(line.recipient == player and #line.message <= 256) end
commands.gsastorystart(guest, 'gsastorystart', 'HIST-08', 'calm')
assert(#chat == 6 and chat[6].recipient == guest and chat[6].message == chat[1].message)
assert(writes == before_rain_writes and GSA.codec.encode(player.account) == rain_account
    and GSA.codec.encode(guest.account) == rain_guest)
print('GSA_MTA_HIST08_REFERENCE_BRIEF_PASS original rain recovery and no mission writes')
chat = {}

commands.gsastory(player, 'gsastory', 'hist-09')
assert(#chat == 6 and chat[1].message:find(
    'HIST-09: Grilleiros in the Rearview · Serra Boundary Survey is not playable in MTA yet.', 1, true)
    and chat[2].message:find('City Hall', 1, true) and chat[2].message:find('Mestre Bastos', 1, true)
    and chat[3].message:find('Do not overwrite', 1, true)
    and chat[4].message:find('both orange stations A and B', 1, true)
    and chat[4].message:find('upload at a blue pad', 1, true)
    and chat[4].message:find('not Office approval', 1, true)
    and chat[5].message:find('Calm City removes the pursuit', 1, true)
    and chat[5].message:find('same readings, rewards and campaign progression', 1, true)
    and chat[6].message:find('approved Office delivery', 1, true))
for _, line in ipairs(chat) do assert(line.recipient == player and #line.message <= 256) end
commands.gsastorystart(guest, 'gsastorystart', 'HIST-09', 'calm')
assert(#chat == 7 and chat[7].recipient == guest and chat[7].message == chat[1].message)
assert(writes == before_tunnel_writes and GSA.codec.encode(player.account) == tunnel_player_bytes
    and GSA.codec.encode(guest.account) == tunnel_guest_bytes)
print('GSA_MTA_HIST09_STORY_TITLE_PASS original title and survey subtitle; no mission writes')
print('GSA_MTA_HIST09_CALM_HANDOFF_PASS')
chat = {}

local ghost_account_bytes = GSA.codec.encode(player.account)
local ghost_guest_bytes = GSA.codec.encode(guest.account)
local ghost_writes, ghost_chat = writes, #chat
commands.gsastory(false, 'gsastory', 'hist-10')
commands.gsastorystart(false, 'gsastorystart', 'hist-10')
assert(#chat == ghost_chat)
commands.gsastory(player, 'gsastory', 'hist-10')
assert(#chat == ghost_chat + 5
    and chat[ghost_chat+1].message == '[GSA Story] HIST-10: Ghost Construction is not playable in MTA yet.'
    and chat[ghost_chat+2].message:find('City Hall', 1, true)
    and chat[ghost_chat+2].message:find('Kombi LiDAR', 1, true)
    and chat[ghost_chat+2].message:find('Dona Clara leads', 1, true)
    and chat[ghost_chat+3].message:find('calibrated field upload before Office review', 1, true)
    and chat[ghost_chat+4].message:find('not the upload or survey checks', 1, true)
    and chat[ghost_chat+5].message:find('Only Office approval', 1, true)
    and chat[ghost_chat+5].message:find('opens van purchase', 1, true)
    and chat[ghost_chat+5].message:find('60 global reputation', 1, true)
    and chat[ghost_chat+5].message:find('60,000 Coords base price', 1, true))
for j = ghost_chat + 1, #chat do
    assert(chat[j].recipient == player and #chat[j].message < 200)
end
commands.gsastory(guest, 'gsastory', 'HIST-10')
for j = 1, 5 do
    assert(chat[ghost_chat+5+j].message == chat[ghost_chat+j].message
        and chat[ghost_chat+5+j].recipient == guest)
end
commands.gsastorystart(player, 'gsastorystart', 'hist-10', 'ordinary')
commands.gsastorystart(guest, 'gsastorystart', 'HIST-10', 'calm')
assert(#chat == ghost_chat + 12
    and chat[#chat-1].recipient == player and chat[#chat].recipient == guest
    and chat[#chat-1].message == chat[ghost_chat+1].message and chat[#chat].message == chat[ghost_chat+1].message)
assert(writes == ghost_writes and GSA.codec.encode(player.account) == ghost_account_bytes
    and GSA.codec.encode(guest.account) == ghost_guest_bytes)
print('GSA_MTA_GHOST_CONSTRUCTION_BRIEFING_PASS')
print('GSA_MTA_GHOST_ORIGINAL_VAN_GATE_PASS')
chat = {}

commands.gsastory(player, 'gsastory', 'hist-11')
assert(#chat == 7 and chat[1].message:find('not playable in MTA yet', 1, true)
    and chat[2].message:find('City Hall', 1, true) and chat[2].message:find('Elias', 1, true)
    and chat[2].message:find('Arnaldo', 1, true) and chat[2].message:find('contracted roads', 1, true)
    and chat[3].message:find('Old Center, Port, Waterfront and Serra', 1, true)
    and chat[3].message:find('protected upload', 1, true)
    and chat[4].message:find('90% of useful 2 m grid cells', 1, true)
    and chat[4].message:find('20 distinct returns per m²', 1, true)
    and chat[4].message:find('also average 20 returns per m²', 1, true)
    and chat[5].message:find('two independent road patches', 1, true)
    and chat[5].message:find('0.050 m plane RMSE', 1, true)
    and chat[6].message:find('Only approved Office delivery', 1, true)
    and chat[6].message:find('/gsafinalepractice', 1, true)
    and chat[6].message:find('Upload any pending van returns', 1, true)
    and chat[6].message:find('handoff pending or handoff cleared', 1, true)
    and chat[7].message:find('samples the city scene', 1, true)
    and chat[7].message:find('not your LiDAR scans or uploads', 1, true)
    and chat[7].message:find('not the survey product', 1, true))
for _, line in ipairs(chat) do
    assert(line.recipient == player and #line.message <= 256)
end
commands.gsastorystart(guest, 'gsastorystart', 'HIST-11', 'calm')
assert(#chat == 8 and chat[8].recipient == guest and chat[8].message == chat[1].message)
assert(writes == before_tunnel_writes and GSA.codec.encode(player.account) == tunnel_player_bytes
    and GSA.codec.encode(guest.account) == tunnel_guest_bytes)
print('GSA_MTA_HIST11_REFERENCE_BRIEF_PASS original cloud gates and no mission writes')
print('GSA_MTA_HIST11_SCENE_VIEW_LORE_PASS')
chat = {}

local facade_file = assert(io.open(resource .. '/../../tests/fixtures/hist01-original-voices.json', 'rb'))
local facade_dialogue = GSA.codec.decode(facade_file:read('*a'))
facade_file:close()
assert(facade_dialogue.scope == 'original_dialogue_only' and facade_dialogue.mission_id == 'HIST-01')
assert(facade_dialogue.source.original_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(#facade_dialogue.beats == 5 and facade_dialogue.beats[4].display_gate == 'qc_rework_required')
local facade_speakers = {dona_clara = {en = 'Dona Clara', pt = 'Dona Clara'},
    eng_arnaldo = {en = 'Engineer Arnaldo', pt = 'Engenheiro Arnaldo'}}
local function facadeOriginalBrief(person, lang, gate)
    local previous, before, saved = #chat, writes, GSA.codec.encode(person.account)
    commands.gsastory(person, 'gsastory', 'hist-01', 'brief', lang)
    if gate == 'preview' or gate == 'complete' then
        local locale = lang == 'pt' and 'pt-BR' or 'en-US'
        local language = lang or 'en'
        assert(#chat == previous + (gate == 'complete' and 5 or 4))
        local lines = gate == 'complete' and {1, 2, 3, 5} or {1, 2, 3}
        for i, index in ipairs(lines) do
            local row = facade_dialogue.beats[index]
            assert(row.display_gate == (index == 5 and 'approved_delivery_committed' or 'briefing'))
            assert(chat[previous + i + 1].message == '[GSA Story] ' .. facade_speakers[row.speaker_id][language]
                .. ': ' .. row.text[locale])
        end
    else
        assert(#chat == previous + 1 and chat[#chat].message:find(gate, 1, true))
    end
    for i = previous + 1, #chat do
        assert(chat[i].recipient == person and #chat[i].message < 200)
    end
    assert(writes == before and GSA.codec.encode(person.account) == saved)
end

assert(Story.start(false) == 'player_required' and Story.start(guest) == 'login_required')
assert(Story.start(player, 'invalid') == 'invalid_variant')
commands.gsastory(false)
assert(#chat == 0)
commands.gsastory(guest)
assert(#chat == 1 and chat[1].recipient == guest and chat[1].message:find('Log in', 1, true))
no_clara_since(0)
chat = {}
commands.gsastory(player, 'gsastory', 'hist-02')
assert(#chat == 1 and chat[1].recipient == player
    and chat[1].message:find('Deliver HIST-01 to unlock HIST-02', 1, true))
no_clara_since(0)
assert(Story.start(player, 'ordinary', 'HIST-02') == 'mission_locked' and not player.account[drainage_key])
chat = {}
commands.gsastory(player)
assert(chat[1].recipient == player and chat[1].message:find('is available', 1, true))
assert(#chat == 3 and chat[2].recipient == player and chat[2].message:find('São Datum', 1, true)
    and chat[2].message:find('Elias Anacleto', 1, true) and chat[2].message:find('handcart', 1, true)
    and chat[2].message:find('Gimbalina', 1, true) and chat[2].message:find('grandmother', 1, true)
    and chat[2].message:find('land grabbing and clandestine construction sustained by outdated maps', 1, true)
    and #chat[2].message <= 256)
assert(not player.account[key], 'Reading the campaign premise accepted a commission')
assert(chat[2].message:find('unemployed cartographic engineering graduate',1,true))
assert(chat[1].message:find('/gsastory intro [en|pt]',1,true))
print('GSA_MTA_CAMPAIGN_PREMISE_PASS')
assert(chat[3].recipient == player and chat[3].message:find('Dona Clara (Office):', 1, true)
    and chat[3].message:find("Coffee's ready, Elias.", 1, true)
    and chat[3].message:find("City Hall's contract is posted", 1, true)
    and chat[3].message:find('separate checkpoints', 1, true) and #chat[3].message <= 256)
assert(not chat[3].message:find('grandmother', 1, true)
    and not chat[3].message:find('calibration', 1, true))
local offer = chat[3].message
commands.gsastory(another, 'gsastory', 'hist-01')
assert(#chat == 6 and chat[6].recipient == another and chat[6].message == offer)
do
    local original_chat = chat
    chat = {}
    local old_writes = writes
    local original_read = getPlayerAccount
    getPlayerAccount = function() error('Intro must not read account') end
    local subjects = {player, guest, {account={[key]='bad'}}}
    local expected = {
        en = {'cartographic engineering','Unemployed and penniless','grandmother','MMS van','land grabbing','quality control','instead of fighting','Coords','does not start'},
        pt = {'Engenharia Cartográfica','Sem emprego e sem dinheiro','avó','van MMS','grilagem','controle de qualidade','em vez de combater','Coords','não inicia'}
    }
    for _,person in ipairs(subjects) do
        local snapshot=person.account and GSA.codec.encode(person.account)
        for _,lang in ipairs({'en','pt'}) do
            local prior=#chat
            commands.gsastory(person,'gsastory','InTrO',lang)
            assert(#chat==prior+4)
            local lines={}
            for i=prior+1,#chat do
                assert(chat[i].recipient==person and #chat[i].message<220)
                lines[#lines+1]=chat[i].message
            end
            local all=table.concat(lines,' ')
            for _,word in ipairs(expected[lang]) do assert(all:find(word,1,true),word) end
            assert(writes==old_writes and (not snapshot or GSA.codec.encode(person.account)==snapshot))
        end
    end
    local before=#chat
    commands.gsastory(guest,'gsastory','intro','es')
    assert(#chat==before+1 and chat[#chat].message:find('Usage / Uso',1,true))
    commands.gsastory(false,'gsastory','intro','pt')
    assert(#chat==before+1)
    getPlayerAccount=original_read
    chat=original_chat
    print('GSA_MTA_CAMPAIGN_INTRO_LOCALIZED_PASS 6')
end
facadeOriginalBrief(another, nil, 'preview')
facadeOriginalBrief(another, 'pt', 'preview')
facadeOriginalBrief(guest, 'en', 'Log in to save campaign progress.')
facadeOriginalBrief(another, 'es', 'Usage: /gsastory hist-01 brief [en|pt]')
do
    local original_chat = chat
    chat = {}
    local file = assert(io.open(resource .. '/../../tests/fixtures/hist01-original-briefing.json', 'rb'))
    local card = assert(GSA.codec.decode(file:read('*a')))
    file:close()
    assert(card.mission == 'HIST-01' and card.scope == 'original_localized_briefing_only')
    assert(card.original_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
    local active = P.new('calm', 'HIST-01')
    assert(P.start(active) == 'started')
    local active_player = {account = {[key] = GSA.codec.encode(active), ['gsa.fleet.v1'] = 'untouched'}}
    local broken = {account = {[key] = 'invalid saved state'}}
    local old_writes = writes
    for _, person in ipairs({another, active_player}) do
        local saved = GSA.codec.encode(person.account)
        for _, row in ipairs({{'en-US'}, {'pt-BR', 'PT'}, {'en-US', 'en'}}) do
            local first = #chat
            commands.gsastory(person, 'gsastory', 'hist-01', 'SuMmArY', row[2])
            local expected = card.locales[row[1]]
            assert(#chat == first + 3)
            assert(chat[first + 1].message == '[GSA Story] HIST-01 · ' .. expected.title)
            assert(chat[first + 2].message == '[GSA Story] ' .. expected.summary)
            assert(chat[first + 3].message:find(row[2] == 'PT' and 'não inicia' or 'does not start', 1, true))
            for i = first + 1, #chat do assert(chat[i].recipient == person and #chat[i].message < 200) end
        end
        assert(GSA.codec.encode(person.account) == saved and writes == old_writes)
    end
    for _, row in ipairs({
        {another, 'es', 'Usage: /gsastory hist-01 summary [en|pt]'},
        {guest, 'pt', 'Log in'},
        {broken, 'en', 'Campaign save could not be loaded.'},
    }) do
        local first, saved = #chat, GSA.codec.encode(row[1].account)
        commands.gsastory(row[1], 'gsastory', 'hist-01', 'summary', row[2])
        assert(#chat == first + 1 and chat[#chat].recipient == row[1])
        assert(chat[#chat].message:find(row[3], 1, true))
        assert(GSA.codec.encode(row[1].account) == saved and writes == old_writes)
    end
    local first = #chat
    commands.gsastory(false, 'gsastory', 'hist-01', 'summary', 'pt')
    assert(#chat == first and writes == old_writes)
    chat = original_chat
    print('GSA_MTA_ORIGINAL_COMMERCE_BRIEFING_PASS 2')
end

do
    local previous_chat = chat
    chat = {}
    local file = assert(io.open(resource .. '/../../tests/fixtures/hist01-original-tutorial-labels.json', 'rb'))
    local card = assert(GSA.codec.decode(file:read('*a')))
    file:close()
    assert(card.mission == 'HIST-01' and card.scope == 'original_tutorial_step_labels_only' and #card.steps == 4)
    local in_progress = P.new('calm', 'HIST-01')
    assert(P.start(in_progress) == 'started')
    local completed = P.new('ordinary', 'HIST-01')
    assert(P.start(completed) == 'started' and P.deliver(completed, 'contract_hist_01', true) == 'settled')
    local people = {another, {account = {[key] = GSA.codec.encode(in_progress), ['gsa.story.hist01.survey.v1'] = 'unmodified'}},
        {account = {[key] = GSA.codec.encode(completed), ['gsa.fleet.v1'] = 'unmodified'}}}
    local old_writes = writes
    for _, person in ipairs(people) do
        local saved = GSA.codec.encode(person.account)
        for _, row in ipairs({{'en-US'}, {'pt-BR', 'PT'}, {'en-US', 'en'}}) do
            local first = #chat
            commands.gsastory(person, 'gsastory', 'HiSt-01', 'StEpS', row[2])
            assert(#chat == first + 6)
            assert(chat[first + 1].message == '[GSA Story] HIST-01 · '
                .. (row[1] == 'pt-BR' and 'Fachadas da Rua do Comércio' or 'Commerce Street facades'))
            for index, step in ipairs(card.steps) do
                assert(chat[first + 1 + index].message == '[GSA Story] ' .. step.text[row[1]])
            end
            assert(chat[first + 6].message:find(row[1] == 'pt-BR' and 'não aciona retrabalho' or 'trigger rework', 1, true))
            for i = first + 1, #chat do assert(chat[i].recipient == person and #chat[i].message < 200) end
        end
        assert(GSA.codec.encode(person.account) == saved and writes == old_writes)
    end
    for _, row in ipairs({
        {another, 'es', 'Usage: /gsastory hist-01 steps [en|pt]'},
        {guest, 'pt', 'Log in'},
        {{account = {[key] = 'invalid saved state'}}, 'en', 'Campaign save could not be loaded.'},
    }) do
        local first, saved = #chat, GSA.codec.encode(row[1].account)
        commands.gsastory(row[1], 'gsastory', 'hist-01', 'steps', row[2])
        assert(#chat == first + 1 and chat[#chat].recipient == row[1])
        assert(chat[#chat].message:find(row[3], 1, true))
        assert(GSA.codec.encode(row[1].account) == saved and writes == old_writes)
    end
    local first = #chat
    commands.gsastory(false, 'gsastory', 'hist-01', 'steps', 'pt')
    assert(#chat == first and writes == old_writes)
    chat = previous_chat
    print('GSA_MTA_HIST01_ORIGINAL_TUTORIAL_LABELS_PASS 9')
end

do
    local previous_chat=chat; chat={}
    local file=assert(io.open(resource..'/../../tests/fixtures/original-commerce-block-witness.json','rb'))
    local witness=assert(GSA.codec.decode(file:read('*a')));file:close()
    local f=witness.facade_sequence
    assert(witness.source_revision=='babe171a62490d7e338d924fbfa574ca68148340' and witness.source_objects==48
        and f.count==20 and f.center_spacing_m==10 and f.width_m==8 and f.height_m==2 and f.depth_m==0.2
        and (f.count-1)*f.center_spacing_m==f.center_span_m and f.center_span_m+f.width_m==f.outer_span_m
        and f.count*f.width_m==f.total_panel_width_m and f.outer_span_m-f.total_panel_width_m==(f.count-1)*f.gap_m
        and f.first_center_enu_m[1]==500020 and f.last_center_enu_m[1]==500210 and f.first_center_enu_m[2]==7400005
        and f.first_center_enu_m[3]==101 and witness.ground_top_u_m==100)
    local active=P.new('calm','HIST-01');assert(P.start(active)=='started')
    local complete=P.new('ordinary','HIST-01');assert(P.start(complete)=='started' and P.deliver(complete,'contract_hist_01',true)=='settled')
    local people={another,{account={[key]=GSA.codec.encode(active),['gsa.story.hist01.survey.v1']='unchanged'}},
        {account={[key]=GSA.codec.encode(complete),['gsa.fleet.v1']='unchanged'}}}
    local old_writes=writes
    for _,person in ipairs(people) do
        local saved=GSA.codec.encode(person.account)
        for _,lang in ipairs({'en','pt'}) do
            local first=#chat
            commands.gsastory(person,'gsastory','HiSt-01','GeOmEtRy',lang)
            assert(#chat==first+6)
            local combined={}
            for i=first+1,#chat do
                assert(chat[i].recipient==person and #chat[i].message<200)
                combined[#combined+1]=chat[i].message
            end
            local all=table.concat(combined,' ')
            for _,n in ipairs({'20','190 m','198 m','160 m','500020','500210','7400005','48'}) do assert(all:find(n,1,true)) end
            assert(all:find(lang=='en' and 'not treat these coordinates as a native MTA route' or 'não representam uma rota nativa do MTA',1,true))
            assert(all:find(lang=='en' and 'does not create a site' or 'não cria local',1,true))
        end
        assert(GSA.codec.encode(person.account)==saved and writes==old_writes)
    end
    for _,row in ipairs({{another,'es','Usage: /gsastory hist-01 geometry [en|pt]'},
        {guest,'pt','Log in'},{{account={[key]='invalid saved state'}},'en','Campaign save could not be loaded.'}}) do
        local first,saved=#chat,GSA.codec.encode(row[1].account)
        commands.gsastory(row[1],'gsastory','hist-01','geometry',row[2])
        assert(#chat==first+1 and chat[#chat].recipient==row[1] and chat[#chat].message:find(row[3],1,true))
        assert(GSA.codec.encode(row[1].account)==saved and writes==old_writes)
    end
    local first=#chat;commands.gsastory(false,'gsastory','hist-01','geometry','pt')
    assert(#chat==first and writes==old_writes)
    chat=previous_chat
    print('GSA_MTA_HIST01_ORIGINAL_COMMERCE_GEOMETRY_PASS 6 20 190 198 160')
end

assert(Story.deliver(player, 'contract_hist_01', report) == 'not_started')
assert(writes == 0)

fail_write = true
assert(Story.start(player, 'calm') == 'save_failed')
assert(player.account[key] == nil)
fail_write = false
do
    false_ack={account=player.account,key=key}
    assert(Story.start(player,'calm')=='save_failed' and player.account[key]==nil and writes==0)
    false_ack=nil
    local competing=P.new('ordinary','HIST-01')
    assert(P.start(competing)=='started')
    local competing_save=GSA.codec.encode(competing)
    conflict={account=player.account,key=key,reads=0,replacement=competing_save}
    assert(Story.start(player,'calm')=='save_failed' and player.account[key]==competing_save and writes==0)
    conflict=nil
    player.account[key]=nil
end
do
    local original,other=player.account,{}
    local read=getAccountData
    getAccountData=function(account,name)
        local value=read(account,name)
        if account==original and name==key then player.account=other end
        return value
    end
    assert(Story.start(player,'calm')=='save_failed' and player.account==other and original[key]==nil and next(other)==nil and writes==0)
    getAccountData=read
    player.account=original
end
local accept_chat = #chat
commands.gsastorystart(player, 'gsastorystart', 'calm')
assert(#chat == accept_chat + 1)
no_clara_since(accept_chat)
assert(chat[#chat].message:find('Accepted HIST-01', 1, true))
assert(P.restore(player.account[key]).variant == 'calm')
assert(Story.deliver(player, 'training', report) == 'wrong_contract')
assert(Story.deliver(player, 'contract_hist_01', true) == 'qc_failed')
local function reject(field, bad, expected)
    local saved = report[field]
    report[field] = bad
    local outcome, qc = Story.deliver(player, 'contract_hist_01', report)
    assert(outcome == 'qc_failed' and qc.reason == expected and writes == 1)
    report[field] = saved
    return qc
end
reject('delivery_format', 'training', 'format_invalid')
reject('format_valid', false, 'format_invalid')
reject('privacy_redacted', false, 'privacy_not_redacted')
reject('cell_size_m', 1, 'coverage_limit')
reject('area_coverage', 0.8999, 'coverage_limit')
reject('area_coverage', math.huge, 'coverage_limit')
reject('valid_image_fraction', 0.7999, 'image_quality')
reject('valid_image_fraction', 0 / 0, 'image_quality')
report.feature_ids[20] = report.feature_ids[19]
local outcome, qc = Story.deliver(player, 'contract_hist_01', report)
assert(outcome == 'qc_failed' and qc.reason == 'missing_features'
    and #qc.missing == 1 and qc.missing[1] == 'facade_20')
report.feature_ids[20] = 'facade_20'
assert(writes == 1)

-- A new player element reads the same committed account data.
local reconnected = {account = player.account}
assert(Story.start(reconnected) == 'already_started')
assert(Story.start(reconnected, 'ordinary', 'HIST-02') == 'mission_locked')
local active_chat = #chat
commands.gsastory(reconnected)
assert(#chat == active_chat + 2 and chat[#chat - 1].recipient == reconnected
    and chat[#chat - 1].message:find('active (calm)', 1, true))
no_clara_since(active_chat)
assert(Story.deliver(another, 'contract_hist_01', report) == 'not_started')
fail_write = true
assert(Story.deliver(reconnected, 'contract_hist_01', report) == 'save_failed')
assert(P.restore(player.account[key]).state == 'active')
fail_write = false
do
    local prior=player.account[key]
    false_ack={account=player.account,key=key}
    assert(Story.deliver(reconnected,'contract_hist_01',report)=='save_failed' and player.account[key]==prior and writes==1)
    false_ack=nil
    local settled=P.restore(prior)
    assert(P.deliver(settled,'contract_hist_01',true)=='settled')
    local newer=GSA.codec.encode(settled)
    conflict={account=player.account,key=key,reads=0,replacement=newer}
    assert(Story.deliver(reconnected,'contract_hist_01',report)=='save_failed' and player.account[key]==newer and writes==1)
    conflict=nil
    player.account[key]=prior
    local original,other=reconnected.account,{}
    local read=getAccountData
    getAccountData=function(account,name)
        local value=read(account,name)
        if account==original and name==key then reconnected.account=other end
        return value
    end
    assert(Story.deliver(reconnected,'contract_hist_01',report)=='save_failed' and reconnected.account==other
        and original[key]==prior and next(other)==nil and writes==1)
    getAccountData=read
    reconnected.account=original
end
assert(Story.deliver(reconnected, 'contract_hist_01', report) == 'settled')
assert(Story.deliver(player, 'contract_hist_01', report) == 'already_settled')
local completed_chat = #chat
commands.gsastory(player)
assert(#chat == completed_chat + 1)
no_clara_since(completed_chat)
assert(chat[#chat].message:find('400 Coords, 100 XP, 2 reputation. Unlocked HIST-02.', 1, true))
assert(writes == 2 and another.account[key] == nil and guest.account[key] == nil)
assert(player.account['gsa.facade.training.v1'] == 'training' and player.account['gsa.fleet.v1'] == 'fleet')

local drainage_voice_file = assert(io.open(resource .. '/../../tests/fixtures/hist02-original-voices.json', 'rb'))
local drainage_voices = GSA.codec.decode(drainage_voice_file:read('*a'))
drainage_voice_file:close()
assert(drainage_voices.scope == 'original_dialogue_only' and drainage_voices.mission_id == 'HIST-02')
assert(drainage_voices.source.original_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(drainage_voices.delivery_gate == 'approved_delivery_committed'
    and drainage_voices.correction_gate == 'office_review_found_rain_blurred_images'
    and #drainage_voices.beats == 5)
local drainage_speakers = {
    eng_arnaldo = {en = 'Engineer Arnaldo', pt = 'Engenheiro Arnaldo'},
    dona_clara = {en = 'Dona Clara', pt = 'Dona Clara'},
    inspetora_bia = {en = 'Inspector Bia', pt = 'Inspetora Bia'},
}
local function drainageVoice(index, lang)
    local row = drainage_voices.beats[index]
    assert(row.previewable == (index <= 3))
    return '[GSA Story] ' .. drainage_speakers[row.speaker_id][lang] .. ': ' .. row.text[lang == 'pt' and 'pt-BR' or 'en-US']
end
local function drainageOriginalBrief(person, language, stage)
    local previous, before, saved = #chat, writes, GSA.codec.encode(person.account)
    commands.gsastory(person, 'gsastory', 'hist-02', 'brief', language)
    local lang = language or 'en'
    if stage == 'preview' or stage == 'completed' then
        assert(#chat == previous + (stage == 'completed' and 6 or 4))
        for i = 1, 3 do assert(chat[previous+i+1].message == drainageVoice(i, lang)) end
        if stage == 'completed' then
            assert(chat[previous+5].message == drainageVoice(5, lang))
            assert(chat[previous+6].message:find('/gsastoryshop', 1, true))
        end
    else
        assert(#chat == previous+1 and chat[#chat].message:find(stage, 1, true))
    end
    for i = previous+1, #chat do
        assert(chat[i].recipient == person and #chat[i].message < 200 and chat[i].message ~= drainageVoice(4, lang == 'pt' and 'pt' or 'en'))
    end
    assert(writes == before and GSA.codec.encode(person.account) == saved)
end
drainageOriginalBrief(another, 'pt', 'Deliver HIST-01')
drainageOriginalBrief(guest, 'en', 'Log in')
drainageOriginalBrief(reconnected, nil, 'preview')
drainageOriginalBrief(reconnected, 'pt', 'preview')
drainageOriginalBrief(reconnected, 'es', 'Usage: /gsastory hist-02 brief')
local before_drainage_brief = #chat
local before_drainage_writes = writes
commands.gsastory(reconnected, 'gsastory', 'hist-02')
assert(#chat == before_drainage_brief + 2 and chat[#chat - 1].recipient == reconnected
    and chat[#chat - 1].message:find('Lost storm drains is available', 1, true)
    and chat[#chat - 1].message:find('/gsastorystart hist-02 [ordinary|calm]', 1, true)
    and chat[#chat].recipient == reconnected and chat[#chat].message:find('City Hall', 1, true)
    and chat[#chat].message:find('/gsadrainexposure short', 1, true)
    and chat[#chat].message:find('Calm mode stays dry', 1, true))
no_clara_since(before_drainage_brief)
print('PASS HIST-01 Dona Clara Office proposal: private available-only cue, unchanged acceptance and reconnect')
assert(writes == before_drainage_writes and not reconnected.account[drainage_key])
fail_write = true
assert(Story.start(reconnected, 'calm', 'HIST-02') == 'save_failed' and not player.account[drainage_key])
fail_write = false
local hist01_save = player.account[key]
do
    local original,other=reconnected.account,{}
    local get_account=getPlayerAccount
    local calls=0
    getPlayerAccount=function(person)
        if person==reconnected then
            calls=calls+1
            if calls==1 then return other end
        end
        return get_account(person)
    end
    assert(Story.start(reconnected,'calm','HIST-02')=='login_required'
        and original[drainage_key]==nil and next(other)==nil and original[key]==hist01_save)
    getPlayerAccount=get_account
end
commands.gsastorystart(reconnected, 'gsastorystart', 'hist-02', 'calm')
assert(chat[#chat].message:find('Accepted HIST-02', 1, true))
local drainage = Story.load(player, 'HIST-02')
assert(drainage.variant == 'calm' and drainage.state == 'active' and player.account[key] == hist01_save)
drainageOriginalBrief(reconnected, 'en', 'preview')
drainageOriginalBrief(reconnected, 'pt', 'preview')
assert(Story.start(player, 'ordinary', 'HIST-02') == 'already_started')
assert(P.deliver(drainage, 'contract_hist_01', true) == 'wrong_contract')
assert(P.deliver(drainage, 'contract_hist_02', false) == 'qc_failed')
assert(#P.view(drainage).vehicle_unlocks == 0)
assert(P.deliver(drainage, 'contract_hist_02', true) == 'settled')
local drainage_view = P.view(P.restore(GSA.codec.encode(drainage)))
assert(drainage_view.unlocked[1] == 'HIST-03' and drainage_view.vehicle_unlocks[1] == 'bicycle')
assert(drainage_view.story_coords == 400 and drainage_view.story_xp == 100 and drainage_view.story_reputation == 2)
assert(writes == 3)

another.account[key] = 'invalid data'
assert(Story.start(another) == 'invalid_save')
assert(Story.deliver(another, 'contract_hist_01', report) == 'invalid_save')
assert(another.account[key] == 'invalid data' and writes == 3)
print('PASS MTA story boundary: image QC, recollection, account isolation, retry, reconnect and duplicate delivery')

local surveyor = {account = {}, x = 30, y = 40, z = 5}
local survey_key = 'gsa.story.hist01.survey.v1'
local function facadeOffload(person)
    local field=GSA.codec.decode(person.account[survey_key])
    local x,y,z=person.x,person.y,person.z
    person.x,person.y,person.z=field.anchor[1],field.anchor[2],field.anchor[3]
    commands.gsastoryoffload(person)
    person.x,person.y,person.z=x,y,z
end
local function survey_report()
    return GSA.story_survey.inspect(GSA.codec.decode(surveyor.account[survey_key]))
end
commands.gsastorysite(surveyor)
assert(not surveyor.account[survey_key])
assert(Story.start(surveyor) == 'started')
commands.gsastorysite(surveyor)
assert(survey_report().next_station[1] == 30)
commands.gsastoryoffload(surveyor)
assert(chat[#chat].message:find('Capture images before offloading',1,true))
GSA._verify_capture_commit(surveyor,survey_key,surveyor,commands.gsastorycapture,GSA.story_survey,'Survey save failed')
surveyor.dimension = 1
commands.gsastorycapture(surveyor)
assert(survey_report().images == 0)
surveyor.dimension = 0
surveyor.vx = 1
commands.gsastorycapture(surveyor)
assert(survey_report().images == 1 and survey_report().valid_images == 0
    and not chat[#chat].message:find('Framing demo', 1, true))
do
local framing_before, framing_writes = surveyor.account[survey_key], writes
commands.gsastoryframing(surveyor)
assert(chat[#chat].recipient==surveyor and chat[#chat].message:find('0/80 distinct 2 m cells (0/320 m²)',1,true))
commands.gsastoryframing(surveyor,'gsastoryframing','next')
assert(chat[#chat].message:find('facade_01 missing west-to-east columns 1, 2, 3, 4',1,true))

assert(surveyor.account[survey_key]==framing_before and writes==framing_writes)
end

surveyor.vx = 0
fail_write = true
commands.gsastorycapture(surveyor)
assert(survey_report().images == 1 and not chat[#chat].message:find('Framing demo', 1, true))
fail_write = false
surveyor.x, surveyor.y = 34.9, 45
commands.gsastorycapture(surveyor)
assert(chat[#chat].recipient == surveyor and chat[#chat].message:find('full cell coverage', 1, true)
    and chat[#chat].message:find('Framing demo: 3/4 virtual columns; not survey coverage.', 1, true)
    and chat[#chat].message:find('Recenter at this station and stop.', 1, true))
do
local before_framing, before_writes=surveyor.account[survey_key],writes
commands.gsastoryframing(surveyor)
assert(chat[#chat].recipient==surveyor and chat[#chat].message:find('3/80 distinct 2 m cells (12/320 m²)',1,true))
commands.gsastoryframing(surveyor,'gsastoryframing','next')
assert(chat[#chat].message:find('facade_01 missing west-to-east columns 1 (1–4)',1,true),chat[#chat].message)

assert(surveyor.account[survey_key]==before_framing and writes==before_writes)
end

surveyor.x, surveyor.y = 30, 40
commands.gsastorycapture(surveyor)
assert(chat[#chat].recipient == surveyor and chat[#chat].message:find('Framing demo: 4/4 virtual columns', 1, true))
assert(survey_report().images == 3 and survey_report().covered_cells == 1)
do
local saved_framing, framing_writes=surveyor.account[survey_key],writes
commands.gsastoryframing(surveyor)
assert(chat[#chat].recipient==surveyor and chat[#chat].message:find('4/80 distinct 2 m cells (16/320 m²)',1,true)
    and chat[#chat].message:find('Includes pending and protected field exposures; not Office coverage',1,true))
assert(#chat[#chat].message<=256 and surveyor.account[survey_key]==saved_framing and writes==framing_writes)
commands.gsastoryframing(surveyor,'gsastoryframing','protected')
assert(chat[#chat].recipient==surveyor and chat[#chat].message:find('field 4/80; verified protected 0/80 cells; 4 pending-only cells. Photos: 0 protected, 3 pending',1,true))
assert(surveyor.account[survey_key]==saved_framing and writes==framing_writes)

commands.gsastoryframing(surveyor,'gsastoryframing','next')
assert(chat[#chat].message:find('facade_02 missing west-to-east columns 1, 2, 3, 4',1,true))
assert(chat[#chat].message:find('Not Office evidence',1,true))
local modeled=GSA.story_survey.new({0,0,0},0,0)
for i=0,19 do assert(GSA.story_survey.capture(modeled,{10*i,0,0},{0,0,0})) end
local aggregate=GSA.story_survey.inspect_framing(modeled)
assert(aggregate.covered_cells==80 and aggregate.total_cells==80 and not aggregate.first_incomplete and not aggregate.missing_columns)
assert(GSA.story_survey.inspect(modeled).covered_cells==20)
print('GSA_MTA_HIST01_FACADE_FRAMING_NEXT_PASS 4')
commands.gsastoryframing(surveyor,'gsastoryframing','extra')
assert(chat[#chat].message:find('without arguments',1,true))
commands.gsastoryframing(another)
assert(chat[#chat].recipient==another and not chat[#chat].message:find('4/80',1,true))
assert(surveyor.account[survey_key]==saved_framing and writes==framing_writes)
print('GSA_MTA_HIST01_FACADE_FRAMING_UNION_PASS 3')
end

local custody_before=surveyor.account[survey_key]
local custody_writes=writes
commands.gsastoryredact(surveyor)
assert(chat[#chat-1].message:find('Offload the field photos',1,true))
commands.gsastorydeliver(surveyor)
assert(chat[#chat-1].message:find('Offload the field photos',1,true))
surveyor.x=33
commands.gsastoryoffload(surveyor)
assert(chat[#chat].message:find('Upload point',1,true))
surveyor.x=30; surveyor.vehicle=true
commands.gsastoryoffload(surveyor)
surveyor.vehicle=nil; surveyor.dimension=1
commands.gsastoryoffload(surveyor)
surveyor.dimension=0; surveyor.z=6.6
commands.gsastoryoffload(surveyor)
surveyor.z=5
fail_write=true
commands.gsastoryoffload(surveyor)
assert(chat[#chat].message:find('Offload save not verified',1,true))
fail_write=false
assert(surveyor.account[survey_key]==custody_before and writes==custody_writes)
local write_account=setAccountData
setAccountData=function(account,name,value)
    if name==survey_key then return true end
    return write_account(account,name,value)
end
facadeOffload(surveyor)
assert(chat[#chat].message:find('Offload save not verified',1,true) and surveyor.account[survey_key]==custody_before)
setAccountData=write_account
verify_offload_commit_failure(surveyor,survey_key,facadeOffload)
facadeOffload(surveyor)
assert(chat[#chat].message:find('Protected 3 photos',1,true))
verify_idempotent_offload_snapshot(surveyor,survey_key,facadeOffload)
local sealed=GSA.codec.decode(surveyor.account[survey_key]).protection
do
local stable=GSA.codec.encode(surveyor.account)
local person={account=GSA.codec.decode(stable),x=40,y=40,z=5,dimension=0,interior=0}
local initial=person.account[survey_key]
local before_writes=writes
commands.gsastoryframing(person,'gsastoryframing','protected')
assert(chat[#chat].recipient==person and chat[#chat].message:find('field 4/80; verified protected 4/80 cells; 0 pending-only cells. Photos: 3 protected, 0 pending',1,true))
assert(person.account[survey_key]==initial and writes==before_writes)
commands.gsastorycapture(person)
local pending=person.account[survey_key]
before_writes=writes
commands.gsastoryframing(person,'gsastoryframing','protected')
assert(chat[#chat].recipient==person and chat[#chat].message:find('field 8/80; verified protected 4/80 cells; 4 pending-only cells. Photos: 3 protected, 1 pending',1,true),chat[#chat].message)
assert(#chat[#chat].message<=256 and person.account[survey_key]==pending and writes==before_writes)
local corrupted=GSA.codec.decode(pending)
corrupted.protection.digest=string.rep('0',64)
person.account[survey_key]=GSA.codec.encode(corrupted)
local invalid=person.account[survey_key]
commands.gsastoryframing(person,'gsastoryframing','protected')
assert(chat[#chat].recipient==person and chat[#chat].message:find('No protected framing result',1,true))
assert(not chat[#chat].message:find('verified protected',1,true) and person.account[survey_key]==invalid and writes==before_writes)
assert(GSA.codec.encode(surveyor.account)==stable)
print('GSA_MTA_HIST01_FACADE_FRAMING_CUSTODY_PASS 4')
local function readiness_case(targets,edge,invalid,expected)
    local model=GSA.story_survey.new({0,0,0},0,0)
    for i=0,targets-1 do
        local offset=type(edge)=='table' and (i<edge.centered and 0 or 4.9) or edge
        assert(GSA.story_survey.capture(model,{10*i+offset,offset,0},{0,0,0}))
    end
    for i=1,invalid do assert(GSA.story_survey.capture(model,{0,0,0},{50,0,0})) end
    local display={account=GSA.codec.decode(stable)}
    if targets>0 then model.protection=assert(GSA.story_photo_custody.seal(model,function(bytes) return hash('sha256',bytes) end)) end
    display.account[survey_key]=GSA.codec.encode(model)
    local raw,n=display.account[survey_key],writes
    commands.gsastoryframing(display,'gsastoryframing','readiness')
    assert(chat[#chat].recipient==display and chat[#chat].message:find(expected,1,true),chat[#chat].message)
    assert(display.account[survey_key]==raw and writes==n)
    assert(#chat[#chat].message<=256)
end
readiness_case(0,0,0,'Offload first. Framing practice not evaluated.')
readiness_case(19,0,0,'area 76/80 (90%: met); targets 19/20 (gap); usable photos 19/19 (80%: met)')
readiness_case(20,4.9,0,'area 60/80 (90%: gap); targets 20/20 (met); usable photos 20/20 (80%: met)')
readiness_case(20,0,5,'area 80/80 (90%: met); targets 20/20 (met); usable photos 20/25 (80%: met)')
readiness_case(20,0,6,'area 80/80 (90%: met); targets 20/20 (met); usable photos 20/26 (80%: gap)')
readiness_case(20,{centered=12},0,'area 72/80 (90%: met); targets 20/20 (met); usable photos 20/20 (80%: met)')
readiness_case(20,{centered=11},0,'area 71/80 (90%: gap); targets 20/20 (met); usable photos 20/20 (80%: met)')
print('GSA_MTA_HIST01_FACADE_FRAMING_READINESS_PASS 7')

end

local offload_saved=surveyor.account[survey_key]
facadeOffload(surveyor)
assert(chat[#chat].message:find('already protected',1,true) and surveyor.account[survey_key]==offload_saved)
local saved = surveyor.account[survey_key]
for _, exposure in ipairs(GSA.codec.decode(saved).exposures) do
    assert(exposure.framing_demo_columns == nil and GSA.story_survey.evaluate(exposure).framing_demo_columns == nil)
end

local rejoined, settled
do
-- The original generic recording is only a response to a rejected live
-- synthetic facade bundle, never a claimed field acquisition or state change.
local facade_response_file=assert(io.open(resource .. '/../../tests/fixtures/original-campaign-response-voices.json','rb'))
local facade_responses=GSA.codec.decode(facade_response_file:read('*a'))
facade_response_file:close()
local facade_failure='[GSA Story] Inspector Bia: ' .. facade_responses.missions[1].cues[1].text['en-US']
assert(facade_responses.missions[1].mission_id=='HIST-01' and facade_responses.missions[1].cues[1].kind=='failure')
local function facadeRejected(person,...)
    local before,before_writes=#chat,writes
    local saved=GSA.codec.encode(person.account)
    commands.gsastorydeliver(person,...)
    assert(#chat>before+1 and chat[before+1].recipient==person and chat[before+1].message==facade_failure)
    for i=before+2,#chat do assert(chat[i].recipient==person and chat[i].message~=facade_failure) end
    assert(writes==before_writes and GSA.codec.encode(person.account)==saved)
end
local function facadeNoFailureVoice(person,...)
    local before=#chat
    commands.gsastorydeliver(person,...)
    assert(#chat>before)
    for i=before+1,#chat do
        assert(chat[i].recipient==person and chat[i].message~=facade_failure)
    end
end
local returning = {account = surveyor.account, y = 40, z = 5}
local before_resume_chat = #chat
commands.gsastory(returning)
for i = before_resume_chat + 1, #chat do assert(not chat[i].message:find('Framing demo', 1, true)) end
assert(returning.account[survey_key] == saved)
local last = #GSA.story_images.facade_ids
for index = 2, last - 1 do
    returning.x = 30 + (index - 1) * 10
    commands.gsastorycapture(returning)
end
local partial = survey_report()
assert(GSA.codec.encode(GSA.codec.decode(returning.account[survey_key]).protection)==GSA.codec.encode(sealed))
assert(#partial.feature_ids == 19 and partial.area_coverage == 0.95 and partial.next_station[1] == 220)
facadeOffload(returning)
commands.gsastoryredact(returning)
facadeRejected(returning)
assert(chat[#chat - 1].recipient == returning and chat[#chat - 1].message:find('Missing facades: facade_20', 1, true))
assert(chat[#chat].recipient == returning and chat[#chat].message:find(
    'Synthetic facade_20 needs a usable photo: east offset 10.0 m, north offset 0.0 m.', 1, true))
assert(P.restore(returning.account[key]).state == 'active')
returning.x = 220
commands.gsastorycapture(returning)
local complete = survey_report()
assert(#complete.feature_ids == 20 and complete.area_coverage == 1 and complete.valid_image_fraction == 21 / 22)
local pending=GSA.codec.decode(returning.account[survey_key])
assert(pending.redacted_through==21 and #pending.exposures==22)
local protected=GSA.story_photo_custody.open(pending,pending.protection,function(bytes) return hash('sha256',bytes) end)
assert(#protected.exposures==21)
facadeRejected(returning)
assert(chat[#chat-2].message:find('Missing facades: facade_20',1,true))
assert(chat[#chat-1].message:find('1 field photos still pending offload',1,true))
assert(chat[#chat].message:find('Upload point',1,true))
commands.gsastoryredact(returning)
assert(GSA.codec.decode(returning.account[survey_key]).redacted_through==21)
facadeOffload(returning)
facadeRejected(returning, 'gsastorydeliver', 'privacy approved')
assert(chat[#chat].message:find('Some thumbnails are unmasked', 1, true))
assert(P.restore(returning.account[key]).state == 'active')
facadeOriginalBrief(returning, 'pt', 'preview')

fail_write = true
commands.gsastoryredact(returning)
assert(chat[#chat].message:find('Privacy review save failed', 1, true))
facadeRejected(returning)
assert(chat[#chat].message:find('Some thumbnails are unmasked', 1, true))
fail_write = false
verify_mask_commit_failure(returning,survey_key,commands.gsastoryredact,'Privacy review save failed')
commands.gsastoryredact(returning)

local B = GSA.story_bundle
local survey = GSA.codec.decode(returning.account[survey_key])
local bundle = B.build(survey)
assert(B.report(survey, bundle).privacy_redacted and B.report(survey, bundle).format_valid)
bundle.images[1].gray8_hex = '20'
assert(not B.report(survey, bundle).format_valid)
bundle = B.build(survey)
bundle.images[1].exposure_index = bundle.images[2].exposure_index
assert(not B.report(survey, bundle).format_valid)

GSA._verify_delivery_snapshot(returning,survey_key,key,commands.gsastorydeliver)
fail_write = true
facadeNoFailureVoice(returning)
assert(chat[#chat].message:find('Delivery save failed', 1, true))
assert(P.restore(returning.account[key]).state == 'active')
facadeOriginalBrief(returning, 'en', 'preview')
fail_write = false
rejoined = {account = returning.account}
facadeNoFailureVoice(rejoined)
assert(chat[#chat].message:find('Delivered HIST-01', 1, true))
settled = rejoined.account[key]
local reward = P.view(P.restore(settled))
assert(reward.story_coords == 400 and reward.story_xp == 100 and reward.story_reputation == 2
    and reward.unlocked[1] == 'HIST-02' and #reward.vehicle_unlocks == 0)
facadeNoFailureVoice(rejoined)
assert(rejoined.account[key] == settled and chat[#chat].message:find('already been delivered', 1, true))
facadeOriginalBrief(rejoined, 'en', 'complete')
facadeOriginalBrief({account = rejoined.account}, 'pt', 'complete')
print('GSA_MTA_HIST01_ORIGINAL_VOICES_PASS 8')


local incomplete_support = {account = {}, x = 0, y = 0, z = 0}
assert(Story.start(incomplete_support) == 'started')
commands.gsastorysite(incomplete_support)
for index = 1, last - 1 do
    incomplete_support.x = (index - 1) * 10
    -- At the near, elevated edge of the permitted lane, northward motion allows
    -- the center image but blurs a cell corner for the first three facades.
    if index <= 3 then
        incomplete_support.y, incomplete_support.z, incomplete_support.vy = 5, 3, 0.5
    else
        incomplete_support.y, incomplete_support.z, incomplete_support.vy = 0, 0, 0
    end
    commands.gsastorycapture(incomplete_support)
    assert(chat[#chat].message:find(index <= 3 and 'visible. Reposition' or 'full cell coverage', 1, true),
        chat[#chat].message)
end
facadeOffload(incomplete_support)
commands.gsastoryredact(incomplete_support)
facadeRejected(incomplete_support)
assert(chat[#chat].message:find('Synthetic facade_20 needs a usable photo', 1, true))
incomplete_support.x = 190
commands.gsastorycapture(incomplete_support)
facadeOffload(incomplete_support)
commands.gsastoryredact(incomplete_support)
local coverage_draft = incomplete_support.account[survey_key]
local coverage = GSA.story_survey.inspect(GSA.codec.decode(coverage_draft))
assert(#coverage.feature_ids == 20 and coverage.covered_cells == 17 and coverage.valid_images == 20)
local before_coverage_rejection = writes
facadeRejected(incomplete_support)
assert(chat[#chat - 1].recipient == incomplete_support and chat[#chat - 1].message:find('Cover at least 90%', 1, true))
assert(chat[#chat].recipient == incomplete_support and chat[#chat].message:find(
    'Synthetic facade_01 is visible but needs full cell support: east offset -190.0 m, north offset 0.0 m.', 1, true))
incomplete_support.dimension = 2
facadeNoFailureVoice(incomplete_support)
assert(chat[#chat].message:find('Return to the interior and dimension', 1, true))
assert(writes == before_coverage_rejection and incomplete_support.account[survey_key] == coverage_draft
    and P.restore(incomplete_support.account[key]).state == 'active')
incomplete_support.x, incomplete_support.dimension = 0, 0
commands.gsastorycapture(incomplete_support)
facadeOffload(incomplete_support)
commands.gsastoryredact(incomplete_support)
assert(GSA.story_survey.inspect(GSA.codec.decode(incomplete_support.account[survey_key])).covered_cells == 18)
facadeNoFailureVoice(incomplete_support)
assert(P.restore(incomplete_support.account[key]).state == 'completed')
print('GSA_MTA_HIST01_LIVE_FAILURE_VOICE_PASS 5')
print('PASS HIST-01 rework: missing IDs before partial support, world guard and recovered 90% coverage')
end

local practice = {account = {}, x = 30}
assert(Story.start(practice) == 'started')
commands.gsastorysite(practice)
commands.gsastorycapture(practice)
facadeOffload(practice)
commands.gsastoryredact(practice)
commands.gsastoryreset(practice)
local function practice_survey()
    return GSA.codec.decode(practice.account[survey_key])
end
assert(#practice_survey().exposures == 1 and practice_survey().redacted_through == 1)
GSA._verify_reset_commit(practice,survey_key,commands.gsastoryreset)
GSA._verify_site_commit(practice,survey_key,commands.gsastorysite)
commands.gsastoryreset(practice, 'gsastoryreset', 'confirm')
assert(#practice_survey().exposures == 0 and practice_survey().redacted_through == nil
    and practice_survey().protection == nil and practice_survey().anchor[1] == 30)
practice.x = 40
commands.gsastorysite(practice)
assert(practice_survey().anchor[1] == 30)
practice.x=30; commands.gsastorycapture(practice); facadeOffload(practice)
assert(practice_survey().protection~=nil)
practice.x=40
commands.gsastorysite(practice, 'gsastorysite', 'relocate')
assert(practice_survey().anchor[1] == 40 and #practice_survey().exposures == 0 and practice_survey().protection==nil)
-- Legacy privacy marker survives an explicit upload of the same raw bytes,
-- but cannot masquerade as an upload. Corruption never reseals itself.
local legacy={account={},x=30}
assert(Story.start(legacy)=='started')
commands.gsastorysite(legacy);commands.gsastorycapture(legacy)
local old=GSA.codec.decode(legacy.account[survey_key]);old.redacted_through=1
legacy.account[survey_key]=GSA.codec.encode(old)
local old_bytes=legacy.account[survey_key]
commands.gsastorydeliver(legacy)
assert(legacy.account[survey_key]==old_bytes and chat[#chat-1].message:find('Offload the field photos',1,true))
facadeOffload(legacy)
local protected_legacy=GSA.codec.decode(legacy.account[survey_key])
assert(protected_legacy.redacted_through==1 and protected_legacy.protection)
protected_legacy.protection.digest=string.rep('0',64)
legacy.account[survey_key]=GSA.codec.encode(protected_legacy)
local bad=legacy.account[survey_key]
commands.gsastoryoffload(legacy); assert(chat[#chat].message:find('Offload could not be verified',1,true))
commands.gsastoryredact(legacy); assert(chat[#chat].message:find('could not be verified',1,true))
commands.gsastorydeliver(legacy); assert(chat[#chat].message:find('could not be verified',1,true))
assert(legacy.account[survey_key]==bad and P.restore(legacy.account[key]).state=='active')
commands.gsastoryreset(legacy,'gsastoryreset','confirm')
assert(GSA.codec.decode(legacy.account[survey_key]).protection==nil)
-- The source Office can settle a valid selected protected batch even
-- when the player has captured extra, unprotected photographs. In the
-- original, only protected selected samples enter its processing recipe.
do
local selected={account={},x=0,y=0,z=0}
assert(Story.start(selected)=='started')
commands.gsastorysite(selected)
for i=1,20 do selected.x=(i-1)*10;commands.gsastorycapture(selected) end
facadeOffload(selected);commands.gsastoryredact(selected)
local reviewed=GSA.codec.decode(selected.account[survey_key])
local receipt=GSA.codec.encode(reviewed.protection)
for i=1,8 do
    selected.x=(i-1)*10; selected.vx=1
    commands.gsastorycapture(selected)
end
local pending_field=GSA.codec.decode(selected.account[survey_key])
assert(#pending_field.exposures==28 and pending_field.redacted_through==20)
assert(GSA.codec.encode(pending_field.protection)==receipt)
assert(GSA.story_survey.inspect(pending_field).valid_image_fraction<0.80)
local proof=assert(GSA.story_photo_custody.review(pending_field,pending_field.protection,function(bytes)return hash('sha256',bytes) end))
assert(proof.pending_count==8 and proof.report.images==20 and proof.report.valid_image_fraction==1)
local field_bytes=selected.account[survey_key]
commands.gsastorydeliver(selected)
assert(chat[#chat].message:find('Delivered HIST-01',1,true) and selected.account[survey_key]==field_bytes)
local earned=P.view(P.restore(selected.account[key]))
assert(earned.story_coords==400 and earned.story_xp==100 and earned.story_reputation==2)
local committed=selected.account[key]
commands.gsastorydeliver(selected)
assert(selected.account[key]==committed and chat[#chat].message:find('already been delivered',1,true))
print('GSA_MTA_HIST01_PROTECTED_SELECTION_PASS 20 8')
end
do
local sample={account={},x=0,y=0,z=0}
assert(Story.start(sample)=='started')
commands.gsastorysite(sample)
for i=1,20 do sample.x=(i-1)*10;commands.gsastorycapture(sample) end
for i=1,6 do sample.x=(i-1)*10;sample.vx=1;commands.gsastorycapture(sample) end
facadeOffload(sample)
local field=GSA.codec.decode(sample.account[survey_key])
assert(#field.exposures==26 and field.protection)
local raw,campaign,n=sample.account[survey_key],sample.account[key],writes
commands.gsastoryreview(sample,'gsastoryreview','all')
assert(chat[#chat].recipient==sample and chat[#chat].message:find('20/26 usable photos; 26 protected, 0 pruned, 0 pending',1,true))
commands.gsastoryreview(sample,'gsastoryreview','prune-rejected')
assert(chat[#chat].recipient==sample and chat[#chat].message:find('20/20 usable photos; 26 protected, 6 pruned, 0 pending',1,true))
assert(sample.account[survey_key]==raw and sample.account[key]==campaign and writes==n)
-- Pruning cannot bypass privacy review.
commands.gsastorydeliver(sample,'gsastorydeliver','prune-rejected')
assert(chat[#chat].message:find('unmasked',1,true) and sample.account[key]==campaign and sample.account[survey_key]==raw)
commands.gsastoryredact(sample)
raw=sample.account[survey_key]
commands.gsastorydeliver(sample)
assert(chat[#chat].message:find('80% of images',1,true) and sample.account[key]==campaign and sample.account[survey_key]==raw)
commands.gsastorydeliver(sample,'gsastorydeliver','prune-rejected','extra')
assert(chat[#chat].message:find('80% of images',1,true) and sample.account[key]==campaign)
commands.gsastorydeliver(sample,'gsastorydeliver','prune-rejected')
assert(chat[#chat].message:find('Delivered HIST-01',1,true) and sample.account[survey_key]==raw)
local earned=P.view(P.restore(sample.account[key]))
assert(earned.story_coords==400 and earned.story_xp==100 and earned.story_reputation==2)
local committed=sample.account[key]
commands.gsastorydeliver(sample,'gsastorydeliver','prune-rejected')
assert(sample.account[key]==committed and sample.account[survey_key]==raw)
local bad={account={},x=0,y=0,z=0,vx=1}
assert(Story.start(bad)=='started')
commands.gsastorysite(bad);commands.gsastorycapture(bad);facadeOffload(bad)
local frozen=bad.account[survey_key]
commands.gsastoryreview(bad,'gsastoryreview','prune-rejected')
assert(chat[#chat].message:find('0/1 usable photos; 1 protected, 0 pruned, 0 pending',1,true) and bad.account[survey_key]==frozen)
commands.gsastorydeliver(bad,'gsastorydeliver','prune-rejected')
assert(P.restore(bad.account[key]).state=='active' and bad.account[survey_key]==frozen)
print('GSA_MTA_HIST01_EXPLICIT_PRUNE_PASS 20 26')
end
print('GSA_MTA_HIST01_LIVE_PHOTO_CUSTODY_PASS')
print('PASS MTA story route: capture, privacy mask, bundle validation, recollection and durable delivery')

local drainage_survey_key = 'gsa.story.hist02.survey.v1'
local function offload(person)
    local field=GSA.codec.decode(person.account[drainage_survey_key])
    local x,y,z=person.x,person.y,person.z
    person.x,person.y,person.z=field.anchor[1],field.anchor[2],field.anchor[3]
    commands.gsadrainoffload(person)
    person.x,person.y,person.z=x,y,z
end

local crew = {account = rejoined.account, x = 0}
local facade_log = crew.account[survey_key]
local Shop = GSA.story_shop
assert(Shop.inspect(crew).balance == 650 and Shop.buy(crew) == 'locked')
assert(Shop.buy(guest) == 'login_required')
commands.gsadrainsite(crew)
assert(not crew.account[drainage_survey_key])
commands.gsastorystart(crew, 'gsastorystart', 'hist-02', 'ordinary')
commands.gsadrainsite(crew)
commands.gsastory(crew, 'gsastory', 'hist-02')
assert(chat[#chat].message:find('Next west view for manhole_01: east offset -2.0 m, north offset 0.0 m, up offset 0.0 m.', 1, true), chat[#chat].message)
crew.x = -2
GSA._verify_capture_commit(crew,drainage_survey_key,crew,commands.gsadraincapture,GSA.drainage)
print('GSA_MTA_FOOT_CAPTURE_SNAPSHOT_PASS 2 8')
commands.gsadraincapture(crew)
do
    local before, saved = writes, crew.account[drainage_survey_key]
    crew.z = 1.2
    commands.gsastory(crew, 'gsastory', 'hist-02')
    assert(chat[#chat].recipient == crew and chat[#chat].message:find(
        'Next east view for manhole_01: east offset 4.0 m, north offset 0.0 m, up offset -1.2 m.', 1, true))
    assert(writes == before and crew.account[drainage_survey_key] == saved)
    crew.z = 0
    commands.gsadrainredact(crew)
    assert(chat[#chat].message:find('Upload your photos at the site anchor before privacy review',1,true))
    assert(writes==before and crew.account[drainage_survey_key]==saved)
    before, saved = writes, crew.account[drainage_survey_key]
    local before_unprotected=#chat
    commands.gsadraindeliver(crew)
    assert(#chat==before_unprotected+1 and chat[#chat].message:find('Upload your photos at the site anchor',1,true))
    assert(writes==before and crew.account[drainage_survey_key]==saved)
    crew.x=-4
    commands.gsadrainoffload(crew)
    assert(chat[#chat].message:find('Upload point (site anchor)',1,true) and writes==before)
    crew.dimension=7
    offload(crew)
    assert(chat[#chat].message:find('Return to the dimension and interior',1,true) and writes==before)
    crew.dimension=0
    crew.x=-2
    fail_write=true
    offload(crew)
    assert(chat[#chat].message:find('Offload save not verified',1,true) and crew.account[drainage_survey_key]==saved)
    fail_write=false
    verify_offload_commit_failure(crew,drainage_survey_key,offload)
    offload(crew)
    assert(chat[#chat].message:find('Protected 1 photos',1,true))
    verify_idempotent_offload_snapshot(crew,drainage_survey_key,offload)
    do
        local unreviewed=crew.account[drainage_survey_key]
        local raw=GSA.codec.decode(unreviewed)
        local corrupt=GSA.codec.decode(unreviewed)
        corrupt.protection.digest=string.rep('0',64)
        local clone={account={[key]=settled,[drainage_key]=crew.account[drainage_key],
            [drainage_survey_key]=GSA.codec.encode(corrupt)}}
        local broken=clone.account[drainage_survey_key]
        local before_mask=writes
        commands.gsadrainredact(clone)
        assert(chat[#chat].message:find('Protected photos could not be verified',1,true)
            and writes==before_mask and clone.account[drainage_survey_key]==broken)
        fail_write=true
        commands.gsadrainredact(crew)
        fail_write=false
        assert(chat[#chat].message:find('Privacy review save failed',1,true)
            and crew.account[drainage_survey_key]==unreviewed)
        verify_mask_commit_failure(crew,drainage_survey_key,commands.gsadrainredact,'Privacy review save failed')
        commands.gsadrainredact(crew)
        local reviewed=GSA.codec.decode(crew.account[drainage_survey_key])
        assert(reviewed.redacted_through==1 and GSA.codec.encode(reviewed.protection)==GSA.codec.encode(raw.protection))
        GSA._verify_reset_commit(crew,drainage_survey_key,commands.gsadrainreset)
        GSA._verify_site_commit(crew,drainage_survey_key,commands.gsadrainsite)
    end
    before, saved = writes, crew.account[drainage_survey_key]
    offload(crew)
    assert(chat[#chat].message:find('already protected',1,true) and writes==before)
    local before_protected=#chat
    commands.gsadraindeliver(crew)
    assert(#chat==before_protected+4 and chat[before_protected+1].recipient==crew
        and chat[before_protected+1].message=="[GSA Story] Inspector Bia: QC audit rejected the HIST-02 batch; check RMSE, coverage, or privacy redaction before resubmitting.")
    assert(chat[#chat - 2].message:find('at least 11 of the 12 drains', 1, true))
    assert(chat[#chat - 1].recipient==crew and chat[#chat - 1].message=="[GSA Story] Engineer Arnaldo: Rework HIST-02: keep prior custody intact and recapture only the gapped segments.")
    assert(chat[#chat].recipient == crew and chat[#chat].message:find('Next east view for manhole_01', 1, true))
    local first=#chat
    commands.gsadraindeliver(crew,'gsadraindeliver','pt')
    assert(#chat==first+4 and chat[#chat-1].recipient==crew
        and chat[#chat-1].message=="[GSA Story] Engenheiro Arnaldo: Retrabalho HIST-02: preserve o lote anterior e capture somente os trechos com lacuna."
        and chat[#chat].message:find('Next east view for manhole_01', 1, true))
    assert(writes==before and crew.account[drainage_survey_key]==saved)
    do
        local review=GSA.drainage_story_custody.review
        GSA.drainage_story_custody.review=function(...)
            local protected,reason=review(...)
            assert(protected and protected.pending_count==0)
            protected.pending_count=1
            return protected,reason
        end
        first=#chat
        commands.gsadraindeliver(crew,'gsadraindeliver','pt')
        GSA.drainage_story_custody.review=review
        assert(#chat>first)
        for i=first+1,#chat do
            assert(chat[i].recipient==crew and not chat[i].message:find('Retrabalho HIST-02',1,true))
        end
        assert(writes==before and crew.account[drainage_survey_key]==saved)
    end
    crew.dimension = 7
    commands.gsadraindeliver(crew)
    assert(chat[#chat].message:find('Return to the dimension and interior', 1, true))
    assert(writes == before and crew.account[drainage_survey_key] == saved)
    crew.dimension = 0
end
print('GSA_MTA_HIST02_PROTECTED_MASK_PASS')
print('GSA_MTA_HIST02_NEXT_STATION_GUIDE_PASS')
crew.x = 2
commands.gsadraincapture(crew)
assert(chat[#chat].message:find('Rain is starting', 1, true))

crew.x, crew.vx = 13, 0.1
for _ = 1, 6 do commands.gsadraincapture(crew) end
assert(chat[#chat].message:find('Rain blurred', 1, true))
do
    -- This clone retains reviewed and pending observations; toggling exposure
    -- must not change previous shutter settings or the protected prefix.
    local clone={account=GSA.codec.decode(GSA.codec.encode(crew.account))}
    local account=clone.account
    local prior=account[drainage_survey_key]
    local original=GSA.codec.decode(prior)
    assert(original.exposure=='standard' and original.protection and #original.exposures>original.redacted_through)
    local count=writes
    local function ask(setting) commands.gsadrainexposure(clone,'gsadrainexposure',setting) end
    local function failed() return chat[#chat].message:find('could not be saved',1,true) end
    ask('invalid')
    assert(chat[#chat].message:find('Usage:',1,true) and account[drainage_survey_key]==prior and writes==count)
    false_ack={account=account,key=drainage_survey_key}
    ask('short')
    false_ack=nil
    assert(failed() and account[drainage_survey_key]==prior and writes==count,
        'false exposure acknowledgement: '..chat[#chat].message)
    local pending=GSA.codec.decode(prior)
    pending.exposures[#pending.exposures+1]=GSA.codec.decode(GSA.codec.encode(pending.exposures[#pending.exposures]))
    local newer=GSA.codec.encode(pending)
    conflict={account=account,key=drainage_survey_key,reads=0,replacement=newer}
    ask('short')
    conflict=nil
    assert(failed() and account[drainage_survey_key]==newer and writes==count)
    account[drainage_survey_key]=prior
    local other={}
    local read=getAccountData
    for transition=1,2 do
        local reads=0
        getAccountData=function(a,k)
            local value=read(a,k)
            if a==account and k==drainage_survey_key then
                reads=reads+1
                if reads==transition then clone.account=other end
            end
            return value
        end
        ask('short')
        getAccountData=read
        assert(failed() and account[drainage_survey_key]==prior and next(other)==nil and writes==count)
        clone.account=account
    end
    -- A no-op may report the current setting only for the same snapshot.
    local reads=0
    getAccountData=function(a,k)
        local value=read(a,k)
        if a==account and k==drainage_survey_key then
            reads=reads+1
            if reads==1 then clone.account=other end
        end
        return value
    end
    ask('standard')
    getAccountData=read
    assert(failed() and account[drainage_survey_key]==prior and next(other)==nil and writes==count)
    clone.account=account
    ask('short')
    local updated=GSA.codec.decode(account[drainage_survey_key])
    assert(chat[#chat].message:find('Camera exposure set to short',1,true) and updated.exposure=='short' and writes==count+1)
    updated.exposure='standard'
    assert(GSA.codec.encode(updated)==prior)
    ask('short')
    assert(chat[#chat].message:find('already set to short',1,true) and writes==count+1)
    ask('standard')
    assert(chat[#chat].message:find('Camera exposure set to standard',1,true) and account[drainage_survey_key]==prior and writes==count+2)
    assert(crew.account[drainage_survey_key]==prior)
end
print('GSA_MTA_HIST02_EXPOSURE_SNAPSHOT_PASS 9')
fail_write = true
commands.gsadrainexposure(crew, 'gsadrainexposure', 'short')
assert(chat[#chat].message:find('could not be saved', 1, true))
fail_write = false
commands.gsadrainexposure(crew, 'gsadrainexposure', 'short')
for index = 2, 11 do
    crew.x = (index - 1) * 15 - 2
    commands.gsadraincapture(crew)
    crew.x = (index - 1) * 15 + 2
    commands.gsadraincapture(crew)
end
do
local before_pending_mask=crew.account[drainage_survey_key]
commands.gsadrainredact(crew)
assert(crew.account[drainage_survey_key]==before_pending_mask
    and chat[#chat].message:find('protected views already reviewed',1,true))
end
commands.gsadrainoffload(crew)
assert(chat[#chat].message:find('Upload point (site anchor)',1,true))
offload(crew)
assert(chat[#chat].message:find('Protected 28 photos',1,true))
assert(GSA.codec.decode(crew.account[drainage_survey_key]).redacted_through==1)
commands.gsadrainredact(crew)
local before_rain_rejection, saved_rain_log = writes, crew.account[drainage_survey_key]
local invalid_before = #chat
commands.gsadraindeliver(crew, 'gsadraindeliver', 'es')
assert(#chat == invalid_before + 1 and chat[#chat].message:find('Usage: /gsadraindeliver [en|pt]', 1, true))
assert(writes == before_rain_rejection and crew.account[drainage_survey_key] == saved_rain_log)
commands.gsadraindeliver(crew, 'gsadraindeliver', 'pt')
assert(chat[#chat-3].recipient==crew and chat[#chat-3].message=="[GSA Story] Inspetora Bia: Auditoria do CQ reprovou o lote de HIST-02; verifique RMSE, cobertura ou privacidade antes do reenvio.")
assert(chat[#chat - 2].recipient == crew and chat[#chat - 2].message == drainageVoice(4, 'pt'))
assert(chat[#chat - 1].recipient == crew and chat[#chat - 1].message:find('At least 80%% of views'))
assert(chat[#chat].recipient == crew and chat[#chat].message:find(
    '22/28 usable views. Capture at least 2 more usable views', 1, true))
assert(writes == before_rain_rejection and crew.account[drainage_survey_key] == saved_rain_log
    and P.restore(crew.account[drainage_key]).state == 'active')

do
    local copy={x=152,account={[key]=settled,[drainage_key]=crew.account[drainage_key],
        [drainage_survey_key]=saved_rain_log}}
    commands.gsadraincapture(copy)
    local raw=copy.account[drainage_survey_key]
    local progress=copy.account[drainage_key]
    local previous=writes
    commands.gsadrainreview(copy,'gsadrainreview','all')
    assert(chat[#chat].recipient==copy and chat[#chat].message:find('22/28 selected views usable (78.6%)',1,true))
    commands.gsadrainreview(copy,'gsadrainreview','prune-rejected')
    assert(chat[#chat].recipient==copy and chat[#chat].message:find('22/22 selected views usable (100.0%)',1,true)
        and chat[#chat].message:find('28 protected, 1 pending',1,true))
    commands.gsadrainreview(copy,'gsadrainreview','all')
    assert(chat[#chat].message:find('22/28 selected views usable (78.6%)',1,true))
    assert(writes==previous and copy.account[drainage_survey_key]==raw and copy.account[drainage_key]==progress)
    local unmasked=GSA.codec.decode(raw); unmasked.redacted_through=0
    copy.account[drainage_survey_key]=GSA.codec.encode(unmasked)
    commands.gsadraindeliver(copy,'gsadraindeliver','en','prune-rejected')
    assert(chat[#chat].message:find('Review the current thumbnails',1,true))
    assert(writes==previous and copy.account[drainage_key]==progress)
    copy.account[drainage_survey_key]=raw
    fail_write=true
    commands.gsadraindeliver(copy,'gsadraindeliver','en','prune-rejected')
    assert(chat[#chat].message:find('Delivery save failed',1,true) and copy.account[drainage_key]==progress)
    fail_write=false
    commands.gsadraindeliver(copy,'gsadraindeliver','en','prune-rejected')
    assert(chat[#chat].message:find('HIST-03 unlocked',1,true))
    local save=copy.account[drainage_key]
    assert(P.view(P.restore(save)).story_coords==400 and copy.account[drainage_survey_key]==raw)
    commands.gsadraindeliver(copy,'gsadraindeliver','en','prune-rejected')
    assert(copy.account[drainage_key]==save and copy.account[drainage_survey_key]==raw)
    assert(crew.account[drainage_survey_key]==saved_rain_log and P.restore(crew.account[drainage_key]).state=='active')
end
print('GSA_MTA_HIST02_STORY_REVIEW_RECIPE_PASS 22 28')


do
    -- Same route and image rejection, with only dry motion blur.
    local dry = GSA.codec.decode(saved_rain_log)
    dry.variant, dry.weather_model, dry.protection = 'calm', nil, nil
    local calm_campaign = GSA.codec.decode(crew.account[drainage_key])
    calm_campaign.variant, calm_campaign.drainage_calendar = 'calm', nil
    for i, shot in ipairs(dry.exposures) do
        shot.wet_at_capture = nil
        if i >= 3 and i <= 8 then shot.velocity = {50, 0, 0} end
    end
    local copy = {x = 152, account = {
        [key] = settled, [drainage_key] = GSA.codec.encode(calm_campaign),
        [drainage_survey_key] = GSA.codec.encode(dry)
    }}
    offload(copy)
    local previous, before = #chat, writes
    commands.gsadraindeliver(copy, 'gsadraindeliver', 'pt')
    assert(#chat == previous + 3 and chat[previous+1].recipient==copy
        and chat[previous+1].message=="[GSA Story] Inspetora Bia: Auditoria do CQ reprovou o lote de HIST-02; verifique RMSE, cobertura ou privacidade antes do reenvio."
        and chat[#chat-1].message:find('At least 80%% of views'))
    assert(writes == before and chat[#chat].recipient == copy)
end

do
    local capped = {x = 152, vx = 1, account = {
        [key] = settled,
        [drainage_key] = crew.account[drainage_key],
        [drainage_survey_key] = saved_rain_log
    }}
    for _ = 29, GSA.drainage.capture_limit do commands.gsadraincapture(capped) end
    offload(capped)
    commands.gsadrainredact(capped)
    local before, saved = writes, capped.account[drainage_survey_key]
    commands.gsadraindeliver(capped)
    assert(chat[#chat].recipient == capped and chat[#chat].message:find('22/100 usable views', 1, true)
        and chat[#chat].message:find('Not enough capture slots left', 1, true)
        and chat[#chat].message:find('/gsadrainreset confirm clears all exposures', 1, true))
    assert(writes == before and capped.account[drainage_survey_key] == saved
        and crew.account[drainage_survey_key] == saved_rain_log)
end

crew = {account = crew.account, x = 152}
commands.gsadraincapture(crew)
local previous_protection=GSA.codec.decode(saved_rain_log).protection
assert(GSA.codec.decode(crew.account[drainage_survey_key]).protection.bytes==previous_protection.bytes)
commands.gsadraindeliver(crew)
assert(chat[#chat].message:find('1 photos still on the device',1,true))
offload(crew)
commands.gsadraindeliver(crew)
assert(chat[#chat].message:find('Review the current thumbnails', 1, true))
commands.gsadrainredact(crew)
commands.gsadraindeliver(crew)
assert(chat[#chat].recipient == crew and chat[#chat].message:find(
    '23/29 usable views. Capture at least 1 more usable view without further rejections.', 1, true))
commands.gsadraincapture(crew)
commands.gsadrainredact(crew)
offload(crew)
commands.gsadrainredact(crew)
GSA._verify_delivery_snapshot(crew,drainage_survey_key,drainage_key,commands.gsadraindeliver)
fail_write = true
local before_failed_commit_reply = #chat
commands.gsadraindeliver(crew, 'gsadraindeliver', 'pt')
assert(#chat == before_failed_commit_reply + 1 and chat[#chat].message:find('Delivery save failed', 1, true))
assert(P.restore(crew.account[drainage_key]).state == 'active')
fail_write = false
commands.gsadraindeliver(crew, 'gsadraindeliver', 'pt')
assert(chat[#chat - 1].recipient == crew and chat[#chat - 1].message == drainageVoice(5, 'pt'))
assert(chat[#chat].message:find('HIST-03 unlocked', 1, true))
drainageOriginalBrief(crew, 'en', 'completed')
drainageOriginalBrief(crew, 'pt', 'completed')
print('GSA_MTA_HIST02_ORIGINAL_VOICES_PASS 5 2')
print('GSA_MTA_DRAINAGE_LIVE_FAILURE_VOICE_PASS 2')
print('GSA_MTA_DRAINAGE_LIVE_REWORK_VOICE_PASS 2')
local drainage_save = crew.account[drainage_key]
local drainage_reward = P.view(P.restore(drainage_save))
assert(drainage_reward.story_coords == 400 and drainage_reward.unlocked[1] == 'HIST-03'
    and drainage_reward.vehicle_unlocks[1] == 'bicycle')
commands.gsadraindeliver(crew)
assert(crew.account[drainage_key] == drainage_save and crew.account[key] == settled
    and crew.account[survey_key] == facade_log)
print('GSA_MTA_HIST02_STORY_OFFLOAD_PASS')
print('PASS MTA HIST-02 route: rain failure, shorter exposure, recollection, reconnect and one-time unlocks')

local shop_key = 'gsa.story.bicycle.v1'
local training_balance = crew.account['gsa.fleet.v1']
local before = Shop.inspect(crew)
assert(before.eligible and not before.owned and before.balance == 1050 and before.price == 398)
assert(Shop.buy(crew, 'scooter') == 'locked')
assert(Story.start(crew, 'ordinary', 'HIST-03') == 'bicycle_required')
assert(Story.start(another, 'ordinary', 'HIST-03') == 'invalid_save')
fail_write = true
assert(Shop.buy(crew) == 'save_failed' and not crew.account[shop_key] and Shop.inspect(crew).balance == 1050)
fail_write = false
do
    local person,field=crew,shop_key
    local prior,written=person.account,writes
    local competing=GSA.codec.encode({schema_version=1,platform='bicycle',paid_coords=400})
    conflict={account=prior,key=field,reads=0,replacement=competing}
    assert(Shop.buy(person,'bicycle')=='save_failed' and prior[field]==competing and writes==written)
    conflict=nil
    prior[field]=nil
    false_ack={account=prior,key=field}
    assert(Shop.buy(person,'bicycle')=='save_failed' and prior[field]==nil and writes==written)
    false_ack=nil
    local other={}
    local read=getAccountData
    getAccountData=function(account,key)
        local value=read(account,key)
        if account==prior and key==field then person.account=other end
        return value
    end
    assert(Shop.buy(person,'bicycle')=='login_required' and person.account==other and prior[field]==nil
        and next(other)==nil and writes==written)
    getAccountData=read
    person.account=prior
end
commands.gsastorybuy(crew, 'gsastorybuy', 'bicycle', '0')
assert(chat[#chat].message:find('purchased for 398 Coords', 1, true))
local receipt = crew.account[shop_key]
local buyer = {account = crew.account}
assert(Shop.inspect(buyer).owned and Shop.inspect(buyer).balance == 652)
assert(Shop.buy(buyer) == 'owned' and buyer.account[shop_key] == receipt)
assert(buyer.account['gsa.fleet.v1'] == training_balance and buyer.account[key] == settled
    and buyer.account[drainage_key] == drainage_save)
buyer.account[shop_key] = '{"schema_version":1,"platform":"bicycle","paid_coords":1}'
assert(Shop.buy(buyer) == 'invalid_receipt' and not Shop.inspect(buyer))
print('PASS campaign bike shop: gate, original discount, failed-write retry, durable ownership and single debit')

buyer.account[shop_key] = receipt
local handlers, vehicles = {}, {}
local cancelled, spawn_failed, dimension_failed
root, resourceRoot = {}, {}
function addEventHandler(name, element, handler)
    handlers[element] = handlers[element] or {}
    handlers[element][name] = handler
    return true
end
function isElement(element) return type(element) == 'table' and not element.destroyed end
function isPedOnGround(element) return not element.airborne end
function createVehicle(model, x, y, z)
    if spawn_failed then return false end
    local vehicle = {model = model, x = x, y = y, z = z}
    vehicles[#vehicles + 1] = vehicle
    return vehicle
end
function setElementDimension(vehicle, dimension)
    if dimension_failed then return false end
    vehicle.dimension = dimension
    return true
end
function destroyElement(element) element.destroyed = true; return true end
function cancelEvent() cancelled = true end
function getVehicleOccupant(vehicle, seat) if seat == 0 then return vehicle.driver end end

dofile(resource .. '/server/story_vehicles.lua')
dofile(resource .. '/server/sidewalk.lua')
dofile(resource .. '/server/signs.lua')
local deploy = commands.gsastorybike
deploy(guest)
deploy({account = {}})
buyer.interior = 1
deploy(buyer)
buyer.interior, buyer.airborne = 0, true
deploy(buyer)
assert(#vehicles == 0)
buyer.airborne, buyer.x, buyer.dimension = false, 40, 7
deploy(buyer)
local bike = vehicles[1]
assert(bike.model == 481 and bike.x == 42 and bike.dimension == 7 and isElement(bike))

local enter = handlers[bike].onVehicleStartEnter
cancelled = false
enter(player)
assert(cancelled)
cancelled = false
enter(buyer)
assert(not cancelled)
local actual_account = buyer.account
buyer.account = player.account
enter(buyer)
assert(cancelled)
buyer.account = actual_account

spawn_failed = true
deploy(buyer)
assert(#vehicles == 1 and isElement(bike))
spawn_failed, dimension_failed = false, true
deploy(buyer)
assert(isElement(bike) and vehicles[2].destroyed)
dimension_failed = false
deploy(buyer)
assert(bike.destroyed and isElement(vehicles[3]))
source = buyer
handlers[root].onPlayerLogout()
source = nil
assert(vehicles[3].destroyed and buyer.account[shop_key] == receipt)

local rider = {account = buyer.account}
deploy(rider)
assert(isElement(vehicles[4]) and Shop.inspect(rider).balance == 652)
handlers[resourceRoot].onResourceStop()
assert(vehicles[4].destroyed and rider.account[shop_key] == receipt)
print('PASS campaign bicycle deployment: owner and dimension, failed spawn, recall, logout and restart')

local hist03_key, sidewalk_key = 'gsa.story.hist03.v1', 'gsa.story.hist03.survey.v1'
local function offloadSidewalk(player,bike)
    local anchor=GSA.codec.decode(player.account[sidewalk_key]).anchor
    local target=bike or player
    local x,y,z=target.x,target.y,target.z
    target.x,target.y,target.z=anchor[1],anchor[2],anchor[3]
    commands.gsasidewalkoffload(player)
    target.x,target.y,target.z=x,y,z
end


local voice_file = assert(io.open(resource .. '/../../tests/fixtures/hist03-original-voices.json', 'rb'))
local hist03_voices = GSA.codec.decode(voice_file:read('*a'))
voice_file:close()
assert(hist03_voices.mission_id == 'HIST-03' and hist03_voices.scope == 'original_dialogue_only')
assert(hist03_voices.source.original_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(#hist03_voices.beats == 5)
local speaker_names = {
    inspetora_bia = {en = 'Inspector Bia', pt = 'Inspetora Bia'},
    dona_clara = {en = 'Dona Clara', pt = 'Dona Clara'},
    eng_arnaldo = {en = 'Engineer Arnaldo', pt = 'Engenheiro Arnaldo'}
}
local function originalSidewalkBrief(player_arg, language, gate)
    local first, before, account_before = #chat, writes, GSA.codec.encode(player_arg.account)
    commands.gsastory(player_arg, 'gsastory', 'hist-03', 'brief', language)
    if gate == 'available' or gate == 'completed' then
        local complete = gate == 'completed'
        local lang = language and language:lower() or 'en'
        assert(#chat == first + (complete and 7 or 5))
        local expected_header = lang == 'pt'
            and 'Calçada acessível: falas originais do contrato da universidade.'
            or 'Accessible sidewalk: original dialogue from the University contract.'
        assert(chat[first + 1].message == '[GSA Story] ' .. expected_header)
        for i, beat in ipairs(hist03_voices.beats) do
            assert(beat.previewable == (i <= 4))
            if complete or beat.previewable then
                local locale = lang == 'pt' and 'pt-BR' or 'en-US'
                assert(chat[first + i + 1].message == '[GSA Story] ' .. speaker_names[beat.speaker_id][lang]
                    .. ': ' .. beat.text[locale])
            end
        end
        if complete then assert(chat[#chat].message:find('/gsastoryshop', 1, true)) end
    else
        assert(#chat == first + 1 and chat[#chat].message:find(gate, 1, true))
    end
    for i = first + 1, #chat do
        assert(chat[i].recipient == player_arg and #chat[i].message < 200)
    end
    assert(writes == before and GSA.codec.encode(player_arg.account) == account_before)
end
local locked_player = {account = {}}
local before_brief = #chat
local before_brief_writes = writes
assert(Story.start(locked_player, 'ordinary', 'HIST-03') == 'mission_locked')
commands.gsastory(locked_player, 'gsastory', 'hist-03')
assert(#chat == before_brief + 1 and chat[#chat].recipient == locked_player
    and chat[#chat].message:find('Deliver HIST-02', 1, true))
assert(commands.gsasidewalkmeasure, 'missing sidewalk measurement command')
commands.gsasidewalkmeasure(locked_player, 'gsasidewalkmeasure', '1')
assert(chat[#chat].recipient == locked_player and chat[#chat].message:find('Deliver HIST-02', 1, true))
commands.gsastory(rider, 'gsastory', 'hist-03')
assert(#chat == before_brief + 4 and chat[#chat - 1].recipient == rider
    and chat[#chat - 1].message:find('/gsastorystart hist-03 [ordinary|calm]', 1, true)
    and chat[#chat].recipient == rider and chat[#chat].message:find('university', 1, true)
    and chat[#chat].message:find('independent checkpoints', 1, true))
assert(writes == before_brief_writes and rider.account[hist03_key] == nil and rider.account[sidewalk_key] == nil)

local no_player_voice_count = #chat
commands.gsastory(false, 'gsastory', 'hist-03', 'brief', 'en')
assert(#chat == no_player_voice_count)
originalSidewalkBrief(locked_player, 'pt', 'Deliver HIST-02')
originalSidewalkBrief(guest, 'en', 'Log in to save campaign progress.')
originalSidewalkBrief(rider, nil, 'available')
originalSidewalkBrief(rider, 'PT', 'available')
originalSidewalkBrief(rider, 'es', 'Usage: /gsastory hist-03 brief [en|pt]')
commands.gsastorystart(rider, 'gsastorystart', 'hist-03', 'calm')
assert(Story.load(rider, 'HIST-03').variant == 'calm')
commands.gsasidewalksite(rider)
commands.gsastory(rider, 'gsastory', 'hist-03')
assert(chat[#chat].message:find('Sidewalk segment 01 pass 1: east offset 23.0', 1, true))
originalSidewalkBrief(rider, 'pt', 'available')
local function preview(segment, expected)
    local before, saved, before_chat = writes, rider.account[sidewalk_key], #chat
    commands.gsasidewalkmeasure(rider, 'gsasidewalkmeasure', segment)
    assert(#chat == before_chat + 1 and chat[#chat].recipient == rider
        and chat[#chat].message:find(expected, 1, true), chat[#chat].message)
    assert(writes == before and rider.account[sidewalk_key] == saved)
end
preview('9', 'Usage: /gsasidewalkmeasure <1-8>')
preview('1', 'Sidewalk segment 01 pass 1: east offset 23.0 m, north offset 0.0 m. /gsasidewalkcapture')
commands.gsasidewalkcapture(rider)
assert(chat[#chat].message:find('Ride your purchased campaign bicycle', 1, true))
deploy(rider)
local survey_bike = vehicles[#vehicles]
survey_bike.driver = player
commands.gsasidewalkcapture(rider)
assert(#GSA.codec.decode(rider.account[sidewalk_key]).exposures == 0)
survey_bike.driver = rider
local riding_account = rider.account
rider.account = player.account
assert(not GSA.story_vehicles.riddenBy(rider, 'bicycle'))
rider.account = riding_account
-- The preview for a later segment must not navigate to the route's earliest gap.
survey_bike.x, survey_bike.y = 198, 2
GSA._verify_capture_commit(rider,sidewalk_key,survey_bike,commands.gsasidewalkcapture,GSA.sidewalk)
commands.gsasidewalkcapture(rider)
assert(chat[#chat].message:find('sidewalk_seg_08 pass 2 saved', 1, true))
survey_bike.x, survey_bike.y = 100, 2
commands.gsastory(rider, 'gsastory', 'hist-03')
assert(chat[#chat].message:find('Sidewalk segment 01 pass 1:', 1, true))
preview('8', 'Sidewalk segment 08 pass 1: east offset 98.0 m, north offset -2.0 m. /gsasidewalkcapture')
survey_bike.dimension = 1
preview('8', 'Return to the dimension and interior')
assert(not chat[#chat].message:find('offset', 1, true))
survey_bike.dimension = 0
survey_bike.x, survey_bike.y, survey_bike.vx = 198, 0, 1
commands.gsasidewalkcapture(rider)
assert(chat[#chat].message:find('Motion blurred', 1, true))
preview('8', 'Sidewalk segment 08 pass 1: east offset 0.0 m, north offset 0.0 m. /gsasidewalkcapture')
assert(not chat[#chat].message:find('clear width', 1, true) and not chat[#chat].message:find('checkpoint', 1, true))
survey_bike.vx = 0
commands.gsasidewalkcapture(rider)
assert(chat[#chat].message:find('sidewalk_seg_08 pass 1 saved', 1, true))
preview('8', 'Synthetic preview 08 (provisional, 0/2 controls)')
print('PASS HIST-03 targeted segment recovery: private requested pass, blurred capture rejected, world guard and no writes')
for pass = 1, 2 do
    survey_bike.y = (pass - 1) * 2
    for index = 1, 8 do
        survey_bike.x = index * 25 - 2
        commands.gsasidewalkcapture(rider)
        assert(chat[#chat].message:find('saved.', 1, true))
        if pass == 1 and index == 1 then
            preview('1', 'Sidewalk segment 01 pass 2: east offset 0.0 m, north offset 2.0 m. /gsasidewalkcapture')
            survey_bike.y, survey_bike.vx = 2, 1
            commands.gsasidewalkcapture(rider)
            assert(chat[#chat].message:find('Motion blurred', 1, true))
            survey_bike.x, survey_bike.y, survey_bike.vx = 13, 1, 0
            local before,saved=writes,rider.account[sidewalk_key]
            commands.gsasidewalkredact(rider)
            assert(chat[#chat].message:find('Upload your photos at the site anchor before privacy review',1,true)
                and writes==before and rider.account[sidewalk_key]==saved)
            local before_unprotected=#chat
            commands.gsasidewalkdeliver(rider)
            assert(#chat==before_unprotected+1 and chat[#chat].message:find('Upload your photos at the site anchor',1,true) and writes==before)
            commands.gsasidewalkoffload(rider)
            assert(chat[#chat].message:find('Upload point (site anchor)',1,true) and writes==before)
            fail_write=true
            offloadSidewalk(rider,survey_bike)
            assert(chat[#chat].message:find('Offload save not verified',1,true) and rider.account[sidewalk_key]==saved)
            fail_write=false
            verify_offload_commit_failure(rider,sidewalk_key,function(person) offloadSidewalk(person,survey_bike) end)
            offloadSidewalk(rider,survey_bike)
            assert(chat[#chat].message:find('Protected ',1,true))
            verify_idempotent_offload_snapshot(rider,sidewalk_key,function(person) offloadSidewalk(person,survey_bike) end)
            do
                local unreviewed=rider.account[sidewalk_key]
                local raw=GSA.codec.decode(unreviewed)
                local broken=GSA.codec.decode(unreviewed)
                broken.protection.digest=string.rep('0',64)
                local corrupt={account={[key]=settled,[drainage_key]=rider.account[drainage_key],
                    [hist03_key]=rider.account[hist03_key],[sidewalk_key]=GSA.codec.encode(broken)}}
                local bad=corrupt.account[sidewalk_key]
                local before_mask=writes
                commands.gsasidewalkredact(corrupt)
                assert(chat[#chat].message:find('Protected photos could not be verified',1,true)
                    and writes==before_mask and corrupt.account[sidewalk_key]==bad)
                fail_write=true
                commands.gsasidewalkredact(rider)
                fail_write=false
                assert(chat[#chat].message:find('Review save failed',1,true) and rider.account[sidewalk_key]==unreviewed)
                verify_mask_commit_failure(rider,sidewalk_key,commands.gsasidewalkredact,'Review save failed')
                commands.gsasidewalkredact(rider)
                local reviewed=GSA.codec.decode(rider.account[sidewalk_key])
                assert(reviewed.redacted_through==#raw.exposures and GSA.codec.encode(reviewed.protection)==GSA.codec.encode(raw.protection))
                GSA._verify_reset_commit(rider,sidewalk_key,commands.gsasidewalkreset)
                GSA._verify_site_commit(rider,sidewalk_key,commands.gsasidewalksite)
            end
            before,saved=writes,rider.account[sidewalk_key]
            offloadSidewalk(rider,survey_bike)
            assert(chat[#chat].message:find('already protected',1,true) and writes==before)
            local before_chat=#chat
            commands.gsasidewalkdeliver(rider)
            assert(#chat == before_chat + 4 and chat[before_chat+1].recipient==rider
                and chat[before_chat+1].message=="[GSA Story] Inspector Bia: QC audit rejected the HIST-03 batch; check RMSE, coverage, or privacy redaction before resubmitting."
                and chat[before_chat+2].recipient==rider
                and chat[before_chat+2].message:find('Capture both passes', 1, true)
                and chat[#chat - 1].recipient == rider
                and chat[#chat - 1].message=="[GSA Story] Engineer Arnaldo: Rework HIST-03: keep prior custody intact and recapture only the gapped segments."
                and chat[#chat].recipient == rider
                and chat[#chat].message:find('Sidewalk segment 01 pass 2: east offset 10.0 m, north offset 1.0 m. /gsasidewalkcapture', 1, true))
            do
                local review=GSA.sidewalk_story_custody.review
                GSA.sidewalk_story_custody.review=function(...)
                    local protected,reason=review(...)
                    assert(protected and protected.pending_count==0)
                    protected.pending_count=1
                    return protected,reason
                end
                local first=#chat
                commands.gsasidewalkdeliver(rider)
                GSA.sidewalk_story_custody.review=review
                assert(#chat>first)
                for i=first+1,#chat do
                    assert(chat[i].recipient==rider and not chat[i].message:find('Rework HIST-03',1,true))
                end
                assert(writes==before and rider.account[sidewalk_key]==saved)
            end
            survey_bike.dimension = 1
            before_chat = #chat
            commands.gsasidewalkdeliver(rider)
            assert(#chat == before_chat + 1 and chat[#chat].recipient == rider
                and chat[#chat].message:find('Return to the dimension and interior', 1, true))
            assert(writes == before and rider.account[sidewalk_key] == saved and Shop.inspect(rider).balance == 652)
            survey_bike.dimension, survey_bike.y = 0, 0
        end
    end
end
preview('1', 'provisional, 0/2 controls')
preview('1', 'clear width 2.38 m; curb height 0.21 m. Not a QC result.')
do
    local field=rider.account[sidewalk_key]
    local before_mask=writes
    commands.gsasidewalkredact(rider)
    assert(chat[#chat].message:find('Current protected images already reviewed',1,true)
        and writes==before_mask and rider.account[sidewalk_key]==field)
end
offloadSidewalk(rider,survey_bike)
commands.gsasidewalkredact(rider)
local diagnostic_writes = writes
local prior_sidewalk = rider.account[sidewalk_key]
commands.gsasidewalkdeliver(rider)
assert(chat[#chat-3].recipient==rider and chat[#chat-3].message=="[GSA Story] Inspector Bia: QC audit rejected the HIST-03 batch; check RMSE, coverage, or privacy redaction before resubmitting.")
assert(chat[#chat - 2].recipient == rider and chat[#chat - 2].message:find('Independent relative checks failed', 1, true)
    and chat[#chat - 1].recipient == rider
    and chat[#chat - 1].message:find('horizontal width RMSE 0.480 m; signed curb height RMSE 0.100 m', 1, true)
    and chat[#chat].recipient == rider
    and chat[#chat].message:find('Published control pass 1: east offset -200.0 m, north offset -2.0 m. /gsasidewalkcapture', 1, true))
assert(P.restore(rider.account[hist03_key]).state == 'active')
assert(writes == diagnostic_writes and rider.account[sidewalk_key] == prior_sidewalk)
print('GSA_MTA_HIST03_RELATIVE_COMPONENTS_PASS')
originalSidewalkBrief(rider, 'en', 'available')
survey_bike.x, survey_bike.y = -2, 0
commands.gsasidewalkcapture(rider)
survey_bike.y = 2
commands.gsasidewalkcapture(rider)
preview('1', 'adjusted, 2/2 controls')
preview('1', 'clear width 1.90 m; curb height 0.11 m. Not a QC result.')
local pending_before=writes
local protected_raw=GSA.codec.decode(rider.account[sidewalk_key]).protection.bytes
commands.gsasidewalkdeliver(rider)
assert(chat[#chat-1].message:find('2 photos still on the device',1,true))
assert(writes==pending_before and GSA.codec.decode(rider.account[sidewalk_key]).protection.bytes==protected_raw)
offloadSidewalk(rider,survey_bike)
commands.gsasidewalkdeliver(rider)
assert(chat[#chat].message:find('Review the current images', 1, true))
commands.gsasidewalkredact(rider)
print('GSA_MTA_HIST03_PROTECTED_MASK_PASS')
print('GSA_MTA_HIST03_STORY_OFFLOAD_PASS')
do
    local person={account=GSA.codec.decode(GSA.codec.encode(rider.account)),dimension=0,interior=0}
    local W,C=GSA.sidewalk,GSA.sidewalk_story_custody
    local field=GSA.codec.decode(person.account[sidewalk_key])
    local digest=function(bytes)return hash('sha256',bytes) end
    local original=assert(C.review(field,field.protection,digest))
    local good=original.report
    assert(good.usable_images>0 and good.control_count==2 and good.feature_count==8)
    for i=1,8 do
        local a=field.anchor
        local frame=assert(W.capture(field,{a[1]+23,a[2],a[3]},{50,0,0}))
        assert(not frame.pixel)
    end
    -- Protected receipt stays unchanged until explicit protected offload.
    local old=C.review(field,field.protection,digest,true)
    assert(old.pending_count==8 and old.report.usable_images==good.usable_images)
    field.protection=assert(C.seal(field,digest))
    local raw=GSA.codec.encode(field)
    person.account[sidewalk_key]=raw
    local all=assert(C.review(field,field.protection,digest))
    local pruned=assert(C.review(field,field.protection,digest,true))
    assert(all.report.valid_image_fraction<0.80 and pruned.report.valid_image_fraction==1
        and pruned.report.feature_count==good.feature_count and pruned.report.control_count==good.control_count
        and pruned.report.relative_rmse_m==good.relative_rmse_m and pruned.report.usable_images==good.usable_images
        and pruned.pruned_count==all.report.images-all.report.usable_images)
    local before,campaign=writes,person.account[hist03_key]
    commands.gsasidewalkreview(person,'gsasidewalkreview','all')
    assert(chat[#chat].message:find(('%d/%d usable survey images'):format(all.report.usable_images,all.report.images),1,true))
    commands.gsasidewalkreview(person,'gsasidewalkreview','prune-rejected')
    assert(chat[#chat].message:find(('%d/%d usable survey images'):format(pruned.report.usable_images,pruned.report.images),1,true))
    assert(person.account[sidewalk_key]==raw and person.account[hist03_key]==campaign and writes==before)
    commands.gsasidewalkdeliver(person)
    assert(chat[#chat].message:find('80% of survey images',1,true)
        and person.account[sidewalk_key]==raw and person.account[hist03_key]==campaign and writes==before)
    commands.gsasidewalkdeliver(person,'gsasidewalkdeliver','prune-rejected','extra')
    assert(chat[#chat].message:find('80% of survey images',1,true) and person.account[hist03_key]==campaign)
    commands.gsasidewalkdeliver(person,'gsasidewalkdeliver','prune-rejected')
    -- No new valid images since the previous mask: all existing valid
    -- thumbnail indices remain reviewed; rejected synthetic frames have no pixels.
    assert(chat[#chat].message:find('HIST-04 unlocked',1,true) and person.account[sidewalk_key]==raw)
    local paid=person.account[hist03_key]
    local reward=P.view(P.restore(paid))
    assert(reward.story_coords==700 and reward.story_xp==125 and reward.story_reputation==2)
    commands.gsasidewalkdeliver(person,'gsasidewalkdeliver','prune-rejected')
    assert(person.account[hist03_key]==paid and person.account[sidewalk_key]==raw)
    local rejected=W.new({0,0,0},0,0)
    assert(not assert(W.capture(rejected,{23,0,0},{50,0,0})).pixel)
    rejected.protection=assert(C.seal(rejected,digest))
    local failed=assert(C.review(rejected,rejected.protection,digest,true))
    assert(failed.report.images==1 and failed.report.usable_images==0 and failed.pruned_count==0
        and failed.report.valid_image_fraction==0)
    print('GSA_MTA_HIST03_EXPLICIT_PRUNE_PASS 8')
end



source = rider
handlers[root].onPlayerQuit()
source = nil
assert(survey_bike.destroyed)
local returned = {account = rider.account}
GSA._verify_delivery_snapshot(returned,sidewalk_key,hist03_key,commands.gsasidewalkdeliver)
fail_write = true
commands.gsasidewalkdeliver(returned)
assert(chat[#chat].message:find('Delivery save failed', 1, true))
assert(Shop.inspect(returned).balance == 652 and Shop.buy(returned, 'scooter') == 'locked')
originalSidewalkBrief(returned, 'pt', 'available')
fail_write = false
commands.gsasidewalkdeliver(returned)
assert(chat[#chat].message:find('HIST-04 unlocked', 1, true))
local sidewalk_save = returned.account[hist03_key]
local sidewalk_reward = P.view(P.restore(sidewalk_save))
assert(sidewalk_reward.story_coords == 700 and sidewalk_reward.story_xp == 125
    and sidewalk_reward.story_reputation == 2 and sidewalk_reward.unlocked[1] == 'HIST-04'
    and sidewalk_reward.vehicle_unlocks[1] == 'scooter')
assert(Shop.inspect(returned).balance == 1352)

originalSidewalkBrief(returned, 'en', 'completed')
originalSidewalkBrief(returned, 'pt', 'completed')
print('GSA_MTA_HIST03_ORIGINAL_VOICES_PASS 10')
print('GSA_MTA_SIDEWALK_LIVE_FAILURE_VOICE_PASS')
print('GSA_MTA_SIDEWALK_LIVE_REWORK_VOICE_PASS')
commands.gsasidewalkmeasure(returned, 'gsasidewalkmeasure', '1')
assert(chat[#chat].recipient == returned and chat[#chat].message:find('has already been delivered', 1, true))
commands.gsasidewalkdeliver(returned)
assert(returned.account[hist03_key] == sidewalk_save and returned.account[shop_key] == receipt
    and returned.account[drainage_key] == drainage_save and returned.account[key] == settled
    and returned.account['gsa.fleet.v1'] == training_balance and Shop.inspect(returned).balance == 1352)
print('PASS HIST-03 ride: bicycle gate, failed QC, local adjustment, reconnect and durable scooter eligibility')

local scooter_key = 'gsa.story.scooter.v1'
local signs_locked_player = {account = {}}
local before_signs_locked = #chat
assert(Story.start(signs_locked_player, 'ordinary', 'HIST-04') == 'mission_locked')
commands.gsastory(signs_locked_player, 'gsastory', 'hist-04')
assert(#chat == before_signs_locked + 1 and chat[#chat].recipient == signs_locked_player
    and chat[#chat].message:find('Deliver HIST-03', 1, true))
assert(Story.start(returned, 'ordinary', 'HIST-04') == 'scooter_required')
local quote = Shop.inspect(returned, 'scooter')
assert(quote.eligible and not quote.owned and quote.price == 1193 and quote.balance == 1352)
assert(Shop.inspect({account = {}}).balance == 250)
fail_write = true
assert(Shop.buy(returned, 'scooter') == 'save_failed' and not returned.account[scooter_key])
assert(Shop.inspect(returned).balance == 1352)
fail_write = false
do
    local person,field=returned,scooter_key
    local prior,written=person.account,writes
    local competing=GSA.codec.encode({schema_version=1,platform='scooter',paid_coords=1200})
    conflict={account=prior,key=field,reads=0,replacement=competing}
    assert(Shop.buy(person,'scooter')=='save_failed' and prior[field]==competing and writes==written)
    conflict=nil
    prior[field]=nil
    false_ack={account=prior,key=field}
    assert(Shop.buy(person,'scooter')=='save_failed' and prior[field]==nil and writes==written)
    false_ack=nil
    local other={}
    local read=getAccountData
    getAccountData=function(account,key)
        local value=read(account,key)
        if account==prior and key==field then person.account=other end
        return value
    end
    assert(Shop.buy(person,'scooter')=='login_required' and person.account==other and prior[field]==nil
        and next(other)==nil and writes==written)
    getAccountData=read
    person.account=prior
end
commands.gsastorybuy(returned, 'gsastorybuy', 'scooter', '0')
assert(chat[#chat].message:find('Scooter purchased for 1193 Coords', 1, true))
local scooter_receipt = returned.account[scooter_key]
local scooter_owner = {account = returned.account}
assert(Shop.inspect(scooter_owner, 'scooter').owned and Shop.inspect(scooter_owner).balance == 159)
assert(Shop.buy(scooter_owner, 'scooter') == 'owned' and scooter_owner.account[scooter_key] == scooter_receipt)
assert(scooter_owner.account[shop_key] == receipt and scooter_owner.account[hist03_key] == sidewalk_save
    and scooter_owner.account['gsa.fleet.v1'] == training_balance)
scooter_owner.account[scooter_key] = GSA.codec.encode({schema_version = 1, platform = 'bicycle', paid_coords = 1193})
assert(Shop.buy(scooter_owner, 'scooter') == 'invalid_receipt')
scooter_owner.account[scooter_key] = scooter_receipt
print('PASS scooter shop: HIST-03 gate, restored starter balance, two receipts, failed-write retry and durable single debit')

local deploy_scooter = commands.gsastoryscooter
local before_spawn = #vehicles
deploy_scooter(guest)
deploy_scooter({account = {}})
assert(#vehicles == before_spawn)
scooter_owner.dimension = 4
deploy(scooter_owner)
local old_bike = vehicles[#vehicles]
deploy_scooter(scooter_owner)
local scooter = vehicles[#vehicles]
assert(old_bike.destroyed and scooter.model == 462 and scooter.dimension == 4)
scooter.driver = scooter_owner
assert(GSA.story_vehicles.riddenBy(scooter_owner, 'scooter') == scooter)
assert(not GSA.story_vehicles.riddenBy(scooter_owner, 'bicycle'))
cancelled = false
handlers[scooter].onVehicleStartEnter(buyer)
assert(cancelled)
source = scooter_owner
handlers[root].onPlayerQuit()
source = nil
assert(scooter.destroyed)
local reconnected_scooter_owner = {account = scooter_owner.account}
deploy_scooter(reconnected_scooter_owner)
scooter = vehicles[#vehicles]
assert(isElement(scooter) and scooter.model == 462 and Shop.inspect(reconnected_scooter_owner).balance == 159)
handlers[resourceRoot].onResourceStop()
assert(scooter.destroyed and reconnected_scooter_owner.account[scooter_key] == scooter_receipt)
print('PASS scooter deployment: ownership, campaign vehicle switching, rider gate and reconnect')

local avenue = reconnected_scooter_owner
local hist04_key = 'gsa.story.hist04.v1'
local signs_key = 'gsa.story.hist04.survey.v1'
local signs_voice_file = assert(io.open(resource .. '/../../tests/fixtures/hist04-original-voices.json', 'rb'))
local hist04_voices = GSA.codec.decode(signs_voice_file:read('*a'))
signs_voice_file:close()
assert(hist04_voices.scope == 'original_dialogue_only' and hist04_voices.mission_id == 'HIST-04')
assert(hist04_voices.source.original_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(hist04_voices.delivery_gate == 'approved_delivery_committed' and #hist04_voices.beats == 5)
local function signsOriginalBrief(player_arg, lang, gate)
    local previous, before, saved = #chat, writes, GSA.codec.encode(player_arg.account)
    local locale = lang == 'pt' and 'pt-BR' or 'en-US'
    commands.gsastory(player_arg, 'gsastory', 'hist-04', 'brief', lang)
    if gate == 'preview' or gate == 'complete' then
        local complete = gate == 'complete'
        assert(#chat == previous + (complete and 7 or 5))
        for i, row in ipairs(hist04_voices.beats) do
            assert(row.previewable == (i <= 4))
            if row.previewable or complete then
                assert(chat[previous + i + 1].message == '[GSA Story] ' .. speaker_names[row.speaker_id][lang]
                    .. ': ' .. row.text[locale])
            end
        end
        if complete then
            assert(chat[#chat].message:find('/gsastoryshop', 1, true))
            assert(chat[#chat].message:find(lang == 'en' and 'not playable' or 'Ainda não há viagem', 1, true))
        end
    else
        assert(#chat == previous + 1 and chat[#chat].message:find(gate, 1, true))
    end
    for i = previous + 1, #chat do
        assert(chat[i].recipient == player_arg and #chat[i].message < 200)
    end
    assert(writes == before and GSA.codec.encode(player_arg.account) == saved)
end
local before_signs_brief = #chat
local before_signs_writes = writes
commands.gsastory(avenue, 'gsastory', 'hist-04')
assert(#chat == before_signs_brief + 2 and chat[#chat - 1].recipient == avenue
    and chat[#chat - 1].message:find('/gsastorystart hist-04 [ordinary|calm]', 1, true)
    and chat[#chat].recipient == avenue and chat[#chat].message:find('City Hall', 1, true)
    and chat[#chat].message:find('two separated views', 1, true)
    and chat[#chat].message:find('Commerce Avenue (Avenida do Comércio)', 1, true)
    and chat[#chat].message:find('Arnaldo: City Hall', 1, true)
    and chat[#chat].message:find('scooter survey of 12 signs', 1, true)
    and chat[#chat].message:find('oblique angle on the same side', 1, true))
assert(writes == before_signs_writes and not avenue.account[hist04_key] and not avenue.account[signs_key])
signsOriginalBrief(signs_locked_player, 'en', 'Deliver HIST-03')
signsOriginalBrief(guest, 'pt', 'Log in to save campaign progress.')
signsOriginalBrief(avenue, 'en', 'preview')
signsOriginalBrief(avenue, 'pt', 'preview')
signsOriginalBrief(avenue, 'es', 'Usage: /gsastory hist-04 brief [en|pt]')
commands.gsastorystart(avenue, 'gsastorystart', 'hist-04', 'ordinary')
assert(Story.load(avenue, 'HIST-04').state == 'active')
local before_preparation = writes
commands.gsastory(avenue, 'gsastory', 'hist-04')
assert(chat[#chat - 1].recipient == avenue and chat[#chat].recipient == avenue
    and chat[#chat - 1].message:find('Dona Clara: The original route', 1, true)
    and chat[#chat - 1].message:find('basic GNSS and published controls', 1, true)
    and chat[#chat].message:find('/gsasignssite', 1, true))
assert(writes == before_preparation and not avenue.account[signs_key])
signsOriginalBrief(avenue, 'pt', 'preview')
commands.gsasignssite(avenue)
assert(chat[#chat].message:find('sign_01 west view', 1, true))
deploy(avenue)
local campaign_bike = vehicles[#vehicles]
campaign_bike.driver = avenue
commands.gsasignscapture(avenue)
assert(chat[#chat].message:find('Ride your purchased campaign scooter', 1, true))
assert(#GSA.codec.decode(avenue.account[signs_key]).exposures == 0)
deploy_scooter(avenue)
local campaign_scooter = vehicles[#vehicles]
campaign_scooter.driver = avenue
campaign_scooter.z = 0
campaign_scooter.x = 16.5
GSA._verify_capture_commit(avenue,signs_key,campaign_scooter,commands.gsasignscapture,GSA.signs)
print('GSA_MTA_STORY_CAPTURE_SNAPSHOT_PASS 2 8')
GSA._verify_capture_commit=nil
fail_write = true
commands.gsasignscapture(avenue)
assert(chat[#chat].message:find('Capture save failed', 1, true)
    and #GSA.codec.decode(avenue.account[signs_key]).exposures == 0)
fail_write = false

local function recover_glare(side, x, y, wanted_east, wanted_north)
    campaign_scooter.x, campaign_scooter.y = x, y
    commands.gsasignscapture(avenue)
    local hint = chat[#chat]
    assert(hint.recipient == avenue and hint.message:find('Glare obscured sign_01. Retake its ' .. side .. ' view', 1, true))
    local east, north = hint.message:match('east offset (-?[%d.]+) m, north offset (-?[%d.]+) m')
    assert(tonumber(east) == wanted_east and tonumber(north) == wanted_north)
    assert(hint.message:find('Stop, then /gsasignscapture', 1, true))
    campaign_scooter.x, campaign_scooter.y = x + tonumber(east), y + tonumber(north)
    commands.gsasignscapture(avenue)
    assert(chat[#chat].recipient == avenue and chat[#chat].message:find('sign_01 ' .. side .. ' view saved', 1, true))
end
recover_glare('west', 16.5, -0.5, -1.5, 0.5)
recover_glare('east', 19.5, 0.5, 1.5, -0.5)

local function sign_view(index, offset)
    campaign_scooter.x = index * 18 + offset
    commands.gsasignscapture(avenue)
    assert(chat[#chat].message:find('view saved', 1, true))
end
-- Branch the same actual route at an incomplete protected inventory.
-- Restore the test fixture's field bytes before the existing full-route oracle.
do
    local old=avenue.account[signs_key]
    do
        local before_mask=writes
        commands.gsasignsredact(avenue)
        assert(chat[#chat].message:find('Upload your photos at the site anchor before privacy review',1,true)
            and writes==before_mask and avenue.account[signs_key]==old)
    end
    local x,y,z=campaign_scooter.x,campaign_scooter.y,campaign_scooter.z
    campaign_scooter.x,campaign_scooter.y,campaign_scooter.z=0,0,0
    verify_offload_commit_failure(avenue,signs_key,commands.gsasignsoffload)
    commands.gsasignsoffload(avenue)
    assert(chat[#chat].message:find('Protected 4 photos',1,true))
    verify_idempotent_offload_snapshot(avenue,signs_key,commands.gsasignsoffload)
    print('GSA_MTA_STORY_OFFLOAD_ACCOUNT_SNAPSHOT_PASS 4 12')
    do
        local unreviewed=avenue.account[signs_key]
        local raw=GSA.codec.decode(unreviewed)
        local corrupt=GSA.codec.decode(unreviewed)
        corrupt.protection.digest=string.rep('0',64)
        local clone={account={[key]=settled,[drainage_key]=avenue.account[drainage_key],
            [hist03_key]=avenue.account[hist03_key],[hist04_key]=avenue.account[hist04_key],
            [signs_key]=GSA.codec.encode(corrupt)}}
        local broken=clone.account[signs_key]
        local before_mask=writes
        commands.gsasignsredact(clone)
        assert(chat[#chat].message:find('Protected photos could not be verified',1,true)
            and writes==before_mask and clone.account[signs_key]==broken)
        fail_write=true
        commands.gsasignsredact(avenue)
        fail_write=false
        assert(chat[#chat].message:find('Review save failed',1,true) and avenue.account[signs_key]==unreviewed)
        verify_mask_commit_failure(avenue,signs_key,commands.gsasignsredact,'Review save failed')
        print('GSA_MTA_STORY_MASK_ACCOUNT_SNAPSHOT_PASS 4 16')
        commands.gsasignsredact(avenue)
        local reviewed=GSA.codec.decode(avenue.account[signs_key])
        assert(reviewed.redacted_through==4 and GSA.codec.encode(reviewed.protection)==GSA.codec.encode(raw.protection))
        GSA._verify_reset_commit(avenue,signs_key,commands.gsasignsreset)
        GSA._verify_site_commit(avenue,signs_key,commands.gsasignssite)
        print('GSA_MTA_STORY_SITE_SNAPSHOT_PASS 4 32')
        GSA._verify_site_commit=nil
        print('GSA_MTA_STORY_RESET_SNAPSHOT_PASS 4 24')
        GSA._verify_reset_commit=nil
    end
    local protected_save=avenue.account[signs_key]
    local old_campaign=avenue.account[hist04_key]
    local before_writes=writes
    local prefix=assert(GSA.signs_story_custody.review(GSA.codec.decode(protected_save),
        GSA.codec.decode(protected_save).protection,function(bytes) return hash('sha256',bytes):lower() end))
    assert(prefix.pending_count==0 and prefix.report.feature_count==1 and prefix.report.next_station.feature_id=='sign_02')
    for _,lang in ipairs({'en','pt'}) do
        local first=#chat
        commands.gsasignsdeliver(avenue,'gsasignsdeliver',lang)
        assert(#chat==first+4 and chat[first+2].message:find('Capture two usable views',1,true))
        local expected=lang=='en' and '[GSA Story] Engineer Arnaldo: Rework HIST-04: keep prior custody intact and recapture only the gapped segments.'
            or '[GSA Story] Engenheiro Arnaldo: Retrabalho HIST-04: preserve o lote anterior e capture somente os trechos com lacuna.'
        assert(chat[first+3].message==expected and chat[first+4].message:find('sign_02 west view',1,true))
        for i=first+1,#chat do assert(chat[i].recipient==avenue) end
    end
    assert(writes==before_writes and avenue.account[signs_key]==protected_save and avenue.account[hist04_key]==old_campaign)
    sign_view(2,-3)
    local pending_save=avenue.account[signs_key]
    local pending=GSA.codec.decode(pending_save)
    assert(pending.protection.bytes==GSA.codec.decode(protected_save).protection.bytes)
    do
        local before_mask=writes
        commands.gsasignsredact(avenue)
        assert(chat[#chat].message:find('Current protected images already reviewed',1,true)
            and writes==before_mask and avenue.account[signs_key]==pending_save)
    end
    local first=#chat
    before_writes=writes
    commands.gsasignsdeliver(avenue,'gsasignsdeliver','pt')
    assert(chat[#chat-1].message:find('1 photos still on the device',1,true))
    for i=first+1,#chat do
        assert(chat[i].recipient==avenue and not chat[i].message:find('Retrabalho',1,true))
    end
    assert(writes==before_writes and avenue.account[signs_key]==pending_save and avenue.account[hist04_key]==old_campaign)
    avenue.account[signs_key]=old
    campaign_scooter.x,campaign_scooter.y,campaign_scooter.z=x,y,z
end
print('GSA_MTA_SIGNS_LIVE_REWORK_VOICE_PASS 2')
for index = 2, 12 do
    sign_view(index, -3)
    sign_view(index, 3)
end
local function sign_status(tip)
    local before, before_writes = #chat, writes
    local old_survey, old_campaign = avenue.account[signs_key], avenue.account[hist04_key]
    commands.gsastory(avenue, 'gsastory', 'hist-04')
    assert(#chat > before and chat[#chat].message:find(tip, 1, true))
    for i = before + 1, #chat do assert(chat[i].recipient == avenue) end
    assert(writes == before_writes and avenue.account[signs_key] == old_survey
        and avenue.account[hist04_key] == old_campaign)
end
local function sign_upload()
    local x,y,z=campaign_scooter.x,campaign_scooter.y,campaign_scooter.z
    campaign_scooter.x,campaign_scooter.y,campaign_scooter.z=0,0,0
    commands.gsasignsoffload(avenue)
    campaign_scooter.x,campaign_scooter.y,campaign_scooter.z=x,y,z
end
sign_status('Spacing check exceeds 0.15 m. Capture the missing published control view')
do
    local before_offload_failure=#chat
    commands.gsasignsdeliver(avenue)
    assert(#chat==before_offload_failure+1 and chat[#chat].message:find('Upload your photos',1,true) and Shop.inspect(avenue).balance==159)
end
commands.gsasignsoffload(avenue)
assert(chat[#chat].message:find('Upload point',1,true))
sign_upload()
assert(chat[#chat].message:find('Protected 26 photos',1,true))
local protected_first=avenue.account[signs_key]
sign_upload()
assert(chat[#chat].message:find('already protected',1,true) and avenue.account[signs_key]==protected_first)
commands.gsasignsredact(avenue)
do
local response_before,response_writes=#chat,writes
local response_campaign,response_survey=avenue.account[hist04_key],avenue.account[signs_key]
commands.gsasignsdeliver(avenue)
assert(#chat==response_before+2 and chat[response_before+1].recipient==avenue
    and chat[response_before+1].message=='[GSA Story] Inspector Bia: QC audit rejected the HIST-04 batch; check RMSE, coverage, or privacy redaction before resubmitting.')
assert(chat[#chat].message:find('Sign spacing failed', 1, true))
assert(writes==response_writes and avenue.account[hist04_key]==response_campaign and avenue.account[signs_key]==response_survey)
print('GSA_MTA_SIGNS_LIVE_FAILURE_VOICE_PASS')
end
assert(Shop.inspect(avenue).balance == 159)
local unfinished = P.view(P.restore(avenue.account[hist04_key]))
assert(not unfinished.act_1_complete and #unfinished.sector_unlocks == 0 and #unfinished.vehicle_unlocks == 0)
for _, index in ipairs({0, 13}) do
    sign_view(index, -3)
    sign_view(index, 3)
end
-- Reproduce six recorded glare rejects total, separate from usable control exposures.
for _ = 1, 4 do
    campaign_scooter.x = 16.5
    commands.gsasignscapture(avenue)
    assert(chat[#chat].message:find('Glare obscured sign_01', 1, true))
end
for _ = 1, 9 do sign_view(1, -3) end
local A = GSA.signs
local viewed = A.inspect(A.restore(GSA.codec.decode(avenue.account[signs_key])))
assert(viewed.usable_images == 33 and viewed.images == 39 and viewed.valid_image_fraction < 0.85)
local before_controls=GSA.codec.decode(avenue.account[signs_key])
local prefix=assert(GSA.signs_story_custody.review(before_controls,before_controls.protection,function(bytes) return hash('sha256',bytes):lower() end))
assert(prefix.report.control_count==0 and prefix.protected_count==26 and prefix.pending_count==17)
sign_upload()
assert(chat[#chat].message:find('Protected 43 photos',1,true))
sign_status('Below 85% usable. Retake signs from the published same-side oblique views')
commands.gsasignsredact(avenue)
commands.gsasignsdeliver(avenue)
assert(chat[#chat].message:find('At least 85% of images must be usable', 1, true)
    and Shop.inspect(avenue).balance == 159)
do
    local person={account=GSA.codec.decode(GSA.codec.encode(avenue.account)),dimension=0,interior=0}
    local raw,campaign,n=person.account[signs_key],person.account[hist04_key],writes
    local field=GSA.codec.decode(raw)
    local C=GSA.signs_story_custody
    local digest=function(bytes)return hash('sha256',bytes):lower() end
    local all=assert(C.review(field,field.protection,digest))
    local pruned=assert(C.review(field,field.protection,digest,true))
    assert(all.report.images==39 and all.report.usable_images==33 and all.report.valid_image_fraction<0.85
        and pruned.report.images==33 and pruned.report.valid_image_fraction==1 and pruned.pruned_count==6
        and all.report.control_count==2 and pruned.report.control_count==all.report.control_count
        and all.report.feature_count==12 and pruned.report.feature_count==all.report.feature_count
        and pruned.report.relative_rmse_m==all.report.relative_rmse_m)
    commands.gsasignsreview(person,'gsasignsreview','all')
    assert(chat[#chat].message:find('33/39 usable sign images, 0 pruned, 2 controls',1,true))
    commands.gsasignsreview(person,'gsasignsreview','prune-rejected')
    assert(chat[#chat].message:find('33/33 usable sign images, 6 pruned, 2 controls',1,true))
    assert(person.account[signs_key]==raw and person.account[hist04_key]==campaign and writes==n)
    commands.gsasignsdeliver(person,'gsasignsdeliver','pt','prune-rejected','extra')
    assert(chat[#chat].message:find('At least 85%',1,true) and person.account[hist04_key]==campaign)
    commands.gsasignsdeliver(person,'gsasignsdeliver','pt','prune-rejected')
    assert(chat[#chat-1].message:find('Act 1 complete',1,true) and person.account[signs_key]==raw)
    local paid=person.account[hist04_key]
    local reward=P.view(P.restore(paid))
    assert(reward.story_coords==900 and reward.story_xp==180 and reward.story_reputation==10)
    commands.gsasignsdeliver(person,'gsasignsdeliver','prune-rejected')
    assert(person.account[hist04_key]==paid and person.account[signs_key]==raw)
    local rejected=A.new({0,0,0},0,0)
    assert(not assert(A.capture(rejected,{16.5,0,0},{0,0,0})).ray)
    rejected.protection=assert(C.seal(rejected,digest))
    local failed=assert(C.review(rejected,rejected.protection,digest,true))
    assert(failed.report.images==1 and failed.report.usable_images==0 and failed.pruned_count==0 and failed.report.valid_image_fraction==0)
    print('GSA_MTA_HIST04_EXPLICIT_PRUNE_PASS 33 39')
end

sign_view(1, -3)
viewed = A.inspect(A.restore(GSA.codec.decode(avenue.account[signs_key])))
assert(viewed.usable_images == 34 and viewed.images == 40 and viewed.valid_image_fraction == 0.85)
sign_status('Inspector Bia: Use /gsasignsredact to review images and /gsasignsdeliver to submit for validation')
sign_upload()
assert(chat[#chat].message:find('Protected 44 photos',1,true))
commands.gsasignsdeliver(avenue)
assert(chat[#chat].message:find('Review the current images', 1, true) and Shop.inspect(avenue).balance == 159)
commands.gsasignsredact(avenue)
print('GSA_MTA_HIST04_PROTECTED_MASK_PASS')
print('GSA_MTA_HIST04_PROTECTED_STORY_PASS')
print('GSA_MTA_HIST04_STORY_VOICES_PASS 3')
print('PASS HIST-04 readiness guidance: private spacing recovery, glare shortfall and exact 85% without bypassing review')
source = avenue
handlers[root].onPlayerQuit()
source = nil
assert(campaign_scooter.destroyed)
avenue = {account = avenue.account}
GSA._verify_delivery_snapshot(avenue,signs_key,hist04_key,commands.gsasignsdeliver)
assert(GSA._delivery_snapshot_failures==0,'Campaign delivery snapshot faults: '..GSA._delivery_snapshot_failures)
print('GSA_MTA_STORY_DELIVERY_EVIDENCE_SNAPSHOT_PASS 4 16')
GSA._verify_delivery_snapshot=nil; GSA._delivery_snapshot_failures=nil
local before_completion_chat = #chat
fail_write = true
commands.gsasignsdeliver(avenue)
assert(#chat == before_completion_chat + 1
    and chat[#chat].message:find('Delivery save failed', 1, true) and Shop.inspect(avenue).balance == 159)
signsOriginalBrief(avenue, 'en', 'preview')
local before_committed_signs_chat = #chat
fail_write = false
commands.gsasignsdeliver(avenue)
assert(#chat == before_committed_signs_chat + 2 and chat[#chat - 1].recipient == avenue
    and chat[#chat - 1].message:find('Act 1 complete', 1, true))
local unlocks_notice = chat[#chat].message
assert(chat[#chat].recipient == avenue
    and unlocks_notice:find('Campaign unlocks recorded: car purchase, Port and Waterfront', 1, true)
    and unlocks_notice:find('Travel to those sectors is not playable', 1, true)
    and unlocks_notice:find('Briefing: /gsastory hist-05.', 1, true))
local final_save = avenue.account[hist04_key]
local act = P.view(P.restore(final_save))
assert(act.story_coords == 900 and act.story_xp == 180 and act.story_reputation == 10 and act.act_1_complete)
assert(act.vehicle_unlocks[1] == 'car' and act.sector_unlocks[1] == 'port'
    and act.sector_unlocks[2] == 'waterfront' and #act.unlocked == 0)
avenue = {account = avenue.account}
local before_status_chat, before_status_writes = #chat, writes
commands.gsastory(avenue, 'gsastory', 'hist-04')
assert(#chat == before_status_chat + 2 and chat[#chat - 1].recipient == avenue
    and chat[#chat - 1].message:find('Act 1 complete. 900 Coords, 180 XP, 10 reputation.', 1, true)
    and chat[#chat].recipient == avenue and chat[#chat].message == unlocks_notice
    and writes == before_status_writes)
commands.gsasignsdeliver(avenue)
assert(avenue.account[hist04_key] == final_save and Shop.inspect(avenue).balance == 1059
    and avenue.account[scooter_key] == scooter_receipt and avenue.account[hist03_key] == sidewalk_save)
print('PASS HIST-04 ride: scooter gate, glare recovery, relative controls, reconnect and one-time Act 1 closure')
signsOriginalBrief(avenue, 'en', 'complete')
signsOriginalBrief(avenue, 'pt', 'complete')
print('GSA_MTA_HIST04_ORIGINAL_VOICES_PASS 10')

do
    local test_dir = arg[0]:match('^(.*[/])[^/]+$') or './'
    local file = assert(io.open(test_dir .. 'fixtures/hist05-original-briefing.json', 'rb'))
    local card = assert(GSA.codec.decode(file:read('*a')))
    file:close()
    assert(card.mission == 'HIST-05' and card.scope == 'original_localized_briefing_only')
    local before, old_writes = #chat, writes
    local saved = GSA.codec.encode(avenue.account)
    for _, row in ipairs({{'en','en-US'}, {'PT','pt-BR'}, {'en','en-US'}}) do
        local first = #chat
        local language
        if first ~= before then language = row[1] end
        commands.gsastory(avenue, 'gsastory', 'hist-05', 'brief', language)
        local expected = card.locales[row[2]]
        assert(#chat == first + 3)
        assert(chat[first + 1].message == '[GSA Story] HIST-05 · ' .. expected.title)
        assert(chat[first + 2].message == '[GSA Story] ' .. expected.summary)
        assert(chat[first + 3].message:find('16', 1, true))
        for i = first + 1, #chat do assert(chat[i].recipient == avenue and #chat[i].message < 200) end
    end
    commands.gsastory(avenue, 'gsastory', 'hist-05', 'brief', 'es')
    assert(#chat == before + 10 and chat[#chat].message == '[GSA Story] Usage: /gsastory hist-05 brief [en|pt]')
    assert(chat[#chat].recipient == avenue)
    commands.gsastory(false, 'gsastory', 'hist-05', 'brief', 'pt')
    assert(#chat == before + 10 and GSA.codec.encode(avenue.account) == saved and writes == old_writes)
    print('GSA_MTA_ORIGINAL_BUS_BRIEFING_PASS 2')
end

do
    local test_dir = arg[0]:match('^(.*[/])[^/]+$') or './'
    local file = assert(io.open(test_dir .. 'fixtures/hist11-original-briefing.json', 'rb'))
    local card = assert(GSA.codec.decode(file:read('*a')))
    file:close()
    assert(card.mission == 'HIST-11' and card.scope == 'original_localized_briefing_only')
    local old_writes = writes
    local saved = GSA.codec.encode(avenue.account)
    for _, row in ipairs({{'en-US'}, {'pt-BR','PT'}, {'en-US','en'}}) do
        local first = #chat
        commands.gsastory(avenue, 'gsastory', 'hist-11', 'brief', row[2])
        local expected = card.locales[row[1]]
        assert(#chat == first + 3)
        assert(chat[first + 1].message == '[GSA Story] HIST-11 · ' .. expected.title)
        assert(chat[first + 2].message == '[GSA Story] ' .. expected.summary)
        assert(chat[first + 3].message:find(row[2] == 'PT' and 'não concede a van' or 'does not start the finale', 1, true))
        for i = first + 1, #chat do assert(chat[i].recipient == avenue and #chat[i].message < 200) end
    end
    local first = #chat
    commands.gsastory(avenue, 'gsastory', 'hist-11', 'brief', 'es')
    assert(#chat == first + 1 and chat[#chat].recipient == avenue)
    assert(chat[#chat].message == '[GSA Story] Usage: /gsastory hist-11 brief [en|pt]')
    commands.gsastory(false, 'gsastory', 'hist-11', 'brief', 'pt')
    assert(#chat == first + 1 and GSA.codec.encode(avenue.account) == saved and writes == old_writes)
    print('GSA_MTA_ORIGINAL_FINALE_BRIEFING_PASS 2')
end

do
    local test_dir = arg[0]:match('^(.*[/])[^/]+$') or './'
    local file = assert(io.open(test_dir .. 'fixtures/hist10-original-briefing.json', 'rb'))
    local card = assert(GSA.codec.decode(file:read('*a')))
    file:close()
    assert(card.mission == 'HIST-10' and card.scope == 'original_localized_briefing_only')
    local old_writes = writes
    local saved = GSA.codec.encode(avenue.account)
    for _, row in ipairs({{'en-US'}, {'pt-BR','PT'}, {'en-US','en'}}) do
        local first = #chat
        commands.gsastory(avenue, 'gsastory', 'hist-10', 'brief', row[2])
        local expected = card.locales[row[1]]
        assert(#chat == first + 3)
        assert(chat[first + 1].message == '[GSA Story] HIST-10 · ' .. expected.title)
        assert(chat[first + 2].message == '[GSA Story] ' .. expected.summary)
        assert(chat[first + 3].message:find(row[2] == 'PT' and 'não desbloqueia a van' or 'does not start the job', 1, true))
        for i = first + 1, #chat do assert(chat[i].recipient == avenue and #chat[i].message < 200) end
    end
    local first = #chat
    commands.gsastory(avenue, 'gsastory', 'hist-10', 'brief', 'es')
    assert(#chat == first + 1 and chat[#chat].recipient == avenue)
    assert(chat[#chat].message == '[GSA Story] Usage: /gsastory hist-10 brief [en|pt]')
    commands.gsastory(false, 'gsastory', 'hist-10', 'brief', 'pt')
    assert(#chat == first + 1 and GSA.codec.encode(avenue.account) == saved and writes == old_writes)
    print('GSA_MTA_ORIGINAL_WORKS_BRIEFING_PASS 2')
end

do
    local test_dir = arg[0]:match('^(.*[/])[^/]+$') or './'
    local file = assert(io.open(test_dir .. 'fixtures/hist03-original-briefing.json', 'rb'))
    local card = assert(GSA.codec.decode(file:read('*a')))
    file:close()
    assert(card.mission == 'HIST-03' and card.scope == 'original_localized_briefing_only')
    local old_writes = writes
    local saved = GSA.codec.encode(rider.account)
    for _, row in ipairs({{'en-US'}, {'pt-BR','PT'}, {'en-US','en'}}) do
        local first = #chat
        commands.gsastory(rider, 'gsastory', 'hist-03', 'summary', row[2])
        local expected = card.locales[row[1]]
        assert(#chat == first + 3)
        assert(chat[first + 1].message == '[GSA Story] HIST-03 · ' .. expected.title)
        assert(chat[first + 2].message == '[GSA Story] ' .. expected.summary)
        assert(chat[first + 3].message:find(row[2] == 'PT' and 'não libera a compra da motoneta' or 'does not start the survey', 1, true))
        for i = first + 1, #chat do assert(chat[i].recipient == rider and #chat[i].message < 200) end
    end
    local first = #chat
    commands.gsastory(rider, 'gsastory', 'hist-03', 'summary', 'es')
    assert(#chat == first + 1 and chat[#chat].recipient == rider)
    assert(chat[#chat].message == '[GSA Story] Usage: /gsastory hist-03 summary [en|pt]')
    commands.gsastory(false, 'gsastory', 'hist-03', 'summary', 'pt')
    assert(#chat == first + 1 and GSA.codec.encode(rider.account) == saved and writes == old_writes)
    for _, case in ipairs({{locked_player, 'Deliver HIST-02'}, {guest, 'Log in to save campaign progress.'}}) do
        local prior = #chat
        local snapshot = GSA.codec.encode(case[1].account)
        commands.gsastory(case[1], 'gsastory', 'hist-03', 'summary', 'en')
        assert(#chat == prior + 1 and chat[#chat].recipient == case[1]
            and chat[#chat].message:find(case[2], 1, true))
        assert(GSA.codec.encode(case[1].account) == snapshot and writes == old_writes)
    end
    print('GSA_MTA_ORIGINAL_SIDEWALK_BRIEFING_PASS 2')
end

do
    local test_dir = arg[0]:match('^(.*[/])[^/]+$') or './'
    local file = assert(io.open(test_dir .. 'fixtures/hist04-original-briefing.json', 'rb'))
    local card = assert(GSA.codec.decode(file:read('*a')))
    file:close()
    assert(card.mission == 'HIST-04' and card.scope == 'original_localized_briefing_only')
    local old_writes = writes
    local saved = GSA.codec.encode(avenue.account)
    for _, row in ipairs({{'en-US'}, {'pt-BR','PT'}, {'en-US','en'}}) do
        local first = #chat
        commands.gsastory(avenue, 'gsastory', 'hist-04', 'summary', row[2])
        local expected = card.locales[row[1]]
        assert(#chat == first + 3)
        assert(chat[first + 1].message == '[GSA Story] HIST-04 · ' .. expected.title)
        assert(chat[first + 2].message == '[GSA Story] ' .. expected.summary)
        assert(chat[first + 3].message:find(row[2] == 'PT' and 'não libera a compra do carro' or 'does not accept the job', 1, true))
        for i = first + 1, #chat do assert(chat[i].recipient == avenue and #chat[i].message < 200) end
    end
    local first = #chat
    commands.gsastory(avenue, 'gsastory', 'hist-04', 'summary', 'es')
    assert(#chat == first + 1 and chat[#chat].recipient == avenue)
    assert(chat[#chat].message == '[GSA Story] Usage: /gsastory hist-04 summary [en|pt]')
    commands.gsastory(false, 'gsastory', 'hist-04', 'summary', 'pt')
    assert(#chat == first + 1 and GSA.codec.encode(avenue.account) == saved and writes == old_writes)
    for _, case in ipairs({{signs_locked_player, 'Deliver HIST-03'}, {guest, 'Log in to save campaign progress.'}}) do
        local prior = #chat
        local snapshot = GSA.codec.encode(case[1].account)
        commands.gsastory(case[1], 'gsastory', 'hist-04', 'summary', 'en')
        assert(#chat == prior + 1 and chat[#chat].recipient == case[1]
            and chat[#chat].message:find(case[2], 1, true))
        assert(GSA.codec.encode(case[1].account) == snapshot and writes == old_writes)
    end
    print('GSA_MTA_ORIGINAL_SIGNS_BRIEFING_PASS 2')
end

local function bus_practice_handoff(p, ...)
    local before = #chat
    local account_before, writes_before = GSA.codec.encode(p.account), writes
    commands.gsastory(p, 'gsastory', 'hist-05')
    assert(#chat == before + 7 and chat[before + 1].message:find('not playable in MTA yet.',1,true))
    for i=before+1,#chat do assert(chat[i].recipient == p and #chat[i].message < 200) end
    for _,word in ipairs({...}) do assert(chat[#chat].message:find(word,1,true),chat[#chat].message) end
    assert(GSA.codec.encode(p.account) == account_before and writes == writes_before)
end

-- Match the original dealer without inventing or granting starting funds.
local car_key='gsa.story.car.v1'
local offered=assert(Shop.inspect(avenue,'car'))
assert(offered.eligible and not offered.owned and offered.price==4428 and offered.balance==1059)
local other_car=assert(Shop.inspect({account={}},'car'))
assert(not other_car.eligible and not other_car.owned and other_car.price==4500 and other_car.balance==250)
assert(Shop.buy({account={}},'car')=='locked')
local before_car_purchase=writes
assert(Shop.buy(avenue,'car')=='insufficient_funds' and not avenue.account[car_key])
assert(writes==before_car_purchase)
commands.gsastoryshop(avenue)
assert(chat[#chat].recipient==avenue and chat[#chat].message:find('Survey car: 4428 Coords. You need 3369 more Coords.',1,true))
do
    local function localized(person, lang, expected)
        local before, old_writes = #chat, writes
        local account = person.account and GSA.codec.encode(person.account)
        commands.gsastoryshop(person,'gsastoryshop',lang)
        assert(#chat==before+#expected)
        for i,line in ipairs(expected) do
            assert(chat[before+i].recipient==person and chat[before+i].message=='[GSA Shop] '..line,
                chat[before+i].message)
        end
        assert(writes==old_writes and (not account or GSA.codec.encode(person.account)==account))
    end
    localized(avenue,'pt', {'Saldo da campanha: 1059 Coords.',
        'Bicicleta: veículo próprio. /gsastorybike','Motoneta: veículo próprio. /gsastoryscooter',
        'Carro Sedã: 4428 Coords. Faltam 3369 Coords.'})
    localized({account={}},'pt-BR', {'Saldo da campanha: 250 Coords.',
        'Bicicleta: entregue HIST-02 para desbloquear a compra.',
        'Motoneta: entregue HIST-03 para desbloquear a compra.',
        'Carro Sedã: entregue HIST-04 para desbloquear a compra.'})
    localized(guest,'pt',{'Entre na sua conta para usar a loja da campanha.'})
    localized(avenue,'xx',{'Usage / Uso: /gsastoryshop [en|pt]'})
    local corrupted={account={['gsa.story.bicycle.v1']='bad'}}
    localized(corrupted,'pt',{'Não foi possível verificar um recibo de compra.'})
end
bus_practice_handoff(avenue,'4428 Coords','3369 more','/gsacitydrain offers')
-- Run the same ten University contracts used by their independent
-- boundary test, using its separate globals. Only the produced records
-- are copied into this synthetic career; the production wallet verifies
-- protected evidence and reconstructs each award from it.
local function isolated_file(filename, env)
    local f
    if _VERSION=='Lua 5.1' then
        f=assert(loadfile(filename))
        setfenv(f,env)
    else
        f=assert(loadfile(filename,'t',env))
    end
    return f
end
local test_path=assert(arg[0]:match('^(.*[/])[^/]+$'))
local uni_env=setmetatable({arg={[0]=test_path..'university_offload_boundary.lua',[1]=resource}}, {__index=_G})
uni_env.dofile=function(file) return isolated_file(file,uni_env)() end
-- Do not give isolated tests a reference to the outer production module table.
uni_env.GSA={}
uni_env.root={}
uni_env.resourceRoot={}
-- The main conformance invocation already prints this fixture's own
-- verdict. Reusing its real records does not create duplicate CI markers.
uni_env.print=function() end
local uni_records,sha_impl=isolated_file(test_path..'university_offload_boundary.lua',uni_env)()
hash=sha_impl
local n=0
for key,raw in pairs(uni_records) do
    assert(not avenue.account[key])
    avenue.account[key]=raw
    n=n+1
end
assert(n==10 and GSA.university_commission.earned(avenue.account).coords==3000)
assert(Shop.inspect(avenue,'car').balance==4059 and Shop.buy(avenue,'car')=='insufficient_funds')
bus_practice_handoff(avenue,'4428 Coords','369 more','/gsacitydrain offers')

-- Same account finishes four genuinely verified City Hall routes from
-- empty paid state, using capture/redact/offload/review/settle through
-- the paid controller. Controlled positions create the exact 80% usable
-- image case, not invented award values or extra story reputation.
for _,module in ipairs({'optional_contract_clock','drainage_receipt','drainage_career'}) do
    dofile(resource..'/core/'..module..'.lua')
end
local tick=0
local saved_events=addEventHandler
local clock_events={}
addEventHandler=function(event,_,fn) clock_events[event]=fn end
function setTimer(fn,step,count) assert(step==30000 and count==0) end
function getTickCount() return tick end
function getMinuteDuration() return 1000 end
avenue.account.fixture_id=101
function getAccountID(a) return a.fixture_id or 102 end
dofile(resource..'/server/drainage_commission.lua')
addEventHandler=saved_events
assert(Shop.inspect(avenue,'car').balance==4059)
local drain_routes={
    {'7',{7,9,11,12}}, {'8',{1,3,4,5}},
    {'21',{7,8,9,10,11,12}}, {'22',{1,2,3,4,5,6}}
}
local function drain(verb,operand,fragment)
    commands.gsacitydrain(avenue,'gsacitydrain',verb,operand)
    assert(chat[#chat].recipient==avenue and chat[#chat].message:find(fragment,1,true),chat[#chat].message)
end
for _,route in ipairs(drain_routes) do
    avenue.x,avenue.y,avenue.z,avenue.dimension=200,250,12,4
    drain('start',route[1],'Paid job accepted')
    for _,id in ipairs(route[2]) do
        for dx=-2,2,4 do
            avenue.x=200+(id-1)*15+dx
            drain('capture',nil,'view saved')
        end
    end
    avenue.vx=8/50
    for i=1,#route[2]/2 do drain('capture',nil,'View rejected') end
    avenue.vx=0
    avenue.x=200
    drain('redact',nil,'Field batch redacted')
    drain('offload',nil,'Protected batch verified')
    drain('review',nil,'Protected copy passes')
    tick=tick+480000
    drain('settle',nil,'Verified City Hall receipt')
    if route[1]=='7' or route[1]=='8' then
        local bridge=assert(Shop.inspect(avenue,'car'))
        assert(bridge.price==4428 and bridge.eligible and not bridge.owned and not avenue.account[car_key])
        if route[1]=='7' then
            assert(bridge.balance==4347 and bridge.price-bridge.balance==81)
            bus_practice_handoff(avenue,'4428 Coords','81 more','/gsacitydrain offers')
        else
            assert(bridge.balance==4635 and bridge.balance-bridge.price==207)
            bus_practice_handoff(avenue,'/gsastorybuy car','No purchase was made.')
            print('GSA_MTA_BUS_CAREER_TWO_OFFER_BRIDGE_PASS 2')
        end
    end
end
local before_full_board=writes
local full_board_from=#chat
drain('offers',nil,'All four posted offers have paid receipts.')
local shown_paid=0
for j=full_board_from+1,#chat do
    assert(chat[j].recipient==avenue)
    if chat[j].message:find('Paid %d+ Coords%.') then shown_paid=shown_paid+1 end
    assert(not chat[j].message:find('Available',1,true))
    assert(not chat[j].message:find('/gsacitydrain start',1,true))
end
assert(shown_paid==4 and writes==before_full_board)
local verified=assert(GSA.drainage_commission.earned(avenue.account))
assert(verified.coords==1242 and verified.city_hall_reputation==4)
local exact=assert(Shop.inspect(avenue,'car'))
assert(exact.price==4428 and exact.balance==5301 and exact.eligible and not exact.owned)
do
    local old_writes, before = writes,#chat
    commands.gsastoryshop(avenue,'gsastoryshop','pt')
    assert(#chat==before+4 and writes==old_writes)
    assert(chat[before+1].message=='[GSA Shop] Saldo da campanha: 5301 Coords.')
    assert(chat[#chat].message=='[GSA Shop] Carro Sedã: 4428 Coords. /gsastorybuy car')
end
bus_practice_handoff(avenue,'/gsastorybuy car','No purchase was made.')
fail_write=true
assert(Shop.buy(avenue,'car')=='save_failed' and not avenue.account[car_key])
assert(Shop.inspect(avenue,'car').balance==5301)
fail_write=false
do
    local person,field=avenue,car_key
    local prior,written=person.account,writes
    local competing=GSA.codec.encode({schema_version=1,platform='car',paid_coords=4500})
    conflict={account=prior,key=field,reads=0,replacement=competing}
    assert(Shop.buy(person,'car')=='save_failed' and prior[field]==competing and writes==written)
    conflict=nil
    prior[field]=nil
    false_ack={account=prior,key=field}
    assert(Shop.buy(person,'car')=='save_failed' and prior[field]==nil and writes==written)
    false_ack=nil
    local other={}
    local read=getAccountData
    getAccountData=function(account,key)
        local value=read(account,key)
        if account==prior and key==field then person.account=other end
        return value
    end
    assert(Shop.buy(person,'car')=='login_required' and person.account==other and prior[field]==nil
        and next(other)==nil and writes==written)
    getAccountData=read
    person.account=prior
end
local read_ownership=getAccountData
local exact_write=setAccountData
local hide_once=false
setAccountData=function(account,key,raw)
    local saved=exact_write(account,key,raw)
    hide_once=saved and account==avenue.account and key==car_key
    return saved
end
getAccountData=function(account,key)
    if hide_once and account==avenue.account and key==car_key then
        hide_once=false
        return false
    end
    return read_ownership(account,key)
end
commands.gsastorybuy(avenue,'gsastorybuy','car')
assert(chat[#chat].message:find('Purchase not verified. Check /gsastoryshop before retrying.',1,true))
getAccountData,setAccountData=read_ownership,exact_write
local after=assert(Shop.inspect(avenue,'car'))
assert(after.owned and after.price==4428 and after.balance==873)
do
    local old_writes, before = writes,#chat
    commands.gsastoryshop(avenue,'gsastoryshop','pt')
    assert(#chat==before+4 and writes==old_writes)
    assert(chat[before+1].message=='[GSA Shop] Saldo da campanha: 873 Coords.')
    assert(chat[#chat].message=='[GSA Shop] Carro Sedã: veículo próprio. /gsastorycar')
    print('GSA_MTA_STORY_SHOP_LOCALIZED_PASS 7')
end
bus_practice_handoff(avenue,'Practice only','/gsastorycar','/gsabuslane start')
local bus_start_chat,bus_start_writes=#chat,writes
commands.gsastorystart(avenue,'gsastorystart','hist-05','calm')
assert(#chat==bus_start_chat+1 and writes==bus_start_writes
    and chat[#chat].message:find('not playable in MTA yet.',1,true))
print('GSA_MTA_BUS_CAREER_HANDOFF_PASS')
local paid=avenue.account[car_key] -- exact once across retries and reconnect
assert(Shop.buy({account=avenue.account},'car')=='owned' and avenue.account[car_key]==paid)
local old_id=#vehicles
commands.gsastorycar(guest)
commands.gsastorycar({account={}})
assert(#vehicles==old_id)
;(function()
dofile(resource .. '/server/geopedia_advanced_book.lua')
local Advanced=GSA.geopedia_advanced_book
local advanced_key='gsa.geopedia.platform.car.v1'
local function read_fixture(file)
    local h=assert(io.open(resource..'/../../tests/fixtures/'..file,'rb'))
    local v=GSA.codec.decode(h:read('*a')); h:close(); return v
end
local shared=read_fixture('geopedia-original-unlocks.json')
local index=read_fixture('geopedia-original-index.json')
assert(shared.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
local expected={}
for _,row in ipairs(shared.entries) do
    if row.milestone=='M4' and row.minimum_platform_level==3 and not row.collectible then
        for _,title in ipairs(index.entries) do
            if title.concept==row.concept then expected[#expected+1]={id=row.id,en=title.original_title['en-US'],pt=title.original_title['pt-BR']} end
        end
    end
end
assert(#expected==9)
local function advanced_status(person, earned)
    local count,before=writes,GSA.codec.encode(person.account)
    local result=assert(Advanced.status(person))
    assert(#result==9)
    for i,row in ipairs(result) do
        assert(row.id==expected[i].id and row.en==expected[i].en and row.pt==expected[i].pt and row.unlocked==earned, GSA.codec.encode({actual=row,expected=expected[i],earned=earned}))
    end
    assert(writes==count and GSA.codec.encode(person.account)==before)
end
local function advanced_message(person,lang,earned)
    local prior,count,before=#chat,writes,GSA.codec.encode(person.account)
    commands.gsageoadvanced(person,'gsageoadvanced',lang)
    assert(#chat==prior+11 and writes==count and GSA.codec.encode(person.account)==before)
    for i,row in ipairs(expected) do
        local prefix=lang=='en' and (earned and 'Unlocked' or 'Pending') or (earned and 'Desbloqueado' or 'Pendente')
        assert(chat[prior+i+1].recipient==person and chat[prior+i+1].message:find(prefix..' · '..row[lang],1,true))
    end
end
advanced_status(avenue,false)
advanced_message(avenue,'en',false)
advanced_status({account={}},false)
local _,guest_reason=Advanced.status(guest);assert(guest_reason=='login_required')
local damaged_save={account={[advanced_key]='corrupt'}}
local _,bad_reason=Advanced.status(damaged_save);assert(bad_reason=='invalid_receipt')
local saved_driver={account=avenue.account,dimension=5,x=2}
commands.gsastorycar(saved_driver)
local deployed=vehicles[#vehicles]
assert(#vehicles==old_id+1 and deployed.model==404 and deployed.dimension==5 and deployed.x==6)
advanced_status(saved_driver,false) -- purchased and deployed, not yet active
local oldtype=getElementType
getElementType=function(e) return e.model and 'vehicle' or (e.ped and 'ped' or 'player') end
local function actual_enter(vehicle,p,seat)
    source=vehicle; handlers[root].onVehicleEnter(p,seat); source=nil
end
local car_story_snapshot=GSA.codec.encode(avenue.account)
local book_writes=writes
handlers[deployed].onVehicleStartEnter(saved_driver) -- not completed entry
actual_enter(deployed,saved_driver,0) -- no authenticated driver in seat
deployed.driver=saved_driver
actual_enter(false,saved_driver,0)
actual_enter(deployed,saved_driver,1) -- passenger
actual_enter({model=404,driver=saved_driver},saved_driver,0) -- foreign vehicle
actual_enter(deployed,guest,0)
actual_enter(deployed,{ped=true,account=avenue.account},0)
actual_enter(deployed,buyer,0)
assert(writes==book_writes and GSA.codec.encode(avenue.account)==car_story_snapshot)
assert(GSA.story_vehicles.riddenBy(saved_driver,'car')==deployed)
local original_paid=avenue.account[car_key]
avenue.account[car_key]='corrupt purchase receipt'
actual_enter(deployed,saved_driver,0)
assert(writes==book_writes and not avenue.account[advanced_key])
avenue.account[car_key]=original_paid
local saved_account=saved_driver.account
saved_driver.account={}
actual_enter(deployed,saved_driver,0)
saved_driver.account=saved_account
assert(writes==book_writes and not avenue.account[advanced_key])
fail_write=true;actual_enter(deployed,saved_driver,0);fail_write=false
assert(writes==book_writes and not avenue.account[advanced_key])
advanced_status(saved_driver,false)
actual_enter(deployed,saved_driver,0)
assert(writes==book_writes+1 and avenue.account[advanced_key]=='car-driver-v1')
advanced_status(saved_driver,true)
advanced_message(saved_driver,'pt',true)
advanced_status({account=avenue.account},true) -- reconnect/demotion retains book
advanced_status({account={}},false)
actual_enter(deployed,saved_driver,0)
assert(writes==book_writes+1)
local received=avenue.account[advanced_key]
avenue.account[advanced_key]=nil
assert(GSA.codec.encode(avenue.account)==car_story_snapshot)
avenue.account[advanced_key]=received
getElementType=oldtype
print('GSA_MTA_GEOPEDIA_M4_DRIVER_BOOK_PASS 9')
cancelled=false; handlers[deployed].onVehicleStartEnter(buyer); assert(cancelled)
local switched={account={}}
saved_driver.account=switched.account
assert(not GSA.story_vehicles.riddenBy(saved_driver,'car'))
source=saved_driver; handlers[root].onPlayerLogout(); source=nil
assert(deployed.destroyed and avenue.account[car_key]==paid)
advanced_status({account=avenue.account},true)
advanced_status(saved_driver,false)
do
    dofile(resource .. '/core/original_skill_tree.lua')
    dofile(resource .. '/server/skill_budget_reference.lua')
    local saved=GSA.codec.encode(avenue.account)
    local before=writes
    local u=assert(GSA.university_commission.earned(avenue.account)).xp
    local h=assert(GSA.drainage_commission.earned(avenue.account)).xp
    local total=505+u+h
    local from=#chat
    commands.gsaskillbook(avenue,'gsaskillbook','career','en')
    assert(#chat==from+9 and chat[from+1].message:find(('story 505 + University %d + City Hall %d = %d'):format(u,h,total),1,true))
    assert(chat[from+2].message:find(('earned %d'):format(math.floor(total/500)),1,true))
    assert(GSA.codec.encode(avenue.account)==saved and writes==before)
    print('GSA_MTA_SKILL_BUDGET_ACTUAL_RECEIPTS_PASS')
end
do
    dofile(resource .. '/core/original_sensor_quotes.lua')
    dofile(resource .. '/server/sensor_quote_reference.lua')
    local saved=GSA.codec.encode(avenue.account)
    local before=writes
    local from=#chat
    commands.gsasensorquote(avenue,'gsasensorquote','career','en','car')
    assert(#chat==from+5 and chat[from+2].message:find('global reputation 16',1,true))
    assert(chat[from+3].message:find('180 → 177',1,true)
        and chat[from+4].message:find('5000 → 4920',1,true)
        and chat[from+4].message:find('Blocked',1,true))
    assert(GSA.codec.encode(avenue.account)==saved and writes==before)
    print('GSA_MTA_SENSOR_QUOTE_ACTUAL_RECEIPT_PASS')
end
do
    local function career(person, lang, expected, only)
        local from, old_writes = #chat,writes
        local snapshot=person.account and GSA.codec.encode(person.account)
        commands.gsacareer(person,'gsacareer',lang)
        local lines={}
        for i=from+1,#chat do
            assert(chat[i].recipient==person and #chat[i].message<200)
            lines[#lines+1]=chat[i].message
        end
        if only then assert(#lines==1) end
        local all=table.concat(lines,'\n')
        for _,word in ipairs(expected) do assert(all:find(word,1,true),word..': '..all) end
        assert(writes==old_writes and (not snapshot or GSA.codec.encode(person.account)==snapshot))
        return all
    end
    local start={account={}}
    local inactive=career(start,'en',{'Act 1: 0/4 delivered','0 Coords, 0 XP, 0 reputation','HIST-01 · Commerce Street facades · Available in story','HIST-04 · Avenue Traffic Signs · Locked','/gsastorystart hist-01'})
    assert(not inactive:find('private radar',1,true) and not inactive:find('anchor-world',1,true))
    career(start,'pt',{'Ato 1: 0/4 entregues','Fachadas da Rua do Comércio · Disponível na história','Placas da Avenida · Bloqueada'})
    assert(Story.start(start,'calm')=='started')
    local first=career(start,'pt',{'HIST-01 · Fachadas da Rua do Comércio · Em andamento','Retome: /gsastory hist-01','Radar privado opcional','/gsastoryguide on pt','/gsastorysite','/gsastoryguide world pt', '/gsastorysite preview pt', '/gsastorysite status pt', '/gsastoryguide anchor pt', '/gsastoryguide anchor-world pt'})
    career(start,'en',{'/gsastorysite preview en','/gsastorysite status en','/gsastoryguide anchor en','/gsastoryguide anchor-world en'})
    assert(not first:find('/gsadrainguide',1,true) and not first:find('/gsastorybike',1,true))
    local act2={account={[key]=avenue.account[key]}}
    assert(Story.start(act2,'calm','HIST-02')=='started')
    local second=career(act2,'en',{'Resume: /gsastory hist-02','Optional private radar once a site is set','/gsadrainguide on','/gsadrainsite','/gsadrainguide world', '/gsadrainsite preview en', '/gsadrainsite status en', '/gsadrainguide anchor en', '/gsadrainguide anchor-world en'})
    career(act2,'pt',{'/gsadrainsite preview pt','/gsadrainsite status pt','/gsadrainguide anchor pt','/gsadrainguide anchor-world pt'})
    assert(not second:find('/gsastorysite',1,true) and not second:find('/gsastorybike',1,true))
    local two={account={[key]=avenue.account[key],[drainage_key]=avenue.account[drainage_key]}}
    career(two,'en',{'Act 1: 2/4 delivered','HIST-03 · Accessible sidewalk · Available in story','buy the bicycle','398 Coords'})
    two.account[shop_key]=avenue.account[shop_key]
    career(two,'pt',{'Próxima: /gsastorystart hist-03'})
    assert(Story.start(two,'calm','HIST-03')=='started')
    local third=career(two,'pt',{'Retome: /gsastory hist-03','/gsasidewalkguide on pt','Não concede crédito de levantamento','/gsasidewalksite','/gsastorybike','/gsasidewalkguide world pt', '/gsasidewalksite preview pt', '/gsasidewalksite status pt', '/gsasidewalkguide anchor pt', '/gsasidewalkguide anchor-world pt'})
    career(two,'en',{'/gsasidewalksite preview en','/gsasidewalksite status en','/gsasidewalkguide anchor en','/gsasidewalkguide anchor-world en'})
    assert(not third:find('/gsastoryscooter',1,true) and not third:find('/gsasignssite',1,true))
    local three={account={[key]=avenue.account[key],[drainage_key]=avenue.account[drainage_key],
        [hist03_key]=avenue.account[hist03_key],[shop_key]=avenue.account[shop_key]}}
    career(three,'pt',{'Ato 1: 3/4 entregues','compre a motoneta','1193 Coords'})
    three.account[scooter_key]=scooter_receipt
    assert(Story.start(three,'calm','HIST-04')=='started')
    local fourth=career(three,'en',{'Resume: /gsastory hist-04','/gsasignsguide on','It gives no survey credit.','/gsasignssite','/gsastoryscooter','/gsasignsguide world', '/gsasignssite preview en', '/gsasignssite status en', '/gsasignsguide anchor en', '/gsasignsguide anchor-world en'})
    career(three,'pt',{'/gsasignssite preview pt','/gsasignssite status pt','/gsasignsguide anchor pt','/gsasignsguide anchor-world pt'})
    assert(not fourth:find('/gsastorybike',1,true) and not fourth:find('/gsasidewalksite',1,true))
    local all=career(avenue,'en',{'Act 1: 4/4 delivered','505 XP, 16 reputation','HIST-05 is not playable','Survey car owned'})
    assert(not all:find('/gsastorystart hist-05',1,true) and not all:find('private radar',1,true) and not all:find('anchor-world',1,true))
    local not_yet={account={}}
    for k,v in pairs(avenue.account) do if k~=car_key then not_yet.account[k]=v end end
    career(not_yet,'pt',{'Ato 1: 4/4','Cotação do carro sedã: 4428 Coords'})
    career(guest,'pt',{'Entre na sua conta'},true)
    career({account={[key]='broken'}},'en',{'could not be verified'},true)
    career({account={[key]=avenue.account[key],[drainage_key]=avenue.account[drainage_key],[shop_key]='broken'}},'en',{'could not be verified'},true)
    career(start,'es',{'Usage / Uso'},true)
    -- A paid desk already uses the original exclusive acceptance gate.
    -- Intercept only the live gate verdict; no synthetic payment or unlock.
    local fresh={account={}}
    local old_active=GSA.drainage_commission.active_paid
    GSA.drainage_commission.active_paid=function(account) assert(account==fresh.account);return true end
    career(fresh,'en',{'Finish your active City Hall commission','/gsacitydrain status'})
    GSA.drainage_commission.active_paid=function() return nil end
    career(fresh,'en',{'could not be verified'},true)
    GSA.drainage_commission.active_paid=old_active
    local old_uni=GSA.university_commission.active_paid
    GSA.university_commission.active_paid=function(account) assert(account==fresh.account);return true end
    career(fresh,'pt',{'Conclua o trabalho ativo da Universidade','/gsauniversity offers'})
    GSA.university_commission.active_paid=old_uni
    local prior, replacement, read = {},{},getAccountData
    local changing={account=prior}
    getAccountData=function(account,field)
        local value=read(account,field)
        if account==prior then changing.account=replacement end
        return value
    end
    local n,old_writes=#chat,writes
    commands.gsacareer(changing,'gsacareer','en')
    assert(#chat==n+1 and chat[#chat].recipient==changing
        and chat[#chat].message:find('could not be verified',1,true) and writes==old_writes
        and next(prior)==nil and next(replacement)==nil)
    getAccountData=read
    -- The same four active accounts have their own existing commands,
    -- yet the dashboard never calls them or changes any committed bytes.
    local workflow={{start,'gsastory'},{act2,'gsadrain'},{two,'gsasidewalk'},{three,'gsasigns'}}
    for _,row in ipairs(workflow) do
        local field=row[2]
        for _,suffix in ipairs({'capture','offload','redact','review','deliver'}) do
            assert(type(commands[field..suffix])=='function')
        end
        for _,lang in ipairs({'en','pt'}) do
            local actual=career(row[1],lang,{'/'..field..'capture','/'..field..'offload',
                '/'..field..'redact','/'..field..'review','/'..field..'deliver'})
            assert(actual:find(lang=='en' and 'no approval is implied' or 'sem aprovação implícita',1,true))
            for _,other in ipairs(workflow) do
                if other[2]~=field then
                    assert(not actual:find('/'..other[2]..'capture',1,true))
                    assert(not actual:find('/'..other[2]..'deliver',1,true))
                end
            end
        end
    end
    for _,entry in ipairs({{fresh,'en'},{avenue,'pt'}}) do
        local actual=career(entry[1],entry[2],{})
        for _,row in ipairs(workflow) do assert(not actual:find('/'..row[2]..'capture',1,true)) end
    end
    print('GSA_MTA_ACT1_CAREER_FIELD_OFFICE_DISCOVERY_PASS 4 8')
    print('GSA_MTA_CAREER_DASHBOARD_PASS 16')
    print('GSA_MTA_CAREER_PRIVATE_GUIDE_DISCOVERY_PASS 4')
    print('GSA_MTA_CAREER_SITE_PREPARATION_DISCOVERY_PASS 4')
    print('GSA_MTA_ACT1_CAREER_ANCHOR_DISCOVERY_PASS 4 8')
end
do
    -- Both accounts have the same completed prerequisites; only the alternate
    -- account owns the required platform. The returned ownership is real:
    -- exercise the existing Shop.inspect, not a forged receipt.
    local cases={
        {mission='HIST-03', platform='bicycle', fields={key,drainage_key}, purchase=shop_key,
            next_key=hist03_key},
        {mission='HIST-04', platform='scooter', fields={key,drainage_key,hist03_key,shop_key},
            purchase=scooter_key, next_key='gsa.story.hist04.v1'}
    }
    for _,case in ipairs(cases) do
        local prior,alternate={},{}
        for _,field in ipairs(case.fields) do
            prior[field]=assert(avenue.account[field])
            alternate[field]=prior[field]
        end
        alternate[case.purchase]=assert(avenue.account[case.purchase])
        local person={account=prior}
        local a,b=GSA.codec.encode(prior),GSA.codec.encode(alternate)
        local before=writes
        assert(Story.start(person,'ordinary',case.mission)==case.platform..'_required')
        local inspect=Shop.inspect
        Shop.inspect=function(p,platform)
            assert(p==person and platform==case.platform and p.account==prior)
            p.account=alternate
            local offer,owner,reason=inspect(p,platform)
            assert(offer and offer.owned and owner==alternate)
            p.account=prior
            return offer,owner,reason
        end
        local outcome=Story.start(person,'ordinary',case.mission)
        Shop.inspect=inspect
        assert(outcome=='login_required', 'foreign '..case.platform..' ownership: '..outcome)
        assert(not prior[case.next_key] and not alternate[case.next_key] and writes==before
            and GSA.codec.encode(prior)==a and GSA.codec.encode(alternate)==b)
        -- Legitimate same-account owner still accepts the same mission once.
        local legitimate={account=alternate}
        assert(Story.start(legitimate,'ordinary',case.mission)=='started')
        assert(Story.start(legitimate,'ordinary',case.mission)=='already_started')
        assert(writes==before+1 and GSA.codec.encode(prior)==a)
    end
    print('GSA_MTA_STORY_PLATFORM_OWNER_PASS 2')
end
do
    -- Actual completed Act 1 and paid car receipt, not a forged ownership
    -- flag. Verify gate is read-only and invalidates a stale host grant.
    local original=GSA.codec.encode(avenue.account)
    local account=GSA.codec.decode(original)
    local person={account=account}
    local before=writes
    assert(select(2,Story.busAcceptanceGate(guest))=='login_required')
    assert(select(2,Story.busAcceptanceGate({account={}}))=='mission_locked')
    local paid=account[car_key];account[car_key]=nil
    assert(select(2,Story.busAcceptanceGate(person))=='car_required')
    account[car_key]=paid
    local gate=assert(Story.busAcceptanceGate(person))
    assert(gate.validate())
    local city,uni=GSA.drainage_commission,GSA.university_commission
    local a,b=city.active_paid,uni.active_paid
    city.active_paid=function()return true end
    assert(select(2,gate.validate())=='paid_city_hall_active')
    city.active_paid=a;uni.active_paid=function()return true end
    assert(select(2,gate.validate())=='paid_university_active')
    uni.active_paid=function()return nil end
    assert(select(2,gate.validate())=='invalid_paid_university')
    uni.active_paid=b
    city.active_paid=nil
    assert(select(2,gate.validate())=='invalid_paid_city_hall')
    city.active_paid=a
    -- Foreign receipt result from a switched login must not qualify.
    local foreign=GSA.codec.decode(original);local inspect=Shop.inspect
    Shop.inspect=function(p,platform)
        p.account=foreign;local result,owner,reason=inspect(p,platform)
        p.account=account;return result,owner,reason
    end
    assert(select(2,gate.validate())=='login_required')
    Shop.inspect=inspect
    person.account=foreign
    assert(select(2,gate.validate())=='login_required')
    person.account=account
    local receipt=GSA.codec.decode(paid);receipt.paid_coords=receipt.paid_coords-1
    account[car_key]=GSA.codec.encode(receipt)
    assert(select(2,gate.validate())=='eligibility_changed')
    account[car_key]=paid
    -- Change persisted evidence while validating the paid slot.
    local old_act=account[hist03_key]
    city.active_paid=function()
        local c=GSA.codec.decode(old_act);c.variant=c.variant=='calm' and 'ordinary' or 'calm'
        account[hist03_key]=GSA.codec.encode(c);return false
    end
    assert(select(2,gate.validate())=='eligibility_changed')
    city.active_paid=a;account[hist03_key]=old_act
    assert(gate.validate() and GSA.codec.encode(account)==original and writes==before)
    print('GSA_MTA_BUS_ACCEPTANCE_GATE_PASS 12')
end
do
    -- Compose the real career gate with an actual canonical host account
    -- record. No player command begins HIST-05, and no settlement exists.
    for _,m in ipairs({'bus_lane','bus_assignment_clock'}) do dofile(resource..'/core/'..m..'.lua') end
    dofile(resource..'/server/bus_assignment_host.lua')
    dofile(resource..'/server/bus_campaign_protection.lua')
    local Host=GSA.bus_assignment_host
    local a=GSA.codec.decode(GSA.codec.encode(avenue.account))
    local other=GSA.codec.decode(GSA.codec.encode(avenue.account))
    local p={account=a}
    local old_name,old_time=getAccountName,getTime
    function getAccountName(account) return account==a and 'bus-test' or 'other-test' end
    function getTime()return 23,59 end
    local old_tick=tick
    local k='gsa.story.hist05.assignment.v1'
    local bind=assert(Host.bind(p))
    local count=writes
    assert(Host.active_for_account(a)==false and not bind.resume())
    false_ack={account=a,key=k}
    assert(select(2,bind.begin('bus-a'))=='unverified_assignment' and not a[k] and writes==count)
    false_ack=nil
    local opened=assert(bind.begin('bus-a'))
    assert(opened.calendar_s==86340 and opened.state_after_clock=='Aceito' and opened.expired==false
        and opened.status=='on_time' and writes==count+1 and Host.active_for_account(a))
    local function career(lang,...)
        local before,old_writes=#chat,writes
        local raw=GSA.codec.encode(a)
        commands.gsacareer(p,'gsacareer',lang)
        local lines={}
        for i=before+1,#chat do
            assert(chat[i].recipient==p and #chat[i].message<200)
            lines[#lines+1]=chat[i].message
        end
        assert(GSA.codec.encode(a)==raw and old_writes==writes)
        local result=table.concat(lines,'\n')
        for _,needle in ipairs({...}) do assert(result:find(needle,1,true),result) end
        assert(not result:find('/gsastorystart hist-05',1,true))
        return result
    end
    local visible=career('en','Act 1: 4/4 delivered','HIST-05 is not playable','assignment: on time','/gsabusclock en','Paid jobs remain blocked')
    assert(not visible:find('/gsastorycar',1,true))
    career('pt','contrato HIST-05 confirmado: no prazo','/gsabusclock pt')
    local saved=a[k]
    assert(not bind.begin('bus-b') and a[k]==saved and writes==count+1)
    assert(bind.current_assignment(p,a).id=='bus-a' and not bind.current_assignment(p,other))
    local adapter=assert(GSA.bus_campaign_protection.bind(p,'bus-a',bind.current_assignment))
    assert(#adapter.inspect().batches==0)
    commands.gsacitydrain(p,'gsacitydrain','start','7')
    assert(chat[#chat].message:find('active Bus Corridor',1,true) and writes==count+1)
    commands.gsauniversity(p,'gsauniversity','accept')
    assert(chat[#chat].message:find('active Bus Corridor',1,true) and writes==count+1)
    tick=tick+1000;assert(bind.advance().calendar_s==86400 and writes==count+2)
    local resumed=assert(Host.bind(p))
    tick=tick+990000
    assert(resumed.resume().calendar_s==86400 and writes==count+2)
    tick=tick+1000;assert(resumed.advance().calendar_s==86460)
    assert(not bind.advance() and not adapter.inspect() and writes==count+3)
    local exact=a[k]
    p.account=other;assert(not resumed.advance() and not resumed.current_assignment(p,a));p.account=a
    a[k]=exact..' ';assert(Host.active_for_account(a)==nil and not resumed.current_assignment(p,a))
    assert(career('en','could not be verified')=='[GSA Story] Campaign or paid receipt could not be verified.')
    commands.gsacitydrain(p,'gsacitydrain','start','7')
    assert(chat[#chat].message:find('verify its saved record',1,true))
    a[k]=exact
    tick=tick+36*60*1000-2000
    assert(resumed.advance().status=='late' and Host.active_for_account(a)==true)
    career('en','assignment: late','Paid jobs remain blocked')
    tick=tick+1;assert(resumed.advance().expired and Host.active_for_account(a)==false)
    local expired=career('pt','contrato HIST-05 confirmado: expirado','sem entrega disponível')
    assert(not expired:find('Trabalhos pagos bloqueados',1,true))
    local reader=getAccountData
    getAccountData=function(owner,field)
        local value=reader(owner,field)
        if owner==a and field==k then p.account=other end
        return value
    end
    assert(career('en','could not be verified')=='[GSA Story] Campaign or paid receipt could not be verified.')
    getAccountData=reader;p.account=a
    print('GSA_MTA_BUS_CAREER_COMMITTED_CLOCK_PASS 6')
    assert(not resumed.begin('bus-b') and other[k]==nil)
    getAccountName,getTime=old_name,old_time;tick=old_tick
    print('GSA_MTA_BUS_HOST_ASSIGNMENT_PASS 11')
end
do
    -- Native API double, genuine paid car deployment/accepted assignment.
    -- Only an empty reconciled store is needed to establish the guard.
    for _,m in ipairs({'bus_photo_offload','bus_photo_buffer','bus_field_admission','bus_lane_adapter','bus_course_occlusion','bus_wagon_motion','bus_inertial_truth','bus_truth_resampler','navigation','bus_sky_replay','original_common_gnss_reference','original_cell_multipath_reference','bus_gnss_observation','bus_observed_nav','bus_mems_observation','bus_modeled_nav_replay','bus_observation_clock','gimbalina_recovery','original_city_lens_cleaning_reference','original_city_camera_environment_reference','bus_capture_readiness','bus_sweep_outcomes','panoramic_visibility','panoramic_quality','bus_reference_thumbnail','bus_reference_sweep','bus_reference_packet'}) do dofile(resource..'/core/'..m..'.lua') end
    dofile(resource..'/server/bus_route_declaration.lua')
    dofile(resource..'/server/bus_field_host.lua')
    local Host=GSA.bus_assignment_host
    local Field=GSA.bus_field_host
    local a=GSA.codec.decode(GSA.codec.encode(avenue.account))
    local other=GSA.codec.decode(GSA.codec.encode(avenue.account))
    local p={account=a,dimension=5,x=1}
    local old_type,old_name,old_seat,old_time=getElementType,getAccountName,getPedOccupiedVehicleSeat,getTime
    function getAccountName(owner)return owner==a and 'field-host' or 'other-host' end
    function getElementType(e)return e.model and 'vehicle' or 'player' end
    function getPedOccupiedVehicleSeat(person)return person.seat end
    function getTime()return 10,0 end
    local old_tick=tick
    local assignment=assert(Host.bind(p))
    assert(assignment.begin('field-host-a').calendar_s==36000)
    local saved_handler,saved_timer=addEventHandler,setTimer
    addEventHandler=function()return true end
    setTimer=function(_,interval,loops)assert(interval==30000 and loops==0);return {} end
    dofile(resource..'/server/bus_calendar_session.lua')
    addEventHandler,setTimer=saved_handler,saved_timer
    assert(GSA.bus_calendar_session.attach(p,assignment)==assignment)
    local queued={}
    local store={career_scope=function()return 'field-host' end,
        list_assignment=function(id,done)
            assert(id=='field-host-a');queued[#queued+1]=function()done(true,{}) end
        end,read=function()error('empty ledger must not request rows') end,
        read_manifest=function()error('empty ledger must not request manifests') end}
    local function flush()
        while #queued>0 do table.remove(queued,1)() end
    end
    local calls,reason,lease=0,nil,nil
    local function done(v,e)calls=calls+1;lease,reason=v,e end
    assert(not Field.open(p,assignment,store,done) and reason=='owned_driver_required')
    commands.gsastorycar(p)
    local car=vehicles[#vehicles]
    car.driver=p;p.vehicle=car;p.seat=1
    assert(not Field.open(p,assignment,store,done) and reason=='owned_driver_required')
    p.seat=0
    assert(not Field.open(p,assignment,{career_scope=function()return 'wrong' end},done) and reason=='invalid_career_store')
    assert(not Field.open(p,{},store,done) and reason=='invalid_assignment')
    assert(not Field.open(p,Host.bind({account=other}),store,done) and reason=='invalid_assignment')
    local another_anchor=assert(Host.bind(p));assert(another_anchor.resume())
    assert(not Field.open(p,another_anchor,store,done) and reason=='invalid_assignment')
    local advance=assignment.advance
    assignment.advance=function()return {id='field-host-a'} end
    assert(not Field.open(p,assignment,store,done) and reason=='invalid_assignment')
    assignment.advance=advance
    calls=0;assert(Field.open(p,assignment,store,done) and calls==0)
    assert(not Field.can_voluntarily_retire(car) and Field.can_voluntarily_retire({}))
    assert(not Field.open(p,assignment,store,function(v,e)assert(not v and e=='field_session_exists')end))
    p.account=other;flush();assert(calls==1 and not lease and reason=='field_host_changed')
    assert(Field.can_voluntarily_retire(car))
    p.account=a;calls=0
    assert(Field.open(p,assignment,store,done));flush()
    assert(calls==1 and lease and not reason)
    local first=assert(lease.sample())
    assert(first.assignment_id=='field-host-a' and first.calendar_s==36000 and first.lane_open and first.pending_count==0)
    local marked=assert(lease.admission_watermarks())
    assert(marked.career_id=='field-host' and marked.assignment_id=='field-host-a'
        and marked.committed_calendar_s==36000 and marked.last_calendar_s==-1 and marked.pending_count==0)
    local old_clock,written_marks=a['gsa.story.hist05.assignment.v1'],writes
    tick=tick+1000
    assert(lease.admission_watermarks().committed_calendar_s==36000
        and old_clock==a['gsa.story.hist05.assignment.v1'] and written_marks==writes)
    assert(lease.sample().calendar_s==36060)
    assert(lease.admission_watermarks().committed_calendar_s==36060)
    p.seat=1;assert(not lease.sample());p.seat=0
    car.dimension=6;assert(not lease.sample());car.dimension=5
    p.account=other;assert(not lease.sample() and not lease.admission_watermarks());p.account=a
    assert(not Field.open(p,assignment,store,function(v,e)assert(not v and e=='field_session_exists')end))
    do
        -- Confirmed loss inspection must survive an ordinary exit from the
        -- exact native car. The clock, buffer, account and protected store
        -- remain unchanged; this API exposes no capture or deletion command.
        local native_confirm=GSA.story_vehicles.isConfirmedVehicleLoss
        local loss_serial=1
        local lost=true
        GSA.story_vehicles.isConfirmedVehicleLoss=function(person,platform,v)
            return lost and person==p and platform=='car' and v==car and person.account==a,loss_serial
        end
        local function inspect_loss(change)
            local called,view,error=0,nil,nil
            Field.inspect_confirmed_loss(p,function(r,e)called=called+1;view,error=r,e end)
            if change then change() end
            flush();assert(called==1)
            return view,error
        end
        local loss_clock,loss_writes=a['gsa.story.hist05.assignment.v1'],writes
        p.seat=1;car.driver=nil;p.vehicle=nil
        assert(not lease.sample())
        local loss=assert(inspect_loss())
        assert(loss.career_id=='field-host' and loss.assignment_id=='field-host-a' and loss.loss_serial==1
            and loss.pending_count==0 and #loss.pending_sample_ids==0 and #loss.protected_sample_ids==0
            and loss.committed_calendar_s==36060 and not loss.expired)
        assert(inspect_loss(function()loss_serial=2 end)==nil)
        assert(select(2,inspect_loss(function()lost=false end))=='loss_scope_changed')
        assert(select(2,inspect_loss())=='confirmed_loss_required')
        lost=true
        assert(select(2,inspect_loss(function()p.account=other end))=='loss_scope_changed')
        p.account=a
        assert(inspect_loss().loss_serial==2 and a['gsa.story.hist05.assignment.v1']==loss_clock and writes==loss_writes)
        p.seat=0;car.driver=p;p.vehicle=car
        assert(lease.close() and not lease.close() and not lease.sample() and not lease.admission_watermarks())
        assert(select(2,inspect_loss())=='no_field_session')
        -- Prepare an independent lease using the real buffer, with test
        -- records admitted only by this deterministic server-side fixture.
        local seed_constructor=GSA.bus_field_admission.from_protected_seed
        local bind_protection=GSA.bus_campaign_protection.bind
        local retained_guard,inject_overlap
        GSA.bus_campaign_protection.bind=function(...)
            local protection=bind_protection(...)
            local read=protection.loss_recovery_scope
            protection.loss_recovery_scope=function(store,vehicle,serial,done)
                return read(store,vehicle,serial,function(result,err,guard)
                    if result then
                        assert(type(guard)=='function' and guard())
                        retained_guard=guard
                        if inject_overlap then result.protected_sample_ids={'camera-360-front_000000'} end
                    end
                    done(result,err,guard)
                end)
            end
            return protection
        end
        local seeded
        GSA.bus_field_admission.from_protected_seed=function(...)
            seeded=seed_constructor(...)
            return seeded
        end
        assert(not Field.open(p,assignment,store,function(v,e)assert(not v and e=='owned_driver_required')end))
        lost=false
        calls=0
        assert(Field.open(p,assignment,store,done));flush()
        lost=true
        GSA.bus_field_admission.from_protected_seed=seed_constructor
        GSA.bus_campaign_protection.bind=bind_protection
        assert(calls==1 and lease and seeded)
        local buffer=seeded.buffer
        local a_id,b_id='camera-360-front_000000','camera-360-front_000001'
        local function add(id)
            return buffer:append({sample_id=id,sensor_id='camera-360-front',
                timestamp_s=36060,quality_pass=true,packet={raw=id}},2)
        end
        assert(add(a_id)==1)
        p.seat=1;car.driver=nil;p.vehicle=nil
        local pending=assert(inspect_loss())
        assert(pending.pending_count==1 and pending.pending_sample_ids[1]==a_id
            and not lease.close() and buffer.count()==1)
        pending.pending_sample_ids[1]='tampered'
        assert(inspect_loss().pending_sample_ids[1]==a_id)
        assert(select(2,inspect_loss(function()assert(add(b_id)==1)end))=='loss_scope_changed')
        assert(buffer.count()==2 and inspect_loss().pending_sample_ids[2]==b_id)
        local function apply_loss(change)
            local called,view,err=0,nil,nil
            Field.apply_confirmed_loss(p,function(r,e)called=called+1;view,err=r,e end)
            if change then change() end
            flush();assert(called==1)
            return view,err
        end
        inject_overlap=true
        assert(select(2,apply_loss())=='overlapping_photo_custody' and buffer.count()==2)
        inject_overlap=false
        assert(retained_guard and not retained_guard())
        local transfer=assert(buffer:lease_pending('fixture'))
        assert(select(2,inspect_loss())=='offloading' and select(2,apply_loss())=='offloading')
        assert(transfer.pause() and select(2,inspect_loss())=='resolve_prior_offload'
            and select(2,apply_loss())=='resolve_prior_offload')
        -- Dispose only this test fixture through the buffer's existing
        -- separately verified transfer seam; the loss host made no writes.
        local retry=assert(buffer:lease_pending('fixture'))
        assert(retry.release_verified({id='fixture',contract='HIST-05',sha256=string.rep('a',64),
            protected_at_s=36061,transition={pending_transfer_completed=true,
                pending_sample_ids={},storage_units_used=0,protected_sample_ids={a_id,b_id}}},
            function()return true end)==2)
        local c_id,d_id='camera-360-front_000002','camera-360-front_000003'
        assert(add(c_id)==1)
        assert(select(2,apply_loss(function()lost=false end))=='loss_scope_changed' and buffer.count()==1)
        lost=true
        assert(select(2,apply_loss(function()assert(add(d_id)==1)end))=='loss_scope_changed' and buffer.count()==2)
        local applied=assert(apply_loss())
        assert(applied.loss_serial==2 and applied.lost_count==2 and applied.lost_sample_ids[1]==c_id
            and applied.lost_sample_ids[2]==d_id and applied.pending_count==0 and #applied.pending_sample_ids==0
            and #applied.protected_sample_ids==0 and applied.committed_calendar_s==36060 and not applied.expired)
        assert(buffer.count()==0 and select(2,apply_loss())=='loss_already_applied'
            and select(2,add(c_id))=='duplicate_photo')
        assert(lease.close() and buffer.count()==0 and a['gsa.story.hist05.assignment.v1']==loss_clock
            and writes==loss_writes)
        print('GSA_MTA_BUS_FIELD_PENDING_LOSS_COMMIT_PASS 9')
        p.seat=0;car.driver=p;p.vehicle=car
        GSA.story_vehicles.isConfirmedVehicleLoss=native_confirm
        print('GSA_MTA_BUS_FIELD_CONFIRMED_LOSS_PREFLIGHT_PASS 10')
        -- Exercise the genuine registered native event and deferred timer
        -- through the real vehicle watcher, host, and protected readback.
        local saved_timer, saved_blown, saved_istimer, saved_kill = setTimer,isVehicleBlown,isTimer,killTimer
        local loss_timers={}
        setTimer=function(fn,ms,count)
            assert(ms==50 and count==1)
            local t={fn=fn,active=true};loss_timers[#loss_timers+1]=t;return t
        end
        isVehicleBlown=function(v)return v.blown==true end
        isTimer=function(t)return t.active end
        killTimer=function(t)t.active=false;return true end
        local function native_event(name)
            source=car;handlers[car][name](p);source=nil
        end
        local function fire()
            local t=loss_timers[#loss_timers];assert(t.active);t.active=false;t.fn()
        end
        GSA.bus_field_admission.from_protected_seed=function(...)
            seeded=seed_constructor(...);return seeded
        end
        calls=0
        assert(Field.open(p,assignment,store,done));flush()
        GSA.bus_field_admission.from_protected_seed=seed_constructor
        assert(calls==1 and lease and seeded)
        local resumed_marks=assert(lease.admission_watermarks())
        assert(resumed_marks.sensors.front.next_sequence==4 and resumed_marks.last_calendar_s==36060)
        buffer=seeded.buffer
        a_id='camera-360-front_000004'
        assert(add(a_id)==1)
        p.seat=1;car.driver=nil;p.vehicle=nil;p.dead=true
        native_event('onVehicleExplode');fire()
        assert(buffer.count()==1 and #queued==0 and not GSA.story_vehicles.isConfirmedVehicleLoss(p,'car',car))
        native_event('onVehicleExplode');native_event('onVehicleExplode')
        assert(#loss_timers==2 and buffer.count()==1)
        car.blown=true;fire()
        assert(buffer.count()==1 and #queued>0)
        native_event('onVehicleExplode');assert(#loss_timers==2)
        assert(not Field.on_confirmed_vehicle_loss(p,{},1))
        assert(not Field.on_confirmed_vehicle_loss(p,car,2))
        flush()
        assert(buffer.count()==0 and select(2,add(a_id))=='duplicate_photo')
        assert(select(2,apply_loss())=='loss_already_applied')
        assert(lease.close() and a['gsa.story.hist05.assignment.v1']==loss_clock and writes==loss_writes)
        car.blown=false;native_event('onVehicleRespawn');p.dead=false;p.seat=0;car.driver=p;p.vehicle=car
        -- A confirmed loss whose custody read is still outstanding must
        -- not erase the field after a native respawn invalidates its ordinal.
        GSA.bus_field_admission.from_protected_seed=function(...)
            seeded=seed_constructor(...);return seeded
        end
        calls=0;assert(Field.open(p,assignment,store,done));flush()
        GSA.bus_field_admission.from_protected_seed=seed_constructor
        assert(calls==1 and lease and seeded)
        local resumed=assert(lease.admission_watermarks())
        assert(resumed.sensors.front.next_sequence==5 and resumed.last_calendar_s==36060)
        buffer=seeded.buffer;a_id='camera-360-front_000005';assert(add(a_id)==1)
        native_event('onVehicleExplode');car.blown=true;fire()
        assert(#queued>0 and buffer.count()==1)
        car.blown=false;native_event('onVehicleRespawn');flush()
        assert(buffer.count()==1 and not lease.close() and #queued==0)
        assert(not Field.on_confirmed_vehicle_loss(p,car,2) and buffer.count()==1)
        local cleanup=assert(buffer:lease_pending('native-loss-fixture'))
        assert(cleanup.release_verified({id='native-loss-fixture',contract='HIST-05',sha256=string.rep('a',64),
            protected_at_s=36061,transition={pending_transfer_completed=true,
                pending_sample_ids={},storage_units_used=0,protected_sample_ids={a_id}}},
            function()return true end)==1)
        assert(lease.close() and a['gsa.story.hist05.assignment.v1']==loss_clock and writes==loss_writes)
        setTimer,isVehicleBlown,isTimer,killTimer=saved_timer,saved_blown,saved_istimer,saved_kill
        print('GSA_MTA_BUS_NATIVE_CONFIRMED_LOSS_DISPATCH_PASS 12')
        print('GSA_MTA_BUS_LOST_SEQUENCE_FLOOR_PASS 2')
    end
    -- The independent calendar keeps connected time across a closed
    -- field session. A new field lease must not reanchor it.
    tick=tick+1000;assert(assignment.advance().calendar_s==36120)
    calls=0;assert(Field.open(p,assignment,store,done));flush();assert(calls==1 and lease)
    assert(lease.sample().calendar_s==36120 and lease.sample().route==nil)
    assert(lease.close())
    -- A declared rotated rigid map frame is independent of car/player
    -- position. These API-double coordinates are not native map placement.
    local Routes=GSA.bus_route_declaration
    local map={id='port_waterfront_bus_corridor',dimension=5,interior=0,
        corner={100,200,10},port_end={330,200,10},waterfront_end={100,-30,10},stops={}}
    for i=1,3 do
        local offset=90+40*i
        map.stops[string.format('bus_stop_port_%02d',i)]={100+offset,194,12}
        map.stops[string.format('bus_stop_waterfront_%02d',i)]={106,200-offset,12}
    end
    local wrong=GSA.codec.decode(GSA.codec.encode(map));wrong.port_end[1]=329
    assert(not Routes.declare(wrong))
    wrong=GSA.codec.decode(GSA.codec.encode(map));wrong.waterfront_end[2]=-31
    assert(not Routes.declare(wrong))
    wrong=GSA.codec.decode(GSA.codec.encode(map));wrong.stops.bus_stop_port_01[2]=200
    assert(not Routes.declare(wrong))
    wrong=GSA.codec.decode(GSA.codec.encode(map));wrong.stops.bus_stop_port_01=nil
    assert(not Routes.declare(wrong))
    wrong=GSA.codec.decode(GSA.codec.encode(map));wrong.interior=1
    assert(not Routes.declare(wrong))
    local route=assert(Routes.declare(map))
    local placed=GSA.codec.decode(GSA.codec.encode(map))
    placed.upload_anchors={}
    for _,row in ipairs(GSA.bus_photo_offload.original_anchors()) do
        local e,n,u=row.position_enu[1]-500900,row.position_enu[2]-7400900,row.position_enu[3]-100
        placed.upload_anchors[row.object_id]={100+n,200-e,10+u}
    end
    wrong=GSA.codec.decode(GSA.codec.encode(placed));wrong.upload_anchors.unload_point_north[1]=wrong.upload_anchors.unload_point_north[1]+.021
    assert(not Routes.declare(wrong))
    wrong=GSA.codec.decode(GSA.codec.encode(placed));wrong.upload_anchors.office_entry=nil
    assert(not Routes.declare(wrong))
    wrong=GSA.codec.decode(GSA.codec.encode(placed));wrong.upload_anchors.fake={100,200,10}
    assert(not Routes.declare(wrong))
    local with_upload=assert(Routes.declare(placed))
    placed.upload_anchors.office_entry[1]=0
    car.x,car.y,car.z=100,200,10
    assert(select(2,Routes.unload_location(route,car))=='upload_anchors_not_declared')
    assert(not assert(Routes.unload_location(with_upload,car)).near)
    car.x,car.y,car.z=-360,650,300
    local near=assert(Routes.unload_location(with_upload,car))
    assert(near.near and near.reference_enu_m[1]==500450 and near.reference_enu_m[2]==7400440
        and near.nearest_anchor_id=='unload_point_north' and near.horizontal_distance_m==10)
    near.reference_enu_m[1]=0
    assert(Routes.unload_location(with_upload,car).near)
    -- Same-distance Office entrance and Wi-Fi midpoint resolves in
    -- original manifest order; southern anchor and nearest Wi-Fi are exact.
    do
    car.x,car.y,car.z=-795.5,868,300
    local tie=assert(Routes.unload_location(with_upload,car))
    assert(tie.near and tie.nearest_anchor_id=='office_entry' and tie.horizontal_distance_m==.5)
    car.x=-796
    local wifi=assert(Routes.unload_location(with_upload,car))
    assert(wifi.near and wifi.nearest_anchor_id=='wifi_zone_office' and wifi.horizontal_distance_m==0)
    car.x,car.y=-798,875
    local south=assert(Routes.unload_location(with_upload,car))
    assert(south.near and south.nearest_anchor_id=='unload_point' and south.horizontal_distance_m==0)
    end
    car.x,car.y,car.z=-360,650,300
    car.y=649.999;assert(not Routes.unload_location(with_upload,car).near)
    car.dimension=6;assert(not Routes.unload_location(with_upload,car));car.dimension=5
    print('GSA_MTA_BUS_DECLARED_UPLOAD_LOCATION_PASS 9')
    car.x,car.y,car.z=-360,650,300
    calls=0;assert(Field.open(p,assignment,store,done,with_upload));flush();assert(calls==1 and lease)
    local before_writes=writes
    local before_clock=a['gsa.story.hist05.assignment.v1']
    tick=tick+500 -- read-only location must not checkpoint this elapsed time.
    local witness=assert(lease.upload_location())
    assert(witness.near and witness.career_id=='field-host' and witness.assignment_id=='field-host-a'
        and witness.pending_count==0 and writes==before_writes and a['gsa.story.hist05.assignment.v1']==before_clock)
    witness.reference_enu_m[1]=0;assert(lease.upload_location().reference_enu_m[1]==500450)
    p.seat=1;assert(not lease.upload_location());p.seat=0
    local read_position=getElementPosition
    local reads=0
    getElementPosition=function(element)
        if element==car then
            reads=reads+1
            if reads==2 then car.y=649.999 end
        end
        return read_position(element)
    end
    assert(select(2,lease.upload_location())=='native_pose_changed')
    getElementPosition=read_position
    assert(not lease.upload_location().near)
    do
    -- Two consistent-authority reads must also agree which original
    -- anchor is nearest, even when both are inside the same 10 m gate.
    car.x,car.y=-795.499,868
    reads=0
    getElementPosition=function(element)
        if element==car then
            reads=reads+1
            if reads==2 then car.x=-795.501 end
        end
        return read_position(element)
    end
    assert(select(2,lease.upload_location())=='native_pose_changed')
    getElementPosition=read_position
    local wifi=assert(lease.upload_location())
    assert(wifi.near and wifi.nearest_anchor_id=='wifi_zone_office')
    -- Stable movement toward the same anchor (within declaration
    -- tolerance) returns the second actual read, not a rounded distance.
    reads=0
    getElementPosition=function(element)
        if element==car then reads=reads+1;if reads==2 then car.x=-795.502 end end
        return read_position(element)
    end
    local stable=assert(lease.upload_location())
    assert(stable.near and stable.nearest_anchor_id=='wifi_zone_office'
        and stable.horizontal_distance_m<wifi.horizontal_distance_m)
    getElementPosition=read_position
    print('GSA_MTA_BUS_NEAREST_UPLOAD_CONSISTENCY_PASS 3')
    end
    car.x,car.y,car.z=-360,650,300;reads=0
    getElementPosition=function(element)
        if element==car then reads=reads+1;if reads==2 then p.account=other end end
        return read_position(element)
    end
    assert(not lease.upload_location())
    getElementPosition=read_position;p.account=a
    assert(writes==before_writes and a['gsa.story.hist05.assignment.v1']==before_clock)
    assert(lease.close() and not lease.upload_location())
    print('GSA_MTA_BUS_FIELD_UPLOAD_LOCATION_PASS 7')
    ;(function()
        -- Isolated native API double for modeled packet custody. A trusted
        -- server test may seed its own private buffer; no client evidence.
        for _,m in ipairs({'bus_photo_batch','bus_photo_async'}) do dofile(resource..'/core/'..m..'.lua') end
        local constructor=GSA.bus_field_admission.from_protected_seed
        local owned
        GSA.bus_field_admission.from_protected_seed=function(...)
            owned=constructor(...);return owned
        end
        local rows,manifests={},{}
        local function later(fn)queued[#queued+1]=fn end
        local mock={career_scope=store.career_scope,
            list_assignment=function(_,cb)later(function()cb(true,{})end)end,
            read=function(id,cb)later(function()cb(true,rows[id])end)end,
            stage=function(row,cb)later(function()rows[row.id]=row;cb(true)end)end,
            commit=function(id,bytes,sha,stamp,guard,cb)later(function()
                assert(rows[id].bytes==bytes and rows[id].sha256==sha and guard())
                rows[id].stage='protected';rows[id].saved_at_s=stamp
                manifests[id]={id=id,contract='HIST-05',sha256=sha,committed_at_s=stamp}
                cb(true)
            end)end,
            read_manifest=function(id,cb)later(function()cb(true,manifests[id])end)end,
            read_protected=function(id,cb)later(function()
                local row=rows[id]
                cb(true,{id=id,contract=row.contract,bytes=row.bytes,sha256=row.sha256,protected_at_s=row.saved_at_s})
            end)end}
        local key='gsa.hist05.protection.'..hash('sha256','field-host-a')
        local before=getAccountData(a,key)
        assert(not before)
        -- Exercise the actual private course adapter as well as its field
        -- coordinator. The client dispatch is a native API double only.
        local old_handler,old_trigger=addEventHandler,triggerClientEvent
        addEventHandler=function()return true end
        triggerClientEvent=function()return true end
        dofile(resource..'/server/bus_course_host.lua')
        addEventHandler=old_handler
        local Course=GSA.bus_course_host
        local uploads={}
        for _,row in ipairs(GSA.bus_photo_offload.original_anchors()) do
            local e,n,u=row.position_enu[1]-500900,row.position_enu[2]-7400900,row.position_enu[3]-100
            uploads[row.object_id]={100+n,200-e,10+u}
        end
        local handle=assert(Course.configure(5,{100,200,10},{330,200,10},{100,-30,10},uploads))
        car.x,car.y,car.z=-360,650,300
        calls=0;assert(Course.open(p,handle,mock,done));flush();assert(calls==1 and lease and owned)
        GSA.bus_field_admission.from_protected_seed=constructor
        assert(not lease.modeled_lens_status())
        local lens=assert(lease.modeled_lens_start())
        assert(lens.event_index==0 and lens.obstruction==0 and not lens.requested)
        lens.obstruction=1
        assert(not lease.modeled_lens_start() and lease.modeled_lens_status().obstruction==0)
        assert(not lease.modeled_lens_event(2,{operation='request'}))
        assert(not lease.modeled_lens_event(1,{operation='splatter',event='unknown'}))
        assert(lease.modeled_lens_event(1,{operation='splatter',event='paint'}).obstruction==.45)
        assert(not lease.modeled_lens_event(1,{operation='request'}))
        assert(lease.modeled_lens_event(2,{operation='request'}).requested)
        local function lens_tick(index,dt,speed,warning)
            return assert(lease.modeled_lens_event(index,{operation='tick',dt_s=dt,speed_mps=speed,held=false,warning=warning}))
        end
        assert(lens_tick(3,2,0,false).cleaning_seconds==2)
        assert(lens_tick(4,1,-.1,false).cleaning_seconds==0)
        assert(lens_tick(5,2,0,false).cleaning_seconds==2)
        assert(lens_tick(6,1,0,true).cleaning_seconds==0)
        assert(lens_tick(7,2.9,0,false).obstruction==.45)
        p.seat=1
        assert(not lease.modeled_lens_event(8,{operation='request'}) and not lease.modeled_lens_status())
        p.seat=0
        assert(not lease.modeled_gimbalina_status())
        local initial_g=assert(lease.modeled_gimbalina_start())
        assert(initial_g.event_index==0 and initial_g.state.stress==0 and not initial_g.gimbalina_fled)
        initial_g.state.stress=100
        assert(not lease.modeled_gimbalina_start() and lease.modeled_gimbalina_status().state.stress==0)
        assert(not lease.modeled_gimbalina_event(2,{op='startle',kind='horn'}))
        assert(not lease.modeled_gimbalina_event(1,{op='tick',elapsed_s=1,active_speed_mps=math.huge}))
        local fed=assert(lease.modeled_gimbalina_event(1,{op='corn'}))
        assert(fed.fed and fed.state.cooldown_s==10 and fed.state.stress==0)
        assert(not lease.modeled_gimbalina_event(1,{op='corn'}))
        local denied=assert(lease.modeled_gimbalina_event(2,{op='corn'}))
        assert(denied.fed==false and denied.state.cooldown_s==10)
        assert(lease.modeled_gimbalina_event(3,{op='tick',elapsed_s=10,active_speed_mps=.1}).state.cooldown_s==0)
        assert(not lease.modeled_autonomy_status())
        local initial=assert(lease.modeled_autonomy_start())
        assert(initial.remaining_autonomy_s==3600 and initial.step_index==0 and initial.used_storage_units==0)
        assert(not lease.modeled_autonomy_start())
        assert(not lease.modeled_autonomy_step(2,.25,{.3,.4,0}))
        local moved=assert(lease.modeled_autonomy_step(1,.25,{.3,.4,0}))
        assert(moved.remaining_autonomy_s==3599.75 and moved.step_index==1)
        moved.remaining_autonomy_s=0
        assert(not lease.modeled_autonomy_step(1,.25,{.3,.4,0}))
        assert(not lease.modeled_autonomy_step(2,-.25,{.3,.4,0}))
        local still=assert(lease.modeled_autonomy_step(2,.25,{0,0,1}))
        assert(still.remaining_autonomy_s==3599.75 and still.step_index==2)
        local resources={remaining_autonomy_s=3599.75,gimbalina_fled=false,gimbalina_has_fled_to_safety=false}
        local result,err,count
        local function complete(v,e)result,err,count=v,e,(count or 0)+1 end
        assert(not lease.modeled_course_offload('empty',resources,complete) and err=='nothing_to_upload')
        local function transfer_state(state,pending,batch)
            local status=assert(lease.modeled_transfer_status())
            assert(status.source=='private_modeled_transfer_state_not_receipt' and status.state==state
                and status.pending_count==pending and status.retry_batch_id==batch)
            local public=assert(Course.upload_status(p))
            assert(public.transfer_state==state and public.pending_count==pending and public.retry_batch_id==nil)
            status.state='forged';status.retry_batch_id='forged'
        end
        transfer_state('idle',0,nil)
        -- Commit a real prepared modeled epoch into the exclusive buffer,
        -- using the same original scientific packet author as the preview.
        local old_matrix,old_velocity=getElementMatrix,getElementVelocity
        getElementMatrix=function(element)
            local x,y,z=getElementPosition(element)
            return {{1,0,0},{0,1,0},{0,0,1},{x,y,z}}
        end
        getElementVelocity=function()return 0,.1,0 end
        car.x,car.y,car.z=230,200,10
        local function zero()return {0,0,0} end
        local initial={gyro_bias=zero(),accel_bias=zero(),gyro_scale=zero(),accel_scale=zero(),common_error_mode='original_correlated_prepared_draws'}
        local function prepare(schedule)
            local draws={}
            for i,row in ipairs(schedule) do
                draws[i]={imu={gyro_walk=zero(),accel_walk=zero(),gyro_white=zero(),accel_white=zero()}}
                if row.gnss_due then
                    local rays={};for j=1,32 do rays[j]={state='clear'} end
                    draws[i].gnss={sky_rays={ground_enu_m={500900,7401030,100},rays=rays,multipath_enu_m=zero()},
                        common_unit_draw=zero(),unit_draw=zero(),unit_heading_draw=0}
                end
            end
            return draws
        end
        assert(lease.modeled_navigation_sample(initial,prepare))
        tick=tick+250;assert(lease.modeled_navigation_sample(nil,prepare))
        tick=tick+250;assert(lease.modeled_navigation_sample(nil,prepare))
        local env,queues={is_raining=false,rain_intensity=0,speed_mps=3},{}
        for _,face in ipairs({'front','right','back','left','up','down'}) do
            queues[face]=face=='front' and 0 or 1
        end
        local dirty=assert(lease.modeled_course_sweep(50,env)).reference
        for _,face in ipairs(dirty.faces) do
            assert(math.abs(face.technical_quality.lens_obstruction_fraction-.45)<1e-12)
            assert(face.technical_quality.lens_obstruction_exceeded)
        end
        assert(#dirty.faces==6)
        local forged={is_raining=false,rain_intensity=0,speed_mps=3,persistent_obstruction_fraction=0}
        assert(select(2,lease.modeled_course_sweep(50,forged))=='invalid_owned_lens_environment')
        assert(owned.buffer.count()==0)
        local budget={remaining_autonomy_s=250,gimbalina_fled=false,used_storage_units=1}
        assert(select(2,lease.modeled_course_admit(50,budget,queues,env))=='invalid_owned_storage_count')
        budget.used_storage_units=0
        assert(select(2,lease.modeled_course_admit(50,budget,queues,env))=='invalid_modeled_autonomy_balance')
        budget.remaining_autonomy_s=3599.75
        local admitted=assert(lease.modeled_course_admit(50,budget,queues,env))
        assert(lease.modeled_autonomy_status().used_storage_units==1)
        assert(admitted.source=='committed_modeled_capture_not_native_image_or_receipt'
            and admitted.scheduler_tick==30 and admitted.admitted.sample_count==1 and owned.buffer.count()==1)
        budget.used_storage_units=1
        assert(not lease.modeled_course_admit(50,budget,queues,env) and owned.buffer.count()==1)
        local captured=owned.buffer.pending_snapshot()[1]
        assert(captured.source=='original_reference_simulation' and captured.sensor_id=='camera-360-front')
        assert(not captured.quality_pass and captured.camera_packet.quality.lens_obstruction_exceeded
            and math.abs(captured.camera_packet.quality.lens_obstruction_fraction-.45)<1e-12)
        -- The next ordinary reference sweep uses automatic queue draining
        -- (original CityBusCorridor) without accepting any backlog input.
        tick=tick+250;assert(lease.modeled_navigation_sample(nil,prepare))
        tick=tick+250;assert(lease.modeled_navigation_sample(nil,prepare))
        local clean=lens_tick(8,.1,0,false)
        assert(clean.cleaned and clean.obstruction==0 and not clean.requested)
        local rainy=assert(lease.modeled_course_sweep(100,{is_raining=true,rain_intensity=1,speed_mps=3})).reference
        for _,face in ipairs(rainy.faces) do
            assert(math.abs(face.technical_quality.lens_obstruction_fraction-.24)<1e-12)
            assert(face.technical_quality.lens_obstruction_exceeded)
        end
        assert(not lease.modeled_course_auto_drained_admit(50,budget,env))
        assert(not lease.modeled_course_auto_drained_admit(100,budget,nil))
        assert(owned.buffer.count()==1)
        local ordinary=assert(lease.modeled_course_auto_drained_admit(100,budget,env))
        assert(ordinary.scheduler_tick==60 and ordinary.admitted.sample_count==6
            and ordinary.admitted.outcomes.saturated_dropped_count==0 and owned.buffer.count()==7)
        local pending=owned.buffer.pending_snapshot()
        for i=2,7 do assert(pending[i].camera_packet.quality.lens_obstruction_fraction==0) end
        assert(pending[2].sensor_id=='camera-360-front' and pending[2].sequence==captured.sequence+1)
        for i,face in ipairs({'right','back','left','up','down'}) do
            assert(pending[i+2].sensor_id=='camera-360-'..face and pending[i+2].sample_id=='camera-360-'..face..'_000000')
        end
        budget.used_storage_units=7
        assert(not lease.modeled_course_auto_drained_admit(100,budget,env) and owned.buffer.count()==7)
        print('GSA_MTA_BUS_AUTO_DRAINED_COURSE_PASS 6')
        -- The original city marks the mechanical flag only when the
        -- prepared stabilizer leaves. Rest is strictly below 0.1 m/s.
        for index=4,7 do
            assert(lease.modeled_gimbalina_event(index,{op='startle',kind='fireworks'}))
        end
        local hold=assert(lease.modeled_gimbalina_event(8,{op='tick',elapsed_s=4.75,active_speed_mps=.1}))
        assert(hold.state.stress==100 and hold.state.max_hold_s==4.75 and not hold.gimbalina_fled)
        local rest=assert(lease.modeled_gimbalina_event(9,{op='tick',elapsed_s=.25,active_speed_mps=-.099}))
        assert(rest.state.stress==98.75 and rest.state.max_hold_s==0 and not rest.gimbalina_fled)
        assert(lease.modeled_gimbalina_event(10,{op='startle',kind='horn'}))
        local departed=assert(lease.modeled_gimbalina_event(11,{op='tick',elapsed_s=5,active_speed_mps=-.1}))
        assert(departed.gimbalina_fled and departed.gimbalina_has_fled_to_safety and departed.state.retreat_count==1
            and not departed.state.injured and owned.buffer.count()==7)
        assert(not lease.modeled_gimbalina_event(12,{op='office'})) -- corridor is not an unload anchor
        tick=tick+250;assert(lease.modeled_navigation_sample(nil,prepare))
        tick=tick+250;assert(lease.modeled_navigation_sample(nil,prepare))
        assert(select(2,lease.modeled_course_auto_drained_admit(150,budget,env))=='invalid_modeled_gimbalina_flags')
        budget.gimbalina_fled=true
        assert(select(2,lease.modeled_course_auto_drained_admit(150,budget,env))=='gimbalina_fled')
        assert(owned.buffer.count()==7)
        getElementMatrix,getElementVelocity=old_matrix,old_velocity
        print('GSA_MTA_BUS_MODELED_ADMISSION_HOST_PASS 4')
        car.x,car.y,car.z=-349,650,300
        assert(not lease.modeled_course_offload('wrong-hazard',resources,complete) and err=='invalid_modeled_gimbalina_flags')
        resources.gimbalina_fled=true
        assert(not lease.modeled_course_offload('wrong-stabilizer',resources,complete) and err=='invalid_modeled_gimbalina_flags')
        resources.gimbalina_has_fled_to_safety=true
        assert(not lease.modeled_course_offload('away',resources,complete) and err=='upload_location' and owned.buffer.count()==7)
        car.x=-360
        resources.remaining_autonomy_s=3600
        assert(not lease.modeled_course_offload('wrong-balance',resources,complete) and err=='invalid_modeled_autonomy_balance')
        resources.remaining_autonomy_s=3599.75
        result,err,count=nil,nil,0
        assert(lease.modeled_course_offload('batch-a',resources,complete) and count==0)
        assert(not lease.modeled_autonomy_step(3,.25,{1,0,0}))
        assert(not lease.modeled_gimbalina_event(12,{op='office'}))
        assert(not lease.modeled_lens_event(9,{operation='splatter',event='mud'}))
        assert(not lease.close())
        transfer_state('in_flight',7,'batch-a')
        -- The staged write can complete after the vehicle has left the
        -- original radius. Keep all pending samples and require the same
        -- batch identity for reconciliation.
        table.remove(queued,1)()
        car.x=-349
        flush()
        assert(count==1 and not result and err=='lease_lost' and owned.buffer.count()==7 and not lease.close())
        car.x=-360
        transfer_state('retry_required',7,'batch-a')
        assert(not lease.modeled_course_offload('another-batch',resources,complete) and err=='resolve_prior_offload')
        result,err,count=nil,nil,0
        -- Even a committed photo row cannot release the buffer when the
        -- independent account registration write is unverified.
        local set_data=setAccountData
        setAccountData=function(owner,k,value)
            if k==key then return false end
            return set_data(owner,k,value)
        end
        assert(lease.modeled_course_offload('batch-a',resources,complete) and count==0)
        flush()
        setAccountData=set_data
        assert(count==1 and not result and err=='campaign_unverified'
            and owned.buffer.count()==7 and not getAccountData(a,key) and not lease.close())
        result,err,count=nil,nil,0
        assert(lease.modeled_course_offload('batch-a',resources,complete) and count==0)
        flush()
        assert(count==1 and result and result.released_count==7 and not err
            and result.receipt.custody_status=='IdempotentNoOp'
            and result.receipt.transition.remaining_autonomy_s==3599.75
            and result.receipt.transition.gimbalina_fled==true
            and owned.buffer.count()==0 and getAccountData(a,key))
        transfer_state('idle',0,nil)
        local returned=assert(lease.modeled_gimbalina_event(12,{op='office'}))
        assert(not returned.gimbalina_fled and not returned.gimbalina_has_fled_to_safety
            and returned.state.stress==0 and returned.state.retreat_count==1 and not returned.state.injured)
        assert(getAccountData(a,key) and owned.buffer.count()==0)
        print('GSA_MTA_BUS_MODELED_GIMBALINA_LEDGER_PASS 12')
        local final=assert(lease.modeled_autonomy_status())
        assert(final.remaining_autonomy_s==3599.75 and final.step_index==2 and final.used_storage_units==0)
        assert(lease.close() and Course.unconfigure(handle))
        assert(not lease.modeled_autonomy_status() and not lease.modeled_gimbalina_status())
        assert(not lease.modeled_lens_status() and not lease.modeled_lens_event(9,{operation='request'}))
        print('GSA_MTA_BUS_MODELED_CITY_LENS_PASS 8 6 6')
        print('GSA_MTA_BUS_MODELED_AUTONOMY_LEDGER_PASS 10')
        assert(not lease.modeled_transfer_status() and not Course.upload_status(p))
        print('GSA_MTA_BUS_MODELED_TRANSFER_STATUS_PASS 5')
        triggerClientEvent=old_trigger
        -- Restore only this disposable account's test protection ledger.
        a[key]=before
        print('GSA_MTA_BUS_MODELED_UPLOAD_HOST_PASS 7')
    end)()
    -- Caller mutation cannot relocate the registered map or alter identity.
    map.corner[1]=900;map.dimension=99;route.frame={};route.dimension=99
    assert(not Field.open(p,assignment,store,done,{} ) and reason=='invalid_route_declaration')
    p.dimension=6;car.dimension=6
    assert(not Field.open(p,assignment,store,done,route) and reason=='invalid_route_declaration')
    p.dimension=5;car.dimension=5
    car.x,car.y,car.z=230,200,11
    calls=0;assert(Field.open(p,assignment,store,done,route));flush();assert(calls==1 and lease)
    assert(select(2,lease.upload_location())=='upload_anchors_not_declared')
    local place=assert(lease.sample()).route
    assert(place.reference_enu_m[1]==500900 and place.reference_enu_m[2]==7401030
        and place.reference_enu_m[3]==101 and place.native_position_m[1]==230
        and place.in_lane and place.place_and_time_pass)
    -- A returned result is detached; the actual car, not the caller's
    -- position or a previous sample, is read on each invocation.
    place.reference_enu_m[1]=0;place.native_position_m[1]=0
    car.y=197.75;assert(lease.sample().route.place_and_time_pass)
    car.y=197.749;local outside=lease.sample().route
    assert(not outside.in_lane and not outside.place_and_time_pass and outside.reason=='use_bus_lane')
    car.y=200
    local closed=Routes.read(route,car,57600)
    assert(closed.in_lane and not closed.place_and_time_pass and closed.reason=='survey_window_closed')
    assert(Routes.read(route,car,86400+36000).place_and_time_pass)
    p.dimension=6;car.dimension=6;assert(not lease.sample());p.dimension=5;car.dimension=5
    local old_position=getElementPosition
    getElementPosition=function(element)
        if element==car then p.seat=1 end
        return old_position(element)
    end
    assert(not lease.sample());getElementPosition=old_position;p.seat=0
    assert(lease.close())
    print('GSA_MTA_BUS_DECLARED_NATIVE_ROUTE_PASS 15')
    -- Private server course host wraps the same authenticated field and
    -- dispatches assets only to the actual driver, never accepts client ack.
    local old_trigger,old_handler=triggerClientEvent,addEventHandler
    local events,dispatch,fail_dispatch={},{},false
    addEventHandler=function(n,_,fn)events[n]=fn;return true end
    triggerClientEvent=function(to,event,origin,...)
        assert(to==p and origin==resourceRoot)
        dispatch[#dispatch+1]={event,...}
        return not fail_dispatch
    end
    dofile(resource..'/server/bus_course_host.lua')
    addEventHandler=old_handler
    local Course=GSA.bus_course_host
    local corner,port,waterfront={100,200,10},{330,200,10},{100,-30,10}
    assert(not Course.configure(0,corner,port,waterfront))
    assert(not Course.configure(5,corner,port,{100,-31,10}))
    local course=assert(Course.configure(5,corner,port,waterfront))
    assert(not Course.configure(5,corner,port,waterfront))
    corner[1]=999;port[1]=999;waterfront[2]=999
    p.dimension=6;car.dimension=6
    assert(not Course.open(p,course,store,done) and reason=='invalid_private_course')
    p.dimension=5;car.dimension=5
    calls=0;assert(Course.open(p,course,store,done) and calls==0)
    assert(not Course.unconfigure(course))
    assert(not Course.status(p)) -- mount still pending
    assert(not Course.open(p,course,store,function(v,e)assert(not v and e=='invalid_private_course')end))
    flush();assert(calls==1 and lease and #dispatch==1)
    local mount=dispatch[1]
    assert(mount[1]=='gsa:busCourseMount' and mount[2][1]==100 and mount[3][1]==330 and mount[4][2]==-30 and mount[5]==5)
    local sample=assert(lease.sample())
    assert(sample.mount_requested and sample.route.in_lane and sample.route.place_and_time_pass)
    local written,clock_before=writes,a['gsa.story.hist05.assignment.v1']
    local function course_readout(person,language,...)
        local before=#chat
        commands.gsabuscourse(person,'gsabuscourse',language)
        local result=''
        for i=before+1,#chat do assert(chat[i].recipient==person);result=result..' '..chat[i].message end
        for _,phrase in ipairs({...}) do assert(result:find(phrase,1,true),result..' missing '..phrase) end
        assert(writes==written and a['gsa.story.hist05.assignment.v1']==clock_before)
    end
    local course_marks=assert(lease.admission_watermarks())
    assert(course_marks.committed_calendar_s==sample.calendar_s and course_marks.last_calendar_s==36060
        and course_marks.sensors.front.next_sequence==5 and course_marks.pending_count==0)
    course_marks.sensors.front.next_sequence=999
    assert(lease.admission_watermarks().sensors.front.next_sequence==5)
    local peek=assert(Course.status(p))
    assert(peek.source=='native_vehicle_position_last_committed_calendar' and peek.in_lane and peek.lane_open
        and peek.reference_enu_m[1]==500900 and peek.reference_enu_m[2]==7401030 and peek.pending_count==0)
    peek.reference_enu_m[1]=0;assert(Course.status(p).reference_enu_m[1]==500900)
    tick=tick+500
    assert(lease.admission_watermarks().committed_calendar_s==sample.calendar_s
        and writes==written and a['gsa.story.hist05.assignment.v1']==clock_before)
    course_readout(p,'en','E 500900.00 / N 7401030.00 / U 101.00','inside','window: open','Place and time: pass','not client geometry proof','Pending records: 0')
    course_readout(p,'pt','dentro','janela registrada: aberta','Local e horário: válidos')
    course_readout({account=other},'en','No verified active private course')
    car.y=197.749
    course_readout(p,'en','outside','Place and time: fail')
    car.y=200;p.seat=1
    course_readout(p,'en','No verified active private course')
    p.seat=0;assert(Course.status(p).in_lane)
    p.dimension=6;car.dimension=6;assert(not Course.status(p));p.dimension=5;car.dimension=5
    local old_position=getElementPosition
    getElementPosition=function(element)if element==car then p.account=other end;return old_position(element)end
    assert(not Course.status(p));getElementPosition=old_position;p.account=a
    assert(writes==written and a['gsa.story.hist05.assignment.v1']==clock_before)
    local advanced=false
    getElementPosition=function(element)
        if element==car and not advanced then advanced=true;assert(assignment.advance()) end
        return old_position(element)
    end
    assert(select(2,lease.admission_watermarks())=='field_host_changed' and advanced)
    getElementPosition=old_position
    written,clock_before=writes,a['gsa.story.hist05.assignment.v1']
    assert(lease.close() and dispatch[2][1]=='gsa:busCourseUnmount' and not lease.sample()
        and not lease.admission_watermarks())
    print('GSA_MTA_BUS_HOST_ADMISSION_WATERMARKS_PASS 8')
    course_readout(p,'en','No verified active private course')
    local silent=#chat;commands.gsabuscourse(nil,'gsabuscourse','en');assert(#chat==silent)
    fail_dispatch=true;calls=0
    assert(Course.open(p,course,store,done));flush();assert(calls==1 and not lease and reason=='mount_dispatch_failed')
    fail_dispatch=false;calls=0
    assert(Course.open(p,course,store,done))
    source=p;events.onPlayerLogout();source=nil;flush()
    assert(calls==1 and not lease and reason=='field_host_changed')
    calls=0;assert(Course.open(p,course,store,done));flush();assert(calls==1 and lease)
    source=p;events.onPlayerQuit();source=nil
    assert(not lease.sample() and Course.unconfigure(course))
    print('GSA_MTA_BUS_SERVER_COURSE_HOST_PASS 12')
    -- A connected owner who exits, dies or moves dimension must not
    -- retain a stale empty course lease. Native events do not reset the
    -- independent assignment clock or modify protected custody.
    course=assert(Course.configure(5,{100,200,10},{330,200,10},{100,-30,10}))
    local function opened()
        calls=0;assert(Course.open(p,course,store,done));flush()
        assert(calls==1 and lease and lease.sample())
    end
    local function revoked()
        assert(not lease.sample() and dispatch[#dispatch][1]=='gsa:busCourseUnmount')
        assert(not lease.close())
    end
    opened();source={};events.onElementDimensionChange();source=nil;assert(lease.sample())
    source=p;events.onPlayerVehicleExit({});source=nil;assert(lease.sample())
    source=p;events.onPlayerVehicleExit(car);source=nil;revoked()
    opened();source=p;events.onPlayerWasted();source=nil;revoked()
    opened();source=p;events.onElementInteriorChange();source=nil;revoked()
    opened();source=car;events.onElementDimensionChange();source=nil;revoked()
    opened();source=car;events.onElementDestroy();source=nil;revoked()
    opened();p.seat=1;assert(not lease.sample());p.seat=0;revoked()
    calls=0;assert(Course.open(p,course,store,done))
    source=car;events.onElementInteriorChange();source=nil;flush()
    assert(calls==1 and not lease and reason=='field_host_changed')
    -- Use the actual native registered explosion handler with a real
    -- private course and field buffer. The API double supplies pending rows.
    ;(function()
        local constructor=GSA.bus_field_admission.from_protected_seed
        local buffer
        local function open_pending(id)
            GSA.bus_field_admission.from_protected_seed=function(...)
                local coordinator=constructor(...);buffer=coordinator.buffer;return coordinator
            end
            opened();GSA.bus_field_admission.from_protected_seed=constructor
            assert(buffer:append({sample_id=id,sensor_id='camera-360-front',
                timestamp_s=assignment.current_assignment(p,a).calendar_s,quality_pass=true,packet={raw=id}},2)==1)
        end
        local old_timer,old_blown,old_istimer,old_kill=setTimer,isVehicleBlown,isTimer,killTimer
        local timers={}
        setTimer=function(fn,ms,count)assert(ms==50 and count==1)
            local t={fn=fn,active=true};timers[#timers+1]=t;return t end
        isVehicleBlown=function(v)return v.blown==true end
        isTimer=function(t)return t.active end
        killTimer=function(t)t.active=false;return true end
        local function native(name)source=car;handlers[car][name](p);source=nil end
        local function fire()local t=timers[#timers];assert(t.active);t.active=false;t.fn() end
        open_pending('camera-360-front_000005')
        local before=#dispatch
        source=p;events.onPlayerVehicleExit(car);source=nil
        p.vehicle=nil;car.driver=nil;p.seat=1
        assert(#dispatch==before+1 and dispatch[#dispatch][1]=='gsa:busCourseUnmount')
        assert(not lease.sample() and not Course.unconfigure(course) and buffer.count()==1)
        native('onVehicleExplode');fire()
        assert(buffer.count()==1 and #queued==0 and not Course.complete_confirmed_loss(p,car,3))
        native('onVehicleExplode');car.blown=true;fire()
        assert(#queued>0 and not Course.complete_confirmed_loss(p,car,3) and buffer.count()==1)
        assert(not Course.complete_confirmed_loss(p,{},3))
        local pending_chat=#chat
        local vehicle_count=#vehicles
        commands.gsastorycar(p)
        assert(#vehicles==vehicle_count and not Field.can_voluntarily_retire(car)
            and GSA.story_vehicles.isDeployedVehicle(p,'car',car) and buffer.count()==1)
        local clock,prior_writes=a['gsa.story.hist05.assignment.v1'],writes
        assert(#chat==pending_chat+1) -- only blocked replacement, no premature success
        local loss_chat=#chat
        flush()
        assert(Field.can_voluntarily_retire(car))
        assert(#chat==loss_chat+1 and chat[#chat].recipient==p
            and chat[#chat].message:find('Pending photos lost: 1; verified protected photos retained: 0.',1,true)
            and chat[#chat].message:find('Assignment clock unchanged',1,true))
        assert(not Field.on_confirmed_vehicle_loss(p,car,3) and #chat==loss_chat+1)
        print('GSA_MTA_BUS_FIELD_RETIRE_GUARD_PASS 4')
        print('GSA_MTA_BUS_NATIVE_LOSS_READOUT_PASS 5')
        assert(buffer.count()==0 and #dispatch==before+1 and not lease.close() and not Course.status(p))
        assert(Course.unconfigure(course) and a['gsa.story.hist05.assignment.v1']==clock and writes==prior_writes)
        assert(not Course.complete_confirmed_loss(p,car,3))
        car.blown=false;native('onVehicleRespawn');p.vehicle=car;car.driver=p;p.seat=0
        course=assert(Course.configure(5,{100,200,10},{330,200,10},{100,-30,10}))
        open_pending('camera-360-front_000006')
        assert(lease.admission_watermarks().sensors.front.next_sequence==6)
        before=#dispatch;clock=a['gsa.story.hist05.assignment.v1'];prior_writes=writes
        native('onVehicleExplode');car.blown=true;fire()
        assert(buffer.count()==1 and #dispatch==before)
        local prior_chat=#chat
        a['gsa.story.hist05.assignment.v1']=clock..' '
        flush()
        assert(buffer.count()==1 and #dispatch==before and #chat==prior_chat+1
            and chat[#chat].recipient==p and chat[#chat].message:find('No pending photos were discarded',1,true))
        a['gsa.story.hist05.assignment.v1']=clock
        -- Test-only trusted invocation after reconciliation, not a native retry.
        assert(Field.on_confirmed_vehicle_loss(p,car,4))
        flush()
        assert(buffer.count()==0 and #dispatch==before+1 and dispatch[#dispatch][1]=='gsa:busCourseUnmount'
            and not lease.close() and Course.unconfigure(course) and a['gsa.story.hist05.assignment.v1']==clock and writes==prior_writes)
        car.blown=false;native('onVehicleRespawn')
        course=assert(Course.configure(5,{100,200,10},{330,200,10},{100,-30,10}))
        opened();assert(lease.admission_watermarks().sensors.front.next_sequence==7)
        assert(lease.close())
        setTimer,isVehicleBlown,isTimer,killTimer=old_timer,old_blown,old_istimer,old_kill
        print('GSA_MTA_BUS_COURSE_CONFIRMED_LOSS_RELEASE_PASS 10')
    end)()
    opened()
    print('GSA_MTA_BUS_COURSE_NATIVE_LIFECYCLE_PASS 9')
    -- A separate physical witness uses the same private owned route,
    -- continuous calendar, and actual server matrix/velocity.
    local old_matrix,old_velocity=getElementMatrix,getElementVelocity
    local mode='valid'
    getElementMatrix=function(element,legacy)
        assert(element==car and legacy==false)
        if mode=='absent' then return false end
        if mode=='driver_changed' then p.seat=1 end
        local x,y,z=getElementPosition(car)
        if mode=='position_changed' then x=x+0.05 end
        if mode=='lane_edge' then y=y-0.001 end
        return {{1,0,0},{0,1,0},{0,0,mode=='mirrored' and -1 or 1},{x,y,z}}
    end
    getElementVelocity=function(element)
        assert(element==car)
        if mode=='invalid_velocity' then return 0,math.huge,0 end
        return 0,0.1,0
    end
    local calendar=assert(lease.sample()).calendar_s
    local witness=assert(lease.motion_sample())
    assert(witness.mount_requested and witness.pending_count==0 and witness.calendar_s==calendar
        and witness.pose_source=='native_game_vehicle_truth_not_navigation_or_shutter')
    assert(witness.physical_pose.time_s==nil
        and math.abs(witness.physical_pose.velocity_enu_mps[1]+5)<1e-8
        and math.abs(witness.physical_pose.velocity_enu_mps[2])<1e-8
        and math.abs(witness.physical_pose.heading_cw_from_north_rad-1.5*math.pi)<1e-8)
    local rotation=GSA.science.rotate(witness.physical_pose.body_to_map_xyzw,{0,1,0})
    assert(math.abs(rotation[1]+1)<1e-8 and math.abs(rotation[2])<1e-8)
    for _,bad in ipairs({'absent','mirrored','position_changed','invalid_velocity'}) do
        mode=bad;assert(not lease.motion_sample() and lease.sample())
    end
    car.y=197.75;mode='lane_edge';local edge,edge_reason=lease.motion_sample()
    assert(not edge and edge_reason=='native_pose_crosses_route_gate' and lease.sample().route.in_lane)
    car.y=200;mode='driver_changed';assert(not lease.motion_sample());p.seat=0;mode='valid'
    assert(lease.motion_sample())
    print('GSA_MTA_BUS_COURSE_PHYSICAL_POSE_PASS 10')
    assert(Routes.native_tick_delta(2147483647,-2147483648)==1)
    assert(Routes.native_tick_delta(4294967295,0)==1)
    assert(Routes.native_tick_delta(-1,0)==1)
    assert(not Routes.native_tick_delta(10,9) and not Routes.native_tick_delta(0,2147483648))
    assert(not Routes.native_tick_delta(0,math.huge) and not Routes.native_tick_delta(0,0.1))
    local first=assert(lease.timed_motion_sample())
    assert(first.physical_clock.elapsed_ms==0 and first.physical_clock.delta_ms==nil
        and first.native_tick_window.span_ms==0 and first.physical_pose.time_s==nil
        and first.physical_clock.source=='native_server_tick_not_sensor_epoch')
    local duplicate,duplicate_reason=lease.timed_motion_sample()
    assert(not duplicate and duplicate_reason=='duplicate_native_tick')
    tick=tick+10
    local second=assert(lease.timed_motion_sample())
    assert(second.physical_clock.elapsed_ms==10 and second.physical_clock.delta_ms==10)
    mode='mirrored';tick=tick+10;assert(not lease.timed_motion_sample())
    mode='valid';tick=tick+17
    local third=assert(lease.timed_motion_sample())
    assert(third.physical_clock.elapsed_ms==37 and third.physical_clock.delta_ms==27
        and third.native_tick_window.end_ms==(tick%4294967296))
    print('GSA_MTA_BUS_COURSE_PHYSICAL_CLOCK_PASS 10')
    assert(first.kinematic_status=='first_physical_sample' and first.kinematic_interval==nil)
    assert(second.kinematic_interval.source=='native_interval_kinematic_model_not_imu'
        and second.kinematic_interval.delta_ms==10 and second.kinematic_interval.ideal_specific_force_body_mps2[3]==9.80665)
    assert(third.kinematic_interval.delta_ms==27)
    third.physical_pose.velocity_enu_mps[1]=9999
    tick=tick+10
    local fourth=assert(lease.timed_motion_sample())
    assert(fourth.kinematic_interval.linear_acceleration_enu_mps2[1]==0)
    local I=GSA.bus_inertial_truth
    local old={velocity_enu_mps={0,0,0},body_to_map_xyzw={0,0,0,1}}
    local same={velocity_enu_mps={0,.04,0},body_to_map_xyzw={0,0,0,1}}
    local accelerated=assert(I.interval(old,same,20))
    assert(math.abs(accelerated.ideal_specific_force_body_mps2[1]-2)<1e-9
        and math.abs(accelerated.ideal_specific_force_body_mps2[2])<1e-9
        and math.abs(accelerated.ideal_specific_force_body_mps2[3]-9.80665)<1e-9)
    local rotated={velocity_enu_mps={0,0,0},body_to_map_xyzw={0,0,-math.sin(.05),math.cos(.05)}}
    local turn=assert(I.interval(old,rotated,100))
    assert(math.abs(turn.interval_angular_velocity_body_rps[3]+1)<1e-8)
    for i=1,4 do rotated.body_to_map_xyzw[i]=-rotated.body_to_map_xyzw[i] end
    local negated=assert(I.interval(old,rotated,100))
    assert(math.abs(negated.interval_angular_velocity_body_rps[3]-turn.interval_angular_velocity_body_rps[3])<1e-9)
    rotated.body_to_map_xyzw={0,0,1,0}
    local ambiguous,why=I.interval(old,rotated,100)
    assert(not ambiguous and why=='ambiguous_half_turn')
    assert(not I.interval(old,same,0) and not I.interval(old,same,math.huge))
    assert(not I.interval(old,{velocity_enu_mps={0,0,0},body_to_map_xyzw={0,0,0,2}},10))
    local mixed,mixed_why=lease.virtual_truth_sample()
    assert(not mixed and mixed_why=='physical_clock_mode_active')
    assert(lease.close())
    opened()
    local start=assert(lease.virtual_truth_sample())
    assert(start.mount_requested and start.physical_clock.elapsed_ms==0 and #start.virtual_truth_epochs==0
        and start.virtual_truth_source=='original_bounded_virtual_truth_interpolation_not_observation')
    local mixed_physical,physical_why=lease.timed_motion_sample()
    assert(not mixed_physical and physical_why=='virtual_clock_mode_active')
    tick=tick+25
    local bounded=assert(lease.virtual_truth_sample())
    assert(#bounded.virtual_truth_epochs==2 and bounded.virtual_truth_epochs[2].tick==2
        and bounded.virtual_truth_epochs[1].accel_body_mps2==nil and bounded.pending_count==0)
    bounded.virtual_truth_epochs[2].position_enu_m[1]=9999
    tick=tick+175
    local next_batch=assert(lease.virtual_truth_sample())
    assert(#next_batch.virtual_truth_epochs==18 and next_batch.virtual_truth_epochs[1].tick==3
        and next_batch.virtual_truth_epochs[18].gnss_due and next_batch.virtual_truth_epochs[1].position_enu_m[1]~=9999)
    local rejected,duplicate=lease.virtual_truth_sample()
    assert(not rejected and duplicate=='duplicate_native_tick')
    tick=tick+251
    local missing,missing_why=lease.virtual_truth_sample()
    assert(not missing and missing_why=='physical_gap_exceeds_original_bound')
    tick=tick+10
    local again,again_why=lease.virtual_truth_sample()
    assert(not again and again_why==missing_why and lease.sample().pending_count==0)
    assert(lease.close() and not lease.virtual_truth_sample())
    opened()
    assert(#assert(lease.virtual_truth_sample()).virtual_truth_epochs==0)
    source=car;events.onElementDimensionChange();source=nil
    assert(not lease.virtual_truth_sample())
    print('GSA_MTA_BUS_COURSE_BOUNDED_VIRTUAL_STREAM_PASS 9')
    -- Trusted modeled mode owns its clock, its draw schedule and the
    -- one uncommitted batch. Callback failure must not consume epochs.
    opened()
    local function z()return {0,0,0} end
    local initial={gyro_bias=z(),accel_bias=z(),gyro_scale=z(),accel_scale=z(),common_error_mode='original_correlated_prepared_draws'}
    local provider_calls=0
    local function prepare(schedule)
        provider_calls=provider_calls+1
        local draws={}
        for i,row in ipairs(schedule) do
            assert(row.position_enu_m==nil and row.ideal_specific_force_body_mps2==nil and row.time_s==row.tick*.01)
            draws[i]={imu={gyro_walk=z(),accel_walk=z(),gyro_white=z(),accel_white=z()}}
            if row.gnss_due then
                local rays={};for j=1,32 do rays[j]={state='clear'} end
                draws[i].gnss={sky_rays={ground_enu_m={500900,7401030,100},rays=rays,multipath_enu_m=z()},
                    common_unit_draw=z(),unit_draw=z(),unit_heading_draw=0}
            end
        end
        return draws
    end
    assert(not lease.modeled_navigation_sample({},prepare))
    assert(not lease.modeled_navigation_sample(initial,nil))
    local mstart=assert(lease.modeled_navigation_sample(initial,prepare))
    assert(mstart.mount_requested and mstart.source=='prepared_modeled_field_navigation_not_native_sensor'
        and mstart.batch_physical_clock.elapsed_ms==0 and #mstart.modeled_navigation.observations==0
        and not mstart.retried_batch and provider_calls==0 and mstart.physical_pose==nil and mstart.route==nil)
    local _,vm=lease.virtual_truth_sample();assert(vm=='modeled_clock_mode_active')
    local _,pm=lease.timed_motion_sample();assert(pm=='modeled_clock_mode_active')
    local _,already=lease.modeled_navigation_sample(initial,prepare);assert(already=='modeled_stream_already_initialized')
    local _,same_tick=lease.modeled_navigation_sample(nil,prepare);assert(same_tick=='duplicate_native_tick' and provider_calls==0)
    tick=tick+25
    local _,failed=lease.modeled_navigation_sample(nil,function(schedule)
        assert(#schedule==2 and schedule[1].tick==1)
        local _,busy=lease.modeled_navigation_sample(nil,prepare)
        assert(busy=='modeled_provider_busy')
        schedule[1].tick=999
        error('prepared source unavailable')
    end)
    assert(failed=='prepared_draw_provider_failed' and lease.sample().pending_count==0)
    tick=tick+15
    local mfirst=assert(lease.modeled_navigation_sample(nil,function(schedule)
        assert(#schedule==2 and schedule[1].tick==1 and schedule[2].tick==2)
        local input=prepare(schedule);schedule[1].tick=999;return input
    end))
    assert(mfirst.retried_batch and mfirst.batch_physical_clock.elapsed_ms==25
        and #mfirst.modeled_navigation.observations==2 and mfirst.modeled_navigation.observations[1].sequence==0)
    local mnext=assert(lease.modeled_navigation_sample(nil,prepare))
    assert(not mnext.retried_batch and mnext.batch_physical_clock.delta_ms==15
        and #mnext.modeled_navigation.observations==2 and mnext.modeled_navigation.observations[2].sequence==3)
    tick=tick+160
    local invalid=lease.modeled_navigation_sample(nil,function(schedule)
        assert(#schedule==16 and schedule[16].gnss_due)
        local values=prepare(schedule);values[16].imu.gyro_white[1]=math.huge;return values
    end)
    assert(not invalid and lease.sample().pending_count==0)
    local mfix=assert(lease.modeled_navigation_sample(nil,prepare))
    assert(mfix.retried_batch and #mfix.modeled_navigation.observations==16
        and mfix.modeled_navigation.observations[16].sequence==19
        and mfix.modeled_navigation.observations[16].gnss~=nil
        and mfix.modeled_navigation.sky_witnesses[1].open_rays==32
        and mfix.modeled_navigation.sky_witnesses[1].tick==20
        and mfix.modeled_navigation.common_error_source=='original_correlated_prepared_draws_not_measurement'
        and #mfix.modeled_navigation.estimates==0)
    tick=tick+200
    local mest=assert(lease.modeled_navigation_sample(nil,prepare))
    assert(#mest.modeled_navigation.observations==20 and #mest.modeled_navigation.estimates==1
        and mest.modeled_navigation.estimates[1].time_s==.4 and lease.sample().pending_count==0)
    -- Exact 2 Hz reference from the committed navigation batch, not an
    -- invented pose, arbitrary timestamp or pending/live camera capture.
    local env={}
    for _,face in ipairs({'front','right','back','left','up','down'}) do
        env['camera-360-'..face]={sun_angle_rad=math.pi/2,base_clipping_fraction=.02,lens_obstruction_fraction=0}
    end
    local function clear()return false end
    assert(not lease.modeled_reference_sweep(40,clear,env))
    tick=tick+100
    local m50=assert(lease.modeled_navigation_sample(nil,prepare))
    assert(#m50.modeled_navigation.estimates==10 and m50.modeled_navigation.estimates[10].time_s==.5)
    local estimated50=m50.modeled_navigation.estimates[10]
    local exact=GSA.codec.encode(estimated50.position_enu_m)
    estimated50.position_enu_m[1]=9999
    estimated50.body_to_map_xyzw[1]=9999
    local preview=assert(lease.modeled_reference_sweep(50,clear,env))
    assert(preview.source=='committed_modeled_reference_not_shutter_or_receipt'
        and preview.virtual_tick==50 and #preview.reference.faces==6
        and preview.reference.estimated_body_pose.time_s==.5
        and GSA.codec.encode(preview.reference.estimated_body_pose.position_enu_m)==exact
        and preview.navigation_quality.last_gnss_age_s>0
        and preview.reference.second_of_day==preview.calendar_bracket_s[2]%86400
        and preview.reference.faces[1].technical_quality~=nil
        and preview.reference.faces[1].capture_id==nil and preview.reference.faces[1].true_start==nil
        and preview.reference.payout==nil and lease.sample().pending_count==0)
    -- Prepared admission/outcome projection reuses the exact committed
    -- 2 Hz estimate, not an arbitrary 60 Hz scheduler timestamp or actual buffer.
    do
    local static_course=assert(lease.modeled_course_sweep(50,env))
    assert(static_course.source=='committed_static_course_geometry_not_native_visibility_or_receipt'
        and static_course.virtual_tick==50 and #static_course.reference.faces==6
        and GSA.codec.encode(static_course.reference.estimated_body_pose.position_enu_m)==exact
        and static_course.reference.capture_id==nil and lease.sample().pending_count==0)
    assert(not lease.modeled_course_sweep(49,env) and not lease.modeled_course_sweep(50,nil))
    print('GSA_MTA_BUS_COURSE_STATIC_VISIBILITY_PASS 3')
    end
    local budget={gimbalina_fled=false,remaining_autonomy_s=30,used_storage_units=1594}
    local states={}
    for _,face in ipairs({'front','right','back','left','up','down'}) do
        states[face]={sequence_exhausted=false,pending_queue_count=0}
    end
    states.front.pending_queue_count=1
    states.right.sequence_exhausted=true
    local prepared=assert(lease.modeled_reference_attempt(50,budget,states,clear,env))
    local outcome=prepared.reference.outcomes
    assert(prepared.source=='committed_prepared_reference_attempt_not_shutter_or_receipt'
        and prepared.virtual_tick==50 and prepared.scheduler_tick==30
        and #prepared.reference.faces==4 and #outcome.captured_face_ids==4
        and outcome.storage_units_used==4 and outcome.saturated_dropped_count==1
        and outcome.reject_reasons.front=='sensor_queue_saturated'
        and outcome.reject_reasons.right=='sensor_sequence_exhausted'
        and GSA.codec.encode(prepared.reference.estimated_body_pose.position_enu_m)==exact
        and prepared.reference.payout==nil and lease.sample().pending_count==0)
    local own_queues={}
    for face,state in pairs(states) do own_queues[face]=state.pending_queue_count end
    local own_before=assert(lease.admission_watermarks())
    local owned_attempt=assert(lease.modeled_owned_attempt(50,budget,own_queues,clear,env))
    assert(owned_attempt.source=='committed_owned_sequence_prepared_resources_not_shutter_or_receipt'
        and owned_attempt.scheduler_tick==30 and #owned_attempt.reference.faces==5
        and owned_attempt.reference.outcomes.reject_reasons.front=='sensor_queue_saturated'
        and owned_attempt.reference.outcomes.reject_reasons.right==nil
        and owned_attempt.reference.outcomes.storage_units_used==5
        and owned_attempt.reference.sample_ids==nil and owned_attempt.reference.payout==nil)
    assert(GSA.codec.encode(assert(lease.admission_watermarks()))==GSA.codec.encode(own_before))
    own_queues.front=nil
    assert(select(2,lease.modeled_owned_attempt(50,budget,own_queues,clear,env))=='invalid_sensor_queue')
    own_queues.front=1
    assert(GSA.codec.encode(assert(lease.modeled_owned_attempt(50,budget,own_queues,clear,env)))==GSA.codec.encode(owned_attempt))
    assert(not lease.modeled_owned_attempt(49,budget,own_queues,clear,env))
    print('GSA_MTA_BUS_COURSE_OWNED_REFERENCE_ATTEMPT_PASS 5')
    do
        -- Same owned admission gates with the declared course geometry
        -- rather than a caller-supplied visibility adapter. Preview only.
        local before=GSA.codec.encode(assert(lease.admission_watermarks()))
        local snapshot=assert(lease.modeled_course_packet_preview(50,budget,own_queues,env))
        assert(snapshot.source=='committed_owned_static_course_packet_preview_not_photo_or_receipt'
            and snapshot.virtual_tick==50 and snapshot.scheduler_tick==30 and snapshot.packet.face_count==5
            and snapshot.packet.raw_rgb_bytes==5*256*144*3
            and snapshot.packet.encoded_rgb_bytes==5*256*144*4
            and snapshot.packet.rows==nil and snapshot.packet.sample_ids==nil)
        for _,row in ipairs(snapshot.packet.faces) do
            assert(row.sensor_id~='camera-360-front' and row.sample_id==nil
                and row.camera_packet==nil and row.navigation_source_time_s==.5)
        end
        local saved=GSA.codec.encode(snapshot)
        snapshot.packet.faces[1].feature_count=999
        assert(GSA.codec.encode(assert(lease.modeled_course_packet_preview(50,budget,own_queues,env)))==saved)
        assert(not lease.modeled_course_packet_preview(49,budget,own_queues,env)
            and not lease.modeled_course_packet_preview(50,budget,own_queues,nil))
        local full={gimbalina_fled=false,remaining_autonomy_s=30,used_storage_units=1595}
        assert(select(2,lease.modeled_course_packet_preview(50,full,own_queues,env))=='virtual_storage_full')
        local blocked={}
        for id in pairs(own_queues) do blocked[id]=1 end
        local empty=assert(lease.modeled_course_packet_preview(50,budget,blocked,env))
        assert(empty.packet.face_count==0 and empty.packet.raw_rgb_bytes==0 and #empty.packet.faces==0
            and GSA.codec.encode(assert(lease.admission_watermarks()))==before and lease.sample().pending_count==0)
        print('GSA_MTA_BUS_COURSE_OWNED_STATIC_PACKET_PREVIEW_PASS 6')
    end

    local packet_preview=assert(lease.modeled_packet_preview(50,budget,states,clear,env))
    assert(packet_preview.source=='committed_modeled_packet_preview_not_photo_or_receipt'
        and packet_preview.virtual_tick==50 and packet_preview.scheduler_tick==30)
    local packet=packet_preview.packet
    assert(packet.source=='prepared_packet_diagnostic_not_photo_or_receipt'
        and packet.practice_ordinal==1 and packet.face_count==4
        and packet.raw_rgb_bytes==4*256*144*3 and packet.encoded_rgb_bytes==4*256*144*4)
    for i,face in ipairs(packet.faces) do
        assert(face.sensor_id=='camera-360-'..outcome.captured_face_ids[i]
            and face.calendar_time_s==packet_preview.calendar_bracket_s[2]
            and face.navigation_source_time_s==.5 and face.width==256 and face.height==144
            and face.format=='rgb8' and face.full_texture_persisted==false
            and face.sample_id==nil and face.camera_packet==nil and face.timestamp_s==nil
            and face.quality_pass==prepared.reference.faces[i].technical_quality.passed)
    end
    assert(packet.rows==nil and packet.sample_ids==nil and packet.thumbnail_rgb_base64==nil
        and lease.sample().pending_count==0)
    local separate_buffer=GSA.bus_photo_buffer.new()
    assert(not separate_buffer:append_group(packet.faces,6) and separate_buffer.count()==0)
    local encoded_packet=GSA.codec.encode(packet_preview)
    packet.faces[1].feature_count=999
    assert(GSA.codec.encode(assert(lease.modeled_packet_preview(50,budget,states,clear,env)))==encoded_packet)
    local before_budget=GSA.codec.encode(budget);local before_states=GSA.codec.encode(states)
    local repeated_attempt=assert(lease.modeled_reference_attempt(50,budget,states,clear,env))
    assert(GSA.codec.encode(repeated_attempt)==GSA.codec.encode(prepared)
        and GSA.codec.encode(budget)==before_budget and GSA.codec.encode(states)==before_states)
    budget.used_storage_units=1595
    local _,full=lease.modeled_reference_attempt(50,budget,states,clear,env);assert(full=='virtual_storage_full')
    budget.used_storage_units=1594;budget.gimbalina_fled=true
    local _,fled=lease.modeled_reference_attempt(50,budget,states,clear,env);assert(fled=='gimbalina_fled')
    budget.gimbalina_fled=false;budget.remaining_autonomy_s=0
    local _,power=lease.modeled_reference_attempt(50,budget,states,clear,env);assert(power=='autonomy_exhausted')
    budget.remaining_autonomy_s=30
    local _,off_grid=lease.modeled_reference_attempt(49,budget,states,clear,env)
    assert(off_grid=='missing_committed_reference_epoch')
    local _,adapter=lease.modeled_reference_attempt(50,budget,states,function()
        assert(select(2,lease.admission_watermarks())=='modeled_provider_busy')
        local _,busy=lease.modeled_navigation_sample(nil,prepare);assert(busy=='modeled_provider_busy')
        error('prepared visibility failed')
    end,env);assert(adapter=='prepared_visibility_adapter_failed')
    for _,state in pairs(states) do state.sequence_exhausted=false;state.pending_queue_count=1 end
    local saturated=assert(lease.modeled_reference_attempt(50,budget,states,clear,env))
    assert(not saturated.reference.outcomes.shutter and saturated.reference.outcomes.storage_units_used==0
        and saturated.reference.outcomes.saturated_dropped_count==6 and lease.sample().pending_count==0)
    local empty_packet=assert(lease.modeled_packet_preview(50,budget,states,clear,env)).packet
    assert(empty_packet.face_count==0 and empty_packet.raw_rgb_bytes==0 and empty_packet.encoded_rgb_bytes==0
        and #empty_packet.faces==0 and lease.sample().pending_count==0)
    assert(not lease.modeled_packet_preview(49,budget,states,clear,env))
    print('GSA_MTA_BUS_COURSE_MODELED_PACKET_PREVIEW_PASS 7')
    print('GSA_MTA_BUS_COURSE_MODELED_ATTEMPT_PASS 9')
    preview.reference.estimated_body_pose.position_enu_m[1]=0
    assert(GSA.codec.encode(assert(lease.modeled_reference_sweep(50,clear,env)).reference.estimated_body_pose.position_enu_m)==exact)
    assert(not lease.modeled_reference_sweep(49,clear,env) and not lease.modeled_reference_sweep(51,clear,env))
    assert(not lease.modeled_reference_sweep(50,clear,nil))
    local _,adapter_error=lease.modeled_reference_sweep(50,function()
        local _,busy=lease.modeled_navigation_sample(nil,prepare);assert(busy=='modeled_provider_busy')
        error('visibility unavailable')
    end,env)
    assert(adapter_error=='prepared_visibility_adapter_failed')
    local blocked=assert(lease.modeled_reference_sweep(50,function()return true end,env))
    for _,face in ipairs(blocked.reference.faces) do assert(#face.features==0 and not face.technical_quality.passed) end
    tick=tick+10
    local _,failed_draw=lease.modeled_navigation_sample(nil,function()error('unavailable')end)
    assert(failed_draw=='prepared_draw_provider_failed' and not lease.modeled_reference_sweep(50,clear,env)
        and not lease.modeled_reference_attempt(50,budget,states,clear,env))
    assert(lease.modeled_navigation_sample(nil,prepare))
    assert(not lease.modeled_reference_sweep(50,clear,env) and lease.sample().pending_count==0)
    print('GSA_MTA_BUS_COURSE_MODELED_REFERENCE_PASS 11')
    tick=tick+251
    local _,gap=lease.modeled_navigation_sample(nil,prepare);assert(gap=='physical_gap_exceeds_original_bound')
    tick=tick+10
    local _,latched=lease.modeled_navigation_sample(nil,prepare);assert(latched==gap and lease.sample())
    assert(lease.close())
    opened()
    assert(#assert(lease.modeled_navigation_sample(initial,prepare)).modeled_navigation.observations==0)
    tick=tick+10
    local revoked_model=lease.modeled_navigation_sample(nil,function(schedule)
        local input=prepare(schedule)
        source=car;events.onElementDimensionChange();source=nil
        return input
    end)
    assert(not revoked_model and not lease.sample())
    opened()
    assert(lease.modeled_navigation_sample(initial,prepare))
    tick=tick+250;assert(lease.modeled_navigation_sample(nil,prepare))
    tick=tick+250;assert(lease.modeled_navigation_sample(nil,prepare))
    assert(lease.modeled_reference_sweep(50,clear,env))
    -- A visibility callback can advance the independent assignment clock
    -- into the next day's open window. The old pose must not become a
    -- current reference merely because both clock readings say open.
    ;(function()
        local next_day=false
        local _,rolled=lease.modeled_reference_sweep(50,function()
            if not next_day then tick=tick+24*60*getMinuteDuration();next_day=true end
            return false
        end,env)
        assert(next_day and rolled=='reference_calendar_not_open' and lease.sample().lane_open)
        local _,old_sweep=lease.modeled_reference_sweep(50,clear,env)
        local _,old_attempt=lease.modeled_reference_attempt(50,budget,states,clear,env)
        local _,old_packet=lease.modeled_packet_preview(50,budget,states,clear,env)
        assert(old_sweep=='reference_calendar_not_open' and old_attempt==old_sweep and old_packet==old_sweep
            and lease.sample().pending_count==0)
        print('GSA_MTA_BUS_COURSE_REFERENCE_REOPEN_PASS 4')
    end)()
    -- The independent assignment calendar crosses the real six-hour
    -- survey-window bound while the old virtual reference still exists.
    tick=tick+6*60*getMinuteDuration()
    local _,closed_reference=lease.modeled_reference_sweep(50,clear,env)
    assert(closed_reference=='reference_calendar_not_open' and not lease.sample().lane_open)
    written,clock_before=writes,a['gsa.story.hist05.assignment.v1']
    course_readout(p,'en','window: closed','Place and time: fail','No native capture or delivery approval')
    print('GSA_MTA_BUS_COURSE_COMMITTED_ROUTE_READOUT_PASS 12')
    local _,closed_attempt=lease.modeled_reference_attempt(50,budget,states,clear,env)
    assert(closed_attempt=='reference_calendar_not_open')
    assert(lease.close() and Course.unconfigure(course))
    local uploads={}
    for _,row in ipairs(GSA.bus_photo_offload.original_anchors()) do
        local e,n,u=row.position_enu[1]-500900,row.position_enu[2]-7400900,row.position_enu[3]-100
        uploads[row.object_id]={100+n,200-e,10+u}
    end
    local c2=assert(Course.configure(5,{100,200,10},{330,200,10},{100,-30,10},uploads))
    uploads.office_entry[1]=0
    car.x,car.y,car.z=-360,650,300
    calls=0;assert(Course.open(p,c2,store,done));flush();assert(calls==1 and lease)
    local after=writes
    assert(lease.upload_location().near and writes==after and not lease.sample().lane_open)
    local upload_clock=a['gsa.story.hist05.assignment.v1']
    local uploaded_writes=writes
    local function upload_readout(person,language,...)
        local before=#chat
        commands.gsabusuploadstatus(person,'gsabusuploadstatus',language)
        local result=''
        for i=before+1,#chat do assert(chat[i].recipient==person);result=result..' '..chat[i].message end
        for _,phrase in ipairs({...}) do assert(result:find(phrase,1,true),result..' missing '..phrase) end
        assert(writes==uploaded_writes and a['gsa.story.hist05.assignment.v1']==upload_clock)
    end
    upload_readout(p,'en','Within the original 10 m horizontal upload radius','Northern unload (10.0 m horizontal)','Pending records: 0','no upload or custody receipt')
    upload_readout(p,'pt','Dentro do raio horizontal original de 10 m','Ponto norte (10.0 m na horizontal)','sem envio ou recibo de custódia')
    car.x=-349;upload_readout(p,'en','Outside the original 10 m horizontal upload radius','Northern unload (14.9 m horizontal)');car.x=-360
    upload_readout({account=other},'en','No verified private course')
    p.seat=1;upload_readout(p,'en','No verified private course');p.seat=0
    local original_position=getElementPosition
    getElementPosition=function(element)if element==car then p.account=other end;return original_position(element)end
    assert(not Course.upload_status(p));getElementPosition=original_position;p.account=a
    local messages_before=#chat;commands.gsabusuploadstatus(nil,'gsabusuploadstatus','en');assert(#chat==messages_before)
    assert(writes==uploaded_writes and a['gsa.story.hist05.assignment.v1']==upload_clock)
    print('GSA_MTA_BUS_NATIVE_UPLOAD_STATUS_PASS 7')
    print('GSA_MTA_BUS_NEAREST_UPLOAD_ANCHOR_PASS 6')

    p.seat=1;assert(not lease.upload_location());p.seat=0
    assert(lease.close() and not lease.upload_location() and Course.unconfigure(c2))
    print('GSA_MTA_BUS_COURSE_UPLOAD_LOCATION_PASS 4')
    print('GSA_MTA_BUS_COURSE_MODELED_REFERENCE_CALENDAR_PASS')
    print('GSA_MTA_BUS_COURSE_MODELED_NAVIGATION_PASS 15')
    print('GSA_MTA_BUS_COURSE_INERTIAL_INTERVAL_PASS 10')
    getElementMatrix,getElementVelocity=old_matrix,old_velocity
    triggerClientEvent=old_trigger
    ;(function()
        -- The real native calendar host drops its active handle when the
        -- committed clock expires. Existing private custody must still be
        -- recoverable on confirmed loss, without reopening the assignment.
        local constructor=GSA.bus_field_admission.from_protected_seed
        local expired_buffer
        GSA.bus_field_admission.from_protected_seed=function(...)
            local coordinator=constructor(...);expired_buffer=coordinator.buffer;return coordinator
        end
        calls=0;assert(Field.open(p,assignment,store,done));flush();assert(calls==1 and lease)
        GSA.bus_field_admission.from_protected_seed=constructor
        local prior=assert(lease.admission_watermarks())
        local lost_id=string.format('camera-360-front_%06d',prior.sensors.front.next_sequence)
        assert(expired_buffer:append({sample_id=lost_id,sensor_id='camera-360-front',
            timestamp_s=prior.committed_calendar_s,quality_pass=true,packet={raw=lost_id}},2)==1)
        assert(not Host.expired_loss_snapshot(p,a,assignment,'field-host-a'))
        local saved_clock=GSA.codec.decode(a['gsa.story.hist05.assignment.v1']).clock.elapsed
        tick=tick+36*60*saved_clock.minute_ms-saved_clock.real_online_ms
        local exact=assert(GSA.bus_calendar_session.checkpoint(p))
        assert(exact.calendar_s==exact.expires_s and not exact.expired
            and GSA.bus_calendar_session.handle(p)==assignment and not Host.expired_loss_snapshot(p,a,assignment,'field-host-a'))
        tick=tick+1
        local expired=assert(GSA.bus_calendar_session.checkpoint(p))
        assert(expired.expired and not GSA.bus_calendar_session.handle(p) and not assignment.current_assignment(p,a))
        assert(not lease.sample() and not lease.close() and not Field.open(p,assignment,store,function(v)assert(not v)end))
        local snapshot=assert(Host.expired_loss_snapshot(p,a,assignment,'field-host-a'))
        assert(snapshot.expired and snapshot.calendar_s==expired.calendar_s and snapshot.calendar_s>snapshot.expires_s)
        assert(not Host.expired_loss_snapshot(p,a,{},'field-host-a') and not Host.expired_loss_snapshot(p,a,assignment,'other'))
        local loss_clock,loss_writes=a['gsa.story.hist05.assignment.v1'],writes
        local original_confirm=GSA.story_vehicles.isConfirmedVehicleLoss
        GSA.story_vehicles.isConfirmedVehicleLoss=function(person,platform,v)
            return person==p and platform=='car' and v==car and person.account==a,9
        end
        p.vehicle=nil;car.driver=nil;p.seat=1
        local count,view,err=0,nil,nil
        local function inspected(r,e)count=count+1;view,err=r,e end
        assert(Field.inspect_confirmed_loss(p,inspected));flush()
        assert(count==1 and view.expired and view.pending_sample_ids[1]==lost_id and view.committed_calendar_s==expired.calendar_s)
        count=0;assert(Field.apply_confirmed_loss(p,inspected))
        a['gsa.story.hist05.assignment.v1']=loss_clock..' '
        flush();assert(count==1 and not view and err=='loss_scope_changed' and expired_buffer.count()==1)
        a['gsa.story.hist05.assignment.v1']=loss_clock
        -- A valid canonical record with the same assignment ID but a
        -- different expired clock is not the exact registry-bound anchor.
        local replaced=GSA.codec.decode(loss_clock)
        replaced.clock=assert(GSA.bus_assignment_clock.sample(replaced.clock,0,60))
        local replacement=GSA.codec.encode(replaced)
        assert(replacement~=loss_clock and GSA.bus_assignment_clock.view(replaced.clock).expired)
        a['gsa.story.hist05.assignment.v1']=replacement
        assert(not Host.expired_loss_snapshot(p,a,assignment,'field-host-a'))
        count=0;assert(not Field.apply_confirmed_loss(p,inspected))
        assert(count==1 and not view and err=='confirmed_loss_required' and expired_buffer.count()==1)
        a['gsa.story.hist05.assignment.v1']=loss_clock
        count=0;assert(Field.apply_confirmed_loss(p,inspected))
        a['gsa.story.hist05.assignment.v1']=replacement
        flush();assert(count==1 and not view and err=='loss_scope_changed' and expired_buffer.count()==1)
        a['gsa.story.hist05.assignment.v1']=loss_clock
        assert(Host.expired_loss_snapshot(p,a,assignment,'field-host-a'))
        print('GSA_MTA_BUS_EXPIRED_LOSS_ANCHOR_PASS 4')
        count=0;assert(Field.apply_confirmed_loss(p,inspected));flush()
        assert(count==1 and view.expired and view.lost_sample_ids[1]==lost_id and expired_buffer.count()==0)
        assert(lease.close() and not Field.open(p,assignment,store,function(v)assert(not v)end) and not GSA.bus_calendar_session.handle(p))
        assert(a['gsa.story.hist05.assignment.v1']==loss_clock and writes==loss_writes)
        GSA.story_vehicles.isConfirmedVehicleLoss=original_confirm
        p.vehicle=car;car.driver=p;p.seat=0
        print('GSA_MTA_BUS_EXPIRED_FIELD_LOSS_PASS 10')
    end)()
    getElementType,getAccountName,getPedOccupiedVehicleSeat,getTime=old_type,old_name,old_seat,old_time;tick=old_tick
    print('GSA_MTA_BUS_EXCLUSIVE_FIELD_HOST_PASS 15')
end
do
    local host=GSA.bus_assignment_host
    local a=GSA.codec.decode(GSA.codec.encode(avenue.account))
    local b=GSA.codec.decode(GSA.codec.encode(avenue.account))
    local p={account=a}
    local old_name,old_time,old_events,old_timer=getAccountName,getTime,addEventHandler,setTimer
    local old_tick=tick
    getAccountName=function(owner)return owner==a and 'clock-career' or 'other-clock' end
    getTime=function()return 10,0 end
    local events,periodic={},nil
    addEventHandler=function(name,_,fn)events[name]=fn;return true end
    setTimer=function(fn,interval,loops)assert(interval==30000 and loops==0);periodic=fn;return {} end
    dofile(resource..'/server/bus_calendar_session.lua')
    local S=GSA.bus_calendar_session
    local function readout(person,language,...)
        local before=#chat
        local written=writes
        local raw=GSA.codec.encode(person.account)
        commands.gsabusclock(person,'gsabusclock',language)
        assert(writes==written and GSA.codec.encode(person.account)==raw)
        local result=''
        for i=before+1,#chat do
            assert(chat[i].recipient==person)
            result=result..' '..chat[i].message
        end
        for _,phrase in ipairs({...}) do assert(result:find(phrase,1,true),result..' missing '..phrase) end
        return result
    end
    assert(not S.resume(p) and not S.handle(p)) -- never accepts a new mission
    local silent=#chat;commands.gsabusclock(nil,'gsabusclock','en');assert(#chat==silent)
    readout(p,'en','No committed Bus Corridor assignment')
    readout(guest,'en','Sign in')
    readout(p,'es','Use /gsabusclock')
    local h=assert(host.bind(p));assert(h.begin('clock-a').calendar_s==36000)
    readout(p,'en','day 1 10:00:00; on time','day 2 16:00:00','day 2 22:00:00','lane: open')
    readout(p,'pt','dia 1 10:00:00; no prazo','dia 2 16:00:00','dia 2 22:00:00','coleta: aberta')
    readout({account=b},'en','No committed Bus Corridor assignment')
    assert(S.attach(p,h)==h and S.handle(p)==h and S.resume(p)==h)
    assert(not S.attach(p,host.bind(p)))
    assert(not S.resume({account=a})) -- one career anchor, even if another player is present
    tick=tick+1000
    readout(p,'en','day 1 10:00:00; on time') -- read does not advance the still-running calendar
    periodic();assert(h.current_assignment(p,a).calendar_s==36060)
    readout(p,'en','day 1 10:01:00; on time')
    local old_read=getAccountData
    getAccountData=function(owner,key)
        local result=old_read(owner,key)
        if owner==a and key=='gsa.story.hist05.assignment.v1' then p.account=b end
        return result
    end
    assert(not host.snapshot(p))
    getAccountData=old_read;p.account=a
    tick=tick+2000
    local before=writes;false_ack={account=a,key='gsa.story.hist05.assignment.v1'}
    periodic();assert(writes==before and h.current_assignment(p,a).calendar_s==36060)
    false_ack=nil;tick=tick+1000;periodic();assert(h.current_assignment(p,a).calendar_s==36240)
    -- Native logout supplies the previous account after the login has
    -- already changed; flush the exact old account, never the new one.
    tick=tick+500;p.account=b;source=p
    local other=GSA.codec.encode(b);events.onPlayerLogout(a);source=nil
    assert(GSA.codec.encode(b)==other and not S.handle(p) and not h.advance())
    local k='gsa.story.hist05.assignment.v1'
    assert(GSA.bus_assignment_clock.view(GSA.codec.decode(a[k]).clock).calendar_s==36270)
    tick=tick+990000;p.account=a;source=p;events.onPlayerLogin(b,a);source=nil
    local resumed=assert(S.handle(p));assert(resumed~=h and resumed.current_assignment(p,a).calendar_s==36270)
    tick=tick+500;periodic();assert(resumed.current_assignment(p,a).calendar_s==36300)
    local ret=host.bind(p);assert(ret.resume());assert(not S.attach(p,ret))
    tick=tick+500;source=p;events.onPlayerQuit();source=nil
    assert(not S.handle(p) and not resumed.advance() and GSA.bus_assignment_clock.view(GSA.codec.decode(a[k]).clock).calendar_s==36330)
    -- A later load can only resume from persisted connected progress.
    tick=tick+100000
    local restored=assert(S.resume(p));assert(restored.current_assignment(p,a).calendar_s==36330)
    -- An unobserved login switch is not authorization to charge time.
    -- A stale handle cannot become valid again when a player returns.
    p.account=b;tick=tick+800;periodic()
    p.account=a
    assert(not restored.advance() and not S.handle(p))
    local again=assert(S.resume(p));assert(again~=restored and again.current_assignment(p,a).calendar_s==36330)
    tick=tick+36*60*1000+1;periodic()
    assert(not S.handle(p) and not S.resume(p) and not host.active_for_account(a))
    readout(p,'en','expired','Last eligible instant: day 2 22:00:00')
    local valid=a[k]
    local boundary=GSA.codec.decode(valid)
    boundary.clock.elapsed.real_online_ms=36*60*1000
    a[k]=GSA.codec.encode(boundary)
    readout(p,'en','day 2 22:00:00; late','Last eligible instant: day 2 22:00:00')
    boundary.clock.elapsed.real_online_ms=boundary.clock.elapsed.real_online_ms+1
    a[k]=GSA.codec.encode(boundary)
    readout(p,'en','day 2 22:00:00; expired','Last eligible instant: day 2 22:00:00')
    a[k]='malformed'
    readout(p,'pt','indisponível')
    a[k]=valid
    print('GSA_MTA_BUS_COMMITTED_CLOCK_READOUT_PASS 13')
    getAccountName,getTime,addEventHandler,setTimer=old_name,old_time,old_events,old_timer;tick=old_tick
    print('GSA_MTA_BUS_CONNECTED_CALENDAR_HOST_PASS 13')
end
print('GSA_MTA_STORY_CAR_SHOP_PASS canonical car price, one paid receipt, authenticated deployment and cleanup')
end)()

print('GSA_MTA_STORY_PROTECTED_MASK_COMMIT_PASS 4 8')
print('GSA_MTA_STORY_OFFLOAD_SNAPSHOT_PASS 4 16')

print('GSA_MTA_STORY_CAMPAIGN_COMMIT_PASS 7')

print("GSA_MTA_STORY_SHOP_RECEIPT_SNAPSHOT_PASS 3 9")

;(function()
    local fresh={account={},x=100,y=200,z=3,dimension=4,interior=0}
    local function preview_site(cmd,count,lo,hi,nlo,nhi)
        local saved=GSA.codec.encode(fresh.account);local write_count=writes
        local before=#chat
        commands[cmd](fresh,cmd,'preview','en')
        assert(#chat==before+2 and chat[#chat-1].recipient==fresh and chat[#chat].recipient==fresh)
        assert(chat[#chat-1].message:find(count..' public views; east offsets '..lo..' to '..hi..' m, north '..nlo..' to '..nhi,1,true))
        assert(chat[#chat].message:find('No terrain or obstruction check',1,true))
        commands[cmd](fresh,cmd,'preview','pt')
        assert(chat[#chat-1].message:find(count..' vistas públicas',1,true))
        commands[cmd](fresh,cmd,'previe')
        assert(chat[#chat].message:find('Usage / Uso:',1,true))
        commands[cmd](fresh,cmd,'relocate','unexpected')
        assert(chat[#chat].message:find('Usage / Uso:',1,true))
        commands[cmd](fresh,cmd,'preview','es')
        assert(chat[#chat].message:find('Usage / Uso:',1,true))
        assert(writes==write_count and GSA.codec.encode(fresh.account)==saved)
    end
    local function anchor_status(cmd,mission,key,has_site)
        local saved=GSA.codec.encode(fresh.account);local write_count=writes
        local before=#chat
        commands[cmd](fresh,cmd,'status','en')
        assert(#chat==before+1 and chat[#chat].recipient==fresh)
        if not has_site then
            assert(chat[#chat].message:find('No saved site',1,true))
        else
            local x,y,z,dim=fresh.x,fresh.y,fresh.z,fresh.dimension
            fresh.x=x-3;fresh.y=y-4;fresh.z=z-2
            commands[cmd](fresh,cmd,'status','en')
            assert(chat[#chat].message:find('Saved '..mission..' anchor: east 3.0 m, north 4.0 m, up 2.0 m; horizontal distance 5.0 m.',1,true))
            commands[cmd](fresh,cmd,'status','pt')
            assert(chat[#chat].message:find('distância horizontal 5.0 m',1,true))
            fresh.dimension=dim+1
            commands[cmd](fresh,cmd,'status','en')
            assert(chat[#chat].message:find('No offset calculated',1,true))
            fresh.x=x;fresh.y=y;fresh.z=z;fresh.dimension=dim
            local original=fresh.account[key];fresh.account[key]='malformed'
            commands[cmd](fresh,cmd,'status','en')
            assert(chat[#chat].message:find('Saved site could not be verified',1,true))
            fresh.account[key]=original
        end
        commands[cmd](fresh,cmd,'status','es')
        assert(chat[#chat].message:find('Usage / Uso:',1,true))
        assert(writes==write_count and GSA.codec.encode(fresh.account)==saved)
    end
    local function reject_mounted_site(cmd,has_site)
        local saved=GSA.codec.encode(fresh.account);local write_count=writes
        local prior=fresh.vehicle
        fresh.vehicle={type='vehicle'}
        commands[cmd](fresh,cmd,has_site and 'relocate' or nil)
        assert(chat[#chat].recipient==fresh and chat[#chat].message:find('on foot',1,true))
        assert(writes==write_count and GSA.codec.encode(fresh.account)==saved)
        -- Read-only planning/status stays available while mounted.
        commands[cmd](fresh,cmd,'preview','en')
        commands[cmd](fresh,cmd,'status','en')
        assert(writes==write_count and GSA.codec.encode(fresh.account)==saved)
        fresh.vehicle=prior
    end
    assert(Story.start(fresh,'ordinary')=='started')
    anchor_status('gsastorysite','HIST-01','gsa.story.hist01.survey.v1',false)
    reject_mounted_site('gsastorysite',false)
    preview_site('gsastorysite',20,0,190,0,0)
    commands.gsastorysite(fresh,'gsastorysite')
    anchor_status('gsastorysite','HIST-01','gsa.story.hist01.survey.v1',true)
    reject_mounted_site('gsastorysite',true)
    preview_site('gsastorysite',20,0,190,0,0)
    local old_events,old_set,old_is,old_kill,old_blip,old_dim,old_destroy=addEventHandler,setTimer,isTimer,killTimer,createBlip,setElementDimension,destroyElement
    local event,timer,blips,worlds={},nil,{},{}
    local old_marker=createMarker
    local fail_marker=false
    local fail_dimension=false
    addEventHandler=function(n,_,fn)event[n]=fn;return true end
    setTimer=function(fn,ms,loops) assert(ms==1000 and loops==0);timer={fn=fn};return timer end
    isTimer=function(t)return t and not t.killed end
    killTimer=function(t)assert(not t.killed);t.killed=true;return true end
    createBlip=function(x,y,z,_,_,_,_,_,_,_,_,visible)
        assert(visible==fresh)
        local b={x=x,y=y,z=z};blips[#blips+1]=b;return b
    end
    createMarker=function(x,y,z,kind,size,r,g,b,a,visible)
        assert(visible==fresh and kind=='corona' and size==0.8 and r==95 and g==215 and b==235 and a==180)
        if fail_marker then return false end
        local marker={x=x,y=y,z=z};worlds[#worlds+1]=marker;return marker
    end
    setElementDimension=function(b,d)if fail_dimension then return false end;b.dimension=d;return true end
    destroyElement=function(b)assert(not b.destroyed);b.destroyed=true;return true end
    local old_guide_trigger=triggerClientEvent
    local guide_views={}
    local views_count=0
    local frame_updates=0
    local last_frames={}
    triggerClientEvent=function(to,name,origin,view)
        assert(to==fresh and name=='gsa:storyGuideView' and origin==resourceRoot and type(view)=='table')
        local allowed=view.active and {active=true,mission=true,locale=true,label=true,returning=true,world=true,frames=true,pending=true,protected=true} or {active=true}
        for field in pairs(view) do assert(allowed[field],'Unexpected guide HUD field '..field) end
        if view.active then
            assert(type(view.label)=='string' and #view.label<=120 and type(view.returning)=='boolean'
                and type(view.world)=='boolean' and (view.locale=='en' or view.locale=='pt'))
            local keys={['HIST-01']='gsa.story.hist01.survey.v1',['HIST-02']='gsa.story.hist02.survey.v1',
                ['HIST-03']='gsa.story.hist03.survey.v1',['HIST-04']='gsa.story.hist04.survey.v1'}
            local recorded=#GSA.codec.decode(fresh.account[keys[view.mission]]).exposures
            assert(view.frames==recorded,'HUD count differs from committed exposures')
            assert((view.pending==false and view.protected==false) or
                (type(view.pending)=='number' and type(view.protected)=='number' and view.pending+view.protected==recorded),
                'HUD custody sum or unknown state invalid')
            if last_frames[view.mission]~=nil and last_frames[view.mission]~=view.frames then frame_updates=frame_updates+1 end
            last_frames[view.mission]=view.frames
            guide_views[view.mission]=true
        end
        views_count=views_count+1
        guide_views.last=view
        return true
    end
    dofile(resource..'/server/story_facade_guide.lua')
    local function cmd(a)commands.gsastoryguide(fresh,'gsastoryguide',a)end
    local function world_witness()
        local w,b=worlds[#worlds],blips[#blips]
        assert(w and not w.destroyed and b and not b.destroyed and w.x==b.x and w.y==b.y and w.z==b.z and w.dimension==b.dimension)
    end
    local function mode(name)
        local before=#blips;local count=#worlds;local snapshot=GSA.codec.encode(fresh.account);local writes_before=writes
        commands[name](fresh,name,'world','pt')
        assert(#worlds==count+1 and #blips==before and chat[#chat].message:find('Marcador 3D privado',1,true))
        world_witness()
        commands[name](fresh,name,'status','en')
        world_witness();assert(#blips==before and #worlds==count+1)
        commands[name](fresh,name,'on')
        assert(worlds[#worlds].destroyed and #blips==before)
        commands[name](fresh,name,'world')
        world_witness();assert(#blips==before and #worlds==count+2)
        assert(writes==writes_before and GSA.codec.encode(fresh.account)==snapshot)
    end
    local function pulse()
        local n=writes
        timer.fn()
        assert(writes==n)
    end
    local function anchor_modes(cmd,key,next_e)
        local original=fresh
        local old_blips,old_worlds,old_timer=blips,worlds,timer
        fresh={account=GSA.codec.decode(GSA.codec.encode(original.account)),x=100,y=200,z=3,dimension=4,interior=0}
        if cmd=='gsastoryguide' then
            local site=GSA.story_survey.restore(GSA.codec.decode(fresh.account[key]))
            assert(GSA.story_survey.capture(site,{100,200,3},{0,0,0}))
            fresh.account[key]=GSA.codec.encode(site)
        end
        local snapshot=GSA.codec.encode(fresh.account);local writes_before=writes
        blips,worlds,timer={},{},nil
        commands[cmd](fresh,cmd,'on','en')
        assert(#blips==1 and blips[1].x==next_e and #worlds==0)
        assert(guide_views.last.active and not guide_views.last.returning and guide_views.last.locale=='en')
        local published=views_count;pulse();assert(views_count==published)
        commands[cmd](fresh,cmd,'anchor-world','pt')
        assert(guide_views.last.active and guide_views.last.returning and guide_views.last.world and guide_views.last.locale=='pt')
        assert(blips[1].destroyed and #blips==2 and blips[2].x==100 and blips[2].y==200 and blips[2].z==3)
        world_witness()
        assert(chat[#chat].message:find('retorno à origem salva',1,true))
        pulse();commands[cmd](fresh,cmd,'status','en')
        assert(chat[#chat].message:find('site anchor',1,true) and #blips==2 and #worlds==1)
        commands[cmd](fresh,cmd,'anchor')
        assert(#blips==2 and worlds[1].destroyed and not blips[2].destroyed)
        commands[cmd](fresh,cmd,'world')
        assert(blips[2].destroyed and #blips==3 and blips[3].x==next_e);world_witness()
        commands[cmd](fresh,cmd,'off')
        assert(timer.killed and blips[3].destroyed and worlds[#worlds].destroyed)
        assert(guide_views.last.active==false)
        assert(writes==writes_before and GSA.codec.encode(fresh.account)==snapshot)
        fresh=original;blips,worlds,timer=old_blips,old_worlds,old_timer
    end
    local function custody_modes(cmd,key,custody)
        local original=fresh
        local old_blips,old_worlds,old_timer=blips,worlds,timer
        fresh={account=GSA.codec.decode(GSA.codec.encode(original.account)),x=100,y=200,z=3,dimension=4,interior=0}
        blips,worlds,timer={},{},nil
        local field=GSA.codec.decode(fresh.account[key])
        assert(#field.exposures>1)
        local prefix=GSA.codec.decode(GSA.codec.encode(field))
        table.remove(prefix.exposures)
        prefix.protection=nil;prefix.redacted_through=0
        local function digest(bytes)return hash('sha256',bytes):lower()end
        field.protection=assert(custody.seal(prefix,digest))
        fresh.account[key]=GSA.codec.encode(field)
        local good=fresh.account[key];local count=writes
        commands[cmd](fresh,cmd,'anchor','en')
        assert(guide_views.last.pending==1 and guide_views.last.protected==#field.exposures-1)
        local marker=blips[#blips];local events_before=views_count
        pulse();assert(views_count==events_before and blips[#blips]==marker)
        field.protection.digest=string.rep('0',64)
        fresh.account[key]=GSA.codec.encode(field)
        pulse();assert(guide_views.last.pending==false and guide_views.last.protected==false and blips[#blips]==marker)
        fresh.account[key]=good
        pulse();assert(guide_views.last.pending==1 and guide_views.last.protected==#field.exposures-1)
        commands[cmd](fresh,cmd,'off')
        assert(writes==count and fresh.account[key]==good)
        fresh=original;blips,worlds,timer=old_blips,old_worlds,old_timer
    end
    anchor_modes('gsastoryguide','gsa.story.hist01.survey.v1',110)
    local raw=GSA.codec.encode(fresh.account)
    local n=writes
    commands.gsastoryguide(fresh,'gsastoryguide','on','pt')
    assert(chat[#chat].message:find('Radar privado:',1,true))
    assert(#blips==1 and blips[1].x==100 and blips[1].y==200 and blips[1].dimension==4)
    pulse();cmd('status');assert(#blips==1 and GSA.codec.encode(fresh.account)==raw and writes==n)
    cmd('on');assert(#blips==1)
    commands.gsastoryguide(fresh,'gsastoryguide','status','pt')
    assert(chat[#chat].recipient==fresh and chat[#chat].message:find('Guia atual:',1,true))
    cmd('status');assert(chat[#chat].message:find('Guia atual:',1,true))
    commands.gsastoryguide(fresh,'gsastoryguide','status','en')
    assert(chat[#chat].message:find('Current guide:',1,true) and #blips==1 and writes==n)
    commands.gsastoryguide(fresh,'gsastoryguide','status','es')
    assert(chat[#chat].message:find('Usage / Uso:',1,true) and #blips==1)
    assert(GSA.codec.encode(fresh.account)==raw)
    mode('gsastoryguide')
    for i=1,20 do
        fresh.x=100+(i-1)*10
        commands.gsastorycapture(fresh,'gsastorycapture')
        pulse()
        local expected=i==20 and 100 or 100+i*10
        assert(blips[#blips].x==expected and blips[#blips-1].destroyed)
        world_witness();assert(worlds[#worlds-1].destroyed)
    end
    local captured=GSA.codec.encode(fresh.account);local count=writes
    cmd('status');assert(GSA.codec.encode(fresh.account)==captured and writes==count)
    local saved_timer=timer
    cmd('off');assert(saved_timer.killed and blips[#blips].destroyed and worlds[#worlds].destroyed)
    saved_timer.fn();assert(#blips==21)
    cmd('on');fresh.dimension=5;pulse();assert(timer.killed and blips[#blips].destroyed)
    fresh.dimension=4;cmd('on')
    local a=fresh.account
    fresh.account={};pulse();assert(timer.killed and blips[#blips].destroyed)
    fresh.account=a;cmd('on')
    local k='gsa.story.hist01.survey.v1';local data=a[k];a[k]='bad'
    pulse();assert(timer.killed and blips[#blips].destroyed);a[k]=data
    fail_dimension=true;cmd('on');assert(blips[#blips].destroyed);fail_dimension=false
    cmd('on');source=fresh;event.onPlayerLogout();source=nil;assert(timer.killed and blips[#blips].destroyed)
    cmd('on');source=fresh;event.onElementInteriorChange();source=nil;assert(timer.killed and blips[#blips].destroyed)
    -- The guide never creates or edits account data, even during a
    -- mocked account change while the current field receipt is read.
    local read=getAccountData
    local alternate={}
    getAccountData=function(owner,key)
        local result=read(owner,key)
        if owner==a and key==k then fresh.account=alternate end
        return result
    end
    local before=#blips
    cmd('on');assert(#blips==before and next(alternate)==nil)
    getAccountData=read;fresh.account=a
    assert(GSA.codec.encode(a)==captured and writes==count)
    custody_modes('gsastoryguide','gsa.story.hist01.survey.v1',GSA.story_photo_custody)
    print('GSA_MTA_HIST01_PRIVATE_NEXT_STATION_GUIDE_PASS 20')
    fresh={account={[key]=avenue.account[key]},x=100,y=200,z=3,dimension=4,interior=0}
    assert(Story.start(fresh,'calm','HIST-02')=='started')
    anchor_status('gsadrainsite','HIST-02','gsa.story.hist02.survey.v1',false)
    reject_mounted_site('gsadrainsite',false)
    preview_site('gsadrainsite',24,-2,167,0,0)
    commands.gsadrainsite(fresh,'gsadrainsite')
    anchor_status('gsadrainsite','HIST-02','gsa.story.hist02.survey.v1',true)
    reject_mounted_site('gsadrainsite',true)
    preview_site('gsadrainsite',24,-2,167,0,0)
    anchor_modes('gsadrainguide','gsa.story.hist02.survey.v1',98)
    local function drain(a)commands.gsadrainguide(fresh,'gsadrainguide',a)end
    local count_before=#blips
    drain('on')
    assert(blips[#blips].x==98 and blips[#blips].dimension==4)
    local drain_lang_count=#blips;local drain_lang_writes=writes;local drain_lang_raw=GSA.codec.encode(fresh.account)
    commands.gsadrainguide(fresh,'gsadrainguide','status','pt')
    assert(chat[#chat].message:find('vista oeste',1,true) and #blips==drain_lang_count)
    commands.gsadrainguide(fresh,'gsadrainguide','status','en')
    assert(chat[#chat].message:find('west view',1,true) and #blips==drain_lang_count)
    assert(writes==drain_lang_writes and GSA.codec.encode(fresh.account)==drain_lang_raw)
    mode('gsadrainguide')
    for i=1,12 do
        fresh.x=100+(i-1)*15-2
        commands.gsadraincapture(fresh)
        pulse()
        assert(blips[#blips].x==100+(i-1)*15+2 and blips[#blips-1].destroyed)
        world_witness();assert(worlds[#worlds-1].destroyed)
        fresh.x=100+(i-1)*15+2
        commands.gsadraincapture(fresh)
        pulse()
        assert(blips[#blips].x==(i==12 and 100 or 100+i*15-2) and blips[#blips-1].destroyed)
        world_witness()
    end
    assert(#blips==count_before+25)
    local drain_saved=GSA.codec.encode(fresh.account);local drain_writes=writes
    drain('status');assert(#blips==count_before+25 and writes==drain_writes)
    local prior_timer=timer;drain('off');assert(prior_timer.killed and blips[#blips].destroyed and worlds[#worlds].destroyed)
    prior_timer.fn();assert(#blips==count_before+25)
    drain('on')
    source=fresh;event.onElementDimensionChange();source=nil
    assert(timer.killed and blips[#blips].destroyed)
    assert(GSA.codec.encode(fresh.account)==drain_saved and writes==drain_writes)
    custody_modes('gsadrainguide','gsa.story.hist02.survey.v1',GSA.drainage_story_custody)
    print('GSA_MTA_HIST02_PRIVATE_NEXT_VIEW_GUIDE_PASS 24')
    -- Controls are public adjustment observations, not independent QC.
    fresh={account={[key]=avenue.account[key],[drainage_key]=rider.account[drainage_key],
        [shop_key]=receipt},x=100,y=200,z=3,dimension=4,interior=0}
    assert(Story.start(fresh,'calm','HIST-03')=='started')
    anchor_status('gsasidewalksite','HIST-03','gsa.story.hist03.survey.v1',false)
    reject_mounted_site('gsasidewalksite',false)
    preview_site('gsasidewalksite',18,-2,198,0,2)
    commands.gsasidewalksite(fresh)
    anchor_status('gsasidewalksite','HIST-03','gsa.story.hist03.survey.v1',true)
    reject_mounted_site('gsasidewalksite',true)
    preview_site('gsasidewalksite',18,-2,198,0,2)
    anchor_modes('gsasidewalkguide','gsa.story.hist03.survey.v1',98)
    deploy(fresh)
    local bicycle=vehicles[#vehicles]
    bicycle.driver=fresh
    local function sidewalk(a)commands.gsasidewalkguide(fresh,'gsasidewalkguide',a)end
    local first=#blips
    sidewalk('on')
    assert(blips[#blips].x==98 and blips[#blips].y==200 and blips[#blips].dimension==4)
    assert(chat[#chat].message:find('Published control pass 1',1,true))
    local sidewalk_lang_writes=writes;local sidewalk_lang_raw=GSA.codec.encode(fresh.account)
    commands.gsasidewalkguide(fresh,'gsasidewalkguide','status','pt')
    assert(chat[#chat].message:find('Controle publicado, passagem 1',1,true) and #blips==first+1)
    commands.gsasidewalkguide(fresh,'gsasidewalkguide','status','en')
    assert(chat[#chat].message:find('Published control pass 1',1,true) and #blips==first+1)
    assert(writes==sidewalk_lang_writes and GSA.codec.encode(fresh.account)==sidewalk_lang_raw)
    mode('gsasidewalkguide')
    for i=0,8 do
        bicycle.x=98+i*25;bicycle.y=200;bicycle.z=3
        commands.gsasidewalkcapture(fresh)
        pulse()
        assert(blips[#blips].x==98+i*25 and blips[#blips].y==202 and blips[#blips-1].destroyed)
        world_witness()
        bicycle.y=202
        commands.gsasidewalkcapture(fresh)
        pulse()
        assert(blips[#blips].x==(i==8 and 100 or 98+(i+1)*25) and blips[#blips].y==200 and blips[#blips-1].destroyed)
        world_witness()
    end
    assert(#blips==first+19)
    local sidewalk_saved=GSA.codec.encode(fresh.account);local sidewalk_writes=writes
    sidewalk('status');assert(#blips==first+19 and writes==sidewalk_writes)
    local old_guide=timer;sidewalk('off')
    assert(old_guide.killed and blips[#blips].destroyed and worlds[#worlds].destroyed)
    old_guide.fn();assert(#blips==first+19)
    sidewalk('on');source=fresh;event.onPlayerLogout();source=nil
    assert(timer.killed and blips[#blips].destroyed)
    assert(GSA.codec.encode(fresh.account)==sidewalk_saved and writes==sidewalk_writes)
    custody_modes('gsasidewalkguide','gsa.story.hist03.survey.v1',GSA.sidewalk_story_custody)
    print('GSA_MTA_HIST03_PRIVATE_NEXT_VIEW_GUIDE_PASS 18')
    fresh={account={[key]=avenue.account[key],[drainage_key]=avenue.account[drainage_key],
        [hist03_key]=avenue.account[hist03_key],[shop_key]=receipt,[scooter_key]=scooter_receipt},
        x=100,y=200,z=3,dimension=4,interior=0}
    assert(Story.start(fresh,'calm','HIST-04')=='started')
    anchor_status('gsasignssite','HIST-04','gsa.story.hist04.survey.v1',false)
    reject_mounted_site('gsasignssite',false)
    preview_site('gsasignssite',28,-3,237,0,0)
    commands.gsasignssite(fresh)
    anchor_status('gsasignssite','HIST-04','gsa.story.hist04.survey.v1',true)
    reject_mounted_site('gsasignssite',true)
    preview_site('gsasignssite',28,-3,237,0,0)
    anchor_modes('gsasignsguide','gsa.story.hist04.survey.v1',97)
    deploy_scooter(fresh)
    local scooter_bike=vehicles[#vehicles]
    scooter_bike.driver=fresh
    local function signs(a)commands.gsasignsguide(fresh,'gsasignsguide',a)end
    local order={0,13,1,2,3,4,5,6,7,8,9,10,11,12}
    local first_sign=#blips
    signs('on')
    local signs_lang_writes=writes;local signs_lang_raw=GSA.codec.encode(fresh.account)
    commands.gsasignsguide(fresh,'gsasignsguide','status','pt')
    assert(chat[#chat].message:find('vista oeste',1,true) and #blips==first_sign+1)
    commands.gsasignsguide(fresh,'gsasignsguide','status','en')
    assert(chat[#chat].message:find('west view',1,true) and #blips==first_sign+1)
    assert(writes==signs_lang_writes and GSA.codec.encode(fresh.account)==signs_lang_raw)
    mode('gsasignsguide')
    for i,index in ipairs(order) do
        for _,offset in ipairs({-3,3}) do
            assert(blips[#blips].x==100+index*18+offset and blips[#blips].y==200 and blips[#blips].dimension==4)
            if index==1 and offset==-3 then
                local before=#blips
                scooter_bike.x=100+index*18-1.5;scooter_bike.y=199.5;scooter_bike.z=3
                commands.gsasignscapture(fresh)
                assert(chat[#chat].message:find('Glare obscured sign_01',1,true))
                pulse()
                assert(#blips==before and blips[#blips].x==115);world_witness()
            end
            scooter_bike.x=100+index*18+offset;scooter_bike.y=200;scooter_bike.z=3
            commands.gsasignscapture(fresh)
            pulse()
            local next_x=offset==-3 and (100+index*18+3) or (i==#order and 100 or 100+order[i+1]*18-3)
            assert(blips[#blips].x==next_x and blips[#blips-1].destroyed);world_witness()
        end
    end
    assert(#blips==first_sign+29)
    local signs_saved=GSA.codec.encode(fresh.account);local signs_writes=writes
    signs('status');assert(#blips==first_sign+29 and writes==signs_writes)
    local old_sign_timer=timer;signs('off');assert(old_sign_timer.killed and blips[#blips].destroyed and worlds[#worlds].destroyed)
    old_sign_timer.fn();assert(#blips==first_sign+29)
    signs('on');source=fresh;event.onElementInteriorChange();source=nil
    assert(timer.killed and blips[#blips].destroyed)
    assert(GSA.codec.encode(fresh.account)==signs_saved and writes==signs_writes)
    signs('on')
    local stale_world_timer=timer;local previous_blip=blips[#blips]
    fail_dimension=true;signs('world');fail_dimension=false
    assert(stale_world_timer.killed and previous_blip.destroyed and worlds[#worlds].destroyed)
    assert(GSA.codec.encode(fresh.account)==signs_saved and writes==signs_writes)
    fail_marker=true
    commands.gsasignsguide(fresh,'gsasignsguide','world')
    assert(blips[#blips].destroyed and GSA.codec.encode(fresh.account)==signs_saved and writes==signs_writes)
    fail_marker=false
    signs('world');world_witness()
    source=fresh;event.onPlayerLogout();source=nil
    assert(timer.killed and blips[#blips].destroyed and worlds[#worlds].destroyed)
    assert(GSA.codec.encode(fresh.account)==signs_saved and writes==signs_writes)
    custody_modes('gsasignsguide','gsa.story.hist04.survey.v1',GSA.signs_story_custody)
    assert(guide_views['HIST-01'] and guide_views['HIST-02'] and guide_views['HIST-03'] and guide_views['HIST-04']
        and guide_views.last.active==false)
    assert(frame_updates>=90,'Committed exposure count did not refresh across all four guides')
    triggerClientEvent=old_guide_trigger
    print('GSA_MTA_ACT1_PRIVATE_GUIDE_HUD_SNAPSHOT_PASS 4')
    print('GSA_MTA_ACT1_PRIVATE_GUIDE_FRAME_COUNT_PASS 4')
    print('GSA_MTA_ACT1_PRIVATE_GUIDE_CUSTODY_COUNT_PASS 4')
    createMarker=old_marker
    addEventHandler,setTimer,isTimer,killTimer,createBlip,setElementDimension,destroyElement=old_events,old_set,old_is,old_kill,old_blip,old_dim,old_destroy
    print('GSA_MTA_HIST04_PRIVATE_NEXT_VIEW_GUIDE_PASS 28')
    print('GSA_MTA_ACT1_PRIVATE_RADAR_LOCALE_PASS 4')
    print('GSA_MTA_ACT1_PRIVATE_WORLD_GUIDE_PASS 4 90')
    print('GSA_MTA_ACT1_SITE_PREVIEW_NO_WRITE_PASS 4 90')
    print('GSA_MTA_ACT1_SITE_ANCHOR_STATUS_PASS 4')
    print('GSA_MTA_ACT1_PRIVATE_ANCHOR_GUIDE_PASS 4')
    print('GSA_MTA_ACT1_SITE_ON_FOOT_PASS 4 8')
end)()
