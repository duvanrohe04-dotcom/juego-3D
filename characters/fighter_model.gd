class_name FighterModel
extends Node3D
## Cuerpo visual del luchador, hecho por código: un esqueleto (Skeleton3D) con huesos
## para cadera, pecho, cabeza, brazos, manos (puño o palma abierta), piernas y pies,
## más la cara (ojos que parpadean, cejas y boca), mechones de pelo y telas
## (bufanda, capa y faldones del abrigo).
## Todo el cuerpo es UNA malla con piel: cada pieza sigue a su hueso y las telas se
## doblan con suavidad. Así cada luchador se dibuja con ~9 draw calls (antes ~130).
## La animación es procedural: cada estado del combate da una pose, los huesos la
## siguen con muelles (con un poco de rebote) y el pelo y las telas tienen física
## secundaria (gravedad, brisa y la velocidad del luchador).
## Para cambiarlo por un modelo de Blender/VRoid basta con mantener build(), animate(),
## animate_preview(), react(), set_transformed(), set_preview_aura() y set_light_layer().

const HIP_HEIGHT := 0.98
const THIGH := 0.46
const SHIN := 0.4
const FOOT_H := 0.07
const SALUTE_TIME := 2.3
const HEAD_SCALE := 0.88
const OUTLINE_WIDTH := 0.014
const OUTLINE_COLOR := Color(0.03, 0.02, 0.05)
## Articulaciones que siguen la pose (cada una con su muelle).
const LIMBS: Array[String] = [
	"hips", "chest", "head",
	"shoulder_l", "shoulder_r", "elbow_l", "elbow_r", "hand_l", "hand_r",
	"hip_l", "hip_r", "knee_l", "knee_r", "ankle_l", "ankle_r",
]
const ARM_KEYS: Array[String] = ["shoulder_l", "shoulder_r", "elbow_l", "elbow_r", "hand_l", "hand_r"]
const LEG_KEYS: Array[String] = ["hip_l", "hip_r", "knee_l", "knee_r"]
const BODY_KEYS: Array[String] = ["hips", "chest", "head"]

## Superficies de la malla (una draw call cada una).
enum Surf { BODY, METAL, HAIR, FACE, IRIS, GLOW }


## Geometría acumulada de una superficie mientras se arma el cuerpo.
class Geo:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var b := PackedInt32Array()
	var w := PackedFloat32Array()
	var i := PackedInt32Array()


## Tela o trenza: cadena de huesos que cuelga y se mueve con muelles.
class Chain:
	var bones := PackedInt32Array()
	var attach := 0
	var pitch := PackedFloat32Array()
	var roll := PackedFloat32Array()
	var pitch_v := PackedFloat32Array()
	var roll_v := PackedFloat32Array()
	var min_pitch := -2.6
	var max_pitch := -0.15
	var drag := 1.0
	var flutter := 0.15
	var stiffness := 110.0
	var phase := 0.0


## Mechón de pelo: se inclina con el viento y rebota con los golpes.
class Lock:
	var bone := 0
	var rot := Vector3.ZERO
	var vel := Vector3.ZERO
	var weight := 1.0


static var _mesh_cache := {}
static var _shape_cache := {}
static var _outline_material: StandardMaterial3D
static var _winding := 0.0

var data: CharacterData
## Pose forzada para la galería de poses ("victory", "salute"). Vacío = según el combate.
var showcase := ""
## Menús: hacia dónde mira (x: -1 izquierda .. 1 derecha, y: -1 abajo .. 1 arriba).
var look_target := Vector2.ZERO
var _look := Vector2.ZERO
## Menús: segundos que le quedan a la reacción al hacerle clic (pose de poder).
var _cheer := 0.0
var _cheer_count := 0

var _skeleton: Skeleton3D
var _mesh: MeshInstance3D
var _bone := {}
var _rest := {}
var _geo: Array[Geo] = []
var _recording := false
var _materials: Array[StandardMaterial3D] = []
var _hair_material: StandardMaterial3D
var _eye_material: StandardMaterial3D

var _limb_bones := PackedInt32Array()
var _jx := PackedVector3Array()
var _jv := PackedVector3Array()
var _root_x := Vector3.ZERO
var _root_v := Vector3.ZERO
var _pivot := 1.0
var _hy := HIP_HEIGHT
var _hy_v := 0.0
var _lift := 0.0
var _lift_v := 0.0
var _spin := 0.0
var _tumble := 0.0
var _chains: Array[Chain] = []
var _locks: Array[Lock] = []
var _hair_scale := 1.0
var _open := {"l": false, "r": false}

var _mouth := 0.0
var _brow := 0.0
var _blink := 0.0
var _blink_timer := 2.5
var _flash := 0.0
var _flash_color := Color.WHITE
var _hit_variant := 0

var _time := 0.0
var _phase := 0.0
var _step_index := 0
var _was_grounded := true
var _fall_speed := 0.0
var _intro_time := 0.0
var _preview_time := 0.0
var _last_blast_hand := -1
var _transformed := false

var _aura: CPUParticles3D
var _sparks: CPUParticles3D
var _aura_light: OmniLight3D
var _orb: MeshInstance3D
var _ground_glow: MeshInstance3D
var _glow_material: StandardMaterial3D
var _debris: CPUParticles3D
var _trail: CPUParticles3D
var _skim: CPUParticles3D


# --- Construcción --------------------------------------------------------------

func build(character: CharacterData) -> void:
	data = character
	scale = Vector3.ONE * data.body_scale
	_skeleton = Skeleton3D.new()
	_skeleton.name = "Skeleton"
	add_child(_skeleton)

	var key := _mesh_key()
	_recording = not _mesh_cache.has(key)
	_geo.clear()
	for s in Surf.size():
		_geo.append(Geo.new())
	_build_legs()
	_build_torso()
	_build_head()
	_build_arms()
	_build_cloth()
	_skeleton.reset_bone_poses()
	for s in ["l", "r"]:
		_skeleton.set_bone_pose_scale(_bone["palm_" + s], Vector3.ONE * 0.001)
	# Cabeza algo más pequeña respecto al cuerpo: proporciones más humanas (≈1:7).
	_skeleton.set_bone_pose_scale(_bone["head"], Vector3.ONE * HEAD_SCALE)
	if _recording:
		_mesh_cache[key] = _commit_mesh()
	_geo.clear()

	_make_materials()
	_mesh = MeshInstance3D.new()
	_mesh.name = "Body"
	_mesh.mesh = _mesh_cache[key]
	_skeleton.add_child(_mesh)
	_mesh.skeleton = NodePath("..")
	var mesh: ArrayMesh = _mesh.mesh
	for i in mesh.get_surface_count():
		_mesh.set_surface_override_material(i, _materials[int(mesh.surface_get_name(i))])

	for joint in LIMBS:
		_limb_bones.append(_bone[joint])
		_jx.append(Vector3.ZERO)
		_jv.append(Vector3.ZERO)
	_build_effects()
	# Empieza ya en guardia (el menú y el primer cuadro de la pelea).
	var pose := _base()
	_pose_guard(pose)
	_finalize(pose, true, 0.0)
	for i in LIMBS.size():
		_jx[i] = pose[LIMBS[i]]
	_hy = pose.hips_y
	_write_bones(pose, 0.0)


func _mesh_key() -> String:
	return "|".join([data.display_name, data.hair_style, data.armored, data.cloth, snappedf(data.bulk, 0.01),
		data.skin_color.to_html(), data.outfit_color.to_html(), data.undersuit_color.to_html(),
		data.accent_color.to_html(), data.cloth_color.to_html(), data.hair_color.to_html()])


func _build_legs() -> void:
	var b := data.bulk
	var under := data.undersuit_color
	var accent := data.accent_color
	var outfit := data.outfit_color
	_add_bone("hips", "", Vector3(0, HIP_HEIGHT, 0))
	_part("hips", _sphere(0.25), Surf.BODY, under, Vector3(0, 0.02, 0), Vector3.ZERO, Vector3(1.1 * b, 0.78, 0.86 * b))
	# Cinturón con hebilla y gema de ki
	_part("hips", _torus(0.21, 0.26), Surf.METAL, accent, Vector3(0, 0.13, 0), Vector3.ZERO, Vector3(1.05 * b, 1.0, 0.82 * b))
	_part("hips", _box(Vector3(0.12, 0.1, 0.05)), Surf.METAL, accent.lightened(0.1), Vector3(0, 0.13, -0.225 * b))
	_part("hips", _sphere(0.032), Surf.GLOW, Color.WHITE, Vector3(0, 0.13, -0.255 * b), Vector3.ZERO, Vector3(1, 1, 0.5))
	if data.armored:
		# Escarcelas: placas que protegen los costados
		for side in [-1, 1]:
			_part("hips", _box(Vector3(0.2, 0.26, 0.06)), Surf.METAL, accent.darkened(0.15),
				Vector3(0.25 * b * side, -0.07, 0.0), Vector3(0, 0, -0.25 * side), Vector3(1.0, 1.0, 1.6 * b))

	for side in [-1, 1]:
		var s := "l" if side < 0 else "r"
		_add_bone("hip_" + s, "hips", Vector3(0.14 * b * side, -0.05, 0))
		_part("hip_" + s, _capsule(0.12, 0.52), Surf.BODY, under, Vector3(0, -0.23, 0), Vector3.ZERO, Vector3(b, 1, b))
		# Cuádriceps: el muslo se ensancha arriba y al frente
		_part("hip_" + s, _sphere(0.1), Surf.BODY, under, Vector3(0.01 * side, -0.17, -0.035), Vector3.ZERO, Vector3(b, 1.7, 0.95 * b))
		_add_bone("knee_" + s, "hip_" + s, Vector3(0, -THIGH, 0))
		_part("knee_" + s, _sphere(0.095), Surf.BODY, under, Vector3.ZERO, Vector3.ZERO, Vector3(b, 1, b))
		_part("knee_" + s, _capsule(0.09, 0.38), Surf.BODY, under, Vector3(0, -0.15, 0), Vector3.ZERO, Vector3(b, 1, b))
		# Gemelo: la pantorrilla tiene volumen detrás
		_part("knee_" + s, _sphere(0.078), Surf.BODY, under, Vector3(0, -0.1, 0.035), Vector3.ZERO, Vector3(b, 1.5, b))
		# Bota: caña, franja de color y rodillera si lleva armadura
		_part("knee_" + s, _cylinder(0.112, 0.24, 0.105), Surf.METAL, accent, Vector3(0, -0.3, 0), Vector3.ZERO, Vector3(b, 1, b))
		_part("knee_" + s, _torus(0.1, 0.13), Surf.BODY, outfit, Vector3(0, -0.19, 0), Vector3.ZERO, Vector3(b, 1, b))
		# Franja de energía en la bota (brilla con el ki del luchador)
		_part("knee_" + s, _torus(0.108, 0.118), Surf.GLOW, Color.WHITE, Vector3(0, -0.34, 0), Vector3.ZERO, Vector3(b, 1.4, b))
		if data.armored:
			_part("knee_" + s, _sphere(0.085), Surf.METAL, accent.lightened(0.08), Vector3(0, 0.01, -0.08 * b), Vector3.ZERO, Vector3(1.1 * b, 1.25, 0.6))
		_add_bone("ankle_" + s, "knee_" + s, Vector3(0, -SHIN, 0))
		_part("ankle_" + s, _sphere(0.1), Surf.METAL, accent, Vector3(0, -0.015, -0.075), Vector3.ZERO, Vector3(b, 0.55, 1.55))
		_part("ankle_" + s, _box(Vector3(0.17 * b, 0.035, 0.31)), Surf.BODY, Color(0.07, 0.06, 0.07), Vector3(0, -0.052, -0.055))


