class_name Foyer
## Logements à vendre à Reims : adresses réelles, plans, prix, crédit, décoration. Tout l'état est dans Game.data.homes.
## homes[id] = {"reste": capital dû, "jour": remboursement quotidien, "murs": {pièce: revêtement}, "sols": {pièce: sol}, "objs": [[modèle, x, y, z, cap, teinte]]}
const TAUX := 0.036
const ECHEANCES := 240          ## jours de jeu pour rembourser
const REVENTE := 0.94

## Façades relevées dans la ville : q sur le plan, n vers la rue, l largeur du mur.
const LIEUX := {
	"roederer": {"nom": "Studio de la gare", "rue": "Boulevard Louis Roederer", "q": Vector2(-788.7, -371.16), "n": Vector2(0.76, 0.65), "l": 22.4, "plan": "studio", "prix": 96000, "texte": "À deux pas de la gare, avec un box fermé. Idéal pour commencer."},
	"laon": {"nom": "Deux chambres, avenue de Laon", "rue": "Avenue de Laon", "q": Vector2(-640.58, -1424.76), "n": Vector2(-0.8719, 0.4897), "l": 18.5, "plan": "t3", "prix": 168000, "texte": "Commerces et tramway au pied de l'immeuble, garage double."},
	"chemin_vert": {"nom": "Maison du Chemin Vert", "rue": "Rue du Chemin Vert", "q": Vector2(1280.1, 781.92), "n": Vector2(-0.6492, 0.7606), "l": 8.3, "plan": "maison", "prix": 228000, "texte": "Cité-jardin des années 1920, au calme, sur les hauteurs."},
	"talleyrand": {"nom": "Appartement Talleyrand", "rue": "Rue de Talleyrand", "q": Vector2(-342.18, -160.42), "n": Vector2(-0.8493, 0.5279), "l": 13.2, "plan": "t3", "prix": 274000, "texte": "En plein centre, rue commerçante, façade des années 1920."},
	"barbatre": {"nom": "Maison de ville du Barbâtre", "rue": "Rue du Barbâtre", "q": Vector2(484.6, 665.12), "n": Vector2(0.8724, -0.4888), "l": 15.3, "plan": "maison", "prix": 312000, "texte": "Vieux quartier Saint-Remi, belles pièces, garage trois places."},
	"courlancy": {"nom": "Maison de Courlancy", "rue": "Rue de Courlancy", "q": Vector2(-567.59, 1402.65), "n": Vector2(-0.6379, 0.7701), "l": 9.8, "plan": "maison", "prix": 339000, "texte": "Près de la Vesle et de ses ponts, quartier résidentiel."},
	"libergier": {"nom": "Appartement de la Cathédrale", "rue": "Rue Libergier", "q": Vector2(-228.94, 144.31), "n": Vector2(-0.5085, -0.8611), "l": 10.9, "plan": "t3", "prix": 420000, "texte": "La rue qui mène droit au parvis. Adresse rare."},
	"bezannes": {"nom": "Villa de Bezannes", "rue": "Rue de Bezannes", "q": Vector2(-1596.73, 880.41), "n": Vector2(-0.6202, -0.7844), "l": 19.2, "plan": "villa", "prix": 545000, "texte": "Grand séjour, trois chambres, bureau et garage pour six voitures."},
	"lundy": {"nom": "Hôtel particulier Lundy", "rue": "Boulevard Lundy", "q": Vector2(106.97, -744.35), "n": Vector2(-0.498, 0.8672), "l": 11.8, "plan": "villa", "prix": 790000, "texte": "Le boulevard des maisons de champagne. Le garage d'un collectionneur."}}

