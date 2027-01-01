class_name CampaignDB
extends RefCounted
## Chapitres de campagne. Mission : id, moteur, pannes [id, cylindre], client, contexte.
## Chaque chapitre finit par un défi de préparation à réussir dans le garage de swap.
const CHAPTERS := [
{"name": "Les années 80", "rep": 0, "missions": [
	["80a", "p_a06", [["bougie_hs", 1]], "Mamie Jeanne", "Elle a toujours marché au quart de tour, mon petit."],
	["80b", "f_302", [["ventilateur", 0]], "Kévin", "Sur l'autoroute, rien. Au feu rouge, l'aiguille monte."],
	["80c", "v_kr", [["batterie", 0]], "Sandrine", "Elle a dormi trois semaines au garage."],
	["80d", "r_c1j", [["carburateur", 0]], "Marco", "Elle marche mieux avec un filet de gaz."],
	["80e", "t_4age", [["allumeur", 0]], "Takumi", "Elle montait bien dans les tours avant."],
	["80f", "f_yb", [["joint_culasse", 1]], "Ancien pilote", "J'ai juste fait trois tours un peu appuyés."]],
	"challenge": {"id": "80z", "title": "La citadine qui déménage", "car": "cita", "kind": "t400", "value": 14.8, "budget": 20000}},
{"name": "Turbos et injections", "rep": 12, "missions": [
	["90a", "r_f7p", [["capteur_pmh", 0]], "Bruno", "Elle a calé en roulant. Depuis, plus rien."],
	["90b", "v_aby", [["prise_air", 0]], "Helga", "J'ai remplacé une durite moi-même le mois dernier."],
	["90c", "p_xud9", [["prechauffage", 0]], "Taxi Dédé", "Une fois chaude, elle démarre sans souci."],
	["90d", "z_b6", [["fuite_huile", 0]], "Claire", "Le sol du parking souterrain, vous verriez."],
	["90e", "i_4g63", [["fuite_suralim", 0]], "Yann", "On entend la voiture arriver avant de la voir."],
	["90f", "n_rb26", [["turbo_hs", 0]], "Import Japon", "Le vendeur m'a dit : elles font toutes ça."]],
	"challenge": {"id": "90z", "title": "Roadster musclé", "car": "roadster", "kind": "hp", "value": 250, "budget": 26000}},
{"name": "L'ère des capteurs", "rep": 26, "missions": [
	["00a", "a_bus", [["debitmetre", 0]], "Dottore Rossi", "La consommation a pris cinq litres."],
	["00b", "v_18t", [["bobine_hs", 2]], "Mehdi", "Le voyant moteur clignote sous la pluie."],
	["00c", "p_dw10", [["egr_ouverte", 0]], "VRP pressé", "J'ai 340 000 km de voie rapide."],
	["00d", "x_k18", [["joint_culasse", 2]], "Nigel", "It never did that before, mon ami."],
	["00e", "h_f20", [["soupape_brulee", 3]], "Julie", "J'ai tourné tout l'été sur circuit."],
	["00f", "b_s54", [["vvt_bloque", 0]], "Stéphane", "Il y a un bruit de noix dans une boîte."]],
	"challenge": {"id": "00z", "title": "Le toit de toile furieux", "car": "deuche", "kind": "t100", "value": 8.5, "budget": 24000}},
{"name": "Diesels et gros cubes", "rep": 42, "missions": [
	["10a", "r_k9k", [["coussinets", 0]], "Livreur", "Je fais la vidange quand le voyant s'allume."],
	["10b", "b_m57", [["volets_admission", 0]], "Famille Martin", "Elle tirait la caravane sans effort."],
	["10c", "c_6bt", [["filtre_carburant", 0]], "Éleveur", "Le gasoil vient de la cuve de la ferme."],
	["10d", "g_ls3", [["bobine_hs", 5], ["fuite_huile", 0]], "Bob", "Deux soucis pour le prix d'un."],
	["10e", "a_mjt", [["catalyseur", 0]], "Lucia", "Je ne fais que de la ville."],
	["10f", "m_156", [["segments", 4]], "Collectionneur", "Le vendeur jurait qu'il ne consommait rien."]],
	"challenge": {"id": "10z", "title": "Berline de l'ombre", "car": "berline", "kind": "t400", "value": 12.4, "budget": 45000}},
{"name": "Moteurs modernes", "rep": 60, "missions": [
	["20a", "p_eb2", [["crepine", 0]], "Infirmière", "La courroie n'a jamais été changée."],
	["20b", "p_ep6", [["distribution_decalee", 0]], "Alexis", "Un cliquetis au démarrage, puis plus de pêche."],
	["20c", "b_n54", [["pompe_hp", 0]], "Karim", "Elle passe en mode dégradé dès que j'attaque."],
	["20d", "ev_leaf", [["isolement", 0]], "Mairie", "Elle a pris l'eau au lavage."],
	["20e", "t_g16", [["wastegate", 0], ["bobine_hs", 1]], "Pilote amateur", "Après une spéciale, plus rien du tout."],
	["20f", "ev_tesla", [["onduleur", 0]], "Startup", "Une tortue s'affiche, c'est mignon."]],
	"challenge": {"id": "20z", "title": "Pick-up de course", "car": "pickup", "kind": "t100", "value": 6.2, "budget": 60000}},
{"name": "Gamme au lion et aux chevrons", "rep": 70, "missions": [
	["psa1", "p_eb2dt", [["distribution_rompue", 0]], "Livreuse", "Un claquement sec sur la rocade, puis le silence. Il paraît que la courroie baignait dans l'huile."],
	["psa2", "p_dv5", [["injecteur_fuit", 2]], "Artisan plombier", "Ça sent le gazole et il y a du goudron noir autour d'un cylindre."],
	["psa3", "p_dw10f", [["carter_perce", 0]], "Moniteur d'équitation", "J'ai coupé par le champ. Il y avait une pierre."],
	["psa4", "p_h145", [["bobine_hs", 1]], "Retraité moderne", "En électrique il est parfait, c'est quand l'essence démarre qu'il tremble."],
	["psa5", "ev_e208", [["resolveur", 0]], "Auto-école", "Elle dit qu'elle est prête, mais elle ne bouge pas."],
	["psa6", "p_ep6pse", [["fuite_suralim", 0], ["fuite_huile", 0]], "Cadre pressé", "Trois cent soixante chevaux sur la facture, la moitié sur la route."]],
	"challenge": {"id": "psaz", "title": "La 208 qui double les sportives", "car": "p208", "kind": "t100", "value": 6.0, "budget": 45000}},
{"name": "Les légendes", "rep": 80, "missions": [
	["30a", "z_13b", [["segments", 1]], "Kenji", "Elle démarre mal à chaud et elle a perdu l'âme."],
	["30b", "e_f40", [["pompe_essence", 0]], "Le Baron", "Au-dessus de quatre mille tours, le néant."],
	["30c", "b_s85", [["coussinets", 0]], "Banquier", "Un petit toc-toc, trois fois rien."],
	["30d", "m_120", [["debitmetre", 0], ["thermostat_ferme", 0]], "Chauffeur", "Monsieur le ministre s'impatiente."],
	["30e", "t_1lr", [["papillon", 0]], "Musée", "Il n'en existe que cinq cents."],
	["30f", "w_16", [["fuite_ldr", 0], ["turbo_hs", 0]], "Anonyme", "Vous n'avez rien vu, vous ne me connaissez pas."]],
	"challenge": {"id": "30z", "title": "Dix secondes", "car": "cita", "kind": "t400", "value": 10.0, "budget": 75000}},
]

