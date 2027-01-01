class_name FaultDB
extends RefCounted
## Pannes : nom, pièce à remplacer, plainte du client, codes défaut (vide si aucun), par cylindre ou non.
const F := {
"bougie_hs": ["Bougie d'allumage hors service","bougies","Il broute et il vibre, surtout au ralenti.",["P030x"],true],
"bobine_hs": ["Bobine d'allumage hors service","bobines","Le moteur tourne sur trois pattes et le voyant clignote.",["P030x","P035x"],true],
"allumeur": ["Allumeur usé et déréglé","allumeur","Il manque de puissance, démarre mal et pétarade.",[],false],
"injecteur_bouche": ["Injecteur bouché","injecteurs","Un à-coup régulier, comme s'il manquait un cylindre.",["P030x","P020x"],true],
"injecteur_fuit": ["Injecteur qui fuit","injecteurs","Ça sent le carburant, il fume noir et il consomme.",["P030x","P0172"],true],
"pompe_essence": ["Pompe à carburant fatiguée","pompe_carburant","Il s'étouffe dès que j'accélère à fond.",["P0171"],false],
"filtre_carburant": ["Filtre à carburant colmaté","filtre_carburant","Plus rien dans les tours, il plafonne.",["P0171"],false],
"pompe_hp": ["Pompe haute pression usée","pompe_hp","Long à démarrer, et il se met en sécurité en charge.",["P0087"],false],
"carburateur": ["Carburateur encrassé","carburateur","Il cale au feu rouge et il a des trous à l'accélération.",[],false],
"joint_culasse": ["Joint de culasse claqué","joint_culasse","Il chauffe, il perd de l'eau et il fume blanc.",["P030x","P0217"],true],
"soupape_brulee": ["Soupape grillée","culasse","Il boite en permanence, chaud ou froid.",["P030x"],true],
"segments": ["Segments usés","pistons","Il fume bleu et je remets de l'huile sans arrêt.",["P030x"],true],
"distribution_decalee": ["Distribution décalée","distribution","Il n'avance plus et le ralenti est instable depuis un bruit au démarrage.",["P0016"],false],
"distribution_rompue": ["Distribution rompue, soupapes tordues","culasse","Il s'est coupé net en roulant. Il ne repart plus.",["P0016","P0340"],false],
"vvt_bloque": ["Déphaseur d'arbre à cames bloqué","vvt","Il est creux en bas et mou en haut, avec un bruit de noix.",["P0011"],false],
"coussinets": ["Coussinets de bielle usés","coussinets","Ça cogne en bas du moteur et le voyant d'huile clignote.",["P0524"],false],
"pompe_huile": ["Pompe à huile fatiguée","pompe_huile","Le voyant rouge d'huile s'allume.",["P0524"],false],
"crepine": ["Crépine d'huile colmatée","carter_huile","Le voyant d'huile s'allume à haut régime.",["P0524"],false],
"fuite_huile": ["Fuite au joint de carter","carter_huile","Il y a une flaque noire sous la voiture.",[],false],
"carter_perce": ["Carter d'huile percé","carter_huile","J'ai touché un trottoir. Depuis, il y a une traînée noire derrière moi et le voyant rouge s'allume.",["P0524"],false],
"pompe_eau": ["Pompe à eau hors service","pompe_eau","L'aiguille de température monte très vite.",["P0217"],false],
"thermostat_ferme": ["Thermostat bloqué fermé","thermostat","Il chauffe, mais le radiateur reste froid.",["P0217"],false],
"thermostat_ouvert": ["Thermostat bloqué ouvert","thermostat","Pas de chauffage dans l'habitacle, et il consomme.",["P0128"],false],
"ventilateur": ["Ventilateur hors service","ventilateur","Il chauffe dans les bouchons, jamais sur route.",["P0480"],false],
"radiateur": ["Radiateur colmaté","radiateur","Il chauffe dès que je tire dedans.",["P0217"],false],
"fuite_ldr": ["Durite de refroidissement percée","durites","Je remets du liquide toutes les semaines.",["P0217"],false],
"alternateur": ["Alternateur hors service","alternateur","Voyant batterie allumé, puis plus rien le matin.",["P0562"],false],
"batterie": ["Batterie hors service","batterie","Il fait clac-clac et ne démarre pas.",["P0562"],false],
"demarreur": ["Démarreur grippé","demarreur","Il lance très lentement, ou pas du tout.",[],false],
"capteur_pmh": ["Capteur de régime hors service","capteur_pmh","Le démarreur tourne bien mais il ne part pas.",["P0335"],false],
"debitmetre": ["Débitmètre d'air faussé","debitmetre","Il est mou et consomme beaucoup plus.",["P0101"],false],
"sonde_lambda": ["Sonde lambda hors service","sonde_lambda","Refusé au contrôle technique pour pollution.",["P0131","P0172"],false],
"prise_air": ["Prise d'air à l'admission","admission","Le ralenti est haut et ça siffle.",["P0171"],false],
"ralenti": ["Régulateur de ralenti encrassé","ralenti","Il cale quand je lâche l'accélérateur.",["P0505"],false],
"papillon": ["Boîtier papillon défaillant","papillon","La pédale ne répond qu'à moitié.",["P2111"],false],
"turbo_hs": ["Turbo hors service","turbo","Un sifflement de sirène, de la fumée bleue, et plus de poussée.",["P0299"],false],
"wastegate": ["Soupape de décharge bloquée ouverte","wastegate","Le turbo ne pousse plus du tout.",["P0299"],false],
"fuite_suralim": ["Durite de turbo percée","durite_turbo","Un gros souffle quand j'accélère, et il manque de pêche.",["P0299"],false],
"egr_ouverte": ["Vanne EGR bloquée ouverte","egr","Il fume noir et il hoquette à bas régime.",["P0401"],false],
"catalyseur": ["Échappement colmaté (catalyseur ou filtre)","catalyseur","Il s'étouffe : impossible de prendre des tours.",["P0420"],false],
"prechauffage": ["Bougies de préchauffage hors service","bougies_prechauffage","Impossible à démarrer à froid.",["P0380"],false],
"volets_admission": ["Volets d'admission bloqués","admission","Il a perdu du couple et il claque à l'admission.",["P2015"],false],
"capteur_cliquetis": ["Capteur de cliquetis hors service","capteur_cliquetis","Il a perdu un peu de puissance et le voyant est allumé.",["P0325"],false],
"onduleur": ["Onduleur en défaut","onduleur","Puissance réduite, tortue au tableau de bord.",["P0A78"],false],
"resolveur": ["Capteur de position rotor hors service","resolveur","Prêt à rouler, mais il n'avance pas.",["P0A3F"],false],
"isolement": ["Défaut d'isolement haute tension","cable_ht","Message : arrêtez le véhicule, défaut électrique.",["P0AA6"],false],
"roulement_ev": ["Roulement de rotor usé","roulement_ev","Un ronronnement qui monte avec la vitesse.",[],false],
}

