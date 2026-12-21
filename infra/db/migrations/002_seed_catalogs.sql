-- 002_seed_catalogs.sql
-- Full 10-Hero Roster, 8 Rackets, 6 Championship Arenas, 3 Modes for Badminton Pro Edition!

INSERT INTO catalog_outfits (id, display_name, rarity, price_coins, model_path, preview_texture, sort_order) VALUES
    ('blaze_red', 'Sunny Yuna', 'starter', 0, 'res://assets/models/characters/athlete_yuna.glb', 'res://assets/textures/portrait_sunny_yuna.jpg', 1),
    ('striker_blue', 'Striker Kai', 'starter', 0, 'res://assets/models/characters/athlete_kai.glb', 'res://assets/textures/portrait_striker_kai.jpg', 2),
    ('phantom_black', 'Phantom Hana', 'rare', 250, 'res://assets/models/characters/athlete_hana.glb', 'res://assets/textures/portrait_phantom_hana.jpg', 3),
    ('sakura_white', 'Iron Ren', 'rare', 300, 'res://assets/models/characters/athlete_ren.glb', 'res://assets/textures/portrait_iron_ren.jpg', 4),
    ('frost_yuki', 'Frost Yuki', 'rare', 350, 'res://assets/models/characters/athlete_yuna.glb', 'res://assets/textures/portrait_frost_yuki.jpg', 5),
    ('volt_raiden', 'Volt Raiden', 'epic', 400, 'res://assets/models/characters/athlete_kai.glb', 'res://assets/textures/portrait_volt_raiden.jpg', 6),
    ('sakura_mei', 'Sakura Mei', 'epic', 400, 'res://assets/models/characters/athlete_hana.glb', 'res://assets/textures/portrait_sakura_mei.jpg', 7),
    ('viper_jin', 'Viper Jin', 'epic', 450, 'res://assets/models/characters/athlete_ren.glb', 'res://assets/textures/portrait_viper_jin.jpg', 8),
    ('nova_sora', 'Nova Sora', 'legendary', 550, 'res://assets/models/characters/athlete_yuna.glb', 'res://assets/textures/portrait_nova_sora.jpg', 9),
    ('emperor_kuro', 'Emperor Kuro', 'legendary', 650, 'res://assets/models/characters/athlete_ren.glb', 'res://assets/textures/portrait_emperor_kuro.jpg', 10)
ON CONFLICT (id) DO UPDATE SET
    display_name = EXCLUDED.display_name, rarity = EXCLUDED.rarity, price_coins = EXCLUDED.price_coins,
    model_path = EXCLUDED.model_path, preview_texture = EXCLUDED.preview_texture, sort_order = EXCLUDED.sort_order;

INSERT INTO catalog_rackets (id, display_name, rarity, price_coins, model_path, preview_texture, frame_color, accent_color, trail_color, sort_order) VALUES
    ('solar_flame', 'Solar Flame Pro', 'starter', 0, 'res://assets/models/rackets/racket_pro.glb', 'res://assets/textures/preview_racket_solar.png', '#f24a3a', '#ffd638', '#ff7828', 1),
    ('aero_swift', 'Aero Swift 100', 'starter', 0, 'res://assets/models/rackets/racket_pro.glb', 'res://assets/textures/preview_racket_aero.png', '#18aefc', '#f8fcff', '#28dcff', 2),
    ('phantom_carbon', 'Phantom Carbon X', 'rare', 200, 'res://assets/models/rackets/racket_pro.glb', 'res://assets/textures/preview_racket_phantom.png', '#202836', '#18ecc0', '#1ceec4', 3),
    ('dragon_gold', 'Dragon Gold 99', 'epic', 400, 'res://assets/models/rackets/racket_pro.glb', 'res://assets/textures/preview_racket_gold.png', '#f6bc22', '#fff4c0', '#ffd842', 4),
    ('glacier_edge', 'Glacier Edge Zero', 'rare', 250, 'res://assets/models/rackets/racket_pro.glb', 'res://assets/textures/preview_racket_glacier.png', '#52e0ff', '#f0fcff', '#64e8ff', 5),
    ('plasma_volt', 'Plasma Volt X', 'epic', 350, 'res://assets/models/rackets/racket_pro.glb', 'res://assets/textures/preview_racket_plasma.png', '#ffdc2c', '#42eaff', '#ffe238', 6),
    ('sakura_bloom', 'Sakura Bloom Pro', 'epic', 350, 'res://assets/models/rackets/racket_pro.glb', 'res://assets/textures/preview_racket_sakura.png', '#f872a8', '#fff0f6', '#ff74b8', 7),
    ('imperial_phoenix', 'Imperial Phoenix', 'legendary', 600, 'res://assets/models/rackets/racket_pro.glb', 'res://assets/textures/preview_racket_phoenix.png', '#fcc222', '#ff5824', '#ff4a20', 8)