func _build_torso() -> void:
	var b := data.bulk
	var skin := data.skin_color
	var outfit := data.outfit_color
	var under := data.undersuit_color
	var accent := data.accent_color
	_add_bone("chest", "hips", Vector3(0, 0.2, 0))
	# Abdomen y pecho en forma de V
	_part("chest", _capsule(0.2, 0.42), Surf.BODY, under, Vector3(0, 0.08, 0), Vector3.ZERO, Vector3(b, 1.0, 0.8 * b))
	_part("chest", _cylinder(0.31, 0.46, 0.21), Surf.BODY, outfit, Vector3(0, 0.36, 0), Vector3.ZERO, Vector3(b, 1.0, 0.68 * b))
	_part("chest", _sphere(0.3), Surf.BODY, outfit, Vector3(0, 0.55, 0), Vector3.ZERO, Vector3(1.05 * b, 0.42, 0.7 * b))
	# Cuello: cilindro que se ensancha hacia los hombros, con nuez y trapecios
	_part("chest", _cylinder(0.078, 0.3, 0.12), Surf.BODY, skin, Vector3(0, 0.63, 0))
	_part("chest", _sphere(0.022), Surf.BODY, skin, Vector3(0, 0.66, -0.068), Vector3.ZERO, Vector3(0.8, 1.2, 0.8))
	for side in [-1, 1]:
		_part("chest", _capsule(0.065, 0.26), Surf.BODY, outfit, Vector3(0.13 * b * side, 0.58, 0.02), Vector3(0, 0, 1.15 * side), Vector3(1.0, 1.0, 0.9 * b))
	if data.armored:
		# Peto curvo con gema, placas del abdomen y gorjal
		_part("chest", _sphere(0.3), Surf.METAL, accent, Vector3(0, 0.4, -0.1 * b), Vector3.ZERO, Vector3(0.95 * b, 0.72, 0.55 * b))
		_part("chest", _sphere(0.22), Surf.METAL, accent.darkened(0.14), Vector3(0, 0.12, -0.06 * b), Vector3.ZERO, Vector3(0.85 * b, 0.6, 0.6 * b))
		_part("chest", _sphere(0.045), Surf.GLOW, Color.WHITE, Vector3(0, 0.44, -0.27 * b), Vector3.ZERO, Vector3(1, 1, 0.4))
		_part("chest", _torus(0.085, 0.14), Surf.METAL, accent.darkened(0.08), Vector3(0, 0.61, 0), Vector3.ZERO, Vector3(b, 1.3, b))
	else:
		# Camiseta en V bajo el abrigo abierto: pectorales marcados, solapas con
		# costura de energía y emblema de ki en el pecho
		_part("chest", _box(Vector3(0.2 * b, 0.38, 0.04)), Surf.BODY, under.lightened(0.06), Vector3(0, 0.36, -0.195 * b), Vector3(0.12, 0, 0))
		for side in [-1, 1]:
			_part("chest", _sphere(0.1), Surf.BODY, under.lightened(0.08), Vector3(0.075 * b * side, 0.43, -0.17 * b), Vector3.ZERO, Vector3(1.05 * b, 0.68, 0.5))
			_part("chest", _box(Vector3(0.05, 0.34, 0.03)), Surf.BODY, outfit.lightened(0.2),
				Vector3(0.085 * b * side, 0.38, -0.205 * b), Vector3(0.12, 0, -0.32 * side))
			_part("chest", _box(Vector3(0.012, 0.34, 0.012)), Surf.GLOW, Color.WHITE,
				Vector3(0.112 * b * side, 0.38, -0.222 * b), Vector3(0.12, 0, -0.32 * side))
		_part("chest", _box(Vector3(0.045, 0.045, 0.02)), Surf.GLOW, Color.WHITE, Vector3(0, 0.27, -0.222 * b), Vector3(0.12, 0, PI * 0.25))
		if data.cloth != 1:
			_part("chest", _torus(0.1, 0.16), Surf.BODY, outfit, Vector3(0, 0.54, 0), Vector3(0.15, 0, 0), Vector3(1.0, 1.5, 0.9))


func _build_head() -> void:
	var skin := data.skin_color
	_add_bone("head", "chest", Vector3(0, 0.73, 0))
	var shade := skin.darkened(0.12)
	var blush := skin.lerp(Color(0.85, 0.42, 0.38), 0.22)
	var lip := skin.lerp(Color(0.62, 0.26, 0.26), 0.45)
	# Cráneo ovalado (más alto que ancho) y nuca
	_part("head", _sphere(0.2), Surf.BODY, skin, Vector3(0, 0.185, 0.005), Vector3.ZERO, Vector3(0.9, 1.06, 0.98))
	# Mandíbula: ancha atrás (ángulos marcados) y que se estrecha hacia el mentón
	_part("head", _sphere(0.14), Surf.BODY, skin, Vector3(0, 0.085, -0.035), Vector3.ZERO, Vector3(0.94, 0.9, 0.98))
	for side in [-1, 1]:
		_part("head", _sphere(0.07), Surf.BODY, skin, Vector3(0.095 * side, 0.06, 0.02), Vector3.ZERO, Vector3(0.9, 1.0, 1.1))
	_part("head", _sphere(0.058), Surf.BODY, skin, Vector3(0, 0.005, -0.075), Vector3.ZERO, Vector3(1.05, 0.9, 0.9))
	# Pómulos (con un leve rubor) y arco de las cejas: dan relieve al rostro
	for side in [-1, 1]:
		_part("head", _sphere(0.05), Surf.FACE, blush, Vector3(0.088 * side, 0.125, -0.142), Vector3.ZERO, Vector3(1.05, 0.7, 0.8))
	_part("head", _capsule(0.03, 0.2), Surf.FACE, skin, Vector3(0, 0.218, -0.158), Vector3(0, 0, PI * 0.5), Vector3(1.0, 1.0, 0.75))
	# Orejas con pabellón interior
	for side in [-1, 1]:
		_part("head", _sphere(0.05), Surf.BODY, skin, Vector3(0.178 * side, 0.15, 0.01), Vector3(0, 0, 0.12 * side), Vector3(0.45, 1.1, 0.8))
		_part("head", _sphere(0.028), Surf.FACE, shade, Vector3(0.19 * side, 0.15, 0.0), Vector3.ZERO, Vector3(0.35, 1.0, 0.7))
	# Nariz: puente, punta y aletas
	_part("head", _capsule(0.014, 0.07), Surf.FACE, skin, Vector3(0, 0.15, -0.18), Vector3(-0.32, 0, 0), Vector3(0.85, 1.0, 0.8))
	_part("head", _sphere(0.02), Surf.FACE, skin, Vector3(0, 0.116, -0.2), Vector3.ZERO, Vector3(1.0, 0.85, 0.95))
	for side in [-1, 1]:
		_part("head", _sphere(0.014), Surf.FACE, shade, Vector3(0.018 * side, 0.11, -0.19), Vector3.ZERO, Vector3(1.0, 0.8, 0.9))
	# Labios (la boca oscura se abre entre ellos al gritar)
	_part("head", _capsule(0.011, 0.07), Surf.FACE, lip, Vector3(0, 0.07, -0.177), Vector3(0, 0, PI * 0.5), Vector3(1.0, 1.0, 0.8))
	_part("head", _capsule(0.013, 0.06), Surf.FACE, lip.lightened(0.05), Vector3(0, 0.044, -0.172), Vector3(0, 0, PI * 0.5), Vector3(1.0, 1.0, 0.8))

	# Ojos almendrados con párpado superior: un solo hueso para parpadear (se aplasta)
	var dark := Color(0.07, 0.05, 0.08)
	var white := Color(0.96, 0.95, 0.94)
	_add_bone("eyes", "head", Vector3(0, 0.168, -0.172))
	for side in [-1, 1]:
		var e := Vector3(0.07 * side, 0, 0)
		_part("eyes", _sphere(0.042), Surf.FACE, white, e, Vector3(0, 0, 0.08 * side), Vector3(1.15, 0.82, 0.42))
		_part("eyes", _sphere(0.025), Surf.IRIS, Color.WHITE, e + Vector3(-0.004 * side, -0.002, -0.013), Vector3.ZERO, Vector3(1.0, 1.0, 0.45))
		_part("eyes", _sphere(0.012), Surf.FACE, dark, e + Vector3(-0.004 * side, -0.002, -0.022), Vector3.ZERO, Vector3(1.0, 1.0, 0.4))
		_part("eyes", _sphere(0.006), Surf.FACE, white, e + Vector3(0.006 * side, 0.01, -0.026))
		# Párpado superior (piel) y línea de pestañas: al parpadear queda el ojo cerrado
		_part("eyes", _sphere(0.046), Surf.BODY, skin.darkened(0.04), e + Vector3(0, 0.02, 0.004), Vector3(0, 0, 0.08 * side), Vector3(1.12, 0.45, 0.5))
		_part("eyes", _box(Vector3(0.095, 0.012, 0.016)), Surf.FACE, dark, e + Vector3(0.002 * side, 0.03, -0.017), Vector3(0, 0, -0.12 * side))
	# Cejas (cambian con el gesto) y boca (se abre al gritar)
	for side in [-1, 1]:
		var s := "l" if side < 0 else "r"
		_add_bone("brow_" + s, "head", Vector3(0.072 * side, 0.226, -0.183))
		_part("brow_" + s, _box(Vector3(0.085, 0.017, 0.02)), Surf.FACE, data.hair_color.darkened(0.35), Vector3.ZERO, Vector3(0, 0, -0.22 * side))
	_add_bone("mouth", "head", Vector3(0, 0.057, -0.168))
	_part("mouth", _sphere(0.032), Surf.FACE, Color(0.3, 0.05, 0.07), Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 0.7, 0.35))
	# Dientes: se ven al abrir la boca
	_part("mouth", _box(Vector3(0.04, 0.008, 0.01)), Surf.FACE, Color(0.95, 0.93, 0.88), Vector3(0, 0.012, -0.01))

	var root := Vector3(0, 0.21, 0)
	match data.hair_style:
		0: _hair_crest(root)
		1: _hair_braid(root)
		_: _hair_topknot(root)


func _build_arms() -> void:
	var b := data.bulk
	var skin := data.skin_color
	var outfit := data.outfit_color
	var accent := data.accent_color
	var glove := outfit.darkened(0.15) if data.armored else skin
	var wrap := Color(0.93, 0.9, 0.84)
	for side in [-1, 1]:
		var s := "l" if side < 0 else "r"
		var shoulder := "shoulder_" + s
		_add_bone(shoulder, "chest", Vector3(0.355 * b * side, 0.485, 0))
		_part(shoulder, _sphere(0.11), Surf.BODY, outfit, Vector3(0, 0.02, 0), Vector3.ZERO, Vector3(1.0 * b, 0.8, 1.0 * b))
		var arm_color := outfit if data.armored else skin
		_part(shoulder, _capsule(0.075, 0.38), Surf.BODY, arm_color, Vector3(0, -0.17, 0), Vector3.ZERO, Vector3(b, 1, b))
		# Bíceps al frente y tríceps detrás: el brazo deja de ser un tubo
		_part(shoulder, _sphere(0.068), Surf.BODY, arm_color, Vector3(0, -0.16, -0.03), Vector3.ZERO, Vector3(b, 1.55, b))
		_part(shoulder, _sphere(0.06), Surf.BODY, arm_color, Vector3(0, -0.13, 0.03), Vector3.ZERO, Vector3(b, 1.6, b))
		if data.armored:
			# Hombrera de dos capas
			_part(shoulder, _sphere(0.17), Surf.METAL, accent, Vector3(0.05 * side, 0.03, 0), Vector3(0, 0, -0.3 * side), Vector3(1.15 * b, 0.65, 1.1 * b))
			_part(shoulder, _sphere(0.15), Surf.BODY, outfit.darkened(0.25), Vector3(0.07 * side, -0.03, 0), Vector3(0, 0, -0.3 * side), Vector3(1.2 * b, 0.5, 1.15 * b))
		else:
			_part(shoulder, _sphere(0.13), Surf.BODY, outfit, Vector3(0.02 * side, 0, 0), Vector3.ZERO, Vector3(1.1 * b, 0.8, 1.05 * b))

		var elbow := "elbow_" + s
		_add_bone(elbow, shoulder, Vector3(0, -0.34, 0))
		_part(elbow, _sphere(0.07), Surf.BODY, outfit if data.armored else skin, Vector3.ZERO, Vector3.ZERO, Vector3(b, 1, b))
		# Antebrazo más fino y que se estrecha hacia la muñeca
		_part(elbow, _capsule(0.056, 0.33), Surf.BODY, arm_color, Vector3(0, -0.14, 0), Vector3.ZERO, Vector3(b, 1, 0.95 * b))
		_part(elbow, _sphere(0.064), Surf.BODY, arm_color, Vector3(0, -0.07, -0.008), Vector3.ZERO, Vector3(b, 1.45, b))
		if data.armored:
			_part(elbow, _cylinder(0.08, 0.2, 0.072), Surf.METAL, accent, Vector3(0, -0.2, 0), Vector3.ZERO, Vector3(b, 1, b))
		else:
			_part(elbow, _cylinder(0.072, 0.1, 0.068), Surf.METAL, accent, Vector3(0, -0.26, 0), Vector3.ZERO, Vector3(b, 1, b))
		_part(elbow, _torus(0.062, 0.076), Surf.GLOW, Color.WHITE, Vector3(0, -0.3, 0), Vector3.ZERO, Vector3(b, 1, b))

		# Mano: dos huesos en el mismo sitio (puño y palma); se ve solo uno.
		var hand := "hand_" + s
		_add_bone(hand, elbow, Vector3(0, -0.3, 0))
		_add_bone("fist_" + s, hand, Vector3.ZERO)
		_add_bone("palm_" + s, hand, Vector3.ZERO)
		var fist := "fist_" + s
		_part(fist, _sphere(0.068), Surf.BODY, glove, Vector3(0, -0.062, -0.005), Vector3.ZERO, Vector3(0.9 * b, 0.95, 0.85))
		# Dedos doblados con cuatro nudillos al frente y pulgar cruzado
		_part(fist, _box(Vector3(0.09 * b, 0.04, 0.045)), Surf.BODY, glove, Vector3(0, -0.07, -0.042))
		for k in 4:
			_part(fist, _sphere(0.016), Surf.BODY, glove, Vector3((-0.033 + k * 0.022) * b, -0.088, -0.058), Vector3.ZERO, Vector3(1.0, 0.9, 1.0))
		_part(fist, _capsule(0.016, 0.06), Surf.BODY, glove, Vector3(-0.022 * side * b, -0.05, -0.068), Vector3(0, 0, 1.3 * side))
		if data.armored:
			_part(fist, _box(Vector3(0.1 * b, 0.045, 0.055)), Surf.METAL, accent, Vector3(0, -0.1, -0.06))
		else:
			_part(fist, _torus(0.05, 0.066), Surf.BODY, wrap, Vector3(0, -0.02, 0), Vector3.ZERO, Vector3(b, 1.3, b))
		var palm := "palm_" + s
		_part(palm, _sphere(0.058), Surf.BODY, glove, Vector3(0, -0.058, 0), Vector3.ZERO, Vector3(1.0 * b, 1.0, 0.52))
		# Cuatro dedos (el medio más largo) y pulgar separado
		var finger_len: Array[float] = [0.075, 0.088, 0.083, 0.066]
		for k in 4:
			var fx := (-0.033 + k * 0.022) * b
			_part(palm, _capsule(0.0125, finger_len[k]), Surf.BODY, glove, Vector3(fx, -0.1 - finger_len[k] * 0.5, 0),
				Vector3(0, 0, (k - 1.5) * 0.06 * side), Vector3(1.0, 1.0, 0.85))
		_part(palm, _capsule(0.021, 0.085), Surf.BODY, glove, Vector3(-0.055 * side * b, -0.058, -0.02), Vector3(0, 0, 0.7 * side))