## Plans : pièces [nom, x0, z0, x1, z1, hauteur, mur, sol], ouvertures [genre, x, z, axe de la normale, largeur, haut, allège], places de garage [x, z, cap].
const PLANS := {
	"studio": {"m2": 38, "pieces": [["Séjour", 0.0, 0.0, 6.4, 5.0, 2.6, "craie", "chene_clair"], ["Salle de bain", 6.56, 0.0, 9.0, 2.4, 2.6, "faience", "damier"], ["Garage", 6.56, 2.56, 10.5, 8.6, 2.8, "beton_clair", "beton"]],
		"trous": [["porte", 6.48, 1.25, "x", 0.83, 2.05, 0.0], ["porte", 6.48, 3.9, "x", 0.83, 2.05, 0.0], ["entree", 0.95, 5.08, "z", 0.95, 2.12, 0.0], ["fenetre", 2.9, 5.08, "z", 1.5, 2.2, 0.9], ["fenetre", 5.1, 5.08, "z", 1.5, 2.2, 0.9], ["garage", 8.53, 8.68, "z", 2.7, 2.2, 0.0]],
		"places": [[8.75, 5.75, 0.0]]},
	"t3": {"m2": 72, "pieces": [["Séjour", 0.0, 0.0, 8.0, 5.4, 2.7, "craie", "chevrons"], ["Chambre", 0.0, -4.16, 4.2, -0.16, 2.7, "bleu_nuit", "chevrons"], ["Salle de bain", 4.36, -3.0, 7.4, -0.16, 2.7, "faience", "damier"], ["Garage", 8.16, -1.0, 14.8, 5.9, 2.9, "beton_clair", "beton"]],
		"trous": [["porte", 3.7, -0.08, "z", 0.83, 2.05, 0.0], ["porte", 5.2, -0.08, "z", 0.83, 2.05, 0.0], ["porte", 8.08, 1.0, "x", 0.83, 2.05, 0.0], ["entree", 7.1, 5.48, "z", 0.95, 2.12, 0.0], ["fenetre", 1.7, 5.48, "z", 1.6, 2.25, 0.85], ["fenetre", 4.5, 5.48, "z", 1.6, 2.25, 0.85],
			["fenetre", 1.3, -4.24, "z", 1.4, 2.25, 0.85], ["garage", 11.5, 5.98, "z", 5.0, 2.3, 0.0]],
		"places": [[10.0, 2.9, 0.0], [13.2, 2.9, 0.0]]},
	"maison": {"m2": 118, "pieces": [["Séjour", 0.0, 0.0, 8.2, 5.8, 2.7, "craie", "chene"], ["Cuisine", 0.0, -4.4, 5.0, -0.16, 2.7, "craie", "gres"], ["Couloir", 5.16, -5.6, 6.5, -0.16, 2.7, "craie", "chene"], ["Chambre", 6.66, -5.6, 11.2, -0.16, 2.7, "sauge", "chene"],
			["Petite chambre", 0.0, -8.8, 5.0, -4.56, 2.7, "ocre", "chene"], ["Salle de bain", 5.16, -8.8, 8.2, -5.76, 2.7, "faience", "damier"], ["Garage", 8.36, 0.0, 18.5, 7.0, 3.0, "beton_clair", "beton"]],
		"trous": [["baie", 2.4, -0.08, "z", 2.6, 2.3, 0.0], ["porte", 5.83, -0.08, "z", 0.83, 2.05, 0.0], ["porte", 6.58, -3.0, "x", 0.83, 2.05, 0.0], ["porte", 5.08, -5.06, "x", 0.83, 2.05, 0.0], ["porte", 5.83, -5.68, "z", 0.83, 2.05, 0.0], ["porte", 8.28, 3.2, "x", 0.83, 2.05, 0.0],
			["entree", 7.3, 5.88, "z", 0.95, 2.12, 0.0], ["fenetre", 1.8, 5.88, "z", 1.8, 2.25, 0.85], ["fenetre", 4.9, 5.88, "z", 1.8, 2.25, 0.85], ["fenetre", -0.08, -1.3, "x", 1.2, 2.2, 1.05], ["fenetre", 11.28, -3.0, "x", 1.6, 2.25, 0.85], ["fenetre", -0.08, -6.7, "x", 1.5, 2.25, 0.85],
			["fenetre", 7.3, -8.88, "z", 0.8, 2.15, 1.25], ["garage", 13.4, 7.08, "z", 5.2, 2.4, 0.0]],
		"places": [[10.2, 3.5, 0.0], [13.5, 3.5, 0.0], [16.7, 3.5, 0.0]]},
	"villa": {"m2": 236, "pieces": [["Séjour", 0.0, 0.0, 11.0, 7.0, 3.0, "craie", "chevrons"], ["Cuisine", 0.0, -5.2, 6.4, -0.16, 3.0, "craie", "travertin"], ["Couloir", 6.56, -11.0, 8.0, -0.16, 3.0, "craie", "chevrons"], ["Bureau", 0.0, -9.6, 6.4, -5.36, 3.0, "vert_anglais", "chevrons"],
			["Grande chambre", 8.16, -5.0, 13.6, -0.16, 3.0, "damas", "moquette"], ["Chambre", 8.16, -9.6, 13.6, -5.16, 3.0, "sauge", "chevrons"], ["Chambre d'amis", 8.16, -14.0, 13.6, -9.76, 3.0, "terracotta", "chevrons"], ["Salle de bain", 0.0, -13.0, 6.4, -9.76, 3.0, "faience", "travertin"], ["Garage", 11.16, 0.0, 21.8, 13.0, 3.3, "anthracite", "resine"]],
		"trous": [["baie", 3.2, -0.08, "z", 3.2, 2.5, 0.0], ["porte", 7.28, -0.08, "z", 0.93, 2.1, 0.0], ["porte", 6.48, -7.5, "x", 0.83, 2.1, 0.0], ["porte", 6.48, -10.4, "x", 0.83, 2.1, 0.0], ["porte", 8.08, -2.5, "x", 0.83, 2.1, 0.0], ["porte", 8.08, -7.4, "x", 0.83, 2.1, 0.0], ["porte", 8.08, -10.4, "x", 0.83, 2.1, 0.0], ["porte", 11.08, 3.5, "x", 0.93, 2.1, 0.0],
			["entree", 9.9, 7.08, "z", 1.0, 2.2, 0.0], ["fenetre", 1.8, 7.08, "z", 1.9, 2.5, 0.5], ["fenetre", 4.7, 7.08, "z", 1.9, 2.5, 0.5], ["fenetre", 7.6, 7.08, "z", 1.9, 2.5, 0.5], ["fenetre", -0.08, -1.6, "x", 1.4, 2.3, 1.05], ["fenetre", -0.08, -7.5, "x", 1.7, 2.4, 0.8], ["fenetre", -0.08, -11.4, "x", 0.9, 2.3, 1.3],
			["fenetre", 13.68, -2.5, "x", 1.8, 2.4, 0.8], ["fenetre", 13.68, -7.4, "x", 1.6, 2.4, 0.8], ["fenetre", 13.68, -11.9, "x", 1.6, 2.4, 0.8], ["fenetre", 7.28, -11.08, "z", 0.8, 2.3, 0.9], ["garage", 16.5, 13.08, "z", 5.4, 2.6, 0.0]],
		"places": [[13.1, 3.4, 0.0], [16.5, 3.4, 0.0], [19.8, 3.4, 0.0], [13.1, 9.4, 0.0], [16.5, 9.4, 0.0], [19.8, 9.4, 0.0]]}}

