--------------------------------------------------------------------------------
-- Animation and prop presets for item use (ox_inventory format).
-- An item can say  client = { anim = 'eating', prop = 'burger' }  instead of a full table.
-- Based on ox_inventory data/animations.lua (GPL-3.0, Overextended). Add your own presets here.
--------------------------------------------------------------------------------
return {
    anim = {
        ['eating']   = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger_fp' },
        ['drinking'] = { dict = 'mp_player_intdrink', clip = 'loop_bottle' },
    },
    prop = {
        ['burger'] = { model = 'prop_cs_burger_01', pos = vec3(0.02, 0.02, -0.02), rot = vec3(0.0, 0.0, 0.0) },
        ['bottle'] = { model = 'prop_ld_flow_bottle', pos = vec3(0.03, 0.03, 0.02), rot = vec3(0.0, 0.0, -1.5) },
    },
}