## Telas con física: bufanda o capa, y faldones si lleva abrigo.
func _build_cloth() -> void:
	var b := data.bulk
	match data.cloth:
		1:  # Bufanda: vuelta al cuello y dos colas
			_part("chest", _torus(0.085, 0.15), Surf.BODY, data.cloth_color, Vector3(0, 0.63, 0), Vector3(0.12, 0, 0), Vector3(1.05 * b, 1.7, b))
			_part("chest", _sphere(0.06), Surf.BODY, data.cloth_color.darkened(0.1), Vector3(0.05, 0.6, 0.16 * b))
			for side in [-1, 1]:
				var c := _chain("scarf_" + ("l" if side < 0 else "r"), "chest", Vector3(0.05 * side + 0.03, 0.6, 0.16 * b),
					5, 0.15, 0.1, 0.085, 0.022, data.cloth_color)
				c.drag = 1.5
				c.flutter = 0.35
				c.stiffness = 70.0
				c.min_pitch = -2.9
				c.max_pitch = -0.2
				c.phase = side * 1.3
		2:  # Capa con broches en los hombros
			for side in [-1, 1]:
				_part("chest", _sphere(0.045), Surf.METAL, data.accent_color, Vector3(0.2 * b * side, 0.58, -0.13 * b))
			_part("chest", _capsule(0.05, 0.64 * b), Surf.BODY, data.cloth_color, Vector3(0, 0.575, 0.18 * b), Vector3(0, 0, PI * 0.5))
			var cape := _chain("cape", "chest", Vector3(0, 0.57, 0.21 * b), 5, 0.25, 0.56 * b, 0.86 * b, 0.03, data.cloth_color, 0.13 * b)
			cape.drag = 0.8
			cape.flutter = 0.12
			cape.stiffness = 90.0
			cape.min_pitch = -2.4
			cape.max_pitch = -0.22
	if not data.armored:
		for side in [-1, 1]:
			var tail := _chain("coat_" + ("l" if side < 0 else "r"), "hips", Vector3(0.12 * b * side, 0.1, 0.17 * b),
				3, 0.2, 0.2 * b, 0.25 * b, 0.03, data.outfit_color)
			tail.drag = 0.6
			tail.flutter = 0.1
			tail.stiffness = 120.0
			tail.min_pitch = -1.9
			tail.max_pitch = -0.25
			tail.phase = side * 0.7


# --- Pelo (diseños originales) ------------------------------------------------

func _hair_crest(root: Vector3) -> void:
	_part("head", _sphere(0.222), Surf.HAIR, Color.WHITE, root + Vector3(0, 0.04, 0.035), Vector3.ZERO, Vector3(1.03, 0.8, 1.0))
	_lock("lock_top", root, 1.0)
	for i in 7:
		var t := (i - 3) / 3.0
		_spike("lock_top", Vector3(t * 0.13, 0.06, 0.03 + absf(t) * 0.04), Vector3(35 + absf(t) * 15, 0, -t * 40), 0.36 - absf(t) * 0.08, 0.08)
	_lock("lock_back", root, 1.4)
	for i in 3:
		var t := float(i - 1)
		_spike("lock_back", Vector3(t * 0.1, -0.04, 0.17), Vector3(115, 0, -t * 20), 0.24, 0.07)
	# Mechones sobre la frente
	_lock("lock_front", root + Vector3(0, 0, -0.12), -0.7)
	for i in 4:
		var t := (i - 1.5) / 1.5
		_spike("lock_front", Vector3(t * 0.1, 0.02, -0.04), Vector3(-160 + absf(t) * 10, 0, t * 25), 0.15 - absf(t) * 0.03, 0.045)


func _hair_braid(root: Vector3) -> void:
	_part("head", _sphere(0.222), Surf.HAIR, Color.WHITE, root + Vector3(0, 0.03, 0.035), Vector3.ZERO, Vector3(1.04, 0.82, 1.02))
	_lock("lock_front", root + Vector3(0, 0, -0.12), -0.7)
	# Flequillo de lado: mechones cortos que no tapan los ojos
	for i in 4:
		_spike("lock_front", Vector3(-0.11 + i * 0.055, 0.03, -0.035), Vector3(-163, 0, 38), 0.12 - i * 0.012, 0.05)
	# Cuernos de cristal
	for side in [-1, 1]:
		var xf := Transform3D(Basis.from_euler(Vector3(deg_to_rad(30), 0, deg_to_rad(-28 * side))), root + Vector3(0.13 * side, 0.04, -0.03))
		_part_xf("head", _cone(0.045, 0.3), Surf.METAL, data.accent_color, xf * Transform3D(Basis(), Vector3(0, 0.15, 0)))
	# Trenza larga con anillos de metal (cuelga y se balancea)
	var braid := _chain("braid", "head", root + Vector3(0, -0.04, 0.18), 5, 0.13, 0.0, 0.0, 0.0, Color.WHITE)
	braid.drag = 0.7
	braid.flutter = 0.06
	braid.stiffness = 150.0
	braid.min_pitch = -2.4
	braid.max_pitch = -0.35
	for i in 5:
		var bone := "braid%d" % i
		_part(bone, _sphere(0.085 - i * 0.008), Surf.HAIR, Color.WHITE, Vector3(0, -0.065, 0), Vector3.ZERO, Vector3(1, 1.35, 1))
		if i % 2 == 1:
			_part(bone, _torus(0.06 - i * 0.006, 0.08 - i * 0.006), Surf.METAL, data.accent_color, Vector3(0, -0.12, 0))


func _hair_topknot(root: Vector3) -> void:
	_part("head", _sphere(0.212), Surf.BODY, data.skin_color, root + Vector3(0, -0.04, 0))
	_lock("lock_top", root + Vector3(0, 0.17, 0.05), 1.2)
	_part("lock_top", _cylinder(0.05, 0.08), Surf.HAIR, Color.WHITE, Vector3(0, 0.0, 0))
	_spike("lock_top", Vector3(0, 0.02, 0), Vector3(15, 0, 0), 0.24, 0.07)
	_part("lock_top", _sphere(0.08), Surf.HAIR, Color.WHITE, Vector3(0, 0.04, 0))
	# Barba y patillas
	var beard := Transform3D(Basis.from_euler(Vector3(deg_to_rad(160), 0, 0)), root + Vector3(0, -0.35, -0.12))
	_part_xf("head", _cone(0.06, 0.16), Surf.HAIR, Color.WHITE, beard * Transform3D(Basis(), Vector3(0, 0.08, 0)))
	for side in [-1, 1]:
		_part("head", _sphere(0.07), Surf.HAIR, Color.WHITE, root + Vector3(0.18 * side, -0.07, 0.06), Vector3.ZERO, Vector3(0.6, 1.0, 1.2))


func _lock(bone_name: String, pos: Vector3, weight: float) -> void:
	_add_bone(bone_name, "head", pos)
	var lock := Lock.new()
	lock.bone = _bone[bone_name]
	lock.weight = weight
	_locks.append(lock)


## Púa de pelo: cono girado sobre su base (`rot_deg` en grados, como rotation_degrees).
func _spike(bone_name: String, pos: Vector3, rot_deg: Vector3, length: float, radius: float) -> void:
	var pivot := Transform3D(Basis.from_euler(rot_deg * (PI / 180.0)), pos)
	_part_xf(bone_name, _cone(radius, length), Surf.HAIR, Color.WHITE, pivot * Transform3D(Basis(), Vector3(0, length * 0.5, 0)))


## Cadena de huesos que cuelga de `attach`. Si `width` > 0 arma una tira de tela
## (piel suave: se dobla sin huecos entre tramos).
func _chain(chain_name: String, attach: String, pos: Vector3, segments: int, seg_len: float,
		width_top: float, width_bottom: float, thickness: float, color: Color, curve := 0.0) -> Chain:
	var chain := Chain.new()
	chain.attach = _bone[attach]
	var parent := attach
	var names: Array[String] = []
	for i in segments:
		var bone_name := "%s%d" % [chain_name, i]
		_add_bone(bone_name, parent, pos if i == 0 else Vector3(0, -seg_len, 0))
		chain.bones.append(_bone[bone_name])
		names.append(bone_name)
		parent = bone_name
	chain.pitch.resize(segments)
	chain.roll.resize(segments)
	chain.pitch_v.resize(segments)
	chain.roll_v.resize(segments)
	if width_top > 0.0:
		_cloth_strip(names, seg_len, width_top, width_bottom, thickness, color, curve)
	_chains.append(chain)
	return chain


func _cloth_strip(names: Array[String], seg_len: float, width_top: float, width_bottom: float, thickness: float,
		color: Color, curve := 0.0) -> void:
	if not _recording:
		return
	var g := _geo[Surf.BODY]
	var top: Vector3 = _rest[names[0]]
	var segments := names.size()
	var rows := segments * 2
	var across := 5 if curve > 0.0 else 2
	var v := g.v
	var n := g.n
	var c := g.c
	var bones := g.b
	var weights := g.w
	var idx := g.i
	# Cara interior (-1) y exterior (+1); con `curve` los bordes se curvan hacia delante
	# (la capa abraza la espalda). Después, los dos cantos.
	for face in [-1.0, 1.0, -2.0, 2.0]:
		var base := v.size()
		var edge := absf(face) > 1.5
		var count := 2 if edge else across
		for r in rows + 1:
			var width := lerpf(width_top, width_bottom, float(r) / rows)
			var half := width * 0.5
			var y := top.y - r * seg_len * 0.5
			var seg := mini(r / 2, segments - 1)
			var a: int = _bone[names[seg]]
			var a_w := 1.0
			var b_bone := 0
			if r % 2 == 0 and r > 0 and r < rows:
				b_bone = _bone[names[seg - 1]]
				a_w = 0.5
			for k in count:
				var u: float = signf(face) if edge else -1.0 + 2.0 * k / (count - 1)
				var depth: float = (-1.0 + 2.0 * k) if edge else signf(face)
				var pos := Vector3(top.x + u * half, y, top.z - curve * u * u + depth * thickness * 0.5)
				var normal := Vector3(signf(face), 0, 0) if edge else (Vector3(2.0 * curve * u / maxf(half, 0.001), 0, 1).normalized() * signf(face))
				v.append(pos)
				n.append(normal)
				c.append(color)
				bones.append(a)
				bones.append(b_bone)
				bones.append(0)
				bones.append(0)
				weights.append(a_w)
				weights.append(1.0 - a_w)
				weights.append(0.0)
				weights.append(0.0)
		var facing := Vector3(signf(face), 0, 0) if edge else Vector3(0, 0, signf(face))
		for r in rows:
			for k in count - 1:
				var q := base + r * count + k
				_tri(v, idx, q, q + 1, q + count, facing)
				_tri(v, idx, q + 1, q + count + 1, q + count, facing)
	g.v = v
	g.n = n
	g.c = c
	g.b = bones
	g.w = weights
	g.i = idx

## Añade un triángulo con el orden de vértices que Godot considera cara frontal.
func _tri(v: PackedVector3Array, idx: PackedInt32Array, a: int, b: int, c: int, normal: Vector3) -> void:
	var facing := (v[b] - v[a]).cross(v[c] - v[a]).dot(normal)
	idx.append(a)
	if facing * _winding_sign() >= 0.0:
		idx.append(b)
		idx.append(c)
	else:
		idx.append(c)
		idx.append(b)


