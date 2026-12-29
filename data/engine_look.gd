class_name EngineLook
extends RefCounted
## Aspect de chaque moteur. Colonnes :
## 0 couvre-culasse, 1 sa matière, 2 inscription, 3 matière de l'inscription,
## 4 habillage du dessus, 5 inscription, 6 matière,
## 7 admission, 8 sa matière, 9 collecteur d'échappement, 10 sa matière,
## 11 ligne d'échappement, 12 turbo [avancée, hauteur], 13 alternateur [côté, hauteur], 14 matière du bloc ("" = selon la masse)
const T := {
# --- Renault
"r_c1j": ["tole", "alu_brut", "RENAULT", "noir", "carbu", "TURBO", "rouge_gaine", "carbu", "alu_brut", "log", "rouille", "petit", [0.30, 0.05], [1, 0.02], "fonte"],
"r_f7p": ["bosses", "magnesium", "16 SOUPAPES", "alu_usine", "centrale", "RENAULT", "noir", "arche", "alu_brut", "421", "fonte", "double", [], [1, 0.0], "fonte"],
"r_f4r": ["plat", "alu_brut", "RENAULT", "noir", "centrale", "2.0 16V", "plastique", "dessus", "plastique", "421", "inox", "bi", [], [1, 0.02], "fonte"],
"r_f4rt": ["plat", "alu_brut", "RENAULT", "noir", "dalle", "TURBO 265", "plastique", "tambour", "alu_brut", "ram", "fonte", "central", [0.05, -0.02], [1, 0.02], "fonte"],
"r_k9k": ["diesel", "alu_brut", "", "noir", "bouclier", "1.5 dCi", "plastique", "rail", "alu", "log", "fonte", "transverse", [-0.10, 0.075], [1, 0.0], "fonte"],
"r_d7f": ["etroit", "noir", "RENAULT", "alu_usine", "filtre", "1.2", "plastique", "dessus", "plastique", "cat", "fonte", "petit", [], [1, -0.02], "fonte"],
"r_m5p": ["plastique", "plastique", "", "gris", "dalle", "TCe 300", "plastique", "escargot", "plastique", "integre", "fonte", "central", [0.0, -0.03], [1, 0.0], "alu"],
# --- Peugeot Citroën
"p_a06": ["air", "alu_brut", "CITROEN", "noir", "carbu", "", "noir", "carbu", "alu_brut", "deuche", "rouille", "deuche", [], [1, 0.0], "alu"],
"p_xu9": ["bosses", "noir_craquele", "16 SOUPAPES", "alu_usine", "centrale", "PEUGEOT", "noir", "arche", "alu_brut", "41", "inox", "double", [], [1, 0.02], "alu"],
"p_tu5": ["bosses", "noir_craquele", "16V", "alu_usine", "centrale", "1.6", "noir", "tambour", "alu_brut", "421", "fonte", "petit", [], [1, 0.0], "fonte"],
"p_xud9": ["etroit", "alu_brut", "TURBO D", "noir", "tuyaux", "", "noir", "rail", "alu", "log", "rouille", "petit", [0.10, 0.04], [1, 0.04], "fonte"],
"p_1kr": ["plastique", "plastique", "", "gris", "filtre", "VVT-i", "plastique", "escargot", "plastique", "cat", "inox", "petit", [], [1, -0.01], "alu"],
"p_dw10": ["diesel", "alu_brut", "", "noir", "bouclier", "HDi", "gris", "rail", "alu", "log", "fonte", "transverse", [0.05, 0.02], [1, 0.03], "fonte"],
"p_ep6": ["plastique", "plastique", "", "gris", "filtre", "THP 150", "plastique", "escargot", "plastique", "ram", "fonte", "double", [0.0, 0.0], [1, 0.0], "alu"],
"p_eb2": ["plastique", "plastique", "", "gris", "vague", "PureTech", "plastique", "escargot", "plastique", "integre", "fonte", "transverse", [-0.05, 0.0], [1, -0.02], "alu"],
"p_dv6": ["diesel", "plastique", "", "gris", "filtre", "1.6 HDi", "plastique", "rail", "plastique", "log", "fonte", "transverse", [0.0, 0.06], [1, 0.0], "alu"],
"p_eb2f": ["plastique", "plastique", "", "gris", "aucun", "VTi", "plastique", "escargot", "plastique", "cat", "fonte", "petit", [], [1, -0.02], "alu"],
"p_eb2dt": ["plastique", "plastique", "", "gris", "vague", "PureTech 110", "plastique", "escargot", "plastique", "integre", "fonte", "transverse", [-0.05, 0.0], [1, -0.02], "alu"],
"p_dw10f": ["diesel", "plastique", "", "gris", "vague", "BlueHDi 180", "plastique", "rail", "plastique", "log", "fonte", "scr", [0.05, 0.03], [1, 0.03], "fonte"],
"p_ep6pse": ["plastique", "plastique", "", "gris", "dalle", "PSE", "plastique", "escargot", "plastique", "ram", "fonte", "bi", [0.0, 0.0], [1, 0.0], "alu"],
"p_ep6h": ["plastique", "plastique", "", "gris", "dalle", "PLUG-IN HYBRID", "plastique", "escargot", "plastique", "ram", "fonte", "transverse", [0.0, 0.0], [1, 0.0], "alu"],
"p_eb3": ["plastique", "plastique", "", "gris", "aucun", "", "plastique", "escargot", "plastique", "integre", "fonte", "transverse", [-0.05, 0.0], [1, -0.02], "alu"],
"p_h110": ["plastique", "plastique", "", "gris", "vague", "HYBRID", "plastique", "escargot", "plastique", "integre", "fonte", "transverse", [-0.05, 0.0], [1, -0.02], "alu"],
"p_h145": ["plastique", "plastique", "", "gris", "vague", "HYBRID 145", "plastique", "escargot", "plastique", "integre", "fonte", "transverse", [-0.05, 0.0], [1, -0.02], "alu"],
"p_phev": ["plastique", "plastique", "", "gris", "dalle", "HYBRID", "plastique", "escargot", "plastique", "ram", "fonte", "transverse", [0.0, 0.0], [1, 0.0], "alu"],
"p_dv5a": ["diesel", "plastique", "", "gris", "filtre", "BlueHDi 100", "plastique", "rail", "plastique", "log", "fonte", "scr", [0.0, 0.05], [1, 0.0], "alu"],
"p_dv5": ["diesel", "plastique", "", "gris", "filtre", "BlueHDi 130", "plastique", "rail", "plastique", "log", "fonte", "scr", [0.0, 0.05], [1, 0.0], "alu"],
"p_22": ["diesel", "alu_brut", "", "noir", "bouclier", "BlueHDi 180", "plastique", "rail", "alu", "log", "fonte", "scr", [0.10, 0.02], [1, 0.04], "fonte"],
# --- Volkswagen Audi
"v_kr": ["bosses", "noir_craquele", "16V", "rouge_gaine", "aucun", "", "noir", "arche", "alu_brut", "421", "fonte", "double", [], [1, 0.0], "fonte"],
"v_afn": ["etroit", "noir", "TDI", "alu_usine", "bouclier", "1.9 TDI", "plastique", "rail", "alu", "log", "rouille", "transverse", [0.15, -0.02], [1, 0.03], "fonte"],
"v_vr6": ["vr", "noir", "VR6", "alu_usine", "centrale", "2.8", "noir", "arche", "alu_brut", "fonte", "fonte", "double", [], [1, 0.02], "fonte"],
"v_18t": ["bosses", "alu_brut", "20V", "noir", "dalle", "1.8 T", "plastique", "tambour", "alu_brut", "ram", "fonte", "bi", [0.12, -0.03], [1, 0.02], "fonte"],
"v_ea888": ["plastique", "plastique", "", "gris", "dalle", "2.0 TSI", "plastique", "escargot", "plastique", "integre", "fonte", "quad", [0.0, -0.02], [1, 0.0], "fonte"],
"v_aby": ["bosses", "rouge", "20V", "alu_usine", "centrale", "TURBO", "noir", "tambour", "alu_brut", "ram", "fonte", "double", [0.22, -0.03], [1, 0.03], "fonte"],
"v_daza": ["plat", "alu_brut", "", "noir", "dalle", "TFSI", "rouge", "tambour", "alu_brut", "ram", "fonte", "ovales", [0.05, -0.02], [1, 0.0], "alu"],
# --- BMW
"b_s14": ["jumeaux", "alu_brut", "M Power", "noir", "centrale", "BMW", "alu_brut", "papillons", "alu_brut", "41", "inox", "double", [], [1, 0.0], "fonte"],
"b_m50": ["dome", "alu_brut", "", "noir", "rampes", "BMW 24V", "plastique", "tambour", "plastique", "2x3", "fonte", "double", [], [1, 0.0], "fonte"],
"b_s54": ["dome", "noir_craquele", "M Power", "alu_usine", "aucun", "", "noir", "papillons", "noir_craquele", "2x3", "inox", "quad", [], [1, 0.0], "fonte"],
"b_n54": ["dome", "plastique", "", "gris", "dalle", "BMW biturbo", "plastique", "tambour", "plastique", "log", "fonte", "bi", [], [1, 0.0], "alu"],
"b_b58": ["plastique", "plastique", "", "gris", "carre", "TwinPower Turbo", "plastique", "tambour", "plastique", "ram", "fonte", "bi", [0.0, 0.0], [1, 0.0], "alu"],
"b_s85": ["dome", "noir_craquele", "", "alu_usine", "aucun", "", "noir", "double", "noir_craquele", "faisceau", "inox", "quad", [], [1, 0.04], "alu"],
"b_m57": ["diesel", "alu_brut", "", "noir", "bouclier", "BMW DIESEL", "plastique", "rail", "plastique", "log", "fonte", "double", [0.20, 0.02], [1, 0.0], "fonte"],
"b_s70": ["jumeaux", "noir_craquele", "M Power", "alu_usine", "aucun", "", "noir", "trompettes", "carbone", "faisceau", "titane", "f1", [], [1, 0.0], "alu"],
# --- Mercedes
"m_606": ["dome", "alu_brut", "", "noir", "tuyaux", "", "noir", "arche", "alu_brut", "log", "rouille", "petit", [0.20, 0.0], [1, 0.0], "fonte"],
"m_120": ["dome", "magnesium", "V12", "alu_usine", "carenage", "V12", "noir", "double", "alu_brut", "fonte", "fonte", "v8", [], [1, 0.05], "alu"],
"m_156": ["plat", "magnesium", "AMG", "alu_usine", "carenage", "AMG 6.3", "gris", "valise", "magnesium", "faisceau", "inox", "quad", [], [1, 0.05], "alu"],
"m_139": ["plastique", "plastique", "", "gris", "carre", "AMG", "carbone", "tambour", "alu_brut", "ram", "fonte", "quad", [0.05, 0.03], [1, 0.0], "alu"],
# --- Porsche
"o_m64": ["air", "noir", "", "alu", "soufflante", "3.6", "noir", "plat6", "plastique", "echangeur", "inox", "fagots", [], [1, 0.0], "alu"],
"o_mez": ["plat", "alu_brut", "", "noir", "aucun", "", "noir", "plat6", "carbone", "faisceau", "titane", "central", [], [1, 0.0], "alu"],
# --- Japon
"t_4age": ["jumeaux", "noir_craquele", "TWIN CAM 16", "bleu", "centrale", "TOYOTA", "noir", "tambour", "alu_brut", "421", "fonte", "petit", [], [1, 0.0], "fonte"],
"t_2jz": ["bosses", "magnesium", "TOYOTA", "alu_usine", "centrale", "2JZ DOHC 24", "plastique", "boite", "alu_brut", "log", "fonte", "canon", [], [1, 0.0], "fonte"],
"t_1nz": ["plat", "alu_brut", "", "noir", "vague", "HYBRID SYNERGY", "plastique", "escargot", "plastique", "cat", "inox", "transverse", [], [1, 0.0], "alu"],
"t_1lr": ["jumeaux", "gris", "", "alu_usine", "carenage", "LFA V10", "noir", "double", "magnesium", "faisceau", "titane", "triangle", [], [1, 0.04], "alu"],
"t_g16": ["plastique", "plastique", "", "gris", "aucun", "", "noir", "tambour", "plastique", "ram", "fonte", "bi", [0.0, 0.02], [1, 0.0], "alu"],
"n_rb26": ["jumeaux", "noir_craquele", "NISSAN", "alu_usine", "centrale", "TWIN CAM 24V", "noir_craquele", "papillons", "alu_brut", "log", "fonte", "canon", [], [1, 0.0], "fonte"],
"n_sr20": ["bosses", "rouge", "NISSAN", "alu_usine", "centrale", "DOHC 16V", "noir", "tambour", "alu_brut", "ram", "fonte", "canon", [0.0, 0.05], [1, 0.0], "alu"],
"n_vr38": ["plat", "rouge", "NISSAN", "alu_usine", "carenage", "3.8 V6 TT", "noir", "valise", "alu_brut", "log", "fonte", "quad", [], [1, 0.03], "alu"],
"h_b16": ["bosses", "noir_craquele", "HONDA", "alu_usine", "centrale", "DOHC VTEC", "noir_craquele", "tambour", "alu_brut", "421", "fonte", "petit", [], [1, 0.0], "alu"],
"h_f20": ["bosses", "rouge", "HONDA", "alu_usine", "centrale", "VTEC", "rouge", "boite", "alu_brut", "41", "inox", "bi", [], [1, 0.0], "alu"],
"h_k20": ["plat", "rouge", "HONDA", "alu_usine", "centrale", "i-VTEC", "noir", "tambour", "alu_brut", "421", "inox", "double", [], [1, 0.0], "alu"],
"z_13b": ["", "", "", "", "", "", "", "", "alu_brut", "", "", "canon", [], [1, 0.0], ""],
"z_b6": ["jumeaux", "alu_usine", "MAZDA", "noir", "centrale", "DOHC 16V", "noir", "tambour", "alu_brut", "421", "inox", "petit", [], [1, 0.0], "fonte"],
"i_4g63": ["bosses", "rouge", "MITSUBISHI", "alu_usine", "centrale", "DOHC 16V TURBO", "noir", "tambour", "alu_brut", "ram", "fonte", "canon", [-0.10, 0.0], [1, 0.0], "fonte"],
"s_ej20": ["bosses", "noir_craquele", "", "alu_usine", "aucun", "", "noir", "araignee", "rouge", "boxer", "inox", "canon", [], [1, 0.0], "alu"],
"u_1340": ["plat", "noir", "SUZUKI", "alu_usine", "aucun", "", "noir", "trompettes", "caoutchouc", "41", "titane", "moto", [], [1, 0.0], "alu"],
# --- Amérique
"g_l98": ["ailettes", "alu_brut", "CORVETTE", "noir", "aucun", "", "noir", "tpi", "alu_brut", "nappe", "inox", "v8", [], [-1, 0.16], "fonte"],
"g_ls3": ["ls", "alu_brut", "", "noir", "carenage", "LS3 6.2", "rouge", "ls", "plastique", "lognat", "fonte", "quad", [], [1, 0.03], "alu"],
"f_302": ["tole", "noir", "FORD", "alu_usine", "plaque", "5.0 H.O.", "alu_brut", "302", "alu_brut", "nappe", "inox", "v8", [], [-1, 0.15], "bleu"],
"f_coy": ["plastique", "plastique", "", "gris", "carenage", "POWERED BY FORD", "gris", "ls", "plastique", "faisceau", "inox", "v8", [], [1, 0.04], "alu"],
"f_yb": ["cosworth", "rouge", "COSWORTH", "alu_usine", "aucun", "", "noir", "boite", "alu_brut", "ram", "fonte", "petit", [-0.05, 0.06], [1, 0.0], "fonte"],
"f_fox": ["plastique", "plastique", "", "gris", "vague", "EcoBoost", "plastique", "escargot", "plastique", "integre", "fonte", "transverse", [0.0, 0.0], [1, -0.02], "fonte"],
"f_dw10": ["diesel", "plastique", "", "gris", "bouclier", "2.0 TDCi", "plastique", "rail", "alu", "log", "fonte", "transverse", [0.05, 0.03], [1, 0.03], "fonte"],
"d_hel": ["ls", "noir_craquele", "", "alu_usine", "aucun", "", "noir", "", "noir_craquele", "nappe", "inox", "v8", [], [1, 0.08], "orange"],
"viper_v10": ["ailettes", "rouge", "VIPER", "alu_usine", "aucun", "", "noir", "croise", "alu_brut", "nappe", "inox", "lateral", [], [-1, 0.14], "alu"],
"j_40": ["tole", "noir", "4.0 LITER", "alu_usine", "plaque", "HIGH OUTPUT", "alu_brut", "tambour", "alu_brut", "nappe", "rouille", "petit", [], [-1, 0.10], "noir"],
"c_6bt": ["pots", "alu_brut", "CUMMINS", "noir", "tuyaux", "TURBO DIESEL", "noir", "rail", "fonte", "log", "rouille", "camion", [0.0, 0.10], [-1, 0.14], "noir"],
"f_73": ["tole", "noir", "POWER STROKE", "alu_usine", "tuyaux", "", "noir", "valise", "alu_brut", "lognat", "rouille", "camion", [], [1, 0.16], "noir"],
# --- Italie
"a_bus": ["bosses", "magnesium", "ALFA ROMEO", "alu_usine", "plaque", "V6 24V", "noir", "busso", "acier", "fonte", "fonte", "double", [], [1, 0.02], "alu"],
"l_int": ["jumeaux", "rouge", "LANCIA", "alu_usine", "centrale", "16v TURBO", "noir", "tambour", "alu_brut", "ram", "fonte", "ovale", [0.10, 0.02], [1, 0.0], "fonte"],
"a_fire": ["etroit", "noir", "FIRE", "alu_usine", "filtre", "1.2", "plastique", "dessus", "plastique", "cat", "fonte", "petit", [], [1, -0.02], "fonte"],
"a_mjt": ["diesel", "alu_brut", "", "noir", "vague", "MultiJet", "plastique", "rail", "plastique", "log", "fonte", "transverse", [0.0, 0.03], [1, 0.0], "fonte"],
"e_f40": ["jumeaux", "rouge", "Ferrari", "alu_usine", "aucun", "", "noir", "double", "rouge", "tubes", "inox", "triple", [], [1, 0.02], "alu"],
"e_f140": ["jumeaux", "rouge", "Ferrari", "alu_usine", "aucun", "", "noir", "double", "rouge", "faisceau", "inox", "quad", [], [1, 0.03], "alu"],
"e_v10": ["plat", "noir_craquele", "", "alu_usine", "carenage", "V10", "carbone", "double", "magnesium", "faisceau", "inox", "quad", [], [1, 0.03], "alu"],
"w_16": ["plat", "magnesium", "", "alu_usine", "carenage", "16.4", "alu_usine", "double", "alu_brut", "log", "fonte", "carre", [], [1, 0.03], "alu"],
# --- Reste de l'Europe
"x_b52": ["bosses", "noir", "VOLVO", "alu_usine", "centrale", "TURBO", "noir", "escargot", "alu_brut", "ram", "fonte", "double", [0.10, -0.02], [1, 0.0], "alu"],
"x_k18": ["plat", "alu_brut", "ROVER", "noir", "centrale", "16V", "noir", "escargot", "plastique", "421", "inox", "petit", [], [1, 0.0], "alu"],
"x_niva": ["tole", "alu_brut", "LADA", "noir", "aucun", "", "noir", "tambour", "alu_brut", "lognat", "rouille", "petit", [], [1, 0.02], "fonte"],
}
const COLS := ["cover", "cover_mat", "txt", "txt_mat", "cap", "cap_txt", "cap_mat", "intake", "intake_mat", "exh", "exh_mat", "line", "turbo", "alt", "block"]

static func of(id: String) -> Dictionary:
	var r: Array = T.get(id, ["plat", "alu_brut", "", "noir", "aucun", "", "noir", "boite", "alu_brut", "41", "inox", "petit", [], [1, 0.0], ""])
	var d := {}
	for i in COLS.size(): d[COLS[i]] = r[i]
	return d
