-- Client presentation only. No client-supplied observations or settlement.
local state={active=false}
local show=true
local sight={}
-- Client view obstruction is advisory only; never transmitted to server.
setTimer(function()
    sight={}
    if not show or not state.active or getElementDimension(localPlayer)~=state.dimension
        or getElementInterior(localPlayer)~=state.interior then return end
    local x,y,z=getCameraMatrix()
    local ignored=getPedOccupiedVehicle(localPlayer) or localPlayer
    for _,t in ipairs(state.targets or {}) do
        if (x-t.x)^2+(y-t.y)^2+(z-t.z)^2<=60^2 then
            sight[t.id]=isLineOfSightClear(x,y,z,t.x,t.y,t.z,true,true,false,true,false,false,false,ignored)
        end
    end
end,500,0)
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
    {'l',function() if state.active then request('lens') end end},
    {'F9',function() if state.active then request('auto') end end}
}
addEventHandler('onClientResourceStart',resourceRoot,function()
    for _,b in ipairs(bindings) do bindKey(b[1],'down',b[2]) end
    request('sync')
    outputChatBox('GSA MMS: F5 start | C capture | L lens | F6 QC | F7 deliver | F8 toggle survey HUD')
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
    local x,y,w=18*scale,sh-358*scale,330*scale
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
    dxDrawRectangle(x,y,w,340*scale,bg)
    dxDrawRectangle(x,y,w,3*scale,cyan)
    text('MMS / FACADE TRAINING',x+12*scale,y+10*scale,cyan,true)
    text('Synthetic targets | ideal platform pose',x+12*scale,y+30*scale)
    local reconstructed=state.reconstructed or 0
    dxDrawRectangle(x+12*scale,y+55*scale,w-24*scale,8*scale,rgba(50,67,76))
    dxDrawRectangle(x+12*scale,y+55*scale,(w-24*scale)*reconstructed/3,8*scale,green)
    text(string.format('%d/3 reconstructed    %d observations',reconstructed,state.total or 0),x+12*scale,y+70*scale,white,true)
    if state.coverage_required then
        text(string.format('Area: %.0f%% (%d/%d m2) | need 90%%',(state.coverage or 0)*100,state.area_m2 or 0,state.required_area_m2 or 12),x+12*scale,y+90*scale,cyan,true)
    else text('Legacy training: feature-only QC',x+12*scale,y+90*scale) end
    local same=getElementDimension(localPlayer)==state.dimension and getElementInterior(localPlayer)==state.interior
    local px,py,pz=getElementPosition(localPlayer)
    if state.coverage_required then
        text('Hollow = gap  |  west left, upper cells on top',x+12*scale,y+108*scale)
    end
    for i,t in ipairs(state.targets or {}) do
        local color=t.complete and green or (t.count>0 and amber or white)
        local status=t.complete and '3D ready' or (t.count>0 and 'More parallax' or 'Not captured')
        local rowY=y+(108+i*20)*scale
        local label=string.upper(t.id)..'  '..status
        if state.coverage_required then
            local covered={}
            for _,id in ipairs(t.cells) do covered[id]=true end
            -- IDs 1/2 are lower west/east; IDs 3/4 are upper west/east.
            for id=1,4 do
                local cellX=x+(12+(id-1)%2*9)*scale
                local cellY=rowY+(1-math.floor((id-1)/2))*9*scale
                dxDrawRectangle(cellX,cellY,8*scale,8*scale,covered[id] and green or amber)
                if not covered[id] then
                    dxDrawRectangle(cellX+2*scale,cellY+2*scale,4*scale,4*scale,bg)
                end
            end
            label=label..string.format(' | %d/4 cells',#t.cells)
            text(label,x+38*scale,rowY,color)
        else
            text(label,x+12*scale,rowY,color)
        end
        if same and distance(px,py,pz,t.x,t.y,t.z)<=60 then
            -- Screen projection is a virtual navigation overlay, not a visibility test.
            local sx,sy=getScreenFromWorldPosition(t.x,t.y,t.z)
            if sx and sy then
                dxDrawRectangle(sx-5*scale,sy-5*scale,10*scale,10*scale,color)
                local blocked=sight[t.id]==false and ' | view blocked' or ''
                dxDrawText(string.format('%s | %.0f m%s',t.id,distance(px,py,pz,t.x,t.y,t.z),blocked),
                    sx-115*scale,sy+8*scale,sx+115*scale,sy+28*scale,color,scale,'default-bold','center')
            end
        end
    end
    local qc=state.settled and 'Delivered' or (state.status or 'pending')
    local metric=state.rmse and string.format(' | RMSE %.3f m',state.rmse) or ''
    text('QC: '..qc..metric,x+12*scale,y+194*scale,(state.status=='approved' or state.settled) and green or amber,true)
    local guide
    if not same then guide='Return to original interior / dimension.'
    elseif state.settled then guide='Training ledger: '..tostring(state.payment or 0)..' Coords'
    elseif state.reason=='coverage_limit' then
        guide=state.lens=='Standard' and 'Make a wider pass or try the wide lens (L).' or 'Make a wider pass facing the hollow cells.'
    elseif state.reason=='rmse_limit' then guide='Position error too high. Recheck viewpoints.'
    elseif state.reason=='image_quality' then guide='Image quality too low. Recollect clear views.'
    elseif state.status=='approved' then guide=state.can_save and 'F7  Deliver product' or 'Log in to deliver durably.'
    elseif (state.total or 0)==0 then guide='C  Capture from the starting area'
    else guide='Move east/west 2+ m and capture again.' end
    text(guide,x+12*scale,y+216*scale,cyan,true)
    if same and state.anchor and not state.settled then
        local ax,ay=state.anchor[1],state.anchor[2]
        text(string.format('Offset: E %+.1f m  N %+.1f m',px-ax,py-ay),x+12*scale,y+238*scale)
    end
    text(string.format('%s | %s (L) | AUTO %s (F9)',state.platform or 'handheld',state.lens or 'Standard',state.auto and 'ON' or 'OFF'),x+12*scale,y+258*scale,cyan,true)
    text('C Capture | F6 QC | F7 Deliver',x+12*scale,y+278*scale)
    if state.message and state.message~='' then
        dxDrawText(state.message,x+12*scale,y+298*scale,x+w-12*scale,y+339*scale,white,0.8*scale,'default','left','top',true,true)
    end
end)