static func _winding_sign() -> float:
	if _winding == 0.0:
		var shape := _sphere(0.25)
		var v: PackedVector3Array = shape[0]
		var n: PackedVector3Array = shape[1]
		var idx: PackedInt32Array = shape[2]
		for t in range(0, idx.size(), 3):
			var cross := (v[idx[t + 1]] - v[idx[t]]).cross(v[idx[t + 2]] - v[idx[t]])
			if cross.length() > 0.0001:
				_winding = signf(cross.dot(n[idx[t]]))
				break
	return _winding


func _add_bone(bone_name: String, parent: String, offset: Vector3) -> void:
	var index := _skeleton.get_bone_count()
	_skeleton.add_bone(bone_name)
	if not parent.is_empty():
		_skeleton.set_bone_parent(index, _bone[parent])
	_skeleton.set_bone_rest(index, Transform3D(Basis(), offset))
	_bone[bone_name] = index
	_rest[bone_name] = offset if parent.is_empty() else (_rest[parent] as Vector3) + offset


func _part(bone_name: String, shape: Array, surf: int, color: Color, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> void:
	_part_xf(bone_name, shape, surf, color, Transform3D(Basis.from_euler(rot) * Basis.from_scale(scl), pos))


## Copia una forma a la malla, colocada respecto a su hueso y pegada a él (piel rígida).
func _part_xf(bone_name: String, shape: Array, surf: int, color: Color, xf: Transform3D) -> void:
	if not _recording:
		return
	var g := _geo[surf]
	var full := Transform3D(Basis(), _rest[bone_name]) * xf
	var normal_basis := full.basis.inverse().transposed()
	var src_v: PackedVector3Array = shape[0]
	var src_n: PackedVector3Array = shape[1]
	var src_i: PackedInt32Array = shape[2]
	var bone: int = _bone[bone_name]
	var v := g.v
	var n := g.n
	var c := g.c
	var bones := g.b
	var weights := g.w
	var idx := g.i
	var base := v.size()
	for k in src_v.size():
		v.append(full * src_v[k])
		n.append((normal_basis * src_n[k]).normalized())
		c.append(color)
		bones.append(bone)
		bones.append(0)
		bones.append(0)
		bones.append(0)
		weights.append(1.0)
		weights.append(0.0)
		weights.append(0.0)
		weights.append(0.0)
	for k in src_i:
		idx.append(base + k)
	g.v = v
	g.n = n
	g.c = c
	g.b = bones
	g.w = weights
	g.i = idx


func _commit_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for s in Surf.size():
		var g := _geo[s]
		if g.v.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g.v
		arrays[Mesh.ARRAY_NORMAL] = g.n
		arrays[Mesh.ARRAY_COLOR] = g.c
		arrays[Mesh.ARRAY_BONES] = g.b
		arrays[Mesh.ARRAY_WEIGHTS] = g.w
		arrays[Mesh.ARRAY_INDEX] = g.i
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_name(mesh.get_surface_count() - 1, str(s))
	# La pose cambia mucho la silueta (tumbado, patadas): caja amplia para no recortarlo.
	mesh.custom_aabb = AABB(Vector3(-2.2, -0.8, -2.2), Vector3(4.4, 4.2, 4.4))
	return mesh


# --- Materiales ---------------------------------------------------------------

func _make_materials() -> void:
	_materials.clear()
	_materials.resize(Surf.size())
	_materials[Surf.BODY] = _toon(0.72, 0.0, true, true)
	# Armadura/metal más reflectante: capta el cielo y la luz nueva del entorno.
	_materials[Surf.METAL] = _toon(0.24, 0.6, true, true)
	_hair_material = _toon(0.78, 0.0, true, false)
	_hair_material.albedo_color = data.hair_color
	# Pelo con brillo anime: algo más liso y con un filo de luz suave en el borde
	# (sin pasarse, para que el pelo claro no se queme con el bloom).
	_hair_material.roughness = 0.62
	_hair_material.rim = 0.42
	_hair_material.rim_tint = 0.55
	_materials[Surf.HAIR] = _hair_material
	_materials[Surf.FACE] = _toon(0.45, 0.0, false, true)
	_eye_material = StandardMaterial3D.new()
	_eye_material.albedo_color = data.eye_color
	_eye_material.roughness = 0.08  # ojos más vivos, con un reflejo nítido
	_eye_material.emission_enabled = true
	_eye_material.emission = data.eye_color
	_eye_material.emission_energy_multiplier = 0.65
	_materials[Surf.IRIS] = _eye_material
	var energy := StandardMaterial3D.new()
	energy.albedo_color = data.ki_color.lightened(0.3)
	energy.emission_enabled = true
	energy.emission = data.ki_color.lightened(0.2)
	energy.emission_energy_multiplier = 2.6
	energy.roughness = 0.3
	_materials[Surf.GLOW] = energy


## Sombreado tipo anime (toon) con colores por vértice y, si se pide, contorno negro.
## La emisión queda activada (en negro) para el destello de los golpes sin recompilar.
func _toon(roughness: float, metallic: float, outlined: bool, vertex_colors: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = vertex_colors
	mat.vertex_color_is_srgb = true
	mat.roughness = roughness
	mat.metallic = metallic
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	mat.rim_enabled = true
	# Filo de luz anime sutil que toma el color del personaje (no un borde blanco,
	# que hacía ver la piel pálida).
	mat.rim = 0.4
	mat.rim_tint = 0.7
	mat.emission_enabled = true
	mat.emission = Color.BLACK
	if outlined:
		mat.next_pass = _outline()
	return mat


## Contorno: la misma malla un poco inflada, de un solo color y vista por dentro.
static func _outline() -> StandardMaterial3D:
	if _outline_material == null:
		_outline_material = StandardMaterial3D.new()
		_outline_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_outline_material.albedo_color = OUTLINE_COLOR
		_outline_material.cull_mode = BaseMaterial3D.CULL_FRONT
		_outline_material.grow = true
		_outline_material.grow_amount = OUTLINE_WIDTH
	return _outline_material


# --- Aura y efectos del cuerpo ------------------------------------------------

func _build_effects() -> void:
	var gradient := Gradient.new()
	# Premultiplicado: en modo aditivo el borde debe apagarse a negro (el alfa no cuenta).
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(0, 0, 0, 0))
	var flame := GradientTexture2D.new()
	flame.gradient = gradient
	flame.fill = GradientTexture2D.FILL_RADIAL
	flame.fill_from = Vector2(0.5, 0.6)
	flame.fill_to = Vector2(0.5, 0.0)
	flame.width = 64
	flame.height = 96

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = flame

	var quad := QuadMesh.new()
	quad.size = Vector2(0.7, 1.3)
	quad.material = mat
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.3))
	grow.add_point(Vector2(0.3, 1.0))
	grow.add_point(Vector2(1.0, 0.0))
	var fade := Gradient.new()
	fade.set_color(0, Color(0.6, 0.6, 0.6, 0.6))
	fade.set_color(1, Color(0, 0, 0, 0))

	_aura = CPUParticles3D.new()
	_aura.emitting = false
	_aura.amount = 56
	_aura.lifetime = 0.55
	_aura.position = Vector3(0, 1.0, 0)
	_aura.mesh = quad
	_aura.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_aura.emission_sphere_radius = 0.55
	_aura.direction = Vector3.UP
	_aura.spread = 20.0
	_aura.gravity = Vector3(0, 6, 0)
	_aura.initial_velocity_min = 0.8
	_aura.initial_velocity_max = 2.5
	_aura.scale_amount_min = 0.6
	_aura.scale_amount_max = 1.3
	_aura.scale_amount_curve = grow
	_aura.color = data.aura_color
	_aura.color_ramp = fade
	_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_aura)

	# Chispas: puntos brillantes que suben rápido entre las llamas.
	var dot := QuadMesh.new()
	dot.size = Vector2(0.09, 0.09)
	dot.material = mat.duplicate()
	_sparks = CPUParticles3D.new()
	_sparks.emitting = false
	_sparks.amount = 24
	_sparks.lifetime = 0.7
	_sparks.position = Vector3(0, 0.9, 0)
	_sparks.mesh = dot
	_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_sparks.emission_sphere_radius = 0.7
	_sparks.direction = Vector3.UP
	_sparks.spread = 12.0
	_sparks.gravity = Vector3(0, 9, 0)
	_sparks.initial_velocity_min = 1.5
	_sparks.initial_velocity_max = 4.0
	_sparks.scale_amount_min = 0.5
	_sparks.scale_amount_max = 1.4
	_sparks.color = data.aura_color.lightened(0.5)
	_sparks.color_ramp = fade
	_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sparks)

	_aura_light = OmniLight3D.new()
	_aura_light.position = Vector3(0, 1.1, 0)
	_aura_light.omni_range = 7.0
	_aura_light.light_energy = 0.0
	_aura_light.light_color = data.aura_color
	add_child(_aura_light)

	# Esfera de energía entre las manos al cargar el rayo.
	_orb = MeshInstance3D.new()
	_orb.mesh = Effects.sphere_mesh(0.5, 16)
	_orb.material_override = Effects.glow_material(data.ki_color.lightened(0.2), 5.0, 0.95)
	_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_orb.visible = false
	_orb.top_level = true
	add_child(_orb)

	# Brillo en el suelo bajo el luchador al cargar ki o transformarse.
	var ring := Gradient.new()
	ring.offsets = PackedFloat32Array([0.0, 0.55, 0.8, 1.0])
	ring.colors = PackedColorArray([Color(0.35, 0.35, 0.35), Color(0.6, 0.6, 0.6), Color(1, 1, 1), Color(0, 0, 0)])
	var ring_tex := GradientTexture2D.new()
	ring_tex.gradient = ring
	ring_tex.fill = GradientTexture2D.FILL_RADIAL
	ring_tex.fill_from = Vector2(0.5, 0.5)
	ring_tex.fill_to = Vector2(1.0, 0.5)
	ring_tex.width = 128
	ring_tex.height = 128
	_glow_material = StandardMaterial3D.new()
	_glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow_material.albedo_texture = ring_tex
	_glow_material.albedo_color = Color.BLACK
	var plane := PlaneMesh.new()
	plane.size = Vector2(4.2, 4.2)
	_ground_glow = MeshInstance3D.new()
	_ground_glow.mesh = plane
	_ground_glow.material_override = _glow_material
	_ground_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground_glow.top_level = true
	_ground_glow.visible = false
	add_child(_ground_glow)

	# Piedritas que se elevan del suelo al cargar (el poder levanta el escenario).
	var pebble := SphereMesh.new()  # pocas caras: parece una roca tallada
	pebble.radius = 0.1
	pebble.height = 0.15
	pebble.radial_segments = 5
	pebble.rings = 2
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.5, 0.46, 0.43)
	stone.roughness = 1.0
	pebble.material = stone
	_debris = CPUParticles3D.new()
	_debris.emitting = false
	_debris.amount = 16
	_debris.lifetime = 1.8
	_debris.local_coords = false
	_debris.mesh = pebble
	_debris.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_debris.emission_ring_axis = Vector3.UP
	_debris.emission_ring_radius = 1.9
	_debris.emission_ring_inner_radius = 0.9
	_debris.emission_ring_height = 0.05
	_debris.position = Vector3(0, 0.05, 0)
	_debris.direction = Vector3.UP
	_debris.spread = 12.0
	_debris.gravity = Vector3(0, 1.6, 0)
	_debris.initial_velocity_min = 0.4
	_debris.initial_velocity_max = 1.4
	_debris.angular_velocity_min = -160.0
	_debris.angular_velocity_max = 160.0
	_debris.particle_flag_rotate_y = true
	_debris.scale_amount_min = 0.5
	_debris.scale_amount_max = 1.5
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 0.0))
	shrink.add_point(Vector2(0.12, 1.0))
	shrink.add_point(Vector2(0.85, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	_debris.scale_amount_curve = shrink
	add_child(_debris)

	# Estela del dash: chispas de aura que quedan atrás en el aire.
	var streak := QuadMesh.new()
	streak.size = Vector2(0.9, 0.9)
	streak.material = mat
	_trail = CPUParticles3D.new()
	_trail.emitting = false
	_trail.amount = 28
	_trail.lifetime = 0.3
	_trail.local_coords = false
	_trail.mesh = streak
	_trail.position = Vector3(0, 1.1, 0)
	_trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_trail.emission_sphere_radius = 0.45
	_trail.gravity = Vector3.ZERO
	_trail.initial_velocity_max = 0.3
	_trail.scale_amount_curve = grow
	_trail.color = data.aura_color * 0.7
	_trail.color_ramp = fade
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trail)

	# Polvo que levanta al volar rasante.
	_skim = Effects.dust_emitter()
	_skim.top_level = true
	add_child(_skim)


## Aura suave y constante para los menús (la de combate es más fuerte).
func set_preview_aura(on: bool) -> void:
	_aura.amount = 20
	_aura.color = data.aura_color * 0.4  # aditivo: más tenue = más oscuro
	_aura.emitting = on
	_sparks.amount = 10
	_sparks.emitting = on
	_aura_light.omni_range = 3.0
	_aura_light.light_energy = 0.45 if on else 0.0


## Capas de render extra (los menús añaden una luz de contorno solo para el luchador).
func set_light_layer(mask: int) -> void:
	for node in find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).layers |= mask


