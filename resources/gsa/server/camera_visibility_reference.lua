-- Private prepared lesson; no live capture, observation or mission state.
local A=GSA.originalCameraVisibilityReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
addCommandHandler('gsacameravisibility',function(player,_,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    if extra or (locale and not locales[locale:lower()]) then return tell(player,'Usage: /gsacameravisibility [en|pt]') end
    local c={ground=false,center_camera_depth_m=10,center_projection_visible=true,
        unoccluded_visible_rays=3,all_corners_depth_gt_005=true,unclipped_width_px=16,unclipped_height_px=18,privacy_review=true}
    local pass=assert(A.evaluate(c));c.unoccluded_visible_rays=2
    local occluded=assert(A.evaluate(c));c.unoccluded_visible_rays=5;c.unclipped_width_px=15.9
    local tiny=assert(A.evaluate(c))
    assert(pass.accepted and not occluded.accepted and not tiny.accepted)
    if lang=='pt' then
        tell(player,'Câmera inicial original: centro visível à frente, até 100 m de profundidade; no mínimo 3 de 5 raios visíveis.')
        tell(player,'3 de 5 raios e 16 x 18 px: passa. 2 de 5: falha. Mesmo com 5 de 5, 15,9 px: falha.')
        tell(player,'Os quatro cantos precisam de profundidade > 0,05 m. Alvos de privacidade continuam exigindo revisão.')
        tell(player,'Exemplo preparado; não captura fotos, não mede pontos 3D nem altera missões ou progresso.')
    else
        tell(player,'Original initial camera: visible centre in front, depth up to 100 m; at least 3 of 5 visible rays.')
        tell(player,'3 of 5 rays and 16 x 18 px: passes. 2 of 5: fails. Even with 5 of 5, 15.9 px: fails.')
        tell(player,'All four corners need depth > 0.05 m. Privacy targets still require review.')
        tell(player,'Prepared example; no photo capture, 3D point measurement, mission or progress change.')
    end
end)
