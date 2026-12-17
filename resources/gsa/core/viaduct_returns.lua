-- Apply the shared opaque detector to the prepared HIST-07 surfaces.
-- Keep one sampler per acquisition stream so the RNG advances across slices.
GSA = GSA or {}
local Returns = {}
GSA.viaduct_returns = Returns
local Detector = assert(GSA.tunnel_returns)
local Geometry = assert(GSA.viaduct_surfaces)

function Returns.sampler(rng)
    local pulse = Detector.opaque_sampler(Geometry.cast,rng)
    return function(source,direction,range,sigma,rain)
        -- Original viaduct rays have no worksite-style short cap.
        return pulse(source,direction,range,range,sigma,rain)
    end
end