func set_transformed(active: bool) -> void:
	_transformed = active
	var hair_color := data.hair_transformed_color if active else data.hair_color
	_hair_material.albedo_color = hair_color
	_hair_material.emission = hair_color * 1.2 if active else Color.BLACK
	var eye_color := data.eye_transformed_color if active else data.eye_color
	_eye_material.albedo_color = eye_color
	_eye_material.emission = eye_color
	_eye_material.emission_energy_multiplier = 2.5 if active else 0.5


## Menús: reacción al hacerle clic (pose de victoria, estallido de aura y destello).
## Devuelve false si ya estaba reaccionando.
func preview_react() -> bool:
	if _cheer > 0.0:
		return false
	_cheer = 2.4
	_cheer_count += 1
	_flash = 0.8
	_flash_color = data.aura_color
	_kick("chest", Vector3(-8.0, 0, 0))
	_kick("head", Vector3(-6.0, 0, 0))
	for lock in _locks:
		lock.vel += Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))
	if _aura:
		var burst := _aura.duplicate() as CPUParticles3D
		burst.one_shot = true
		burst.amount = 40
		burst.color = data.aura_color * 0.6
		burst.emitting = true
		add_child(burst)
		get_tree().create_timer(2.0).timeout.connect(burst.queue_free)
	return true


## Reacción visual a un golpe: destello, sacudida y cambio de gesto de dolor.
func react(blocked: bool, launched: bool) -> void:
	if blocked:
		_flash = 0.55
		_flash_color = Color(0.45, 0.75, 1.0)
		_kick("chest", Vector3(5.0, 0, 0))
		_kick("shoulder_l", Vector3(-5.0, 0, 0))
		_kick("shoulder_r", Vector3(-5.0, 0, 0))
		return
	_flash = 1.0
	_flash_color = Color(1.0, 0.92, 0.8)
	_hit_variant = (_hit_variant + 1 + randi() % 2) % 3
	_kick("head", Vector3(14.0, randf_range(-5, 5), randf_range(-6, 6)))
	_kick("chest", Vector3(9.0 if not launched else 14.0, 0, randf_range(-3, 3)))
	_root_v.x += 2.5
	for lock in _locks:
		lock.vel += Vector3(randf_range(-9, 9), 0, randf_range(-9, 9))


func _kick(joint: String, impulse: Vector3) -> void:
	var i := LIMBS.find(joint)
	if i >= 0:
		_jv[i] += impulse


# --- Animación ----------------------------------------------------------------

func animate(delta: float, f: Fighter) -> void:
	_time += delta
	var grounded := not f.flying and (f.is_on_floor() or f.global_position.y < 0.06)
	var local_v := f.global_basis.inverse() * f.velocity
	_track_landing(f, grounded)

	var pose := _pose_for(f, local_v, grounded, delta)
	var look := 0.0
	if f.opponent != null and f.state != Fighter.State.KO and showcase.is_empty():
		var to := f.opponent.get_chest_position() - f.get_chest_position()
		look = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.9, 0.9)
	if f.state != Fighter.State.KO:
		_finalize(pose, grounded, look)
	if f.blast_hand != _last_blast_hand:
		_last_blast_hand = f.blast_hand
		_kick("shoulder_" + ("r" if f.blast_hand == 0 else "l"), Vector3(-9.0, 0, 0))
	_integrate(pose, delta)
	_write_bones(pose, delta)
	_update_secondary(f.velocity, delta)
	_update_effects(f, grounded, delta)
	_update_footsteps(f, local_v, grounded, delta)


var _slow_secondary := Platform.is_mobile()  # pelo y telas a 30 Hz en el teléfono
var _secondary_acc := 0.0


## Para los menús: flota en guardia, sigue el cursor con la mirada y, de vez en
## cuando, saluda con una reverencia. Al hacerle clic, responde con su pose de poder.
func animate_preview(delta: float) -> void:
	_time += delta
	_preview_time += delta
	_look = _look.lerp(look_target.clamp(Vector2(-1, -1), Vector2(1, 1)), minf(1.0, delta * 5.0))
	var pose := _base()
	_pose_hover(pose)
	if _cheer > 0.0:
		_cheer -= delta
		_pose_victory(pose, false)
		pose.brow = 0.6
		pose.mouth = 0.55 + 0.25 * absf(sin(_time * 4.0))
		_preview_time = 0.0  # no encadena el saludo justo después
	else:
		var cycle := fmod(_preview_time, 11.0)
		if cycle > 7.5:
			_pose_salute(pose, cycle - 7.5, false)
		# Sigue el cursor: la cabeza gira más y el torso acompaña un poco.
		pose.head = pose.head + Vector3(_look.y * 0.32, _look.x * 0.65, 0)
		pose.chest = pose.chest + Vector3(_look.y * 0.08, _look.x * 0.2, 0)
	_finalize(pose, false, 0.0)
	_integrate(pose, delta)
	_write_bones(pose, delta)
	_update_secondary(Vector3.ZERO, delta)


func _pose_for(f: Fighter, local_v: Vector3, grounded: bool, delta: float) -> Dictionary:
	var p := _base()
	if grounded:
		_pose_guard(p)
	else:
		_pose_hover(p)
	if not showcase.is_empty():
		match showcase:
			"victory": _pose_victory(p, grounded)
			"salute": _pose_salute(p, 1.2, grounded)
		return p
	# Fuera del combate: saludo de honor al empezar y celebración al ganar.
	var foe := f.opponent
	if f.state == Fighter.State.NORMAL and not f.controls_enabled and foe != null:
		if foe.state == Fighter.State.KO:
			if foe.state_time > 0.45:
				_pose_victory(p, grounded)
				return p
		elif _intro_time < SALUTE_TIME:
			_intro_time += delta
			_pose_salute(p, _intro_time, grounded)
			return p

	var top_ground := f.data.ground_speed * f.speed_multiplier()
	var top_fly := f.data.fly_speed * f.speed_multiplier()
	match f.state:
		Fighter.State.NORMAL:
			if f.is_dashing():
				_pose_dash(p, local_v)
			elif grounded:
				_pose_ground_move(p, local_v, top_ground, delta)
			else:
				_pose_fly(p, local_v, top_fly)
			if f.blast_anim_time > 0.0:
				_pose_blast(p, f.blast_hand)
		Fighter.State.ATTACK:
			_pose_attack(p, f)
		Fighter.State.HITSTUN:
			_pose_hit(p)
		Fighter.State.KNOCKBACK:
			_pose_knockback(p)
		Fighter.State.BLOCK:
			_pose_block(p, grounded)
		Fighter.State.CHARGE:
			_pose_charge(p, grounded, 1.0)
		Fighter.State.BEAM_CHARGE:
			_pose_beam_charge(p, grounded, f.state_time)
		Fighter.State.BEAM_FIRE:
			_pose_beam_fire(p, grounded)
		Fighter.State.TRANSFORMING:
			_pose_transform(p, grounded, f.state_time)
		Fighter.State.KO:
			_pose_ko(p, grounded)
	return p


func _base() -> Dictionary:
	var p := {}
	for joint in LIMBS:
		p[joint] = Vector3.ZERO
	p.root = Vector3.ZERO
	p.pivot = 1.0
	p.lift = 0.0
	p.hips_y = HIP_HEIGHT
	p.ground = false  # true: los pies se apoyan (altura de cadera calculada)
	p.open_l = false
	p.open_r = false
	p.mouth = 0.0
	p.brow = 0.25
	p.eyes = 1.0
	p.k = 300.0
	p.root_k = 120.0
	p.tremble = 0.0
	p.tumble = false
	return p


## Brazo: `raise` lo adelanta/levanta, `out` lo abre hacia fuera (negativo = hacia dentro),
## `bend` dobla el codo y `wrist` dobla la muñeca hacia atrás (palma al frente con ~1.3).
func _arm(p: Dictionary, s: String, raise: float, out: float, bend: float, wrist := 0.2) -> void:
	var m := -1.0 if s == "l" else 1.0
	p["shoulder_" + s] = Vector3(raise, 0.0, out * m)
	p["elbow_" + s] = Vector3(bend, 0.0, 0.0)
	p["hand_" + s] = Vector3(wrist, 0.0, 0.0)


## Pierna: `lift` la adelanta, `out` la abre y `bend` dobla la rodilla.
func _leg(p: Dictionary, s: String, lift: float, out: float, bend: float) -> void:
	var m := -1.0 if s == "l" else 1.0
	p["hip_" + s] = Vector3(lift, 0.0, out * m)
	p["knee_" + s] = Vector3(-bend, 0.0, 0.0)


func _mix(p: Dictionary, q: Dictionary, t: float, keys: Array) -> void:
	if t <= 0.0:
		return
	for key in keys:
		p[key] = (p[key] as Vector3).lerp(q[key], minf(t, 1.0))


## Mirada al rival, pies planos en el suelo y altura de cadera según las piernas.
func _finalize(p: Dictionary, grounded: bool, look: float) -> void:
	p.head = p.head + Vector3(look * 0.45, 0, 0)
	p.chest = p.chest + Vector3(look * 0.18, 0, 0)
	if not grounded:
		p.root = p.root + Vector3(look * 0.4, 0, 0)
	for s in ["l", "r"]:
		var key: String = "ankle_" + s
		if p[key] == Vector3.ZERO:
			if p.ground:
				var total: float = p.hips.x + p["hip_" + s].x + p["knee_" + s].x
				p[key] = Vector3(-total, 0, 0)
			else:
				p[key] = Vector3(-0.5, 0, 0)
	if p.ground and grounded:
		p.hips_y = 0.05 + maxf(_leg_extent(p, "l"), _leg_extent(p, "r"))


## Altura que alcanza una pierna con la pose dada (para apoyar el pie en el suelo).
func _leg_extent(p: Dictionary, s: String) -> float:
	var hip: Vector3 = p["hip_" + s]
	var knee: Vector3 = p["knee_" + s]
	var hips: Vector3 = p.hips
	var a := hips.x + hip.x
	var spread := cos(hip.z + hips.z)
	return (THIGH * cos(a) + SHIN * cos(a + knee.x)) * spread + FOOT_H


# --- Poses --------------------------------------------------------------------

## Guardia de artes marciales: de perfil, pierna izquierda delante y un leve rebote.
func _pose_guard(p: Dictionary) -> void:
	var bounce := sin(_time * TAU * 1.4)
	var breath := sin(_time * 2.1)
	p.ground = true
	p.hips = Vector3(-0.08, -0.4, 0.0)
	p.chest = Vector3(0.02 + breath * 0.02, 0.24, 0.0)
	p.head = Vector3(-0.02, 0.16, 0.0)
	_arm(p, "l", 0.78 + bounce * 0.04, 0.15, 1.5 + breath * 0.05, 0.25)
	_arm(p, "r", 0.42 + bounce * 0.04, -0.3, 2.05 + breath * 0.05, 0.3)
	_leg(p, "l", 0.36, 0.16, 0.42 + bounce * 0.1)
	_leg(p, "r", -0.26, 0.14, 0.4 + bounce * 0.1)


## Flotando: una rodilla arriba, la otra pierna colgando y la guardia suelta.
func _pose_hover(p: Dictionary) -> void:
	var bob := sin(_time * 1.9)
	p.ground = false
	p.hips = Vector3(0.06, -0.22, 0.0)
	p.chest = Vector3(0.02 + bob * 0.02, 0.14, 0.0)
	p.head = Vector3(-0.02, 0.08, 0.0)
	_arm(p, "l", 0.62, 0.1, 1.45 + bob * 0.06, 0.3)
	_arm(p, "r", 0.36, -0.12, 1.85 + bob * 0.06, 0.3)
	_leg(p, "l", 0.75 + bob * 0.05, 0.08, 1.3)
	_leg(p, "r", 0.12 - bob * 0.04, 0.1, 0.45)
	p.lift = bob * 0.05