## Revêtements : [nom, prix au m², matière PBR ou "", teinte, échelle, rugosité]
const MURS := {
	"craie": ["Blanc craie", 12, "", "e9e6de"], "lin": ["Lin", 12, "", "cfc4b0"], "gris_perle": ["Gris perle", 12, "", "b3b6b8"], "anthracite": ["Anthracite", 12, "", "33363a"], "bleu_nuit": ["Bleu nuit", 14, "", "26364a"], "bleu_celebes": ["Bleu Célèbes", 14, "", "1c5668"], "sauge": ["Vert sauge", 14, "", "94a08a"],
	"vert_anglais": ["Vert anglais", 14, "", "1f3a2c"], "ocre": ["Ocre", 14, "", "c79a55"], "terracotta": ["Terre cuite", 14, "", "a85f42"], "rouge": ["Rouge atelier", 14, "", "8c1f1c"], "rose": ["Rose poudré", 14, "", "cfa79c"], "noir": ["Noir mat", 14, "", "17181a"],
	"damas": ["Papier peint damas", 32, "floral_jacquard", "c9cbd6", 0.9, 1.0], "damas_or": ["Papier peint damas or", 36, "floral_jacquard", "ffd98a", 0.9, 1.0], "damas_rouge": ["Tenture rouge", 42, "quatrefoil_jacquard_fabric", "ffffff", 0.9, 1.0], "toile": ["Toile de lin bleue", 30, "rough_linen", "ffffff", 1.2, 1.0],
	"brique": ["Brique apparente", 48, "large_red_bricks", "b9a79c", 0.42, 1.0], "beton_clair": ["Béton clair", 18, "concrete_wall_008", "dddedf", 0.3, 0.95], "beton_cire": ["Béton ciré", 44, "white_plaster_02", "c9c9c6", 0.35, 0.7], "lambris": ["Lambris de chêne", 62, "laminate_floor_02", "d8b48a", 0.5, 0.9], "bardage": ["Bois sombre", 66, "wood_cabinet_worn_long", "b99a80", 0.55, 0.9],
	"faience": ["Faïence métro blanche", 46, "@metro", "eef0ee"], "faience_verte": ["Faïence métro verte", 52, "@metro", "1f5a46"], "faience_noire": ["Faïence métro noire", 52, "@metro", "15171a"], "rayures": ["Papier peint à rayures", 28, "@rayures", "d9d3c4"]}
