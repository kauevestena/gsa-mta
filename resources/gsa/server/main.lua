-- MTA boundary only. No client event can submit coordinates or award unlocks.
addEventHandler("onResourceStart", resourceRoot, function()
    outputDebugString("GSA survey core 0.1.0 loaded; gameplay integration pending.")
end)
addCommandHandler("gsaenu", function(player)
    if not isElement(player) or getElementType(player)~="player" then return end
    local x,y,z=getElementPosition(player)
    local enu=GSA.science.from_engine({x,y,z})
    local geoid,H=GSA.science.heights(enu)
    outputChatBox(string.format("GSA ENU: %.3f %.3f h=%.3f m | H=%.3f m | N_g=%.3f m",enu[1],enu[2],enu[3],H,geoid),player)
end)
