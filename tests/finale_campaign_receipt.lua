local root=assert(arg[1])
for _,name in ipairs({'codec','finale_sector_geometry','finale_campaign_receipt'}) do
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
