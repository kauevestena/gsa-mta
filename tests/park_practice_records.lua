dofile('resources/gsa/core/park_practice_records.lua')
local Records=GSA.park_practice_records
local data={bicycle={},handcart={}}
local unavailable,short,writes=false,false,0
local function read(mode,slot)
    if unavailable and slot==2 then return false end
    return data[mode][slot]
end
local function write(mode,slot,packet)
    writes=writes+1
    data[mode][slot]=short and packet:sub(1,-4) or packet
    return not short
end
local function score(time, stable, state, gate)
    return {seconds=time,state=state or 'finished',gate=gate or 5,medal='gold',samples=100,stable=stable or 95}
end
local function fresh() return Records.new(read,write) end
local practice=fresh()
for _,bad in ipairs({score(1,94),score(1,101),score(1,95,'missed_gate'),score(1,95,'finished',4),score(math.huge),score(0)}) do
    assert(not practice.submit('bicycle',bad).improved)
end
assert(writes==0 and not practice.best('bicycle'))
assert(practice.submit('bicycle',19.125).improved==false)
local r=practice.submit('bicycle',score(19.125))
assert(r.improved and r.saved and r.best==19.125 and fresh().best('bicycle')==19.125)
assert(writes==1 and not practice.best('handcart'))
assert(not practice.submit('bicycle',score(20)).improved)
assert(not practice.submit('bicycle',score(19.125)).improved)
assert(practice.submit('handcart',score(55)).saved and fresh().best('handcart')==55)
assert(writes==2)
short=true; r=practice.submit('bicycle',score(18.5))
assert(r.improved and not r.saved and r.best==18.5)
assert(fresh().best('bicycle')==19.125 and practice.best('bicycle')==18.5)
local best,is_saved=practice.best('bicycle')
assert(best==18.5 and not is_saved)
short=false; unavailable=true
r=fresh().submit('bicycle',score(17.5)); assert(r.improved and not r.saved and writes==3)
unavailable=false
r=fresh().submit('bicycle',score(17.5)); assert(r.saved and fresh().best('bicycle')==17.5 and writes==4)
data.bicycle[2]=data.handcart[1]
assert(fresh().best('bicycle')==19.125)
assert(fresh().best('handcart')==55)
print('GSA_MTA_PARK_PRACTICE_RECORD_POLICY_PASS')
