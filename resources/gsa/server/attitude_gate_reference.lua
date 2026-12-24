-- Bilingual prepared attitude examples, no access to live orientation.
local A=GSA.originalAttitudeGateReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
addCommandHandler('gsaattitude',function(player,_,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    if extra or (locale and not locales[locale:lower()]) then return tell(player,'Usage: /gsaattitude [en|pt]') end
    local a=assert(A.evaluate({dt_s=1,stationary_flag=false,observed_specific_force_norm_m_s2=9.80665,
       prepared_forward_horiz_len=1,prepared_estimated_yaw_deg=179,observed_heading_deg=-179}))
    local b=assert(A.evaluate({dt_s=.01,stationary_flag=true,observed_specific_force_norm_m_s2=9.80665,
       prepared_forward_horiz_len=0,observed_heading_deg=30}))
    if lang=='pt' then
        tell(player,('Ganho complementar: a 100 Hz %.6f; em 1 s %.6f.'):format(b.gain,a.gain))
        tell(player,('Rumo estimado +179°, observado -179°: erro circular +%.0f°; incremento +%.3f°.'):format(a.wrapped_yaw_error_deg,a.prepared_yaw_correction_deg))
        tell(player,'Módulo da força igual à gravidade não basta sem evidência de parada. Eixo de avanço vertical não oferece rumo horizontal utilizável.')
        tell(player,'Exemplos preparados; não muda posição real, quaternion, filtro, missão nem progresso.')
    else
        tell(player,('Complementary gain: at 100 Hz %.6f; at 1 s %.6f.'):format(b.gain,a.gain))
        tell(player,('Estimated +179°, observed -179°: circular error +%.0f°; increment +%.3f°.'):format(a.wrapped_yaw_error_deg,a.prepared_yaw_correction_deg))
        tell(player,'Gravity-like force alone is insufficient without stationary evidence. A vertical forward axis has no usable horizontal heading.')
        tell(player,'Prepared examples; no actual position, quaternion, filter, mission or progress change.')
    end
end)