## Correr en el suelo: la cadera gira hacia donde va, el pecho sigue mirando al rival.
func _pose_ground_move(p: Dictionary, lv: Vector3, top_speed: float, delta: float) -> void:
	var speed := Vector2(lv.x, lv.z).length()
	var amount := clampf(speed / maxf(top_speed, 0.1), 0.0, 1.2)
	if amount < 0.05:
		return
	var ang := atan2(lv.x, -lv.z)
	var backward := absf(ang) > 2.1
	var dir := -1.0 if backward else 1.0
	var yaw := -(ang - signf(ang) * PI) * 0.6 if backward else -clampf(ang, -1.35, 1.35) * 0.9
	var stride := lerpf(1.2, 2.3, minf(amount, 1.0)) * (0.7 if backward else 1.0)
	_phase += speed / stride * TAU * delta
	var s := sin(_phase)
	var c := cos(_phase)
	var w := smoothstep(0.05, 0.3, amount)
	var a := minf(amount, 1.0)
	var swing := (0.55 if backward else 0.85) * a
	var lean := 0.12 if backward else -0.34 * a * (1.0 - absf(ang) / PI)

	var q := p.duplicate()
	q.hips = Vector3(lean, yaw - s * 0.12 * a, 0.0)
	q.chest = Vector3(0.05 * a, -yaw * 0.85 + s * 0.22 * a, 0.0)
	q.head = Vector3(-lean * 0.6, -yaw * 0.12, 0.0)
	_leg(q, "l", dir * s * swing + 0.05, 0.05, 0.2 + maxf(c, 0.0) * 1.5 * a)
	_leg(q, "r", -dir * s * swing + 0.05, 0.05, 0.2 + maxf(-c, 0.0) * 1.5 * a)
	_mix(p, q, w, BODY_KEYS)
	_mix(p, q, w, LEG_KEYS)
	# Brazos: bombean al correr hacia delante; de lado o hacia atrás siguen en guardia.
	var pump := clampf(cos(ang), 0.0, 1.0) * w * (0.0 if backward else 1.0)
	_arm(q, "l", 0.3 - dir * s * 0.85 * a, 0.12, 1.4, 0.1)
	_arm(q, "r", 0.3 + dir * s * 0.85 * a, 0.12, 1.4, 0.1)
	_mix(p, q, pump, ARM_KEYS)


## Volar: tumbado hacia delante a toda velocidad, inclinado al girar.
func _pose_fly(p: Dictionary, lv: Vector3, top_speed: float) -> void:
	var top := maxf(top_speed, 0.1)
	var fwd := clampf(-lv.z / top, -1.0, 1.0)
	var side := clampf(lv.x / top, -1.0, 1.0)
	var up := clampf(lv.y / top, -1.0, 1.0)
	var dash := smoothstep(0.25, 0.95, fwd)
	if dash > 0.0:
		var q := p.duplicate()
		q.root = Vector3(-1.15, 0, 0)
		q.hips = Vector3(-0.05, 0, 0)
		q.chest = Vector3(0.12, 0, 0)
		q.head = Vector3(0.6, 0, 0)
		_arm(q, "l", -0.5, 0.28, 0.25, 0.1)
		_arm(q, "r", -0.5, 0.28, 0.25, 0.1)
		_leg(q, "l", -0.05, 0.05, 0.25)
		_leg(q, "r", 0.02, 0.05, 0.45)
		_mix(p, q, dash, BODY_KEYS + ARM_KEYS + LEG_KEYS + ["root"])
	if fwd < -0.1:
		p.root = p.root + Vector3(0.4 * -fwd, 0, 0)
		p.hip_l = p.hip_l + Vector3(0.3 * -fwd, 0, 0)
		p.hip_r = p.hip_r + Vector3(0.4 * -fwd, 0, 0)
	p.root = p.root + Vector3(0, 0, -side * 0.5)
	if up > 0.2:
		var q := p.duplicate()
		_arm(q, "l", -0.35, 0.35, 0.35, 0.1)
		_arm(q, "r", -0.35, 0.35, 0.35, 0.1)
		_leg(q, "l", 0.05, 0.06, 0.2)
		_leg(q, "r", -0.05, 0.06, 0.3)
		_mix(p, q, (up - 0.2) / 0.8, ARM_KEYS + LEG_KEYS)
	elif up < -0.2:
		var q := p.duplicate()
		_leg(q, "l", 0.9, 0.1, 1.6)
		_leg(q, "r", 0.6, 0.1, 1.3)
		_arm(q, "l", 1.1, 0.4, 0.9, 0.1)
		_arm(q, "r", 1.0, 0.4, 0.9, 0.1)
		_mix(p, q, (-up - 0.2) / 0.8, ARM_KEYS + LEG_KEYS)


func _pose_dash(p: Dictionary, lv: Vector3) -> void:
	p.ground = false
	p.k = 520.0
	p.root_k = 260.0
	var ang := atan2(lv.x, -lv.z)
	if absf(ang) < 0.9:
		p.root = Vector3(-1.3, 0, 0)
		p.head = Vector3(0.75, 0, 0)
		_arm(p, "l", -0.55, 0.25, 0.2, 0.1)
		_arm(p, "r", -0.55, 0.25, 0.2, 0.1)
		_leg(p, "l", -0.08, 0.04, 0.2)
		_leg(p, "r", 0.0, 0.04, 0.4)
	elif absf(ang) > 2.3:
		p.root = Vector3(0.55, 0, 0)
		_arm(p, "l", 1.1, 0.35, 1.2, 0.2)
		_arm(p, "r", 1.0, 0.35, 1.3, 0.2)
		_leg(p, "l", 0.9, 0.1, 1.2)
		_leg(p, "r", 0.7, 0.1, 0.9)
	else:
		p.root = Vector3(-0.25, 0, -signf(ang) * 0.95)
		_arm(p, "l", 0.2, 0.7, 0.6, 0.1)
		_arm(p, "r", 0.2, 0.7, 0.6, 0.1)
		_leg(p, "l", 0.25, 0.25, 0.7)
		_leg(p, "r", 0.0, 0.2, 0.4)


func _pose_blast(p: Dictionary, hand: int) -> void:
	var s := "r" if hand == 0 else "l"
	_arm(p, s, 1.5, 0.15, 0.08, 1.35)
	p["open_" + s] = true
	p.chest = p.chest + Vector3(0, 0.3 if s == "r" else -0.3, 0)
	p.brow = 0.8


## Curva de un golpe: x = carga (preparación), y = extensión (impacto y recuperación).
func _attack_curve(t: float, peak: float) -> Vector2:
	var windup_end := peak * 0.55
	if t < windup_end:
		return Vector2(1.0 - pow(1.0 - t / windup_end, 2.0), 0.0)
	if t < peak:
		var u := (t - windup_end) / (peak - windup_end)
		return Vector2(1.0 - u, u * u)
	var hold := peak + 0.15
	if t < hold:
		return Vector2(0.0, 1.0)
	return Vector2(0.0, 1.0 - smoothstep(0.0, 1.0, (t - hold) / maxf(1.0 - hold, 0.01)))


func _pose_attack(p: Dictionary, f: Fighter) -> void:
	var spec: Dictionary = Fighter.ATTACKS[f.attack_kind]
	var peak: float = spec["hit_time"] / spec["duration"]
	var t := f.attack_progress()
	var curve := _attack_curve(t, peak)
	p.k = 1100.0
	p.brow = 1.0
	p.mouth = curve.y * 0.6
	match f.attack_kind:
		"light":
			match f.combo_step % 3:
				1: _pose_straight(p, curve.x, curve.y)
				2: _pose_uppercut(p, curve.x, curve.y)
				_: _pose_side_kick(p, curve.x, curve.y)
		"finisher":
			_pose_hammer(p, curve.x, curve.y)
		"heavy":
			_pose_roundhouse(p, t, peak, curve.x, curve.y)


## Directo de derecha: la cadera gira, el pie de delante avanza y el brazo se estira.
func _pose_straight(p: Dictionary, wu: float, ex: float) -> void:
	p.hips = Vector3(-0.1 - 0.12 * ex, -0.4 - 0.25 * wu + 0.55 * ex, 0.0)
	p.chest = Vector3(-0.04 * ex, 0.24 - 0.15 * wu + 0.11 * ex, 0.0)
	p.head = Vector3(0.0, -(p.hips.y + p.chest.y) * 0.85, 0.0)
	_arm(p, "r", 0.42 - 0.3 * wu + 1.12 * ex, -0.3 + 0.12 * wu + 0.75 * ex, 2.05 + 0.25 * wu - 2.0 * ex, 0.1)
	_arm(p, "l", 0.78 - 0.3 * ex, 0.15, 1.5 + 0.55 * ex, 0.3)
	_leg(p, "l", 0.36 + 0.22 * ex, 0.16, 0.42 + 0.18 * ex)
	_leg(p, "r", -0.26 - 0.28 * ex, 0.14, 0.4 - 0.3 * ex)


## Gancho ascendente de izquierda: se agacha, gira y sube con el puño.
func _pose_uppercut(p: Dictionary, wu: float, ex: float) -> void:
	p.hips = Vector3(-0.1 + 0.05 * ex, -0.4 + 0.25 * wu - 0.35 * ex, 0.0)
	p.chest = Vector3(-0.12 * wu + 0.18 * ex, 0.24 + 0.1 * wu - 0.3 * ex, 0.0)
	p.head = Vector3(0.1 * ex, -(p.hips.y + p.chest.y) * 0.85, 0.0)
	_arm(p, "l", 0.78 - 0.53 * wu + 0.37 * ex, 0.15 + 0.1 * wu - 0.45 * ex, 1.5 - 0.3 * wu + 0.35 * ex, 0.2)
	_arm(p, "r", 0.42, -0.3, 2.05, 0.3)
	_leg(p, "l", 0.36 + 0.15 * ex, 0.16, 0.42 + 0.35 * wu - 0.25 * ex)
	_leg(p, "r", -0.26, 0.14, 0.4 + 0.35 * wu - 0.25 * ex)
	p.lift = 0.1 * ex


## Patada lateral de derecha: recoge la rodilla, gira de lado y estira la pierna.
func _pose_side_kick(p: Dictionary, wu: float, ex: float) -> void:
	p.hips = Vector3(0.0, -0.4 + 1.25 * wu + 1.75 * ex, 0.0)
	p.chest = Vector3(0.0, 0.24 - 0.6 * wu - 0.95 * ex, 0.45 * ex)
	p.head = Vector3(0.0, -(p.hips.y + p.chest.y) * 0.9, -0.3 * ex)
	_leg(p, "l", 0.1, 0.12, 0.35)
	_leg(p, "r", 1.4 * wu + 0.15 * ex, 0.14 + 0.06 * wu + 1.26 * ex, 0.4 + 1.7 * wu - 0.35 * ex)
	p.ankle_r = Vector3(0.35 * ex + 0.001, 0, 0)
	_arm(p, "l", 0.78, 0.15, 1.5, 0.25)
	_arm(p, "r", 0.42 - 0.6 * ex, -0.3 + 0.8 * ex, 2.05 - 1.6 * ex, 0.2)


## Martillo a dos manos: salta, sube los brazos juntos y los baja de golpe.
func _pose_hammer(p: Dictionary, wu: float, ex: float) -> void:
	p.lift = 0.45 * wu + 0.05 * ex
	p.hips = Vector3(-0.05 - 0.15 * ex, -0.15, 0.0)
	p.chest = Vector3(0.35 * wu - 0.5 * ex, 0.15, 0.0)
	p.head = Vector3(0.25 * wu - 0.1 * ex, 0.0, 0.0)
	var raise := 0.6 + 2.5 * wu + 0.55 * ex
	var bend := 0.4 + 0.7 * wu - 0.25 * ex
	_arm(p, "l", raise, -0.22, bend, 0.1)
	_arm(p, "r", raise, -0.22, bend, 0.1)
	_leg(p, "l", 0.36 + 0.5 * wu, 0.12, 0.42 + 0.8 * wu)
	_leg(p, "r", -0.1 + 0.4 * wu, 0.12, 0.4 + 0.9 * wu)
	p.root = Vector3(-0.25 * ex, 0, 0)
	p.mouth = maxf(wu * 0.3, ex)


## Patada giratoria: da una vuelta entera y suelta la pierna al terminar el giro.
func _pose_roundhouse(p: Dictionary, t: float, peak: float, wu: float, ex: float) -> void:
	var start := peak * 0.3
	var turn := clampf((t - start) / (peak - start), 0.0, 1.0)
	p.spin = TAU * smoothstep(0.0, 1.0, turn) if t < peak else 0.0
	p.hips = Vector3(0.0, -0.4 - 0.4 * wu + 0.6 * ex, 0.0)
	p.chest = Vector3(-0.1 * wu + 0.25 * ex, 0.24, 0.3 * ex)
	p.head = Vector3(0.0, -(p.hips.y + p.chest.y) * 0.7, 0.0)
	_arm(p, "l", 0.5, 0.55 + 0.3 * ex, 0.9, 0.2)
	_arm(p, "r", 0.3, 0.75 + 0.2 * ex, 0.7, 0.2)
	_leg(p, "l", 0.1, 0.1, 0.45 + 0.25 * wu)
	_leg(p, "r", 0.2 * wu + 1.25 * ex, 0.1 + 0.85 * ex, 0.5 + 0.9 * wu - 1.35 * ex)
	p.ankle_r = Vector3(-0.6 * ex - 0.001, 0, 0)
	p.mouth = ex


