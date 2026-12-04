-- Hazard state machine (PLAY-02/04) and the calm variant in the career save.
local root=assert(arg[1])
for _,p in ipairs({'codec','science','camera','platform','quality','navigation','contracts','facades','career','hazard'}) do
    dofile(root..'/core/'..p..'.lua')
end
local H,K,C,J=GSA.hazard,GSA.contracts,GSA.career,GSA.codec
local hazard=K.get('lsia-hangar-row').hazard
assert(hazard and hazard.hold_s==10 and K.get('verdant-street-pair').hazard)
-- Only acquisition inside the exposed zone interrupts, and only once.
local h=H.new()
assert(H.step(h,hazard,false,true,-7,5,0)==nil and h.phase=='armed')     -- outside
assert(H.step(h,hazard,false,false,0,5,0)==nil and h.phase=='armed')     -- not acquiring
assert(H.step(h,hazard,false,true,nil,nil,0)==nil)                       -- position unknown
assert(H.step(h,hazard,false,true,0,5,1000)=='interrupt' and H.holding(h))
assert(H.remaining_s(h,1000)==10 and H.remaining_s(h,10500)==1)
assert(H.step(h,hazard,false,true,0,5,10999)==nil and H.holding(h))
assert(H.step(h,hazard,false,true,0,5,11000)=='recover' and not H.holding(h) and H.remaining_s(h,11000)==0)
assert(H.step(h,hazard,false,true,0,5,12000)==nil and h.phase=='cleared')
-- Calm: never interrupted; switching to calm during a hold ends it.
local calm=H.new()
assert(H.step(calm,hazard,true,true,0,5,0)==nil and calm.phase=='armed')
local held=H.new()
assert(H.step(held,hazard,false,true,0,5,0)=='interrupt' and H.step(held,hazard,true,false,0,5,100)=='recover')
-- A clock that runs backwards ends the hold instead of extending it.
local wrap=H.new()
assert(H.step(wrap,hazard,false,true,0,5,5000)=='interrupt' and H.step(wrap,hazard,false,false,0,5,10)=='recover')
-- Contracts without a hazard are never interrupted.
assert(H.step(H.new(),nil,false,true,0,0,0)==nil)
print('PASS hazard: zone and acquisition gate, one interruption, timed recovery, calm variant, clock rollback')

-- The variant is a career setting: saved, restored and validated; it never
-- changes balances, unlocks or settlement rules.
local c=C.new();assert(c.calm==false)
local raw=J.encode({schema_version=1,active=K.training,delivered={},purchases={},calm=true})
local r=C.restore(raw);assert(r.calm==true and C.balance(r)==0)
assert(C.restore(J.encode({schema_version=1,active=K.training,delivered={},purchases={}})).calm==false)
assert(not pcall(C.restore,J.encode({schema_version=1,active=K.training,delivered={},purchases={},calm='yes'})))
print('PASS calm variant: saved with the career, legacy saves default to hazardous, invalid values refused')
