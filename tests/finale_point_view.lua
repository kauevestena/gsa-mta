local resource,path=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/finale_point_view.lua')
local J,V=GSA.codec,GSA.finale_point_view
local f=assert(io.open(path,'rb'))
local d=J.decode(f:read('*a'));f:close()
assert(d.suite=='hist-11-postgame-point-view/0.1.0')
assert(d.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(V.radius_m==d.view.half_width_m and V.spacing_m==d.view.spacing_m
    and V.refresh_m==d.view.refresh_distance_m and V.limit==d.view.point_limit)
assert(#d.switch_cases==5 and #d.refresh_cases==5)
for _,case in ipairs(d.switch_cases) do
    local view=assert(V.visibility(case.requested,case.hist11_completed,case.filter_unlocked,case.show_survey_cloud))
    assert(J.encode(view)==J.encode(case.visible),case.id)
end
for _,case in ipairs(d.refresh_cases) do
    local anchor
    if case.anchor_m~=J.null then anchor=case.anchor_m end
    assert(V.needs_refresh(case.enabled,anchor,case.position_m)==case.refresh,case.id)
end
assert(not V.visibility(true,0,false,false))
assert(not V.needs_refresh(true,nil,{0,0,math.huge}))
assert(not V.needs_refresh(true,{true,0,0},{0,0,0}))
local handler,chat=nil,{}
local a,b,c={kind='player'},{kind='player'},{kind='vehicle'}
function addCommandHandler(n,h) assert(n=='gsafinalepractice');handler=h end
function isElement(e) return e==a or e==b or e==c end
function getElementType(e) return e.kind end
function outputChatBox(line,owner) assert(#line<256);chat[#chat+1]={line,owner} end
function getPlayerAccount() error('preview cannot read an account') end
function setAccountData() error('preview cannot write an account') end
function getElementPosition() error('preview cannot read an actual map position') end
dofile(resource..'/server/finale_practice.lua')
local function run(player,n,text,...)
    local start=#chat+1
    handler(player,'gsafinalepractice',...)
    assert(#chat==start-1+n)
    if n>0 then
        assert(chat[start][1]:find(text,1,true),chat[start][1])
        for i=start,#chat do assert(chat[i][2]==player) end
        if n==2 then assert(chat[start+1][1]:find('not measured LiDAR',1,true)) end
    end
end
run(a,2,'Ordinary city: visible | Scene point view: hidden | Survey overlay: visible','view','locked')
run(b,2,'Ordinary city: hidden | Scene point view: visible | Survey overlay: hidden','view','scene')
run(a,2,'Survey overlay: visible','view','ordinary')
run(b,2,'24 m horizontal and 18 m up refreshes','view','refresh')
run(a,1,'Use /gsafinalepractice view','view','refresh','extra')
run(a,1,'Use /gsafinalepractice view','view','unknown')
run(c,0,'','view','scene')
print('GSA_MTA_FINALE_POINT_VIEW_PRACTICE_PASS 10')