func _pose_hit(p: Dictionary) -> void:
	p.k = 900.0
	p.mouth = 0.8
	p.brow = -1.0
	p.eyes = 0.35
	match _hit_variant:
		0:  # Golpe en la cara: la cabeza se va hacia atrás
			p.hips = Vector3(0.12, -0.2, 0.0)
			p.chest = Vector3(0.38, 0.1, 0.0)
			p.head = Vector3(0.55, 0.0, 0.1)
			_arm(p, "l", 0.35, 0.55, 0.7, 0.1)
			_arm(p, "r", 0.5, 0.65, 0.55, 0.1)
			_leg(p, "l", 0.25, 0.15, 0.55)
			_leg(p, "r", -0.15, 0.15, 0.3)
		1:  # Golpe en el estómago: se dobla hacia delante
			p.hips = Vector3(0.28, -0.2, 0.0)
			p.chest = Vector3(-0.55, 0.0, 0.0)
			p.head = Vector3(-0.25, 0.0, 0.0)
			_arm(p, "l", 0.6, -0.35, 1.5, 0.2)
			_arm(p, "r", 0.65, -0.4, 1.4, 0.2)
			_leg(p, "l", 0.4, 0.15, 0.75)
			_leg(p, "r", 0.1, 0.15, 0.6)
			p.eyes = 0.1
		_:  # Golpe de lado: gira y se ladea
			p.hips = Vector3(0.05, -0.1, -0.15)
			p.chest = Vector3(0.1, 0.5, 0.4)
			p.head = Vector3(0.15, 0.35, 0.35)
			_arm(p, "l", 0.2, 0.9, 0.5, 0.1)
			_arm(p, "r", 0.7, 0.4, 1.2, 0.1)
			_leg(p, "l", 0.2, 0.25, 0.4)
			_leg(p, "r", -0.1, 0.1, 0.35)


## Lanzado por los aires: da vueltas con brazos y piernas abiertos.
func _pose_knockback(p: Dictionary) -> void:
	p.ground = false
	p.k = 500.0
	p.mouth = 0.9
	p.brow = -1.0
	p.eyes = 0.25
	p.tumble = true
	p.hips = Vector3(0.2, 0.0, 0.0)
	p.chest = Vector3(-0.2, 0.0, 0.0)
	p.head = Vector3(-0.3, 0.0, 0.0)
	_arm(p, "l", 2.3, 0.9, 0.4, 0.1)
	_arm(p, "r", 2.1, 1.0, 0.3, 0.1)
	_leg(p, "l", 0.6, 0.35, 0.9)
	_leg(p, "r", -0.1, 0.3, 0.35)


## Bloqueo: antebrazos cruzados delante de la cara y el cuerpo agachado.
func _pose_block(p: Dictionary, grounded: bool) -> void:
	p.k = 700.0
	p.brow = 0.7
	p.hips = Vector3(-0.05, -0.25, 0.0)
	p.chest = Vector3(-0.18, 0.2, 0.0)
	p.head = Vector3(-0.22, 0.05, 0.0)
	_arm(p, "l", 1.25, -0.55, 1.8, 0.2)
	_arm(p, "r", 1.35, -0.6, 1.7, 0.2)
	if grounded:
		_leg(p, "l", 0.4, 0.18, 0.7)
		_leg(p, "r", -0.3, 0.16, 0.65)


## Cargar ki: piernas abiertas y flexionadas, puños apretados, pecho fuera y grito.
func _pose_charge(p: Dictionary, grounded: bool, power: float) -> void:
	p.k = 500.0
	p.tremble = power
	p.mouth = 1.0
	p.brow = 1.0
	p.hips = Vector3(-0.06, 0.0, 0.0)
	p.chest = Vector3(0.3, 0.0, 0.0)
	p.head = Vector3(0.15, 0.0, 0.0)
	_arm(p, "l", -0.3, 0.5, 1.15, 0.35)
	_arm(p, "r", -0.3, 0.5, 1.15, 0.35)
	if grounded:
		_leg(p, "l", 0.28, 0.5, 1.0)
		_leg(p, "r", 0.28, 0.5, 1.0)
	else:
		_leg(p, "l", 0.35, 0.25, 0.9)
		_leg(p, "r", 0.3, 0.25, 0.85)


## Cargar el rayo: manos juntas a un costado con la esfera de energía entre ellas.
func _pose_beam_charge(p: Dictionary, grounded: bool, t: float) -> void:
	p.k = 450.0
	p.tremble = 0.35 + minf(t, 1.5) * 0.3
	p.brow = 1.0
	p.mouth = 0.25
	p.hips = Vector3(-0.08, -0.85, 0.0)
	p.chest = Vector3(-0.08, -0.15, 0.0)
	p.head = Vector3(0.0, 0.95, 0.0)
	_arm(p, "r", -0.3, 0.2, 1.75, 1.1)
	_arm(p, "l", 0.45, -0.75, 1.9, 1.1)
	p.open_l = true
	p.open_r = true
	if grounded:
		_leg(p, "l", 0.42, 0.25, 0.75)
		_leg(p, "r", -0.3, 0.2, 0.6)


## Disparar el rayo: palmas al frente, pierna de atrás estirada para aguantar el empuje.
func _pose_beam_fire(p: Dictionary, grounded: bool) -> void:
	p.k = 700.0
	p.tremble = 0.7
	p.mouth = 1.0
	p.brow = 1.0
	p.hips = Vector3(-0.12, 0.1, 0.0)
	p.chest = Vector3(-0.05, -0.05, 0.0)
	p.head = Vector3(0.05, -0.05, 0.0)
	_arm(p, "l", 1.5, -0.16, 0.06, 1.3)
	_arm(p, "r", 1.5, -0.16, 0.06, 1.3)
	p.open_l = true
	p.open_r = true
	if grounded:
		_leg(p, "l", 0.55, 0.18, 0.65)
		_leg(p, "r", -0.5, 0.16, 0.12)


## Transformación: brazos abiertos hacia abajo, espalda arqueada y grito al cielo.
func _pose_transform(p: Dictionary, grounded: bool, t: float) -> void:
	_pose_charge(p, grounded, 2.0)
	var rise := smoothstep(0.0, 0.5, t)
	p.chest = Vector3(0.45 * rise, 0.0, 0.0)
	p.head = Vector3(0.55 * rise, 0.0, 0.0)
	_arm(p, "l", -0.15, 0.95, 0.75, 0.3)
	_arm(p, "r", -0.15, 0.95, 0.75, 0.3)
	p.lift = 0.1 * rise


## KO: cae de espaldas como un tronco y queda tendido con los brazos abiertos.
func _pose_ko(p: Dictionary, grounded: bool) -> void:
	p.ground = false
	p.k = 140.0
	p.root_k = 55.0
	p.pivot = 0.0
	p.root = Vector3(PI * 0.5 if grounded else 0.75, 0.0, 0.0)
	p.lift = 0.2 if grounded else 0.0
	p.hips = Vector3.ZERO
	p.chest = Vector3(0.05, 0.0, 0.0)
	p.head = Vector3(0.1, 0.5, 0.0)
	_arm(p, "l", 0.35, 1.3, 0.35, 0.0)
	_arm(p, "r", 0.5, 1.15, 0.6, 0.0)
	_leg(p, "l", 0.12, 0.15, 0.1)
	_leg(p, "r", 0.5, 0.06, 1.05)
	p.ankle_l = Vector3(-0.3, 0, 0)
	p.ankle_r = Vector3(-0.1, 0, 0)
	p.eyes = 0.0
	p.mouth = 0.3
	p.brow = -0.6


## Celebración al ganar (cada luchador tiene la suya).
func _pose_victory(p: Dictionary, grounded: bool) -> void:
	var breath := sin(_time * 2.0)
	p.k = 170.0
	p.brow = 0.5
	if grounded:
		p.ground = true
		p.hips = Vector3.ZERO
		_leg(p, "l", 0.05, 0.18, 0.12)
		_leg(p, "r", -0.05, 0.18, 0.12)
	match data.victory_pose:
		0:  # Puño al cielo y la otra mano en la cadera
			p.chest = Vector3(0.12 + breath * 0.02, 0.0, 0.0)
			p.head = Vector3(0.3, 0.0, 0.0)
			_arm(p, "r", 3.0, 0.15, 0.25, 0.1)
			_arm(p, "l", -0.25, 0.65, 1.7, 0.2)
			p.mouth = 0.6 + 0.3 * absf(sin(_time * 3.0))
		1:  # Brazos cruzados, cadera ladeada
			p.hips = p.hips + Vector3(0, 0, 0.1)
			p.chest = Vector3(0.04 + breath * 0.015, 0.15, -0.05)
			p.head = Vector3(0.12, -0.25, 0.08)
			_arm(p, "l", 0.55, -0.6, 1.95, 0.2)
			_arm(p, "r", 0.45, -0.55, 2.05, 0.2)
			p.mouth = 0.1
			p.brow = 0.2
		_:  # Bíceps
			p.chest = Vector3(0.1 + breath * 0.02, 0.0, 0.0)
			p.head = Vector3(0.05, 0.0, 0.0)
			_arm(p, "l", 1.57, 1.45, 1.9 + breath * 0.05, 0.3)
			_arm(p, "r", 1.57, 1.45, 1.9 + breath * 0.05, 0.3)
			p.mouth = 0.5


## Saludo de honor antes de pelear: puño contra la palma y una reverencia.
func _pose_salute(p: Dictionary, t: float, grounded: bool) -> void:
	var bow := smoothstep(0.35, 0.9, t) * (1.0 - smoothstep(1.45, 2.1, t))
	var hands := smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(1.9, 2.3, t))
	p.k = 200.0
	p.brow = 0.0
	p.eyes = 1.0 - 0.85 * bow
	var q := p.duplicate()
	q.chest = Vector3(-0.38 * bow, 0.0, 0.0)
	q.head = Vector3(-0.15 * bow, 0.0, 0.0)
	q.hips = Vector3(-0.05 * bow, 0.0, 0.0)
	_arm(q, "r", 0.85, -0.8, 1.6, 0.05)
	_arm(q, "l", 0.85, -0.8, 1.6, 1.1)
	if grounded:
		_leg(q, "l", 0.02, 0.06, 0.1)
		_leg(q, "r", 0.02, 0.06, 0.1)
		_mix(p, q, hands, LEG_KEYS)
	_mix(p, q, hands, BODY_KEYS + ARM_KEYS)
	p.open_l = hands > 0.5


# --- Muelles y huesos ---------------------------------------------------------

func _integrate(p: Dictionary, delta: float) -> void:
	var targets := PackedVector3Array()
	targets.resize(LIMBS.size())
	for i in LIMBS.size():
		targets[i] = p[LIMBS[i]]
	var k: float = p.k
	var c := 2.0 * 0.6 * sqrt(k)
	var kr: float = p.root_k
	var cr := 2.0 * 0.55 * sqrt(kr)
	var root_target: Vector3 = p.root
	var hips_target: float = p.hips_y
	var lift_target: float = p.lift
	var steps := maxi(1, ceili(delta * 90.0))
	var h := delta / steps
	for _step in steps:
		for i in LIMBS.size():
			_jv[i] += ((targets[i] - _jx[i]) * k - _jv[i] * c) * h
			_jx[i] += _jv[i] * h
		_root_v += ((root_target - _root_x) * kr - _root_v * cr) * h
		_root_x += _root_v * h
		_hy_v += ((hips_target - _hy) * 500.0 - _hy_v * 31.0) * h
		_hy += _hy_v * h
		_lift_v += ((lift_target - _lift) * 260.0 - _lift_v * 22.0) * h
		_lift += _lift_v * h
	_pivot = lerpf(_pivot, p.pivot, minf(1.0, delta * 6.0))
	if p.has("spin"):
		_spin = p.spin
	else:
		_spin = lerp_angle(_spin, 0.0, minf(1.0, delta * 12.0))
	if p.tumble:
		_tumble += delta * 11.0
	else:
		_tumble = lerp_angle(_tumble, 0.0, minf(1.0, delta * 10.0))


