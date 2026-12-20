local root, path = assert(arg[1]), assert(arg[2])
dofile(root..'/core/codec.lua')
dofile(root..'/core/park_sprint.lua')
dofile(root..'/core/park_preview_clock.lua')
local f = assert(io.open(path,'rb'))
local fixture = assert(GSA.codec.decode(f:read('*a')))
f:close()
assert(fixture.source_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
local Clock = GSA.park_preview_clock
local dt = 1000/60
local function near(a,b) assert(math.abs(a-b) < 1e-9, tostring(a)..' != '..tostring(b)) end

local function run_trace(trace, segments)
    local session = Clock.new()
    for _,command in ipairs(trace.inputs) do
        session.input('w',command[2]==1)
        session.input('s',command[2]==-1)
        session.input('space',command[3]==1)
        session.input('a',command[4]==1)
        session.input('d',command[4]==-1)
        local count = command[1]
        while count > 0 do
            local group = math.min(count,segments)
            local previous = session.score()
            if segments == 1 then
                near(session.frame(5,true),0)
                near(session.frame(dt-5,true),1)
            else
                near(session.frame(group*dt,true),group)
            end
            if segments == 1 then
                local current = session.score()
                local pitch,roll = session.head()
                if current.samples == previous.samples + 1 then
                    local passes = math.abs(pitch)<=5 and math.abs(roll)<=5
                    assert(current.stable-previous.stable == (passes and 1 or 0))
                end
            end
            count = count-group
        end
    end
    for i,v in ipairs(trace.end_pose) do near(session.pose()[i],v) end
    local actual = session.score()
    for key,v in pairs(trace.outcome) do
        if key == 'seconds' then near(actual.seconds,v)
        else assert(actual[key]==v,key) end
    end
    assert(session.frame(50,true) == 0)
end

for _,trace in ipairs(fixture.traces) do
    run_trace(trace,1) -- Split each fixed step across render frames.
    run_trace(trace,3) -- 20 Hz frames provide the same 60 Hz rider ticks.
end

local a,b = Clock.new(),Clock.new()
assert(a.input('w',true) and a.input('d',true) and not a.input('c',true))
assert(a.frame(12,true)==0)
assert(a.frame(120,true)==0) -- Stall drops old input and fractional debt.
assert(a.frame(8,true)==0)
near(a.pose()[1], -7)
assert(a.input('w',true) and a.input('s',true) and a.input('a',true) and a.input('d',true))
a.frame(50,true)
near(a.pose()[1], -7)
near(a.pose()[3], 0)
assert(a.frame(dt,false)==0) -- Suspended session must not advance.
assert(a.input('w',true))
a.frame(dt,true)
assert(a.pose()[4] > 0)
near(b.pose()[4], 0)
assert(a.input('space',true))
a.frame(dt,true)
near(a.pose()[4], 0)
a.retry()
near(a.pose()[1], -7)
assert(a.score().state=='ready' and a.score().gate==0)
assert(a.frame(0/0,true)==0 and a.frame(math.huge,true)==0 and a.frame(-1,true)==0)
print(('GSA_MTA_PARK_PREVIEW_CLOCK_PASS %d'):format(#fixture.traces * 2))
