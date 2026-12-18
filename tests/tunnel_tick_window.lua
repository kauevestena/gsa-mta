local root=assert(arg[1])
dofile(root..'/core/tunnel_tick_window.lua')
local W=GSA.tunnel_tick_window
local state=W.new(4294967276,50)
local a=W.advance(state,20) -- exactly 40 ms including unsigned wrap
assert(a.before_ms==0 and a.after_ms==40 and a.first==1 and a.last==2)
assert(math.abs(W.fraction(a,1)-5/12)<1e-14 and math.abs(W.fraction(a,2)-5/6)<1e-14)
assert(W.fraction(a,0)==nil and W.fraction(a,3)==nil)
local none,why=W.advance(state,20)
assert(none==nil and why=='duplicate')
none,why=W.advance(state,19)
assert(none==nil and why=='stale')
none,why=W.advance(state,0/0)
assert(none==nil and why=='invalid' and state.elapsed_ms==40)
local b=W.advance(state,60)
assert(b.first==3 and b.last==4 and b.after_ms==80)
local gap=W.advance(state,140)
assert(gap.discontinuous and gap.skipped==5 and gap.before_ms==80 and gap.after_ms==160)
assert(W.fraction(gap,5)==nil)
local c=W.advance(state,180)
assert(c.first==10 and c.last==12 and W.fraction(c,12)==1)
local d=W.advance(state,181)
assert(d.first==13 and d.last==12 and W.fraction(d,12)==nil)
local n,s=0,W.new(200,45)
for t=240,3200,40 do
    local window=W.advance(s,t)
    for k=window.first,window.last do
        assert(k==n+1 and W.fraction(window,k)>0 and W.fraction(window,k)<=1)
        n=n+1
    end
end
assert(n==180 and s.elapsed_ms==3000) -- 75 native callbacks are not 180 observations.
print('GSA_MTA_HARBOR_TICK_WINDOW_PASS')