const SOLS := {
	"chene_clair": ["Stratifié chêne clair", 22, "laminate_floor_02", "ffffff", 0.45, 0.75], "chene": ["Parquet chêne massif", 64, "wood_floor", "ffffff", 0.45, 0.7], "chevrons": ["Parquet point de Hongrie", 92, "herringbone_parquet", "ffffff", 0.55, 0.65], "mosaique": ["Parquet exotique", 78, "diagonal_parquet", "d8c0b0", 0.5, 0.6], "fume": ["Chêne fumé", 84, "wood_floor", "6a625c", 0.45, 0.6],
	"gres": ["Grès beige en diagonale", 38, "interior_tiles", "ffffff", 0.5, 0.6], "damier": ["Damier ancien", 54, "floor_tiles_06", "ffffff", 0.55, 0.45], "travertin": ["Travertin", 88, "marble_01", "ffffff", 0.4, 0.4], "marbre": ["Marbre gris poli", 140, "marble_01", "b9c2cc", 0.3, 0.15], "mosaique_noire": ["Mosaïque de grès", 58, "square_tiles", "ffffff", 0.7, 0.6],
	"moquette": ["Moquette grise", 26, "poly_wool_herringbone", "d5d2cc", 0.9, 1.0], "moquette_bleue": ["Moquette bleue", 26, "poly_wool_herringbone", "6f8fb4", 0.9, 1.0], "beton": ["Dalle béton", 16, "brushed_concrete", "b5b6b8", 0.28, 0.85], "resine": ["Résine époxy grise", 58, "brushed_concrete", "70747a", 0.2, 0.28], "carreaux_atelier": ["Damier d'atelier", 44, "@damier", "d8dadb"], "dalles_rouges": ["Damier rouge et noir", 48, "@damier", "a3161a"]}

