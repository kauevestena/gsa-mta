-- Client presentation only. No client-supplied observations or settlement.
local state={active=false}
local show=true
local function request(action)
    triggerServerEvent('gsa:surveyAction',resourceRoot,action)
end
addEvent('gsa:surveySnapshot',true)
addEventHandler('gsa:surveySnapshot',resourceRoot,function(view)
    if source==resourceRoot and type(view)=='table' then state=view end
end,false)
local bindings={
    {'F5',function() request('start') end},
    {'c',function() if state.active then request('capture') end end},
    {'F6',function() request('status') end},
    {'F7',function() if state.active then request('deliver') end end},
    {'F8',function() show=not show end},
    {'F9',function() if state.active then request('auto') end end}
}
addEventHandler('onClientResourceStart',resourceRoot,function()
    for _,b in ipairs(bindings) do bindKey(b[1],'down',b[2]) end
    request('sync')
    outputChatBox('GSA MMS: F5 start | C capture | F6 QC | F7 deliver | F8 toggle survey HUD')
end)
addEventHandler('onClientResourceStop',resourceRoot,function()
    for _,b in ipairs(bindings) do unbindKey(b[1],'down',b[2]) end
end)
local function rgba(r,g,b,a) return tocolor(r,g,b,a or 255) end
local function distance(x,y,z,tx,ty,tz)
    return math.sqrt((x-tx)^2+(y-ty)^2+(z-tz)^2)
end
addEventHandler('onClientRender',root,function()
    if not show then return end
    local sw,sh=guiGetScreenSize()
    local scale=math.max(0.65,math.min(1.2,sw/1280,sh/720))
    local x,y,w=18*scale,sh-320*scale,310*scale
    local bg=rgba(12,22,32,225);local white=rgba(235,245,250)
    local cyan=rgba(105,215,245);local green=rgba(105,230,160);local amber=rgba(255,190,90)
    local function text(t,xx,yy,color,bold)
        dxDrawText(t,xx,yy,xx+w,yy+20*scale,color or white,scale,bold and 'default-bold' or 'default')
    end
    if not state.active then
        dxDrawRectangle(x,sh-72*scale,w,50*scale,bg)
        text('GSA | Mobile mapping',x+10*scale,sh-67*scale,cyan,true)
        text('F5  Start / restore training    F8  Hide',x+10*scale,sh-45*scale)
        return
    end
    dxDrawRectangle(x,y,w,302*scale,bg)
    dxDrawRectangle(x,y,w,3*scale,cyan)
    text('MMS / FACADE TRAINING',x+12*scale,y+10*scale,cyan,true)
    text('Synthetic targets | ideal platform pose',x+12*scale,y+30*scale)
    local reconstructed=state.reconstructed or 0
    dxDrawRectangle(x+12*scale,y+55*scale,w-24*scale,8*scale,rgba(50,67,76))
    dxDrawRectangle(x+12*scale,y+55*scale,(w-24*scale)*reconstructed/3,8*scale,green)
    text(string.format('%d/3 reconstructed    %d observations',reconstructed,state.total or 0),x+12*scale,y+70*scale,white,true)
    local same=getElementDimension(localPlayer)==state.dimension and getElementInterior(localPlayer)==state.interior
    local px,py,pz=getElementPosition(localPlayer)
    for i,t in ipairs(state.targets or {}) do
        local color=t.complete and green or (t.count>0 and amber or white)
        local status=t.complete and 'Mapped' or (t.count>0 and 'More parallax' or 'Not captured')
        text(string.format('%s  %s (%d)',string.upper(t.id),status,t.count),x+12*scale,y+(91+i*20)*scale,color)
        if same and distance(px,py,pz,t.x,t.y,t.z)<=60 then
            -- Screen projection is a virtual navigation overlay, not a visibility test.
            local sx,sy=getScreenFromWorldPosition(t.x,t.y,t.z)
            if sx and sy then
                dxDrawRectangle(sx-5*scale,sy-5*scale,10*scale,10*scale,color)
                dxDrawText(string.format('%s | %.0f m',t.id,distance(px,py,pz,t.x,t.y,t.z)),
                    sx-70*scale,sy+8*scale,sx+70*scale,sy+28*scale,color,scale,'default-bold','center')
            end
        end
    end
    local qc=state.settled and 'Delivered' or (state.status or 'pending')
    local metric=state.rmse and string.format(' | RMSE %.3f m',state.rmse) or ''
    text('QC: '..qc..metric,x+12*scale,y+175*scale,(state.status=='approved' or state.settled) and green or amber,true)
    local guide
    if not same then guide='Return to original interior / dimension.'
    elseif state.settled then guide='Training ledger: '..tostring(state.payment or 0)..' Coords'
    elseif reconstructed==3 then guide=state.can_save and 'F7  Deliver product' or 'Log in to deliver durably.'
    elseif (state.total or 0)==0 then guide='C  Capture from the starting area'
    else guide='Move east/west 2+ m and capture again.' end
    text(guide,x+12*scale,y+198*scale,cyan,true)
    if same and state.anchor and not state.settled then
        local ax,ay=state.anchor[1],state.anchor[2]
        text(string.format('Offset: E %+.1f m  N %+.1f m',px-ax,py-ay),x+12*scale,y+219*scale)
    end
    text(string.format('%s | AUTO %s (F9)',state.platform or 'handheld',state.auto and 'ON' or 'OFF'),x+12*scale,y+239*scale,cyan,true)
    text('C Capture | F6 QC | F7 Deliver',x+12*scale,y+257*scale)
    if state.message and state.message~='' then
        dxDrawText(state.message,x+12*scale,y+277*scale,x+w-12*scale,y+301*scale,white,0.8*scale,'default','left','top',true,true)
    end
end)
