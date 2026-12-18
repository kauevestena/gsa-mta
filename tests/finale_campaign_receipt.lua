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