## Mobilier : [nom, famille, prix, pose] ; pose : s au sol, m au mur, p au plafond, t sur un meuble.
const FAMILLES := ["Salon", "Salle à manger", "Cuisine", "Chambre", "Salle de bain", "Bureau", "Rangement", "Luminaires", "Décoration", "Plantes", "Tapis et cloisons", "Garage"]
const MEUBLES := {
	"canape_angle": ["Canapé d'angle", 0, 1490, "s"], "sofa_03": ["Canapé trois places", 0, 1190, "s"], "sofa_02": ["Canapé cuir vintage", 0, 980, "s"], "Sofa_01": ["Banquette ancienne", 0, 540, "s"], "ArmChair_01": ["Fauteuil Voltaire", 0, 390, "s"], "modern_arm_chair_01": ["Fauteuil moderne", 0, 420, "s"], "mid_century_lounge_chair": ["Fauteuil lounge années 50", 0, 1350, "s"], "Rockingchair_01": ["Rocking-chair", 0, 260, "s"], "Ottoman_01": ["Pouf ottoman", 0, 140, "s"],
	"modern_coffee_table_01": ["Table basse design", 0, 240, "s"], "modern_coffee_table_02": ["Table basse carrée", 0, 310, "s"], "coffee_table_round_01": ["Table basse ronde", 0, 280, "s"], "industrial_coffee_table": ["Table basse industrielle", 0, 330, "s"], "side_table_01": ["Bout de canapé", 0, 95, "s"], "side_table_tall_01": ["Sellette", 0, 85, "s"], "meuble_tele": ["Meuble télé et barre de son", 0, 420, "s"], "tele": ["Télévision 65 pouces", 0, 890, "tm"], "gaming_console": ["Console de jeu", 0, 349, "t"], "boombox": ["Radio-cassette", 0, 75, "t"],
	"dining_table": ["Table de repas et sa nappe", 1, 420, "s"], "round_wooden_table_01": ["Table ronde en bois", 1, 430, "s"], "WoodenTable_03": ["Table de ferme", 1, 260, "s"], "dining_chair_02": ["Chaise de salle à manger", 1, 85, "s"], "gallinera_chair": ["Fauteuil gothique", 1, 210, "s"], "bar_chair_round_01": ["Tabouret de bar", 1, 90, "s"], "metal_stool_01": ["Tabouret métal", 1, 65, "s"], "wooden_stool_01": ["Tabouret bois", 1, 40, "s"],
	"cuisine": ["Cuisine équipée 3 m", 2, 5400, "s"], "ilot": ["Îlot central", 2, 1650, "s"], "frigo": ["Réfrigérateur américain", 2, 1290, "s"], "wooden_bowl_01": ["Saladier en bois", 2, 25, "t"], "wicker_basket_02": ["Paniers en osier", 2, 20, "t"],
	"lit_double": ["Lit double et sa couette", 3, 980, "s"], "lit_simple": ["Lit simple", 3, 520, "s"], "GothicBed_01": ["Lit ancien sculpté", 3, 1250, "s"], "painted_wooden_nightstand": ["Chevet peint", 3, 90, "s"], "ClassicNightstand_01": ["Chevet classique", 3, 130, "s"], "armoire": ["Armoire à miroir", 3, 760, "s"], "chinese_screen_panels": ["Paravent laqué", 3, 420, "s"], "vintage_suitcase": ["Valises anciennes", 3, 110, "s"], "throw_pillows_01": ["Coussins", 3, 60, "t"],
	"baignoire": ["Baignoire îlot", 4, 1390, "s"], "douche": ["Douche à l'italienne", 4, 980, "s"], "vasque": ["Meuble vasque et miroir", 4, 740, "s"], "toilettes": ["WC suspendus", 4, 420, "s"],
	"bureau": ["Bureau double écran", 5, 1680, "s"], "metal_office_desk": ["Bureau métallique", 5, 340, "s"], "SchoolDesk_01": ["Pupitre d'écolier", 5, 120, "s"], "classic_laptop": ["Ordinateur portable", 5, 650, "t"], "desk_lamp_arm_01": ["Lampe d'architecte", 5, 95, "t"],
	"modern_wooden_cabinet": ["Grand buffet moderne", 6, 890, "s"], "vintage_cabinet_01": ["Vaisselier ancien", 6, 1150, "s"], "drawer_cabinet": ["Étagère à tiroirs", 6, 480, "s"], "ClassicConsole_01": ["Console Louis XV", 6, 690, "s"], "wooden_bookshelf_worn": ["Bibliothèque en bois", 6, 340, "s"], "wooden_display_shelves_01": ["Étagère ajourée", 6, 160, "s"], "small_wooden_table_01": ["Petit banc", 6, 90, "s"],
	"plafonnier": ["Plafonnier LED", 7, 75, "p"], "modern_ceiling_lamp_01": ["Suspension moderne", 7, 190, "p"], "hanging_industrial_lamp": ["Suspension d'usine", 7, 160, "p"], "Chandelier_03": ["Lustre à branches", 7, 620, "p"], "lantern_chandelier_01": ["Lanterne suspendue", 7, 280, "p"], "ceiling_fan": ["Ventilateur de plafond", 7, 210, "p"], "industrial_wall_lamp": ["Applique industrielle", 7, 85, "m"], "industrial_pipe_lamp": ["Lampe à poser tuyau", 7, 70, "t"], "lampadaire": ["Lampadaire", 7, 150, "s"], "neon_bleu": ["Tube néon bleu", 7, 60, "m"], "neon_rouge": ["Tube néon rouge", 7, 60, "m"],
	"hanging_picture_frame_01": ["Tableau portrait", 8, 120, "m"], "hanging_picture_frame_02": ["Tableau paysage", 8, 110, "m"], "hanging_picture_frame_03": ["Petit cadre", 8, 60, "m"], "fancy_picture_frame_01": ["Cadre doré", 8, 180, "m"], "fancy_picture_frame_02": ["Grand cadre sculpté", 8, 260, "m"], "ornate_mirror_01": ["Miroir ouvragé", 8, 210, "m"], "wall_clock": ["Horloge murale", 8, 45, "m"], "dartboard": ["Cible de fléchettes", 8, 50, "m"], "vintage_grandfather_clock_01": ["Horloge comtoise", 8, 980, "s"], "mantel_clock_01": ["Pendule", 8, 120, "t"], "marble_bust_01": ["Buste en marbre", 8, 480, "t"], "horse_statue_01": ["Cheval en bronze", 8, 220, "t"], "chess_set": ["Jeu d'échecs", 8, 90, "t"], "book_encyclopedia_set_01": ["Encyclopédies", 8, 60, "t"], "ceramic_vase_01": ["Vase en céramique", 8, 40, "t"], "ceramic_vase_03": ["Vase élancé", 8, 45, "t"], "antique_ceramic_vase_01": ["Vase ancien", 8, 190, "t"], "brass_vase_01": ["Vase en laiton", 8, 130, "s"], "standing_picture_frame_01": ["Photo encadrée", 8, 25, "t"], "rideaux": ["Rideaux sur tringle", 8, 130, "s"],
	"potted_plant_01": ["Grande plante verte", 9, 95, "s"], "potted_plant_02": ["Plante touffue", 9, 70, "s"], "potted_plant_04": ["Petite plante en pot", 9, 25, "t"],
	"tapis": ["Tapis rectangulaire", 10, 190, "s"], "tapis_grand": ["Grand tapis", 10, 320, "s"], "tapis_rond": ["Tapis rond", 10, 170, "s"], "cloison": ["Cloison, 1 m", 10, 140, "s"], "cloison_basse": ["Muret, 1 m", 10, 90, "s"], "verriere": ["Verrière d'atelier, 1 m", 10, 380, "s"],
	"etabli": ["Établi complet", 11, 1150, "s"], "tool_cart": ["Servante d'atelier", 11, 420, "s"], "industrial_storage_cart": ["Chariot de stockage", 11, 260, "s"], "steel_frame_shelves_03": ["Rayonnage acier", 11, 240, "s"], "worn_metal_rack": ["Étagère métallique", 11, 110, "s"], "old_military_compressor": ["Compresseur", 11, 590, "s"], "hand_truck": ["Diable", 11, 75, "s"], "ladder_sectioned_01": ["Échelle", 11, 90, "s"], "Barrel_01": ["Fût d'huile", 11, 45, "s"], "rusted_wheel_rim_01": ["Jante ancienne", 11, 30, "t"], "metal_jerrycan_green": ["Jerrican", 11, 40, "s"], "wooden_crate_02": ["Caisse en bois", 11, 35, "s"], "plastic_crate_02": ["Caisse plastique", 11, 15, "t"], "cardboard_box_01": ["Carton", 11, 3, "s"], "metal_trash_can": ["Bacs à déchets", 11, 90, "s"], "security_camera_01": ["Caméra de surveillance", 11, 120, "m"]}