func _write_bones(p: Dictionary, delta: float) -> void:
	var tremble: float = p.tremble
	for i in LIMBS.size():
		var rot := _jx[i]
		if tremble > 0.0 and i < 6:
			rot += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * tremble * 0.03
		_skeleton.set_bone_pose_rotation(_limb_bones[i], Quaternion.from_euler(rot))
	_skeleton.set_bone_pose_position(_bone["hips"], Vector3(0, _hy, 0))

	var basis := Basis.from_euler(Vector3(_root_x.x + _tumble, _root_x.y + _spin, _root_x.z))
	var pivot := Vector3(0, _pivot, 0)
	var shake := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * tremble * 0.012
	_skeleton.transform = Transform3D(basis, pivot - basis * pivot + Vector3(0, _lift, 0) + shake)

	# Manos: puño o palma abierta
	for s in ["l", "r"]:
		var open: bool = p["open_" + s]
		if open != _open[s]:
			_open[s] = open
			_skeleton.set_bone_pose_scale(_bone["fist_" + s], Vector3.ONE * (0.001 if open else 1.0))
			_skeleton.set_bone_pose_scale(_bone["palm_" + s], Vector3.ONE * (1.0 if open else 0.001))

	# Cara: boca, cejas y parpadeo
	_mouth = move_toward(_mouth, p.mouth, delta * 9.0)
	_brow = move_toward(_brow, p.brow, delta * 6.0)
	_blink_timer -= delta
	if _blink_timer <= 0.0:
		_blink = 1.0
		_blink_timer = randf_range(2.0, 5.0)
	_blink = maxf(0.0, _blink - delta * 8.0)
	var lid := 1.0 - sin(_blink * PI)
	var eyes: float = p.eyes
	_skeleton.set_bone_pose_scale(_bone["eyes"], Vector3(1.0, maxf(0.08, minf(eyes, lid)), 1.0))
	_skeleton.set_bone_pose_scale(_bone["mouth"], Vector3(1.0 + _mouth * 0.15, lerpf(0.12, 1.1, _mouth), 1.0))
	for side in [-1, 1]:
		var s := "l" if side < 0 else "r"
		var bone: int = _bone["brow_" + s]
		_skeleton.set_bone_pose_rotation(bone, Quaternion.from_euler(Vector3(0, 0, _brow * 0.35 * side)))
		var rest: Vector3 = _skeleton.get_bone_rest(bone).origin
		_skeleton.set_bone_pose_position(bone, rest + Vector3(0, maxf(-_brow, 0.0) * 0.02, 0))

	# Detalles de energía (costuras, emblema, botas): laten con el ki; brillan más
	# transformado o al presumir en el menú.
	var glow := _materials[Surf.GLOW]
	glow.emission_energy_multiplier = (2.1 + 0.7 * sin(_time * 3.2)) * (1.8 if _transformed else 1.0) + (2.5 if _cheer > 0.0 else 0.0)

	# Destello de golpe (emisión de los materiales del cuerpo)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 7.0)
		var e := _flash_color * (_flash * 0.9)
		_materials[Surf.BODY].emission = e
		_materials[Surf.METAL].emission = e
		var hair_base := data.hair_transformed_color * 1.2 if _transformed else Color.BLACK
		_hair_material.emission = hair_base + e


# --- Pelo y telas -------------------------------------------------------------

func _update_secondary(world_velocity: Vector3, delta: float) -> void:
	# En el teléfono el pelo y las telas se calculan a 30 Hz (a ojo es igual y cuesta la mitad).
	if _slow_secondary:
		_secondary_acc += delta
		if _secondary_acc < 0.03:
			return
		delta = _secondary_acc
		_secondary_acc = 0.0
	var wind := Vector3(sin(_time * 0.7) * 1.3, 0.0, cos(_time * 0.53) * 0.9)
	var air := -world_velocity + wind
	var steps := maxi(1, ceili(delta * 60.0))
	var h := delta / steps
	# Las posturas de los huesos de anclaje se leen ANTES de mover ninguna cadena: así el
	# esqueleto se recalcula una sola vez en lugar de una por cadena.
	var skeleton_xf := _skeleton.global_transform
	var bases: Array[Basis] = []
	for chain in _chains:
		bases.append((skeleton_xf * _skeleton.get_bone_global_pose(chain.attach)).basis.orthonormalized())
	var head := Basis.IDENTITY
	if not _locks.is_empty():
		head = (skeleton_xf * _skeleton.get_bone_global_pose(_bone["head"])).basis.orthonormalized()
	for c in _chains.size():
		_update_chain(_chains[c], air, h, steps, bases[c])

	_hair_scale = lerpf(_hair_scale, 1.25 if _transformed else 1.0, minf(1.0, delta * 8.0))
	if _locks.is_empty():
		return
	var air_local := head.transposed() * air
	for lock in _locks:
		var target := Vector3(
			clampf(air_local.z * 0.022 * lock.weight, -0.3, 0.38) + sin(_time * 2.3 + lock.bone) * 0.03,
			0.0,
			clampf(-air_local.x * 0.016 * lock.weight, -0.25, 0.25))
		lock.vel += ((target - lock.rot) * 170.0 - lock.vel * 9.0) * delta
		lock.rot += lock.vel * delta
		_skeleton.set_bone_pose_rotation(lock.bone, Quaternion.from_euler(lock.rot))
		_skeleton.set_bone_pose_scale(lock.bone, Vector3.ONE * _hair_scale)


## Cada tramo intenta colgar en la dirección de (gravedad + viento relativo), con un
## muelle que le da retraso y ondulación (más fuerte cuanto más rápido va).
func _update_chain(chain: Chain, air: Vector3, h: float, steps: int, parent: Basis) -> void:
	var pull := Vector3.DOWN * 9.0 + air * chain.drag
	var speed := air.length()
	var wave_amount := chain.flutter * (0.3 + minf(speed / 14.0, 1.4))
	for i in chain.bones.size():
		var d := parent.transposed() * pull
		var length := maxf(d.length(), 0.001)
		var wave := sin(_time * (5.0 + speed * 0.35) - i * 0.9 + chain.phase) * wave_amount
		var target_pitch := atan2(-d.z, -d.y) + wave
		var target_roll := asin(clampf(d.x / length, -1.0, 1.0)) + wave * 0.4
		if i == 0:
			target_pitch = clampf(target_pitch, chain.min_pitch, chain.max_pitch)
		else:
			target_pitch = clampf(target_pitch, -1.3, 1.3)
		target_roll = clampf(target_roll, -1.2, 1.2)
		var k := chain.stiffness * (1.0 - 0.1 * i)
		var c := 2.0 * 0.45 * sqrt(k)
		var pitch := chain.pitch[i]
		var roll := chain.roll[i]
		var pitch_v := chain.pitch_v[i]
		var roll_v := chain.roll_v[i]
		for _step in steps:
			pitch_v += ((target_pitch - pitch) * k - pitch_v * c) * h
			pitch += pitch_v * h
			roll_v += ((target_roll - roll) * k - roll_v * c) * h
			roll += roll_v * h
		chain.pitch[i] = pitch
		chain.roll[i] = roll
		chain.pitch_v[i] = pitch_v
		chain.roll_v[i] = roll_v
		var rot := Vector3(pitch, 0.0, roll)
		_skeleton.set_bone_pose_rotation(chain.bones[i], Quaternion.from_euler(rot))
		parent = parent * Basis.from_euler(rot)


# --- Efectos según el estado --------------------------------------------------

func _update_effects(f: Fighter, grounded: bool, delta: float) -> void:
	var powering := f.state == Fighter.State.CHARGE or f.state == Fighter.State.TRANSFORMING
	var active := powering or f.transformed or f.is_dashing() or f.state == Fighter.State.BEAM_CHARGE
	_aura.emitting = active and f.state != Fighter.State.KO
	_sparks.emitting = _aura.emitting and (powering or _transformed)
	var color := data.aura_transformed_color if (_transformed or f.state == Fighter.State.TRANSFORMING) else data.aura_color
	_aura.color = color
	_sparks.color = color.lightened(0.5)
	_aura_light.light_color = color
	var target_energy := 0.0
	if powering:
		target_energy = 5.0
	elif active:
		target_energy = 1.8
	_aura_light.light_energy = lerpf(_aura_light.light_energy, target_energy, minf(1.0, delta * 8.0))
	_aura.speed_scale = 1.6 if powering else 1.0

	# Brillo en el suelo y piedras flotando al cargar cerca del suelo
	var height := f.global_position.y
	var near_ground := powering and height < 3.0
	_ground_glow.visible = near_ground
	if near_ground:
		var pulse := 0.75 + 0.25 * sin(_time * 14.0)
		_glow_material.albedo_color = color * (pulse * (1.0 - height / 3.0) * 0.9)
		_ground_glow.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * (1.0 + 0.06 * sin(_time * 9.0))), Vector3(f.global_position.x, 0.04, f.global_position.z))
	_debris.emitting = powering and grounded

	_trail.emitting = f.is_dashing()

	# Esfera de energía entre las manos
	var charging := f.state == Fighter.State.BEAM_CHARGE
	var firing := f.state == Fighter.State.BEAM_FIRE
	_orb.visible = charging or firing
	if _orb.visible:
		var hands := (_hand_point("l") + _hand_point("r")) * 0.5
		var size := 0.22 + minf(f.state_time / 1.5, 1.0) * 0.3 if charging else 0.3
		size *= 1.0 + 0.12 * sin(_time * 40.0)
		_orb.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * size * data.body_scale), hands)

	# Polvo al volar rasante
	var flat := Vector2(f.velocity.x, f.velocity.z).length()
	_skim.emitting = f.flying and height < 2.6 and (flat > 8.0 or f.is_dashing()) and f.state != Fighter.State.KO
	if _skim.emitting:
		_skim.global_position = Vector3(f.global_position.x, 0.15, f.global_position.z)


func _hand_point(s: String) -> Vector3:
	var pose := _skeleton.get_bone_global_pose(_bone["hand_" + s])
	return _skeleton.global_transform * (pose.origin + pose.basis.y * -0.1)


## Polvo al aterrizar y a cada paso de la carrera.
func _update_footsteps(f: Fighter, lv: Vector3, grounded: bool, _delta: float) -> void:
	var speed := Vector2(lv.x, lv.z).length()
	if not grounded or speed < 3.5 or f.state != Fighter.State.NORMAL or f.is_dashing():
		return
	var step := floori((_phase - PI * 0.5) / PI)
	if step == _step_index:
		return
	_step_index = step
	var foot := "ankle_l" if step % 2 == 0 else "ankle_r"
	var pos := _skeleton.global_transform * _skeleton.get_bone_global_pose(_bone[foot]).origin
	Effects.puff(f.get_parent(), Vector3(pos.x, 0.08, pos.z), 0.55)


func _track_landing(f: Fighter, grounded: bool) -> void:
	if grounded and not _was_grounded and _fall_speed > 6.0:
		var impact := clampf(_fall_speed / 22.0, 0.25, 1.0)
		_hy_v -= impact * 4.5
		_kick("chest", Vector3(-impact * 6.0, 0, 0))
		Effects.puff(f.get_parent(), Vector3(f.global_position.x, 0.08, f.global_position.z), 1.0 + impact * 1.4)
	_was_grounded = grounded
	_fall_speed = 0.0 if grounded else maxf(0.0, -f.velocity.y)


# --- Formas base (compartidas entre luchadores) -------------------------------

static func _shape(key: String, make: Callable) -> Array:
	if not _shape_cache.has(key):
		var mesh: Mesh = make.call()
		var arrays := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		if indices == null:
			var fallback := PackedInt32Array()
			for k in vertices.size():
				fallback.append(k)
			indices = fallback
		_shape_cache[key] = [vertices, arrays[Mesh.ARRAY_NORMAL], indices]
	return _shape_cache[key]


# Pocos segmentos: con el sombreado toon y el contorno no se nota.
static func _sphere(radius: float) -> Array:
	# Las piezas diminutas (dedos, nudillos, pupilas) no necesitan tantas caras.
	var segments := 6 if radius < 0.025 else (8 if radius < 0.05 else 14)
	return _shape("s%.4f" % radius, func() -> Mesh:
		var mesh := SphereMesh.new()
		mesh.radius = radius
		mesh.height = radius * 2.0
		mesh.radial_segments = segments
		mesh.rings = int(segments * 0.5)
		return mesh)


static func _capsule(radius: float, height: float) -> Array:
	return _shape("c%.4f_%.4f" % [radius, height], func() -> Mesh:
		var mesh := CapsuleMesh.new()
		mesh.radius = radius
		mesh.height = height
		mesh.radial_segments = 14
		mesh.rings = 2
		return mesh)


## Cilindro; con bottom_radius distinto queda en forma de tronco de cono.
static func _cylinder(radius: float, height: float, bottom_radius := -1.0) -> Array:
	var bottom := radius if bottom_radius < 0.0 else bottom_radius
	return _shape("y%.4f_%.4f_%.4f" % [radius, height, bottom], func() -> Mesh:
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = bottom
		mesh.height = height
		mesh.radial_segments = 14
		mesh.rings = 1
		return mesh)


static func _cone(radius: float, height: float) -> Array:
	return _shape("k%.4f_%.4f" % [radius, height], func() -> Mesh:
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.0
		mesh.bottom_radius = radius
		mesh.height = height
		mesh.radial_segments = 8
		mesh.rings = 1
		mesh.cap_top = false
		return mesh)


static func _torus(inner: float, outer: float) -> Array:
	return _shape("t%.4f_%.4f" % [inner, outer], func() -> Mesh:
		var mesh := TorusMesh.new()
		mesh.inner_radius = inner
		mesh.outer_radius = outer
		mesh.rings = 16
		mesh.ring_segments = 6
		return mesh)


static func _box(size: Vector3) -> Array:
	return _shape("b%s" % size, func() -> Mesh:
		var mesh := BoxMesh.new()
		mesh.size = size
		return mesh)
