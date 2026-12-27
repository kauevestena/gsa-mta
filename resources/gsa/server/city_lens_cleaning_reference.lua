-- Private prepared exercise; never changes a live lens, input, weather or campaign.
local A=GSA.originalCityLensCleaningReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
addCommandHandler('gsacityclean',function(player,_,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    if extra or (locale and not locales[locale:lower()]) then return tell(player,'Usage: /gsacityclean [en|pt]') end
    local trace=assert(A.sequence({initial_obstruction=.45,steps={
        {operation='request'},
        {operation='tick',dt_s=2,speed_mps=0,held=false,warning=false},
        {operation='tick',dt_s=1,speed_mps=0,held=false,warning=true},
        {operation='tick',dt_s=3,speed_mps=-.099,held=false,warning=false}}}))
    if lang=='pt' then
        tell(player,('Com tinta: %.0f%%. Limpeza por %.0f s: ainda %.0f%%. Interrupção: contador %.0f s, pedido mantido.'):format(trace[1][1]*100,trace[2][2],trace[2][1]*100,trace[3][2]))
        tell(player,('Mais 3 s abaixo de 0,1 m/s após a interrupção: %.0f%%. A chuva instantânea pode continuar.'):format(trace[4][1]*100))
        tell(player,'Exemplo preparado do original; não altera lente, clima, fotos ou missão.')
    else
        tell(player,('With paint: %.0f%%. Cleaning for %.0f s: still %.0f%%. Interruption: timer %.0f s, request retained.'):format(trace[1][1]*100,trace[2][2],trace[2][1]*100,trace[3][2]))
        tell(player,('Another 3 s below 0.1 m/s after the interruption: %.0f%%. Transient rain can remain.'):format(trace[4][1]*100))
        tell(player,'Prepared original example; no lens, weather, photo or mission changes.')
    end
end)
