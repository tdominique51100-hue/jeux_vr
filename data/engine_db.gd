class_name EngineDB
extends RefCounted
## Catalogue. Colonnes : id, marque, nom, début, fin, voiture, architecture, cylindres, angle, cm3,
## alésage, course, rapport volumétrique, soupapes/cyl, distribution, carburant, alimentation,
## suralimentation, bar, ch, tr/min, Nm, tr/min, ralenti, rupteur, kg,
## ordre d'allumage (* = bancs impairs/pairs), entraînement, refroidissement, faiblesses.
const ROWS := [
# --- Renault
["r_c1j","Renault","C1J 1.4 Turbo",1985,1991,"R5 GT Turbo","I",4,0,1397,76.0,77.0,7.9,2,"Culbuté","E","carbu","turbo",0.7,120,5750,165,3750,900,6500,110,"1-3-4-2","chaine","eau","joint_culasse carburateur allumeur"],
["r_f7p","Renault","F7P 1.8 16S",1990,1997,"Clio 16S","I",4,0,1764,82.0,83.5,10.0,4,"DACT","E","mpi","atmo",0,137,6500,161,4250,900,7200,135,"1-3-4-2","courroie","eau","capteur_pmh ralenti distribution_decalee"],
["r_f4r","Renault","F4R 2.0 16V",2000,2012,"Clio RS","I",4,0,1998,82.7,93.0,11.2,4,"DACT","E","mpi","atmo",0,172,6250,200,5400,800,7300,138,"1-3-4-2","courroie","eau","vvt_bloque bobine_hs papillon"],
["r_f4rt","Renault","F4Rt 2.0 Turbo",2009,2016,"Mégane RS 265","I",4,0,1998,82.7,93.0,8.6,4,"DACT","E","mpi","turbo",1.2,265,5500,360,3000,850,6800,150,"1-3-4-2","courroie","eau","wastegate bobine_hs fuite_suralim"],
["r_k9k","Renault","K9K 1.5 dCi",2001,2024,"Clio II / Mégane II","I",4,0,1461,76.0,80.5,17.9,2,"SACT","D","rail","turbo",1.2,82,4000,185,2000,800,4900,130,"1-3-4-2","courroie","eau","coussinets injecteur_bouche egr_ouverte"],
["r_d7f","Renault","D7F 1.2 8V",1996,2014,"Twingo I","I",4,0,1149,69.0,76.8,9.65,2,"SACT","E","mpi","atmo",0,58,5250,93,2500,750,6000,80,"1-3-4-2","courroie","eau","bobine_hs ralenti joint_culasse"],
["r_m5p","Renault","M5Pt 1.8 TCe",2017,2024,"Mégane IV RS Trophy","I",4,0,1798,79.7,90.1,8.9,4,"DACT","E","di","turbo",1.55,300,6000,420,3200,850,7000,140,"1-3-4-2","chaine","eau","turbo_hs pompe_hp bobine_hs"],
# --- Peugeot Citroën
["p_a06","Citroën","A06/635 602 cm3",1979,1990,"2CV 6","F",2,180,602,74.0,70.0,8.5,2,"Culbuté","E","carbu","atmo",0,29,5750,39,3500,850,6500,45,"1-2","cascade","air","carburateur allumeur bougie_hs"],
["p_xu9","Peugeot","XU9J4 1.9 16S",1987,1992,"405 Mi16","I",4,0,1905,83.0,88.0,10.4,4,"DACT","E","mpi","atmo",0,160,6500,177,5000,900,7200,130,"1-3-4-2","courroie","eau","fuite_huile coussinets debitmetre"],
["p_tu5","Peugeot","TU5J4 1.6 16V",1996,2003,"106 S16 / Saxo VTS","I",4,0,1587,78.5,82.0,10.8,4,"DACT","E","mpi","atmo",0,118,6600,145,5200,850,7300,105,"1-3-4-2","courroie","eau","joint_culasse sonde_lambda ralenti"],
["p_xud9","Peugeot","XUD9TE 1.9 TD",1987,1999,"405 / 306 TD","I",4,0,1905,83.0,88.0,21.8,2,"SACT","D","pompe","turbo",0.8,92,4000,196,2250,800,5000,150,"1-3-4-2","courroie","eau","joint_culasse prechauffage pompe_eau"],
["p_1kr","Citroën","1KR-FE 1.0 68",2005,2021,"C1 / 107 / Aygo","I",3,0,998,71.0,84.0,10.5,4,"DACT","E","mpi","atmo",0,68,6000,93,3600,900,6500,69,"1-2-3","chaine","eau","pompe_eau bobine_hs sonde_lambda"],
["p_dw10","Peugeot","DW10 2.0 HDi",1999,2006,"406 / 307 HDi 110","I",4,0,1997,85.0,88.0,17.6,2,"SACT","D","rail","turbo",1.1,109,4000,250,1750,800,5000,155,"1-3-4-2","courroie","eau","egr_ouverte debitmetre pompe_hp"],
["p_ep6","PSA-BMW","EP6DT 1.6 THP",2006,2013,"207 GT / Mini Cooper S","I",4,0,1598,77.0,85.8,10.5,4,"DACT","E","di","turbo",0.9,150,5800,240,1400,800,6500,120,"1-3-4-2","chaine","eau","distribution_decalee pompe_hp thermostat_ouvert"],
["p_eb2","Peugeot","EB2DTS 1.2 PureTech",2014,2023,"208 / 308 130","I",3,0,1199,75.0,90.5,10.5,4,"DACT","E","di","turbo",1.1,130,5500,230,1750,850,6500,90,"1-3-2","humide","eau","crepine distribution_decalee segments"],
["p_dv6","Citroën","DV6 1.6 HDi 110",2004,2012,"C4 / Berlingo / 307","I",4,0,1560,75.0,88.3,18.0,4,"DACT","D","rail","turbo",1.3,109,4000,240,1750,780,5000,125,"1-3-4-2","courroie","eau","turbo_hs injecteur_fuit crepine"],
["p_eb2f","Citroën","EB2F 1.2 VTi 82",2012,2023,"C3 III / 208","I",3,0,1199,75.0,90.5,11.0,4,"DACT","E","mpi","atmo",0,82,5750,118,2750,850,6400,82,"1-3-2","humide","eau","crepine bobine_hs distribution_decalee"],
["p_eb2dt","Citroën","EB2DT 1.2 PureTech 110",2014,2023,"C3 III / C4 / 2008","I",3,0,1199,75.0,90.5,10.5,4,"DACT","E","di","turbo",0.9,110,5500,205,1500,850,6400,90,"1-3-2","humide","eau","distribution_rompue crepine segments"],
["p_dw10f","Peugeot","DW10F 2.0 BlueHDi 180",2014,2021,"308 GT / 508 II / C5 Aircross","I",4,0,1997,85.0,88.0,16.7,4,"DACT","D","rail","turbo",1.8,177,3750,400,2000,780,5000,165,"1-3-4-2","courroie","eau","egr_ouverte capteur_pmh fuite_suralim"],
["p_ep6pse","Peugeot","1.6 Hybrid4 360 PSE",2021,2024,"508 Peugeot Sport Engineered","I",4,0,1598,77.0,85.8,10.2,4,"DACT","E","di","turbo",1.5,200,6000,300,3000,850,6700,131,"1-3-4-2","chaine","eau","pompe_hp fuite_suralim batterie"],
["p_ep6h","Citroën","1.6 Plug-in Hybrid 225",2019,2024,"C5 Aircross / C5 X / 3008 II","I",4,0,1598,77.0,85.8,10.2,4,"DACT","E","di","turbo",1.3,180,6000,300,3000,850,6500,131,"1-3-4-2","chaine","eau","pompe_hp thermostat_ouvert batterie"],
["p_eb3","Citroën","1.2 Turbo 100",2024,2026,"C3 IV / C3 Aircross / 208","I",3,0,1199,75.0,90.5,10.5,4,"DACT","E","di","turbo",0.9,101,5500,205,1750,850,6400,92,"1-3-2","chaine","eau","bobine_hs injecteur_bouche fuite_suralim"],
["p_h110","Citroën","1.2 Hybrid 110",2024,2026,"C3 IV / C4 / 208 / 2008","I",3,0,1199,75.0,90.5,10.5,4,"DACT","E","di","turbo",1.0,101,5500,205,1750,900,6400,96,"1-3-2","chaine","eau","batterie injecteur_fuit thermostat_ouvert"],
["p_h145","Peugeot","1.2 Hybrid 145",2023,2026,"208 / 308 / 3008 III / C5 Aircross","I",3,0,1199,75.0,90.5,10.5,4,"DACT","E","di","turbo",1.3,136,5500,230,1750,900,6500,98,"1-3-2","chaine","eau","batterie fuite_huile vvt_bloque"],
["p_phev","Peugeot","1.6 Plug-in Hybrid 195",2023,2026,"308 / 408 / 3008 III / C5 Aircross II","I",4,0,1598,77.0,85.8,10.5,4,"DACT","E","di","turbo",1.1,150,6000,250,1750,850,6500,131,"1-3-4-2","chaine","eau","pompe_hp injecteur_fuit batterie"],
["p_dv5a","Citroën","DV5R 1.5 BlueHDi 100",2018,2026,"Berlingo / C3 III","I",4,0,1499,75.0,84.8,16.4,4,"DACT","D","rail","turbo",1.3,102,3500,250,1750,780,5000,118,"1-3-4-2","courroie","eau","egr_ouverte distribution_rompue injecteur_fuit"],
["p_dv5","Peugeot","DV5R 1.5 BlueHDi 130",2017,2026,"308 / 408 / Rifter / C4","I",4,0,1499,75.0,84.8,16.4,4,"DACT","D","rail","turbo",1.6,131,3750,300,1750,780,5000,120,"1-3-4-2","courroie","eau","distribution_rompue egr_ouverte debitmetre"],
["p_22","Citroën","2.2 BlueHDi 180",2024,2026,"Jumpy / SpaceTourer / Expert","I",4,0,2184,83.8,99.0,16.0,4,"DACT","D","rail","turbo",1.9,180,3750,400,2000,780,4800,190,"1-3-4-2","courroie","eau","fuite_huile pompe_hp turbo_hs"],
["ev_ec3","Citroën","Moteur ë-C3 113",2024,2026,"ë-C3 / ë-C3 Aircross","E",0,0,0,0,0,0,0,"-","V","ev","atmo",0,113,6340,125,0,0,13500,48,"","aucune","eau","onduleur batterie pompe_eau"],
["ev_e208","Peugeot","M3 156",2023,2026,"e-208 / e-308 / ë-C4","E",0,0,0,0,0,0,0,"-","V","ev","atmo",0,156,4220,260,0,0,14000,62,"","aucune","eau","resolveur isolement batterie"],
["ev_e3008","Peugeot","M4 210",2024,2026,"e-3008 / e-5008 / ë-C5 Aircross","E",0,0,0,0,0,0,0,"-","V","ev","atmo",0,213,4370,345,0,0,14000,74,"","aucune","eau","onduleur roulement_ev isolement"],
["ev_e208g","Peugeot","M4+ 280 GTi",2026,2026,"e-208 GTi","E",0,0,0,0,0,0,0,"-","V","ev","atmo",0,280,5700,345,0,0,14000,78,"","aucune","eau","onduleur resolveur roulement_ev"],
# --- Volkswagen Audi
["v_kr","Volkswagen","KR 1.8 16V",1986,1992,"Golf II GTI 16S","I",4,0,1781,81.0,86.4,10.0,4,"DACT","E","mpi","atmo",0,139,6100,168,4600,900,7200,125,"1-3-4-2","courroie","eau","injecteur_bouche pompe_essence prise_air"],
["v_afn","Volkswagen","1.9 TDI AFN",1996,2001,"Golf III / Passat TDI 110","I",4,0,1896,79.5,95.5,19.5,2,"SACT","D","pompe","turbo",1.1,110,4150,235,1900,900,5000,150,"1-3-4-2","courroie","eau","debitmetre wastegate egr_ouverte"],
["v_vr6","Volkswagen","VR6 2.8 AAA",1991,1998,"Golf III VR6","V",6,15,2792,81.0,90.3,10.0,2,"DACT","E","mpi","atmo",0,174,5800,235,4200,750,6600,165,"1-5-3-6-2-4","chaine","eau","distribution_decalee bobine_hs thermostat_ferme"],
["v_18t","Audi","1.8T 20V BAM",1999,2006,"Audi TT 225","I",4,0,1781,81.0,86.4,9.0,5,"DACT","E","mpi","turbo",1.05,225,5900,280,2200,800,6800,145,"1-3-4-2","courroie","eau","bobine_hs fuite_suralim debitmetre"],
["v_ea888","Volkswagen","EA888 2.0 TSI",2013,2020,"Golf VII R","I",4,0,1984,82.5,92.8,9.6,4,"DACT","E","di","turbo",1.3,300,5500,380,1800,800,6800,140,"1-3-4-2","chaine","eau","thermostat_ferme distribution_decalee fuite_huile"],
["v_aby","Audi","2.2 20VT ABY",1992,1995,"Audi S2","I",5,0,2226,81.0,86.4,9.3,4,"DACT","E","mpi","turbo",1.1,230,5900,350,1950,800,7200,180,"1-2-4-5-3","courroie","eau","turbo_hs capteur_pmh prise_air"],
["v_daza","Audi","2.5 TFSI DAZA",2017,2024,"RS3 / TT RS","I",5,0,2480,82.5,92.8,10.0,4,"DACT","E","di","turbo",1.35,400,5850,480,1700,850,7200,160,"1-2-4-5-3","chaine","eau","fuite_huile bobine_hs pompe_hp"],
# --- BMW
["b_s14","BMW","S14B23",1986,1991,"M3 E30","I",4,0,2302,93.4,84.0,10.5,4,"DACT","E","mpi","atmo",0,200,6750,240,4750,900,7250,106,"1-3-4-2","chaine","eau","distribution_decalee papillon fuite_huile"],
["b_m50","BMW","M50B25",1990,1996,"325i E36","I",6,0,2494,84.0,75.0,10.0,4,"DACT","E","mpi","atmo",0,192,5900,245,4700,750,6500,198,"1-5-3-6-2-4","chaine","eau","pompe_eau radiateur bobine_hs"],
["b_s54","BMW","S54B32",2000,2008,"M3 E46","I",6,0,3246,87.0,91.0,11.5,4,"DACT","E","mpi","atmo",0,343,7900,365,4900,900,8000,217,"1-5-3-6-2-4","chaine","eau","vvt_bloque coussinets papillon"],
["b_n54","BMW","N54B30",2006,2013,"335i E92","I",6,0,2979,84.0,89.6,10.2,4,"DACT","E","di","biturbo",0.6,306,5800,400,1300,700,7000,195,"1-5-3-6-2-4","chaine","eau","pompe_hp wastegate pompe_eau"],
["b_b58","BMW","B58B30",2015,2024,"M140i","I",6,0,2998,82.0,94.6,11.0,4,"DACT","E","di","turbo",0.9,340,5500,500,1520,700,7000,180,"1-5-3-6-2-4","chaine","eau","fuite_ldr fuite_huile vvt_bloque"],
["b_s85","BMW","S85B50 V10",2005,2010,"M5 E60","V",10,90,4999,92.0,75.2,12.0,4,"DACT","E","mpi","atmo",0,507,7750,520,6100,850,8250,240,"1-6-5-10-2-7-3-8-4-9","chaine","eau","coussinets vvt_bloque papillon"],
["b_m57","BMW","M57D30TU",2002,2007,"530d / X5 3.0d","I",6,0,2993,84.0,90.0,17.0,4,"DACT","D","rail","turbo",1.4,218,4000,500,2000,700,4800,220,"1-5-3-6-2-4","chaine","eau","volets_admission thermostat_ouvert turbo_hs"],
["b_s70","BMW-McLaren","S70/2 V12",1993,1998,"McLaren F1","V",12,60,6064,86.0,87.0,11.0,4,"DACT","E","mpi","atmo",0,627,7400,650,5600,900,7500,266,"1-7-5-11-3-9-6-12-2-8-4-10","chaine","eau","injecteur_bouche fuite_huile alternateur"],
# --- Mercedes
["m_606","Mercedes","OM606 3.0 TD",1995,2001,"E 300 TD","I",6,0,2996,87.0,84.0,22.0,4,"DACT","D","pompe","turbo",0.9,177,4400,330,1600,650,5200,220,"1-5-3-6-2-4","chaine","eau","prechauffage filtre_carburant injecteur_bouche"],
["m_120","Mercedes","M120 6.0 V12",1991,2001,"S 600 W140","V",12,60,5987,89.0,80.2,10.0,4,"DACT","E","mpi","atmo",0,394,5200,570,3800,650,6000,290,"1-12-5-8-3-10-6-7-2-11-4-9","chaine","eau","debitmetre joint_culasse fuite_huile"],
["m_156","Mercedes-AMG","M156 6.2 V8",2006,2014,"C 63 AMG","V",8,90,6208,102.2,94.6,11.3,4,"DACT","E","mpi","atmo",0,457,6800,600,5000,650,7200,199,"1-5-4-2-6-3-7-8","chaine","eau","joint_culasse vvt_bloque segments"],
["m_139","Mercedes-AMG","M139 2.0 Turbo",2019,2024,"A 45 S","I",4,0,1991,83.0,92.0,9.0,4,"DACT","E","di","turbo",2.1,421,6750,500,5000,900,7200,161,"1-3-4-2","chaine","eau","fuite_suralim turbo_hs injecteur_fuit"],
# --- Porsche
["o_m64","Porsche","M64 3.6",1989,1994,"911 type 964","F",6,180,3600,100.0,76.4,11.3,2,"SACT","E","mpi","atmo",0,250,6100,310,4800,880,6700,238,"1-6-2-4-3-5","chaine","air","fuite_huile allumeur segments"],
["o_mez","Porsche","Mezger 4.0",2011,2012,"911 GT3 RS 4.0","F",6,180,3996,102.7,80.4,12.6,4,"DACT","E","mpi","atmo",0,500,8250,460,5750,900,8500,205,"1-6-2-4-3-5","chaine","eau","fuite_ldr vvt_bloque capteur_pmh"],
# --- Japon
["t_4age","Toyota","4A-GE 1.6 16V",1983,1991,"Corolla AE86","I",4,0,1587,81.0,77.0,9.4,4,"DACT","E","mpi","atmo",0,124,6600,142,5000,850,7600,123,"1-3-4-2","courroie","eau","allumeur ralenti fuite_huile"],
["t_2jz","Toyota","2JZ-GTE",1993,2002,"Supra Mk4","I",6,0,2997,86.0,86.0,8.5,4,"DACT","E","mpi","biturbo",0.85,330,5600,441,4800,700,6800,230,"1-5-3-6-2-4","courroie","eau","turbo_hs pompe_huile fuite_huile"],
["t_1nz","Toyota","1NZ-FXE Hybride",2003,2016,"Prius II","I",4,0,1497,75.0,84.7,13.0,4,"DACT","E","mpi","atmo",0,77,5000,115,4000,1000,5200,87,"1-3-4-2","chaine","eau","pompe_eau papillon batterie"],
["t_1lr","Lexus","1LR-GUE V10",2010,2012,"LFA","V",10,72,4805,88.0,79.0,12.0,4,"DACT","E","mpi","atmo",0,560,8700,480,7000,900,9500,205,"1-6-5-10-2-7-3-8-4-9","chaine","eau","papillon injecteur_bouche capteur_cliquetis"],
["t_g16","Toyota","G16E-GTS",2020,2024,"GR Yaris","I",3,0,1618,87.5,89.7,10.5,4,"DACT","E","di","turbo",1.6,261,6500,360,3000,900,7200,109,"1-2-3","chaine","eau","fuite_suralim turbo_hs bobine_hs"],
["n_rb26","Nissan","RB26DETT",1989,2002,"Skyline GT-R","I",6,0,2568,86.0,73.7,8.5,4,"DACT","E","mpi","biturbo",0.75,280,6800,353,4400,950,8000,255,"1-5-3-6-2-4","courroie","eau","pompe_huile turbo_hs debitmetre"],
["n_sr20","Nissan","SR20DET",1990,2002,"Silvia S13 / 200SX","I",4,0,1998,86.0,86.0,8.5,4,"DACT","E","mpi","turbo",0.7,205,6000,274,4000,850,7200,140,"1-3-4-2","chaine","eau","debitmetre coussinets bobine_hs"],
["n_vr38","Nissan","VR38DETT",2007,2024,"GT-R R35","V",6,60,3799,95.5,88.4,9.0,4,"DACT","E","mpi","biturbo",0.8,485,6400,588,3200,750,7000,276,"1-2-3-4-5-6*","chaine","eau","injecteur_bouche fuite_suralim capteur_cliquetis"],
["h_b16","Honda","B16A2 VTEC",1992,2000,"Civic VTi","I",4,0,1595,81.0,77.4,10.2,4,"DACT","E","mpi","atmo",0,160,7600,150,7000,800,8200,130,"1-3-4-2","courroie","eau","allumeur vvt_bloque segments"],
["h_f20","Honda","F20C",1999,2009,"S2000","I",4,0,1997,87.0,84.0,11.0,4,"DACT","E","mpi","atmo",0,240,8300,208,7500,850,9000,148,"1-3-4-2","chaine","eau","soupape_brulee segments sonde_lambda"],
["h_k20","Honda","K20A2",2001,2005,"Civic Type R EP3","I",4,0,1998,86.0,86.0,11.0,4,"DACT","E","mpi","atmo",0,200,7400,196,5900,800,8250,139,"1-3-4-2","chaine","eau","vvt_bloque sonde_lambda capteur_cliquetis"],
["z_13b","Mazda","13B-REW",1992,2002,"RX-7 FD","R",2,0,1308,240.0,80.0,9.0,0,"Lumières","E","mpi","biturbo",0.7,239,6500,294,5000,800,8000,135,"1-2","aucune","eau","segments bougie_hs prise_air"],
["z_b6","Mazda","B6ZE 1.6",1989,1997,"MX-5 NA","I",4,0,1597,78.0,83.6,9.4,4,"DACT","E","mpi","atmo",0,115,6500,135,5500,850,7200,120,"1-3-4-2","courroie","eau","fuite_huile bobine_hs capteur_pmh"],
["i_4g63","Mitsubishi","4G63T",1996,2001,"Lancer Evo VI","I",4,0,1997,85.0,88.0,8.8,4,"DACT","E","mpi","turbo",1.15,280,6500,373,3000,850,7500,165,"1-3-4-2","courroie","eau","fuite_huile coussinets fuite_suralim"],
["s_ej20","Subaru","EJ207",1998,2007,"Impreza WRX STi","F",4,180,1994,92.0,75.0,8.0,4,"DACT","E","mpi","turbo",1.1,280,6500,353,4000,800,8000,147,"1-3-2-4*","courroie","eau","joint_culasse coussinets segments"],
["u_1340","Suzuki","1340 Hayabusa",2008,2020,"GSX1300R (moto)","I",4,0,1340,81.0,65.0,12.5,4,"DACT","E","mpi","atmo",0,197,9500,155,7200,1150,11000,80,"1-2-4-3","chaine","eau","batterie bougie_hs demarreur"],
# --- Amérique
["g_l98","Chevrolet","L98 5.7 V8",1985,1991,"Corvette C4","V",8,90,5733,101.6,88.4,9.5,2,"Culbuté","E","mpi","atmo",0,248,4300,461,3200,600,5000,260,"1-8-4-3-6-5-7-2*","chaine","eau","allumeur injecteur_fuit prise_air"],
["g_ls3","Chevrolet","LS3 6.2 V8",2008,2017,"Corvette C6 / Camaro SS","V",8,90,6162,103.25,92.0,10.7,2,"Culbuté","E","mpi","atmo",0,436,5900,575,4600,650,6600,190,"1-8-7-2-6-5-4-3*","chaine","eau","fuite_huile soupape_brulee bobine_hs"],
["f_302","Ford","5.0 HO Windsor",1987,1993,"Mustang GT Fox","V",8,90,4942,101.6,76.2,9.0,2,"Culbuté","E","mpi","atmo",0,228,4200,407,3200,700,5500,208,"1-3-7-2-6-5-4-8","chaine","eau","allumeur ralenti ventilateur"],
["f_coy","Ford","Coyote 5.0 V8",2011,2014,"Mustang GT S197","V",8,90,4951,92.2,92.7,11.0,4,"DACT","E","mpi","atmo",0,418,6500,529,4250,700,7000,195,"1-5-4-8-6-3-7-2","chaine","eau","capteur_cliquetis bobine_hs papillon"],
["f_yb","Ford-Cosworth","YB 2.0 Turbo",1986,1992,"Sierra RS Cosworth","I",4,0,1993,90.8,77.0,8.0,4,"DACT","E","mpi","turbo",0.6,204,6000,276,4500,900,7000,150,"1-3-4-2","courroie","eau","joint_culasse turbo_hs capteur_pmh"],
["f_fox","Ford","1.0 EcoBoost",2012,2023,"Fiesta / Focus 125","I",3,0,999,71.9,82.0,10.0,4,"DACT","E","di","turbo",1.0,125,6000,170,1400,900,6500,97,"1-2-3","humide","eau","fuite_ldr crepine joint_culasse"],
["f_dw10","Ford","2.0 TDCi 115",2010,2015,"C-Max II / Focus III","I",4,0,1997,85.0,88.0,16.0,4,"DACT","D","rail","turbo",1.2,115,3500,300,1750,780,5000,165,"1-3-4-2","courroie","eau","egr_ouverte pompe_hp fuite_suralim"],
["d_hel","Dodge","Hemi 6.2 Hellcat",2015,2023,"Challenger SRT Hellcat","V",8,90,6166,103.9,90.9,9.5,2,"Culbuté","E","mpi","compresseur",0.8,717,6000,881,4000,750,6200,300,"1-8-4-3-6-5-7-2*","chaine","eau","ventilateur pompe_essence soupape_brulee"],
["viper_v10","Dodge","Viper 8.0 V10",1992,2002,"Viper RT/10","V",10,90,7990,101.6,98.6,9.1,2,"Culbuté","E","mpi","atmo",0,406,4600,630,3600,700,6000,323,"1-10-9-4-3-6-5-8-7-2*","chaine","eau","joint_culasse radiateur fuite_ldr"],
["j_40","Jeep","4.0 HO",1991,2006,"Cherokee / Wrangler","I",6,0,3956,98.4,86.7,8.8,2,"Culbuté","E","mpi","atmo",0,193,4750,305,3000,650,5300,234,"1-5-3-6-2-4","chaine","eau","radiateur capteur_pmh fuite_huile"],
["c_6bt","Cummins","6BT 5.9",1989,1998,"Dodge Ram 2500","I",6,0,5883,102.0,120.0,17.5,2,"Culbuté","D","pompe","turbo",1.0,162,2500,542,1700,750,2900,500,"1-5-3-6-2-4","cascade","eau","filtre_carburant injecteur_bouche demarreur"],
["f_73","Ford","7.3 Power Stroke",1994,2003,"F-250","V",8,90,7275,104.4,106.2,17.5,2,"Culbuté","D","rail","turbo",1.0,213,3000,576,2000,680,3600,417,"1-2-7-3-4-5-6-8*","cascade","eau","capteur_pmh pompe_hp prechauffage"],
# --- Italie
["a_bus","Alfa Romeo","Busso 3.0 V6 24V",1996,2005,"GTV / 166","V",6,60,2959,93.0,72.6,10.0,4,"DACT","E","mpi","atmo",0,220,6300,270,5000,800,7000,175,"1-4-2-5-3-6","courroie","eau","pompe_eau distribution_rompue debitmetre"],
["l_int","Lancia","2.0 16V Turbo",1989,1994,"Delta HF Integrale Evo","I",4,0,1995,84.0,90.0,8.0,4,"DACT","E","mpi","turbo",1.0,210,5750,298,3500,850,6800,165,"1-3-4-2","courroie","eau","joint_culasse wastegate distribution_decalee"],
["a_fire","Fiat","FIRE 1.2 8V",1993,2020,"Punto / Panda / 500","I",4,0,1242,70.8,78.9,9.8,2,"SACT","E","mpi","atmo",0,60,5000,102,2500,800,6200,85,"1-3-4-2","courroie","eau","joint_culasse ralenti bobine_hs"],
["a_mjt","Fiat","1.3 MultiJet",2003,2018,"Punto / Corsa","I",4,0,1248,69.6,82.0,18.0,4,"DACT","D","rail","turbo",1.2,70,4000,180,1750,850,5000,130,"1-3-4-2","chaine","eau","egr_ouverte catalyseur distribution_decalee"],
["e_f40","Ferrari","F120A 2.9 V8 biturbo",1987,1992,"F40","V",8,90,2936,82.0,69.5,7.7,4,"DACT","E","mpi","biturbo",1.1,478,7000,577,4000,1000,7750,230,"1-5-3-7-4-8-2-6","courroie","eau","turbo_hs pompe_essence allumeur"],
["e_f140","Ferrari","F140GA 6.5 V12",2017,2023,"812 Superfast","V",12,65,6496,94.0,78.0,13.6,4,"DACT","E","di","atmo",0,800,8500,718,7000,900,8900,235,"1-7-5-11-3-9-6-12-2-8-4-10","chaine","eau","pompe_hp injecteur_bouche fuite_huile"],
["e_v10","Lamborghini","5.2 V10",2014,2024,"Huracán LP610-4","V",10,90,5204,84.5,92.8,12.7,4,"DACT","E","di","atmo",0,610,8250,560,6500,900,8500,250,"1-6-5-10-2-7-3-8-4-9","chaine","eau","fuite_huile bobine_hs papillon"],
["w_16","Bugatti","8.0 W16 quadriturbo",2005,2015,"Veyron 16.4","W",16,90,7993,86.0,86.0,9.0,4,"DACT","E","mpi","biturbo",1.2,1001,6000,1250,2200,750,6500,400,"1-14-9-4-7-12-15-6-13-8-3-16-11-2-5-10","chaine","eau","fuite_ldr turbo_hs pompe_essence"],
# --- Reste de l'Europe
["x_b52","Volvo","B5234T 2.3 T5",1994,1998,"850 T-5","I",5,0,2319,81.0,90.0,8.5,4,"DACT","E","mpi","turbo",0.75,225,5200,300,2000,800,6500,160,"1-2-4-5-3","courroie","eau","fuite_huile papillon turbo_hs"],
["x_k18","Rover","K18 1.8 16V",1995,2005,"MGF / Lotus Elise","I",4,0,1796,80.0,89.3,10.5,4,"DACT","E","mpi","atmo",0,120,5500,165,3000,850,7000,96,"1-3-4-2","courroie","eau","joint_culasse fuite_ldr ralenti"],
["x_niva","Lada","21214 1.7",1994,2021,"Niva 4x4","I",4,0,1690,82.0,80.0,9.3,2,"SACT","E","mpi","atmo",0,81,5000,129,4000,850,6000,117,"1-3-4-2","chaine","eau","alternateur prise_air radiateur"],
# --- Électrique
["ev_tesla","Tesla","Moteur arrière Model S",2012,2016,"Model S P85","E",0,0,0,0,0,0,0,"-","V","ev","atmo",0,421,6000,600,0,0,16000,132,"","aucune","eau","roulement_ev onduleur pompe_eau"],
["ev_leaf","Nissan","EM57",2017,2024,"Leaf II","E",0,0,0,0,0,0,0,"-","V","ev","atmo",0,150,3300,320,0,0,10500,56,"","aucune","eau","resolveur isolement batterie"],
]