static func label(id: String) -> String: return F[id][0]
static func part(id: String) -> String: return F[id][1]
static func complaint(id: String) -> String: return F[id][2]
static func per_cyl(id: String) -> bool: return F[id][4]

## Une panne n'est possible que si le moteur possède la pièce concernée.
static func possible(s: EngineSpec, id: String) -> bool:
	return Parts.exists(s, F[id][1]) and not (id == "distribution_rompue" and s.drive in ["cascade", "aucune"]) \
		and not (id == "volets_admission" and not (s.feed == "rail" and s.valves > 2)) \
		and not (id in ["crepine", "carter_perce"] and s.is_rotary()) \
		and not (id == "soupape_brulee" and s.is_rotary()) \
		and not (id == "distribution_decalee" and s.is_rotary())

static func possible_for(s: EngineSpec) -> Array[String]:
	var out: Array[String] = []
	for id in F:
		if possible(s, id): out.append(id)
	return out

## Applique une panne {id, cyl, sev} à l'état physique.
static func apply(x: Fx, f: Dictionary, s: EngineSpec) -> void:
	var c: int = clampi(f.cyl, 0, maxi(s.cyl - 1, 0))
	var v: float = f.sev
	match f.id:
		"bougie_hs": x.spark[c] = 1.0 - v
		"bobine_hs": x.spark[c] = 0.0
		"allumeur":
			x.ign_offset -= 14.0 * v
			x.spark[0] = minf(x.spark[0], 1.0 - 0.55 * v)
		"injecteur_bouche": x.inj[c] = 1.0 - 0.75 * v
		"injecteur_fuit": x.inj[c] = 1.0 + 1.1 * v
		"pompe_essence":
			x.fuel_p *= 1.0 - 0.35 * v
			x.fuel_flow *= 1.0 - 0.72 * v
		"filtre_carburant": x.fuel_flow *= 1.0 - 0.7 * v
		"pompe_hp":
			x.fuel_p *= 1.0 - 0.4 * v
			x.fuel_flow *= 1.0 - 0.68 * v
		"carburateur":
			x.carb_mix *= 1.0 - 0.27 * v
			x.idle_block = maxf(x.idle_block, 0.45 * v)
		"joint_culasse":
			x.comp[c] *= 1.0 - 0.45 * v
			var n := c + 1 if c + 1 < s.cyl else c - 1
			if n >= 0: x.comp[n] *= 1.0 - 0.4 * v
			x.gasket = maxf(x.gasket, v)
			x.cool_leak += 3.0 * v
		"soupape_brulee":
			x.comp[c] *= 1.0 - 0.75 * v
			x.top_noise = maxf(x.top_noise, 0.4 * v)
		"segments":
			x.comp[c] *= 1.0 - 0.5 * v
			x.oil_burn = maxf(x.oil_burn, v)
			x.oil_leak += 0.3 * v
		"distribution_decalee":
			x.cam_offset += 16.0 * v
			x.top_noise = maxf(x.top_noise, 0.5 * v)
		"distribution_rompue":
			x.valves_dead = true
			x.comp.fill(0.0)
		"vvt_bloque":
			x.vvt_dead = true
			x.top_noise = maxf(x.top_noise, 0.6 * v)
		"coussinets":
			x.oil_clear += 3.6 * v
			x.bottom_noise = maxf(x.bottom_noise, v)
		"pompe_huile": x.oil_pump *= 1.0 - 0.72 * v
		"crepine": x.oil_pump *= 1.0 - 0.6 * v
		"fuite_huile": x.oil_leak += 2.5 * v
		"carter_perce": x.oil_leak += 130.0 * v
		"pompe_eau": x.cool_pump *= 1.0 - 0.92 * v
		"thermostat_ferme": x.thermostat = 0.04
		"thermostat_ouvert": x.thermostat = 1.0
		"ventilateur": x.fan = 0.0
		"radiateur": x.rad *= 1.0 - 0.75 * v
		"fuite_ldr": x.cool_leak += 9.0 * v
		"alternateur": x.alt = 1.0 - v
		"batterie": x.battery = 1.0 - 0.85 * v
		"demarreur": x.starter = 1.0 - 0.82 * v
		"capteur_pmh": x.crank_signal = false
		"debitmetre": x.maf = 1.0 - 0.38 * v
		"sonde_lambda": x.o2_dead = true
		"prise_air": x.air_leak += 1.3 * v
		"ralenti": x.idle_block = maxf(x.idle_block, 0.85 * v)
		"papillon": x.throttle_max = 1.0 - 0.8 * v
		"turbo_hs":
			x.turbo_eff *= 1.0 - 0.9 * v
			x.turbo_noise = v
			x.oil_burn = maxf(x.oil_burn, 0.6 * v)
		"wastegate": x.wg_leak = v
		"fuite_suralim": x.boost_leak = 0.65 * v
		"egr_ouverte": x.egr = 0.3 * v
		"catalyseur": x.exh_block = v
		"prechauffage": x.glow = 1.0 - v
		"volets_admission": x.swirl = v
		"capteur_cliquetis": x.knock_deaf = true
		"onduleur": x.inverter = 1.0 - 0.65 * v
		"resolveur": x.resolver = false
		"isolement": x.isolation = 60.0
		"roulement_ev": x.ev_bearing = v