ON CONFLICT (id) DO UPDATE SET
    display_name = EXCLUDED.display_name, rarity = EXCLUDED.rarity, price_coins = EXCLUDED.price_coins,
    model_path = EXCLUDED.model_path, preview_texture = EXCLUDED.preview_texture,
    frame_color = EXCLUDED.frame_color, accent_color = EXCLUDED.accent_color, trail_color = EXCLUDED.trail_color, sort_order = EXCLUDED.sort_order;

INSERT INTO catalog_courts (id, display_name, rarity, price_coins, floor_material, net_material, preview_texture, surround_color, line_color, ambient_energy, sun_energy, sort_order) VALUES
    ('christmas_concert', 'Christmas Concert Dome', 'legendary', 0, 'res://assets/materials/mat_court_christmas.tres', 'res://assets/materials/mat_net_mesh.tres', 'res://assets/textures/preview_court_christmas.png', '#0b162c', '#fff5dc', 0.42, 0.86, 1),
    ('indoor_maple', 'BWF Maple Arena', 'starter', 0, 'res://assets/materials/mat_court_badminton.tres', 'res://assets/materials/mat_net_mesh.tres', 'res://assets/textures/court_badminton_green.png', '#d4a46a', '#ffffff', 0.44, 0.88, 2),
    ('sunset_beach', 'Sunset Beach Open', 'starter', 0, 'res://assets/materials/mat_court_beach.tres', 'res://assets/materials/mat_net_mesh.tres', 'res://assets/textures/court_beach_sand_albedo.png', '#c4944e', '#ffffff', 0.42, 0.82, 3),
    ('tokyo_night', 'Tokyo Neon Hall', 'rare', 300, 'res://assets/materials/mat_court_night.tres', 'res://assets/materials/mat_net_mesh.tres', 'res://assets/textures/court_tokyo_night_albedo.png', '#13223b', '#42f0ff', 0.36, 0.74, 4),
    ('kyoto_sakura', 'Kyoto Sakura Shrine', 'epic', 400, 'res://assets/materials/mat_court_sakura.tres', 'res://assets/materials/mat_net_mesh.tres', 'res://assets/textures/court_kyoto_sakura.png', '#6a3c32', '#fff2f6', 0.42, 0.82, 5),
    ('cyber_dome', 'Cyber Sky Dome', 'legendary', 550, 'res://assets/materials/mat_court_cyber.tres', 'res://assets/materials/mat_net_mesh.tres', 'res://assets/textures/court_cyber_dome.png', '#091428', '#52f6ff', 0.38, 0.78, 6)
ON CONFLICT (id) DO UPDATE SET
    display_name = EXCLUDED.display_name, rarity = EXCLUDED.rarity, price_coins = EXCLUDED.price_coins,
    floor_material = EXCLUDED.floor_material, net_material = EXCLUDED.net_material,
    preview_texture = EXCLUDED.preview_texture, surround_color = EXCLUDED.surround_color,
    line_color = EXCLUDED.line_color, ambient_energy = EXCLUDED.ambient_energy, sun_energy = EXCLUDED.sun_energy, sort_order = EXCLUDED.sort_order;

INSERT INTO catalog_modes (id, display_name, players_per_team, court_half_length, court_half_width, points_to_win, win_by_margin, win_coins, win_xp, sort_order) VALUES
    ('1v1', '1v1 Đơn', 1, 7.2, 3.35, 21, 2, 75, 95, 1),
    ('2v2', '2v2 Đôi', 2, 7.2, 3.35, 21, 2, 105, 130, 2)
ON CONFLICT (id) DO UPDATE SET
    display_name = EXCLUDED.display_name, players_per_team = EXCLUDED.players_per_team,
    court_half_length = EXCLUDED.court_half_length, court_half_width = EXCLUDED.court_half_width,
    points_to_win = EXCLUDED.points_to_win, win_by_margin = EXCLUDED.win_by_margin,
    win_coins = EXCLUDED.win_coins, win_xp = EXCLUDED.win_xp, sort_order = EXCLUDED.sort_order;
