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
        stored='Stored exposures: %d (not approved)',caution='Synthetic guide only · no survey credit',hide='/gsaguidehud to hide'},
    pt={header='GUIA DE CAMPO',next='Próxima estação pública',anchor='Volte à origem salva',
        capture='Coleta: /%scapture',offload='Descarga a pé: /%soffload',
        stored='Fotos salvas: %d (sem aprovação)',caution='Guia sintético · sem crédito',hide='/gsaguidehud para ocultar'}
}
addEvent('gsa:storyGuideView',true)
addEventHandler('gsa:storyGuideView',resourceRoot,function(value)
    if source~=resourceRoot then return end
    if type(value)~='table' or value.active~=true or not commands[value.mission]
        or not words[value.locale] or type(value.label)~='string' or #value.label==0 or #value.label>120
        or type(value.returning)~='boolean' or type(value.world)~='boolean'
        or type(value.frames)~='number' or value.frames%1~=0 or value.frames<0 or value.frames>100 then
        view=nil;return
    end
    view={mission=value.mission,locale=value.locale,label=value.label,returning=value.returning,world=value.world,frames=value.frames}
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
    local width,height=340*scale,138*scale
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
    text(w.caution,99,accent)
    text(w.hide,116,light)
end)
