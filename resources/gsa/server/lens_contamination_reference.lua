-- Private prepared lesson; no weather, camera, storage, or campaign operation.
local A=GSA.originalLensContaminationReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
addCommandHandler('gsalensclean',function(player,_,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    if extra or (locale and not locales[locale:lower()]) then return tell(player,'Usage: /gsalensclean [en|pt]') end
    local t=assert(A.sequence({initial_obstruction=0,steps={
        {operation='rain',dt_s=4,rain_intensity=1},
        {operation='clean',dt_s=4,speed_mps=1.5},
        {operation='clean',dt_s=2,speed_mps=0},
        {operation='clean',dt_s=1,speed_mps=0}}}))
    if lang=='pt' then
        tell(player,('Chuva máxima por 4 s: %.0f%% da lente obstruída. Movimento por 4 s: ainda %.0f%%.'):format(t[1].obstruction*100,t[2].obstruction*100))
        tell(player,('Após 2 s parado: %.0f%%. Mais 1 s: %.0f%%.'):format(t[3].obstruction*100,t[4].obstruction*100))
        tell(player,'A limpeza exige velocidade absoluta < 0,1 m/s durante 3 s. Chuva positiva ou respingos reiniciam a contagem.')
        tell(player,'Exemplo preparado do original; não altera clima, lente, fotos, missão ou progresso.')
    else
        tell(player,('Four seconds of full rain: %.0f%% lens obstruction. Four seconds moving: still %.0f%%.'):format(t[1].obstruction*100,t[2].obstruction*100))
        tell(player,('After 2 s stopped: %.0f%%. One more second: %.0f%%.'):format(t[3].obstruction*100,t[4].obstruction*100))
        tell(player,'Cleaning requires absolute speed < 0.1 m/s for 3 s. Positive rain or splatter resets the counter.')
        tell(player,'Prepared original example; no weather, lens, photo, mission or progress change.')
    end
end)
