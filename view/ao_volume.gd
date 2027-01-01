class_name AOVolume
extends Resource
## Volume d'occlusion précalculé d'un moteur (voir tools/bake_ao.gd).
@export var box := AABB()
@export var size := Vector3i.ONE
@export var tris := 0          ## triangles du moteur au moment du calcul : repère un volume périmé
@export var data := PackedByteArray()

func texture() -> ImageTexture3D:
	var imgs: Array[Image] = []
	var n := size.x * size.y
	for z in size.z: imgs.append(Image.create_from_data(size.x, size.y, false, Image.FORMAT_R8, data.slice(z * n, (z + 1) * n)))
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_R8, size.x, size.y, size.z, false, imgs)
	return t
