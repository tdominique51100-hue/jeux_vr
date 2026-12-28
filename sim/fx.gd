class_name Fx
extends RefCounted
## État physique modifié par les pannes. Un moteur sain a toutes ces valeurs par défaut.
var spark := PackedFloat32Array()  ## énergie d'étincelle par cylindre, 0 à 1
var inj := PackedFloat32Array()    ## débit relatif d'injecteur par cylindre
var comp := PackedFloat32Array()   ## étanchéité par cylindre, 0 à 1
var fuel_p := 1.0       ## pression d'alimentation relative
var fuel_flow := 1.6    ## débit maxi relatif au besoin à pleine charge
var oil_pump := 1.0
var oil_clear := 1.0    ## jeu des coussinets relatif
var oil_leak := 0.0     ## litres par heure
var oil_burn := 0.0     ## 0 à 1
var cool_pump := 1.0
var thermostat := -1.0  ## -1 normal, sinon ouverture bloquée 0 à 1
var fan := 1.0
var rad := 1.0
var cool_leak := 0.0    ## litres par heure à chaud
var gasket := 0.0       ## fuite de combustion vers l'eau 0 à 1
var alt := 1.0
var battery := 1.0
var starter := 1.0
var crank_signal := true
var maf := 1.0
var o2_dead := false
var air_leak := 0.0     ## section de prise d'air relative à la section de ralenti
var idle_block := 0.0   ## encrassement du passage de ralenti 0 à 1
var throttle_max := 1.0
var turbo_eff := 1.0
var wg_leak := 0.0      ## soupape de décharge ouverte 0 à 1
var boost_leak := 0.0
var egr := 0.0
var exh_block := 0.0
var glow := 1.0
var ign_offset := 0.0   ## avance ajoutée en degrés
var cam_offset := 0.0   ## décalage d'arbre à cames en degrés
var valves_dead := false
var vvt_dead := false
var knock_deaf := false
var carb_mix := 1.0     ## richesse relative du carburateur
var swirl := 0.0
var bottom_noise := 0.0
var top_noise := 0.0
var turbo_noise := 0.0
var inverter := 1.0
var resolver := true
var isolation := 5000.0 ## kilo-ohms
var ev_bearing := 0.0

func _init(n: int) -> void:
	spark.resize(n); spark.fill(1.0)
	inj.resize(n); inj.fill(1.0)
	comp.resize(n); comp.fill(1.0)
