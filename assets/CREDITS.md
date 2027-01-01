# Ressources externes
Textures, éclairages HDR et objets scannés : Poly Haven (https://polyhaven.com), licence CC0.
Tout le reste (moteurs, sons, circuit) est généré par le jeu.
Police : Barlow Condensed (Jeremy Tribby), licence SIL OFL 1.1, voir fonts/OFL.txt.

## Ville de Reims

Plan, rues, bâtiments, arbres et mobilier : © contributeurs OpenStreetMap, https://www.openstreetmap.org/copyright, licence ODbL 1.0, diffusés par Overture Maps Foundation (version 2026-12-16.0).
Emprises de bâtiments complétées par Microsoft ML Buildings, licence ODbL.
Relief, hauteurs et formes de toits, position et taille des arbres : IGN, LiDAR HD (modèles numériques de terrain et de hauteur). Couleur des toits et végétation : IGN, BD ORTHO. Bâtiments absents d'OpenStreetMap et largeur des grandes rues : IGN, BD TOPO. Licence Ouverte Etalab 2.0, https://geoservices.ign.fr.
Année de construction, matériaux et nombre de niveaux : CSTB, Base de données nationale des bâtiments (BDNB), Licence Ouverte Etalab 2.0.
Noms des commerces : Overture Maps Places (CDLA Permissive 2.0), posés en toutes lettres, sans logo ; ils datent du relevé et certains commerces ont pu changer.
Silhouettes des passants : corps et articulations de MakeHuman (fichiers graphiques sous CC0), habillés et animés par tools/pietons.py. Panneaux routiers dessinés par tools/panneaux.py.
Les fichiers assets/reims/ville.bin et ville2.bin forment une base dérivée, distribuée elle aussi sous licence ODbL 1.0. Elle est fabriquée par tools/reims.py, tools/reims_ign.py (mesures IGN), tools/reims_monuments.py (monuments), tools/reims_ponts.py (ponts) et tools/reims_pietons.py (trottoirs et traversées).
Hauteurs estimées quand aucun relevé ne les donne ; façades imaginées par le jeu dans le style de leur époque ; monuments simplifiés ; forme et hauteur des ponts déduites du croisement des voies et du relief, avec un dessin de garde-corps et de piles imaginé ; tunnels non représentés.
Matières : brick_wall_10, clay_roof_tiles_02, roof_slates_02, white_plaster_02 (Poly Haven, CC0).

## Édition PC

Poly Haven, licence CC0. Forêts : images tirées de « Fir Tree 01 », « Tree Small 02 » et « Jacaranda Tree ». Arbre « Island Tree 02 » allégé avec `tools/lighten_tree.py`.

- Objets : Barrel_01, Drill_01, Sofa_01, adjustable_wrench, bench_vice_01, cardboard_box_01, classic_laptop, cleaner_tin_01, coffee_table_round_01, concrete_road_barrier, covered_car, cross_pein_hammer, desk_lamp_arm_01, grass_medium_02, hand_truck, industrial_storage_cart, island_tree_02, ladder_sectioned_01, lubricant_spray, metal_jerrycan_green, metal_office_desk, metal_stool_01, metal_trash_can, oil_tin, old_military_compressor, pipe_wrench, plastic_crate_01, plastic_crate_02, plastic_crate_03, pliers, power_box_01, retro_multimeter, rusted_wheel_rim_01, screwdriver, security_camera_01, shrub_03, small_oil_can_01, spray_paint_bottles, steel_frame_shelves_03, tool_cart, wooden_crate_02, worn_metal_rack.
- Mobilier des logements : antique_ceramic_vase_01, ArmChair_01, bar_chair_round_01, book_encyclopedia_set_01, boombox, brass_vase_01, ceiling_fan, ceramic_vase_01, ceramic_vase_03, Chandelier_03, chess_set, chinese_screen_panels, ClassicConsole_01, ClassicNightstand_01, dartboard, dining_chair_02, dining_table, drawer_cabinet, fancy_picture_frame_01, fancy_picture_frame_02, gallinera_chair, gaming_console, GothicBed_01, hanging_industrial_lamp, hanging_picture_frame_01, hanging_picture_frame_02, hanging_picture_frame_03, horse_statue_01, industrial_coffee_table, industrial_pipe_lamp, industrial_wall_lamp, lantern_chandelier_01, mantel_clock_01, marble_bust_01, mid_century_lounge_chair, modern_arm_chair_01, modern_ceiling_lamp_01, modern_coffee_table_01, modern_coffee_table_02, modern_wooden_cabinet, ornate_mirror_01, Ottoman_01, painted_wooden_nightstand, potted_plant_01, potted_plant_02, potted_plant_04, Rockingchair_01, round_wooden_table_01, SchoolDesk_01, side_table_01, side_table_tall_01, small_wooden_table_01, sofa_02, sofa_03, standing_picture_frame_01, throw_pillows_01, vintage_cabinet_01, vintage_grandfather_clock_01, vintage_suitcase, wall_clock, wicker_basket_02, wooden_bookshelf_worn, wooden_bowl_01, wooden_display_shelves_01, wooden_stool_01, WoodenTable_03.
- Mobilier modelé pour le jeu par `tools/meubles.py` : lit_double, lit_simple, cuisine, ilot, frigo, armoire, tele, meuble_tele, bureau, douche, baignoire, toilettes, vasque, rideaux, canape_angle, etabli.
- Revêtements des logements : diagonal_parquet, herringbone_parquet, laminate_floor_02, wood_floor, floor_tiles_06, marble_01, interior_tiles, square_tiles, poly_wool_herringbone, curly_teddy_natural, white_plaster_02, quatrefoil_jacquard_fabric, floral_jacquard, wood_cabinet_worn_long, rough_linen.
- Matières : asphalt_track, box_profile_metal_sheet, brushed_concrete, concrete_wall_008, large_red_bricks, leafy_grass.
- Ville de Reims (assets/pc/ville) : asphalt_02, asphalt_04, concrete_tiles_02, square_cobblestone, concrete_pavement_02, gravel_concrete_03, roof_09, grey_roof_01, sandstone_blocks_08, red_brick_03, white_stucco_02, painted_plaster_wall ; ciels kloofendal_48d_partly_cloudy_puresky et evening_road_01_puresky en 8K ; arbres tree_small_02, jacaranda_tree et island_tree_01 recomposés feuille par feuille par `tools/arbres.py`.
- Ciels : autoshop_01.hdr, kloofendal_48d_partly_cloudy_puresky.hdr, kloofendal_overcast_puresky.hdr, rogland_clear_night.hdr, zwartkops_straight_afternoon.hdr, zwartkops_straight_sunset.hdr.

## Voitures 3D

Modèles Sketchfab, licence Creative Commons Attribution (CC BY 4.0), obtenus via Objaverse (Allen Institute for AI).
Modifiés pour ce jeu : échelle, roues séparées, maillages fusionnés, textures réduites, couleur de peinture.

- cita : « City Compact '95 - Low poly model » par Daniel Zhabotinsky (DanielZhabotinsky), https://sketchfab.com/3d-models/122a22d210234596ad23623588d0d166
- deuche : « CITROEN DIANA » par 3DDomino (3DDomino), https://sketchfab.com/3d-models/d55aefff494d43a6813dd26a53e854c3
- compacte : « Volkswagen corrado VR6 - Low poly model » par Daniel Zhabotinsky (DanielZhabotinsky), https://sketchfab.com/3d-models/2e14302c06b546b0821af441da718b68
- drift : « Toyota AE86 Trueno - Initial D spec » par Daniel Zhabotinsky (DanielZhabotinsky), https://sketchfab.com/3d-models/59a0eaaa2af144b2956957e7032d0221
- roadster : « Mazda Miata MX-5 NA » par Lexyc16 (Lexyc16), https://sketchfab.com/3d-models/d51fcd44b74f4daf8012c41e0400c041
- berline : « (Low-poly) BMW E34 (free download) » par KrStolorz (KrStolorz), https://sketchfab.com/3d-models/1baa016f2c814cd7ace8ea86a927fa4a
- muscle : « American Muscle '71 - Low poly model » par Daniel Zhabotinsky (DanielZhabotinsky), https://sketchfab.com/3d-models/955edc733c6d44fabc0ad7c246a15896
- gt : « Nissan Skyline R32 GT-R » par Lexyc16 (Lexyc16), https://sketchfab.com/3d-models/8810e677eca543a6b840cf67dd064aa4
- rallye : « Italian Group A '89 Hot Hatch - Low poly model » par Daniel Zhabotinsky (DanielZhabotinsky), https://sketchfab.com/3d-models/97b15b067111443ebe05840137b49c65
- break : « '80s Generic USA Station wagon - Low poly model » par Daniel Zhabotinsky (DanielZhabotinsky), https://sketchfab.com/3d-models/aa0becb6e854422596cac6b21bf79787
- arriere : « Porsche 911 (930) Turbo 1975 » par Lexyc16 (Lexyc16), https://sketchfab.com/3d-models/de1ffd344c41481892511f7fd332c136
- supercar : « Prototipo Speciale '95 - Low poly model » par Daniel Zhabotinsky (DanielZhabotinsky), https://sketchfab.com/3d-models/3ab977050c334c13b6abb5de078b4957
- pickup : « Lightbody Pickup '85 - Low poly model » par Daniel Zhabotinsky (DanielZhabotinsky), https://sketchfab.com/3d-models/67beae18c3d24be68f9c8f0ec382d8e3
- electrique : « Generic sedan 2010 - Low poly model » par Daniel Zhabotinsky (DanielZhabotinsky), https://sketchfab.com/3d-models/7fd6e15785fa4aa9bfd6e31eb7c97ba6
- p208 : « Nouvelle Peugeot 208 - lowpoly » par GrunyStudio, https://sketchfab.com/3d-models/nouvelle-peugeot-208-lowpoly-3d4a1578573645de9a2915e93b7edcf7
- c4 : « Citroen C4 3D model » par ziedarchi, https://sketchfab.com/3d-models/citroen-c4-3d-model-1d14eaf9cfcb4bed8fcb3b3ce32f9091
- c1 : « Citroen C1 » par 3DDomino, https://sketchfab.com/3d-models/citroen-c1-334053c217c749c2ab12f664050c9435
- p5008 (Peugeot 5008 II) et cmax2 (Ford C-Max II) : modèles du projet, sculptés par tools/modele_5008.py et tools/modele_cmax.py d'après les cotes publiées, sans modèle tiers.

## Modèles originaux faits avec Blender

Le mobilier de rue et le tramway (`tools/mobilier.py`, `assets/pc/ville/mobilier/`) et la cathédrale Notre-Dame (`tools/cathedrale.py`, `assets/pc/ville/cathedrale.glb`) sont modelés pour ce jeu par des scripts Blender. La cathédrale suit l'emprise OpenStreetMap et les dimensions connues du monument ; ses sculptures sont une interprétation, pas un relevé.