const RATE := 62   ## euros par heure facturée

static func mission(m: Array) -> Dictionary:
	var f: Array = []
	for x in m[2]: f.append({"id": x[0], "cyl": x[1], "sev": 1.0})
	return {"id": m[0], "engine": m[1], "faults": f, "client": m[3], "story": m[4]}

static func find(id: String) -> Dictionary:
	for c in CHAPTERS:
		for m in c.missions:
			if m[0] == id: return mission(m)
	return {}

## Client aléatoire, tiré parmi les faiblesses connues du moteur.
static func random_job(rng: RandomNumberGenerator, level: int) -> Dictionary:
	var all := EngineDB.all()
	var s: EngineSpec = all[rng.randi() % all.size()]
	var pool: Array = Array(s.weak)
	if rng.randf() < 0.45: pool = Array(FaultDB.possible_for(s))
	pool = pool.filter(func(x): return x != "distribution_rompue" or level > 40)
	var faults := []
	var n := 1 + int(rng.randf() < level * 0.006)
	while faults.size() < n and not pool.is_empty():
		var id: String = pool.pop_at(rng.randi() % pool.size())
		faults.append({"id": id, "cyl": rng.randi() % maxi(s.cyl, 1), "sev": 1.0})
	var who := ["Client de passage", "Voisin", "Agence de location", "Étudiant", "Artisan", "Passionné", "Marchand d'occasion"]
	return {"id": "", "engine": s.id, "faults": faults, "client": who[rng.randi() % who.size()], "story": "Je vous la laisse, rappelez-moi."}

## Toutes les pièces à déposer pour atteindre celles qui sont en panne.
static func teardown(s: EngineSpec, targets: Array) -> Array[String]:
	var out: Array[String] = []
	var todo := targets.duplicate()
	while not todo.is_empty():
		var p: String = todo.pop_back()
		if p in out: continue
		out.append(p)
		todo.append_array(Parts.needs(s, p))
	return out

## Devis : pièces, heures prévues et paiement.
static func quote(job: Dictionary) -> Dictionary:
	var s := EngineDB.get_spec(job.engine)
	var t := []
	var parts := 0
	for f in job.faults:
		var p := FaultDB.part(f.id)
		if p in t: continue
		t.append(p)
		parts += Parts.price(s, p)
	var h := 0.0
	for p in teardown(s, t): h += Parts.hours(p)
	var allotted: float = h * 1.35 + 2.0 + 0.75 * (job.faults.size() - 1)
	return {"parts": parts, "hours": h, "allotted": allotted, "pay": int((parts * 1.25 + (h + 1.5) * RATE + 90) / 10.0) * 10}