## Teintes proposées pour les tissus, tapis et cloisons.
const TEINTES := ["", "26364a", "1c5668", "5b6a57", "8a3324", "b98a4a", "c9bda6", "2a2b2e", "7c4a62", "e6e1d6"]

## Ameublement livré avec le logement : [modèle, x, z, cap en degrés, hauteur, teinte]
const DEPART := {
	"studio": [["cuisine", 1.75, 0.34, 0], ["frigo", 3.75, 0.36, 0], ["canape_angle", 4.5, 3.9, 180], ["modern_coffee_table_01", 4.35, 2.5, 90], ["tapis", 4.4, 2.6, 0, 0, 1], ["meuble_tele", 5.4, 0.25, 0], ["tele", 5.4, 0.16, 0, 0.58], ["lit_simple", 1.12, 2.55, 90], ["potted_plant_01", 2.1, 4.5, 0], ["modern_ceiling_lamp_01", 2.2, 2.4, 0, -1], ["plafonnier", 4.6, 2.4, 0, -1],
		["douche", 8.38, 0.47, 0], ["vasque", 8.35, 2.13, 180], ["toilettes", 7.2, 0.33, 0], ["plafonnier", 7.8, 1.2, 0, -1], ["plafonnier", 8.5, 4.4, 0, -1], ["plafonnier", 8.5, 7.0, 0, -1], ["worn_metal_rack", 9.95, 2.9, 0]],
	"t3": [["cuisine", 0.34, 1.75, 90], ["frigo", 0.36, 3.85, 90], ["ilot", 2.1, 2.0, -90], ["bar_chair_round_01", 2.98, 1.5, -90], ["bar_chair_round_01", 2.98, 2.05, -90], ["sofa_03", 3.8, 3.8, 90], ["modern_arm_chair_01", 5.6, 4.85, 180], ["modern_coffee_table_02", 5.2, 3.5, 0], ["tapis_grand", 5.2, 3.5, 90, 0, 6], ["meuble_tele", 7.77, 3.3, -90], ["tele", 7.9, 3.3, -90, 0.58], ["potted_plant_01", 7.65, 1.97, 0], ["potted_plant_02", 0.5, 4.95, 0],
		["hanging_industrial_lamp", 2.1, 1.5, 0, -1], ["hanging_industrial_lamp", 2.1, 2.5, 0, -1], ["modern_ceiling_lamp_01", 5.2, 3.0, 0, -1], ["rideaux", 1.7, 5.31, 180], ["rideaux", 4.5, 5.31, 180], ["lit_double", 1.12, -2.55, 90, 0, 0], ["painted_wooden_nightstand", 0.3, -1.25, 90], ["armoire", 3.1, -3.8, 0], ["tapis", 2.6, -1.7, 90, 0, 6], ["plafonnier", 2.1, -2.1, 0, -1], ["hanging_picture_frame_02", 4.17, -2.2, -90, 1.55],
		["baignoire", 5.9, -2.6, 0], ["vasque", 6.85, -0.45, 180], ["toilettes", 4.72, -1.5, 90], ["plafonnier", 5.9, -1.5, 0, -1], ["etabli", 10.2, -0.65, 0], ["tool_cart", 12.4, -0.55, 0], ["plafonnier", 10.0, 2.4, 0, -1], ["plafonnier", 13.2, 2.4, 0, -1], ["worn_metal_rack", 14.1, -0.65, 0]],
	"maison": [["sofa_03", 3.3, 5.1, 180], ["modern_arm_chair_01", 1.65, 3.4, 100], ["mid_century_lounge_chair", 5.6, 3.9, -120], ["modern_coffee_table_01", 3.3, 3.6, 90], ["tapis_grand", 3.3, 3.6, 0, 0, 2], ["modern_wooden_cabinet", 0.44, 2.6, 90], ["ClassicConsole_01", 4.55, 0.32, 0], ["tele", 4.55, 0.06, 0, 1.15], ["potted_plant_01", 0.5, 5.1, 0], ["rideaux", 1.8, 5.71, 180], ["rideaux", 4.9, 5.71, 180], ["lampadaire", 5.2, 5.3, 0], ["modern_ceiling_lamp_01", 3.2, 3.0, 0, -1], ["plafonnier", 6.6, 3.0, 0, -1], ["hanging_picture_frame_02", 6.9, 0.03, 0, 1.6],
		["cuisine", 1.75, -4.06, 0], ["frigo", 3.8, -4.04, 0], ["round_wooden_table_01", 2.2, -1.7, 0], ["dining_chair_02", 1.18, -1.7, 90], ["dining_chair_02", 3.22, -1.7, -90], ["hanging_industrial_lamp", 2.2, -1.7, 0, -1], ["plafonnier", 2.4, -3.2, 0, -1], ["plafonnier", 5.8, -3.0, 0, -1],
		["lit_double", 8.9, -4.5, 0, 0, 3], ["ClassicNightstand_01", 7.7, -5.35, 0], ["ClassicNightstand_01", 10.1, -5.35, 0], ["armoire", 9.9, -0.5, 180], ["tapis", 8.9, -2.8, 0, 0, 6], ["plafonnier", 8.9, -2.6, 0, -1],
		["lit_simple", 1.12, -8.0, 90], ["bureau", 3.6, -8.4, 0], ["dining_chair_02", 3.6, -7.4, 180], ["wooden_bookshelf_worn", 1.9, -4.9, 180], ["tapis_rond", 2.3, -6.6, 0, 0, 4], ["plafonnier", 2.5, -6.7, 0, -1],
		["baignoire", 6.3, -8.35, 0], ["vasque", 7.9, -7.2, -90], ["toilettes", 5.5, -6.9, 90], ["plafonnier", 6.7, -7.2, 0, -1],
		["etabli", 10.0, 0.36, 0], ["tool_cart", 12.3, 0.45, 0], ["steel_frame_shelves_03", 14.6, 0.4, 0], ["old_military_compressor", 17.9, 1.0, 0], ["plafonnier", 10.2, 3.5, 0, -1], ["plafonnier", 13.5, 3.5, 0, -1], ["plafonnier", 16.7, 3.5, 0, -1]],
	"villa": [["canape_angle", 3.6, 5.2, 180], ["mid_century_lounge_chair", 1.2, 3.9, 90], ["modern_coffee_table_02", 3.4, 3.6, 0], ["tapis_grand", 3.5, 3.8, 0, 0, 6], ["meuble_tele", 5.8, 0.25, 0], ["tele", 5.8, 0.16, 0, 0.58], ["dining_table", 8.3, 3.9, 90], ["dining_chair_02", 7.3, 3.4, 90], ["dining_chair_02", 7.3, 4.4, 90], ["dining_chair_02", 9.3, 3.4, -90], ["dining_chair_02", 9.3, 4.4, -90], ["Chandelier_03", 8.3, 3.9, 0, -1], ["modern_ceiling_lamp_01", 3.4, 3.4, 0, -1], ["potted_plant_01", 0.5, 6.4, 0], ["potted_plant_01", 6.2, 6.5, 0], ["rideaux", 1.8, 6.91, 180], ["rideaux", 4.7, 6.91, 180], ["rideaux", 7.6, 6.91, 180], ["fancy_picture_frame_02", 9.5, 0.05, 0, 1.6], ["ClassicConsole_01", 9.5, 0.33, 0], ["marble_bust_01", 9.5, 0.33, 0, 0.95], ["plafonnier", 6.0, 2.0, 0, -1],
		["cuisine", 2.4, -4.86, 0], ["frigo", 4.5, -4.84, 0], ["ilot", 2.6, -2.9, 180], ["bar_chair_round_01", 2.0, -1.95, 180], ["bar_chair_round_01", 3.2, -1.95, 180], ["hanging_industrial_lamp", 2.1, -2.9, 0, -1], ["hanging_industrial_lamp", 3.2, -2.9, 0, -1], ["plafonnier", 4.9, -3.0, 0, -1], ["plafonnier", 7.3, -2.5, 0, -1], ["plafonnier", 7.3, -8.0, 0, -1],
		["bureau", 3.2, -7.2, 0], ["ArmChair_01", 3.2, -6.0, 180], ["wooden_bookshelf_worn", 1.2, -9.3, 0], ["wooden_bookshelf_worn", 2.7, -9.3, 0], ["vintage_grandfather_clock_01", 4.3, -9.35, 0], ["lantern_chandelier_01", 3.2, -7.4, 0, -1], ["tapis", 3.2, -6.9, 0, 0, 4],
		["lit_double", 11.0, -3.9, 0, 0, 2], ["ClassicNightstand_01", 9.8, -4.75, 0], ["ClassicNightstand_01", 12.2, -4.75, 0], ["armoire", 10.5, -0.5, 180], ["Chandelier_03", 11.0, -2.3, 0, -1], ["lit_double", 11.0, -8.5, 0, 0, 3], ["armoire", 11.0, -5.5, 180], ["plafonnier", 11.0, -7.0, 0, -1], ["lit_simple", 12.47, -13.0, -90], ["drawer_cabinet", 9.6, -13.7, 0], ["plafonnier", 11.0, -11.8, 0, -1],
		["baignoire", 3.0, -12.5, 0], ["douche", 5.7, -12.5, 0], ["vasque", 2.6, -10.05, 180], ["vasque", 4.0, -10.05, 180], ["toilettes", 0.4, -10.4, 90], ["plafonnier", 1.8, -11.4, 0, -1], ["plafonnier", 4.6, -11.4, 0, -1],
		["etabli", 13.0, 0.36, 0], ["tool_cart", 15.2, 0.45, 0], ["steel_frame_shelves_03", 17.6, 0.4, 0], ["old_military_compressor", 21.2, 1.0, 0], ["neon_bleu", 14.0, 12.97, 180, 2.95], ["neon_bleu", 19.5, 12.97, 180, 2.95], ["plafonnier", 13.1, 3.4, 0, -1], ["plafonnier", 16.5, 3.4, 0, -1], ["plafonnier", 19.8, 3.4, 0, -1], ["plafonnier", 13.1, 9.4, 0, -1], ["plafonnier", 16.5, 9.4, 0, -1], ["plafonnier", 19.8, 9.4, 0, -1]]}

