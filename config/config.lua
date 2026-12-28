return {
    Debug = false,
    UseModels = false,
    Tips = { min = 1, max = 1000, cooldown = 3, distance = 4.5, range = 5.0 },
    -- Tips: amount limits, seconds between tips, target distance for dancers, server max distance check
    -- Pole fields: position (vec4, w = heading), spawn (create the prop), job (optional job lock),
    -- dancer / dancerDance (set by /newdancer, offset of the dancer and dance number 1-3)
    -- Add poles with /newpole, then paste its line here. Example:
    -- { position = vec4(x, y, z, 0.0), spawn = true, job = 'unicorn', dancer = vec4(0.0330, 0.2520, 1.1500, 0.0), dancerDance = 3 },
    Poles = {
        { position = vec4(-1388.7698974609, -674.28186035156, 27.856121063232, 0.0), spawn = true },
        { position = vec4(104.82, -1294.22, 28.25, 30) },
        { position = vec4(102.26, -1289.92, 28.25, 30) },
    },
    -- In-game setup: most placed dancers, spawn distance, how far the aim moves a dancer off its pole
    MaxDancers = 40,
    DancerDistance = 60.0,
    PoleRadius = 1.5,
    DancerModels = {
        { label = 'Stripper 1', model = 's_f_y_stripper_01' },
        { label = 'Stripper 2', model = 's_f_y_stripper_02' },
        { label = 'Stripper lite', model = 's_f_y_stripperlite' },
        { label = 'Stripper 3', model = 'csb_stripper_01' },
        { label = 'Stripper 4', model = 'csb_stripper_02' },
        { label = 'Club guest 1', model = 'a_f_y_clubcust_01' },
        { label = 'Club guest 2', model = 'a_f_y_clubcust_02' },
        { label = 'Club guest 3', model = 'a_f_y_clubcust_03' },
        { label = 'Dancer 1', model = 'u_f_y_danceburl_01' },
        { label = 'Dancer 2', model = 'u_f_y_mistress' },
        { label = 'Dancer 3', model = 'mp_f_boatstaff_01' },
        { label = 'Dancer 4', model = 'mp_f_cardesign_01' },
        { label = 'Dancer 5', model = 'u_f_y_spyactress' },
        { label = 'Dancer 6', model = 'u_f_y_poppymich_02' },
        { label = 'Dancer 7', model = 'u_f_m_miranda_02' },
        { label = 'Bartender', model = 'mp_f_chbar_01' },
    },
    -- Style fields: order in the menu, label, anim dict, anim name, anim flag, pole (needs a pole)
    Styles = {
        pole1 = { order = 1, label = 'Pole dance 1', dict = 'mini@strip_club@pole_dance@pole_dance1', anim = 'pd_dance_01', flag = 1, pole = true },
        pole2 = { order = 2, label = 'Pole dance 2', dict = 'mini@strip_club@pole_dance@pole_dance2', anim = 'pd_dance_02', flag = 1, pole = true },
        pole3 = { order = 3, label = 'Pole dance 3', dict = 'mini@strip_club@pole_dance@pole_dance3', anim = 'pd_dance_03', flag = 1, pole = true },
        club1 = { order = 4, label = 'Dance in place, fast', dict = 'anim@amb@nightclub@mini@dance@dance_solo@female@var_a@', anim = 'high_center', flag = 1 },
        club2 = { order = 5, label = 'Dance in place, medium', dict = 'anim@amb@nightclub@mini@dance@dance_solo@female@var_a@', anim = 'med_center', flag = 1 },
        club3 = { order = 6, label = 'Dance in place, slow', dict = 'anim@amb@nightclub@mini@dance@dance_solo@female@var_a@', anim = 'low_center', flag = 1 },
        lap = { order = 7, label = 'Lap dance', dict = 'mp_safehouse', anim = 'lap_dance_girl', flag = 1, ownHeight = true },
        private = { order = 8, label = 'Private dance', dict = 'mini@strip_club@private_dance@part1', anim = 'priv_dance_p1', flag = 1 },
        idle = { order = 9, label = 'Stand idle', dict = 'mini@strip_club@idles@stripper', anim = 'stripper_idle_01', flag = 1 },
    },
    -- Tip reactions: lowest tip for each reaction, seconds between reactions per dancer
    TipReactions = {
        { min = 20, reaction = 'kiss' },
        { min = 100, reaction = 'special' },
        { min = 500, reaction = 'private' },
    },
    TipReactionGap = 20,
    -- Reaction fields: anim dict, clip, duration (ms), loop, face / approach the tipper, alt clip, pole styles to switch to
    Reactions = {
        kiss = { dict = 'anim@mp_player_intcelebrationfemale@blow_kiss', clip = 'blow_kiss', duration = 3500, face = true },
        special = { dict = 'mini@strip_club@lap_dance@ld_girl_a_song_a_p1', clip = 'ld_girl_a_song_a_p1_f', duration = 20000, loop = true, face = false,
            poleStyles = { 'pole1', 'pole2', 'pole3' } },
        private = { dict = 'mini@strip_club@private_dance@part1', clip = 'priv_dance_p1', duration = 25000, loop = true, face = true, approach = true,
            alt = { dict = 'mini@strip_club@private_dance@part2', clip = 'priv_dance_p2' } },
    },
}