static var _all: Array[EngineSpec] = []
static var _by_id := {}

## Hybrides : puissance (kW) et couple (Nm) de la machine électrique, ramenés à l'entrée de boîte.
const ASSIST := {
	"t_1nz": [50.0, 120.0], "p_h110": [16.0, 51.0], "p_h145": [16.0, 51.0], "p_phev": [92.0, 118.0], "p_ep6h": [81.0, 320.0], "p_ep6pse": [118.0, 320.0],
}

static func _load() -> void:
	for r in ROWS:
		var s := EngineSpec.new()
		s.id = r[0]; s.maker = r[1]; s.name = r[2]; s.year0 = r[3]; s.year1 = r[4]; s.car = r[5]
		s.layout = r[6]; s.cyl = r[7]; s.angle = r[8]; s.cc = r[9]; s.bore = r[10]; s.stroke = r[11]
		s.cr = r[12]; s.valves = r[13]; s.valvetrain = r[14]; s.fuel = r[15]; s.feed = r[16]
		s.induction = r[17]; s.boost = r[18]; s.hp = r[19]; s.hp_rpm = r[20]; s.nm = r[21]; s.nm_rpm = r[22]
		s.idle = r[23]; s.redline = r[24]; s.mass = r[25]
		var o: String = r[26]
		s.odd_even = o.ends_with("*")
		for n in o.trim_suffix("*").split("-", false): s.order.append(int(n))
		s.drive = r[27]; s.cooling = r[28]
		for w in (r[29] as String).split(" ", false): s.weak.append(w)
		if ASSIST.has(s.id):
			s.assist_kw = ASSIST[s.id][0]; s.assist_nm = ASSIST[s.id][1]
		_all.append(s)
		_by_id[s.id] = s

static func all() -> Array[EngineSpec]:
	if _all.is_empty(): _load()
	return _all

## Ajoute ou remplace une création du bureau d'études.
static func register(s: EngineSpec) -> void:
	all()
	var old: EngineSpec = _by_id.get(s.id)
	if old: _all[_all.find(old)] = s
	else: _all.append(s)
	_by_id[s.id] = s
	EngineSim.forget(s.id)

static func unregister(id: String) -> void:
	_all.erase(_by_id.get(id))
	_by_id.erase(id)

static func get_spec(id: String) -> EngineSpec:
	if _all.is_empty(): _load()
	return _by_id.get(id)
