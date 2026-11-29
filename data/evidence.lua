--------------------------------------------------------------------------------
-- bt-inventory police evidence lockers (ported from ox_inventory data/evidence.lua)
--
-- Every point opens the same set of lockers: the officer types a locker number and gets
-- stash `evidence-<number>`. Access is Config.Evidence.groups (see config.lua).
--   name      unique zone name
--   coords    the server only opens lockers within Config.Evidence.distance of a point
--   target    { length, width, heading, minZ, maxZ }  (zone centred on coords)
--------------------------------------------------------------------------------

return {
	{
		coords = vec3(458.97, -982.79, 30.68),
		target = { -- qtarget support
			name = 'mrpd_evidence', -- name of zone must be uniuqe
			loc = vec3(459.07, -984.07, 30.69),
			length = 1.4,
			width = 3.2,
			heading = 0,
			minZ = 29.09,
			maxZ = 31.89
		}
	}
}