static func name_of(id: String) -> String: return LIEUX[id].nom if LIEUX.has(id) else ""
static func plan_of(id: String) -> Dictionary: return PLANS[LIEUX[id].plan]
static func places(id: String) -> int: return plan_of(id).places.size()
static func owned(id: String) -> bool: return Game.data.homes.has(id)
static func cars(id: String) -> Array: return Game.data.garage.filter(func(c): return c.lieu == id)

## Mise de départ : un dixième du prix, le reste à crédit.
static func apport(id: String) -> int: return roundi(LIEUX[id].prix * 0.1 / 100.0) * 100
static func echeance(capital: float) -> int:
	var r := TAUX / 12.0
	return ceili(capital * r / (1.0 - pow(1.0 + r, -ECHEANCES)))

static func deco(id: String) -> Dictionary:
	var h: Dictionary = Game.data.homes.get(id, {})
	if h.has("objs"): return h
	var o := {"murs": {}, "sols": {}, "objs": []}
	for x in DEPART[LIEUX[id].plan]:
		o.objs.append([x[0], x[1], float(x[4]) if x.size() > 4 else 0.0, x[2], deg_to_rad(x[3]), x[5] if x.size() > 5 else 0])
	return o

static func buy(id: String, credit: bool) -> bool:
	if owned(id) or not LIEUX.has(id): return false
	var cost: int = apport(id) if credit else LIEUX[id].prix
	if Game.data.money < cost: return false
	Game.data.money -= cost
	var h := deco(id)
	h.reste = float(LIEUX[id].prix - cost)
	h.jour = echeance(h.reste) if credit else 0
	Game.data.homes[id] = h
	Game.save()
	return true

## Valeur de reprise, capital restant dû déduit.
static func value(id: String) -> int: return roundi(LIEUX[id].prix * REVENTE - Game.data.homes[id].reste)

static func sell(id: String) -> int:
	if not owned(id): return 0
	var v := value(id)
	Game.data.money += v
	for c in cars(id): c.lieu = ""
	Game.data.homes.erase(id)
	Game.save()
	return v

## Échéances du jour : intérêts, puis capital.
static func day() -> int:
	var t := 0
	for id in Game.data.homes:
		var h: Dictionary = Game.data.homes[id]
		if h.reste <= 0.0: continue
		var i: float = h.reste * TAUX / 12.0
		var p: float = minf(h.jour, h.reste + i)
		h.reste = maxf(h.reste + i - p, 0.0)
		if h.reste < 1.0: h.reste = 0.0
		t += roundi(p)
	Game.data.money -= t
	return t

static func surface(id: String, piece: int, sol: bool) -> float:
	var p: Array = plan_of(id).pieces[piece]
	var a: float = p[3] - p[1]
	var b: float = p[4] - p[2]
	return a * b if sol else 2.0 * (a + b) * p[5]
