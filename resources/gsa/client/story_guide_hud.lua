-- Private presentation of the already verified guide. No client actions,
-- capture, account state, coordinates or scientific acceptance.
local view=nil
local shown=true
local commands={
    ['HIST-01']='gsastory',['HIST-02']='gsadrain',
    ['HIST-03']='gsasidewalk',['HIST-04']='gsasigns'
}
local words={
    en={header='FIELD GUIDE',next='Next public station',anchor='Return to saved anchor',
        capture='Collect: /%scapture',offload='Offload on foot: /%soffload',
        stored='Stored exposures: %d (not approved)',custody='On device: %d  |  Protected: %d',unknown='Photo custody unverified',caution='Synthetic guide only · no survey credit',hide='/gsaguidehud to hide'},
    pt={header='GUIA DE CAMPO',next='Próxima estação pública',anchor='Volte à origem salva',
        capture='Coleta: /%scapture',offload='Descarga a pé: /%soffload',
        stored='Fotos salvas: %d (sem aprovação)',custody='No dispositivo: %d  |  Protegidas: %d',unknown='Custódia das fotos não verificada',caution='Guia sintético · sem crédito',hide='/gsaguidehud para ocultar'}
}
local function count(n)
    return type(n)=='number' and n%1==0 and n>=0 and n<=100
end
addEvent('gsa:storyGuideView',true)
addEventHandler('gsa:storyGuideView',resourceRoot,function(value)
    if source~=resourceRoot then return end
    if type(value)~='table' or value.active~=true or not commands[value.mission]
        or not words[value.locale] or type(value.label)~='string' or #value.label==0 or #value.label>120
        or type(value.returning)~='boolean' or type(value.world)~='boolean'
        or not count(value.frames) or not ((value.pending==false and value.protected==false)
            or (count(value.pending) and count(value.protected) and value.pending+value.protected==value.frames)) then
        view=nil;return
    end
    view={mission=value.mission,locale=value.locale,label=value.label,returning=value.returning,world=value.world,frames=value.frames,pending=value.pending,protected=value.protected}
end,false)
addCommandHandler('gsaguidehud',function()shown=not shown end)
addEventHandler('onClientPlayerWasted',localPlayer,function()view=nil end)
addEventHandler('onClientElementDimensionChange',localPlayer,function()view=nil end,false)
addEventHandler('onClientElementInteriorChange',localPlayer,function()view=nil end,false)
addEventHandler('onClientResourceStop',resourceRoot,function()view=nil end)
addEventHandler('onClientRender',root,function()
    if not shown or not view then return end
    local sw,sh=guiGetScreenSize()
    local scale=math.max(.55,math.min(1.15,sw/1280,sh/720))
    local width,height=340*scale,156*scale
    local x,y=sw-width-18*scale,sh-height-22*scale
    local w=words[view.locale]
    local light=tocolor(225,240,245,255)
    local accent=tocolor(105,215,245,255)
    dxDrawRectangle(x,y,width,height,tocolor(12,22,32,225))
    dxDrawRectangle(x,y,width,3*scale,accent)
    local function text(line,row,color,bold)
        dxDrawText(line,x+10*scale,y+row*scale,x+width-10*scale,y+(row+18)*scale,
            color or light,scale,bold and 'default-bold' or 'default','left','top',true,false,false,false)
    end
    text(view.mission..'  |  '..w.header,7,accent,true)
    text((view.returning and w.anchor or w.next)..':',26)
    text(view.label,44,light,true)
    text((view.returning and w.offload or w.capture):format(commands[view.mission]),63)
    text(w.stored:format(view.frames),81,light)
    text(view.pending==false and w.unknown or w.custody:format(view.pending,view.protected),99,light)
    text(w.caution,117,accent)
    text(w.hide,134,light)
end)
