-- A private prepared example; no live GNSS state, random draw or ledger access.
local A=GSA.originalCommonGnssReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
addCommandHandler('gsacommonerror',function(player,_,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    if extra or (locale and not locales[locale:lower()]) then return tell(player,'Usage: /gsacommonerror [en|pt]') end
    local s=assert(A.sequence({sigma_m=.5,tau_s=30,steps={
        {time_s=5,prepared_standard_normals={1,-1,.5}},{time_s=5},{time_s=4},
        {time_s=35,prepared_standard_normals={.5,-.25,1}}}}))
    local zero=assert(A.sequence({sigma_m=0,tau_s=30,steps={{time_s=0},{time_s=30}}}))
    if lang=='pt' then
        tell(player,('Erro ENU comum preparado em 5 s: %.2f, %.2f, %.2f m; mesma época repete sem novo sorteio.'):format(s[1].common_enu_m[1],s[1].common_enu_m[2],s[1].common_enu_m[3]))
        tell(player,('Após 30 s: alfa %.6f; sigma da inovação %.6f m. Consulta anterior rejeitada sem avanço.'):format(s[4].alpha,s[4].innovation_sigma_m))
        tell(player,('Sigma zero: %d sorteios em duas épocas. O erro comum é de síntese, não de uma observação medida.'):format(zero[1].draw_count+zero[2].draw_count))
        tell(player,'Exemplos preparados; não alteram GNSS ativo, posição real, missões nem progresso.')
    else
        tell(player,('Prepared common ENU error at 5 s: %.2f, %.2f, %.2f m; same epoch repeats without a new draw.'):format(s[1].common_enu_m[1],s[1].common_enu_m[2],s[1].common_enu_m[3]))
        tell(player,('After 30 s: alpha %.6f; innovation sigma %.6f m. Backward query rejected without advancing.'):format(s[4].alpha,s[4].innovation_sigma_m))
        tell(player,('Zero sigma: %d draws in two epochs. Common error belongs to synthesis, not a measured observation.'):format(zero[1].draw_count+zero[2].draw_count))
        tell(player,'Prepared examples; no live GNSS, actual position, mission or progress change.')
    end
end)
