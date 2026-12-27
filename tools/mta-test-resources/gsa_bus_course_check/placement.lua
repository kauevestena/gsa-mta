-- Copy only onto a disposable test server with gsa_bus_course.
-- Fill in operator-verified outdoor private placement; no defaults.
BusCourseCheckPlacement = false
-- Schema (not real coordinates):
-- BusCourseCheckPlacement = {
--     dimension = <nonzero private dimension>,
--     corner = {<x>, <y>, <level deck z>},
--     portEnd = {<x>, <y>, <same z>}, -- 230 m north in course frame
--     waterfrontEnd = {<x>, <y>, <same z>}, -- 230 m right of port direction
-- }
