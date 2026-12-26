extends Node3D

const MAX_FLOOR_COUNT := 4
@export_range(1, MAX_FLOOR_COUNT, 1) var generate_floor_count := MAX_FLOOR_COUNT
@export var generate_roof := true
const FLOOR_HEIGHT := 4.4
const HOUSE_WIDTH := 32.0
const HOUSE_DEPTH := 28.0
const WALL_HEIGHT := 3.6
const WALL_THICKNESS := 0.30

var floor_material: StandardMaterial3D
var wall_material: StandardMaterial3D
var trim_material: StandardMaterial3D
var stair_material: StandardMaterial3D

func _ready():
    create_materials()
    generate_mansion()

func create_materials():
    floor_material = make_material(Color(0.20, 0.105, 0.055), 0.48)
    wall_material = make_material(Color(0.30, 0.245, 0.20), 0.92)
    trim_material = make_material(Color(0.075, 0.035, 0.018), 0.32)
    stair_material = make_material(Color(0.13, 0.065, 0.028), 0.38)

    # Generate texture maps internally using Godot noise.
    floor_material.albedo_texture = create_procedural_surface(
        Color(0.38, 0.20, 0.09), Color(0.045, 0.018, 0.008), 0.045)
    wall_material.albedo_texture = create_procedural_surface(
        Color(0.38, 0.32, 0.25), Color(0.12, 0.095, 0.075), 0.035)
    stair_material.albedo_texture = create_procedural_surface(
        Color(0.28, 0.13, 0.045), Color(0.035, 0.012, 0.004), 0.055)

    floor_material.uv1_scale = Vector3(2.0, 2.0, 1.0)
    wall_material.uv1_scale = Vector3(3.0, 3.0, 1.0)
    stair_material.uv1_scale = Vector3(2.0, 2.0, 1.0)


func make_material(color: Color, roughness: float) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = roughness
    mat.metallic = 0.0
    return mat


func create_procedural_surface(base: Color, dark: Color,
        frequency: float) -> NoiseTexture2D:
    var noise := FastNoiseLite.new()
    noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
    noise.frequency = frequency
    noise.fractal_octaves = 3
    noise.fractal_gain = 0.55

    var gradient := Gradient.new()
    gradient.set_color(0, dark)
    gradient.set_color(1, base)
    gradient.add_point(0.5, dark.lerp(base, 0.55))

    var texture := NoiseTexture2D.new()
    texture.width = 256
    texture.height = 256
    texture.seamless = true
    texture.noise = noise
    texture.color_ramp = gradient

    return texture


func generate_mansion():
    for floor_index in range(generate_floor_count):
        var y := float(floor_index) * FLOOR_HEIGHT
        create_floor(floor_index, y)
        create_outer_walls(floor_index, y)
        create_room_partitions(floor_index, y)
        create_pillars(y)
        create_victorian_details(floor_index, y)
        create_room_furnishings(floor_index, y)
        create_architectural_details(floor_index, y)

        if floor_index < generate_floor_count - 1:
            create_staircase(y)

    if generate_roof:
        create_roof()

func add_solid_box(box_name: String, position: Vector3,
        dimensions: Vector3, mat: Material):
    var mesh_node := MeshInstance3D.new()
    mesh_node.name = box_name
    var mesh := BoxMesh.new()
    mesh.size = dimensions
    mesh_node.mesh = mesh
    mesh_node.material_override = mat
    mesh_node.position = position
    add_child(mesh_node)

    var body := StaticBody3D.new()
    body.name = box_name + "Collision"
    body.position = position
    add_child(body)

    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = dimensions
    collision.shape = shape
    body.add_child(collision)


func create_floor(floor_index: int, y: float):
    var slab_y := y - 0.15
    var slab_thickness := 0.3

    # Ground floor stays solid. Upper floors leave a stairwell opening.
    if floor_index == 0:
        add_solid_box("GroundFloor",
            Vector3(0, slab_y, 0),
            Vector3(HOUSE_WIDTH, slab_thickness, HOUSE_DEPTH), floor_material)
        return

    # Upper floors leave a stairwell opening aligned with both stair flights.
    add_solid_box("Floor_%d_Left" % floor_index,
        Vector3(-4.5, slab_y, 0),
        Vector3(23, slab_thickness, HOUSE_DEPTH), floor_material)

    add_solid_box("Floor_%d_Right" % floor_index,
        Vector3(13.5, slab_y, 0),
        Vector3(5, slab_thickness, HOUSE_DEPTH), floor_material)

    add_solid_box("Floor_%d_StairFront" % floor_index,
        Vector3(9.0, slab_y, -10.0),
        Vector3(4, slab_thickness, 8), floor_material)

    add_solid_box("Floor_%d_StairBack" % floor_index,
        Vector3(9.0, slab_y, 9.0),
        Vector3(4, slab_thickness, 10), floor_material)

func create_outer_walls(floor_index: int, y: float):
    var center_y := y + WALL_HEIGHT / 2.0

    add_solid_box("BackWall_%d" % floor_index,
        Vector3(0, center_y, -HOUSE_DEPTH / 2.0),
        Vector3(HOUSE_WIDTH, WALL_HEIGHT, WALL_THICKNESS), wall_material)

    add_solid_box("LeftWall_%d" % floor_index,
        Vector3(-HOUSE_WIDTH / 2.0, center_y, 0),
        Vector3(WALL_THICKNESS, WALL_HEIGHT, HOUSE_DEPTH), wall_material)

    add_solid_box("RightWall_%d" % floor_index,
        Vector3(HOUSE_WIDTH / 2.0, center_y, 0),
        Vector3(WALL_THICKNESS, WALL_HEIGHT, HOUSE_DEPTH), wall_material)

    if floor_index == 0:
        # Entrance is centred in the front exterior wall.
        add_wall_with_opening(0, y, 5.0, HOUSE_WIDTH, true, HOUSE_DEPTH / 2.0)
    else:
        # Upper-floor front wall with a centered balcony doorway.
        add_wall_with_opening(0, y, 3.0, HOUSE_WIDTH, true, HOUSE_DEPTH / 2.0)

func add_wall_with_opening(center: float, y: float,
        opening_width: float, wall_length: float, along_x: bool,
        wall_offset: float):
    var half_length := wall_length / 2.0
    var half_opening := opening_width / 2.0
    var left_length := half_length + center - half_opening
    var right_length := half_length - center - half_opening
    var center_y := y + WALL_HEIGHT / 2.0

    if left_length > 0.1:
        var left_center := -half_length + left_length / 2.0
        if along_x:
            add_solid_box("WallSegment",
                Vector3(left_center, center_y, wall_offset),
                Vector3(left_length, WALL_HEIGHT, WALL_THICKNESS), wall_material)
        else:
            add_solid_box("WallSegment",
                Vector3(wall_offset, center_y, left_center),
                Vector3(WALL_THICKNESS, WALL_HEIGHT, left_length), wall_material)

    if right_length > 0.1:
        var right_center := center + half_opening + right_length / 2.0
        if along_x:
            add_solid_box("WallSegment",
                Vector3(right_center, center_y, wall_offset),
                Vector3(right_length, WALL_HEIGHT, WALL_THICKNESS), wall_material)
        else:
            add_solid_box("WallSegment",
                Vector3(wall_offset, center_y, right_center),
                Vector3(WALL_THICKNESS, WALL_HEIGHT, right_length), wall_material)

    var lintel_size := Vector3(opening_width, 0.5, WALL_THICKNESS) if along_x else Vector3(WALL_THICKNESS, 0.5, opening_width)
    var lintel_position := Vector3(center, y + WALL_HEIGHT - 0.25, wall_offset) if along_x else Vector3(wall_offset, y + WALL_HEIGHT - 0.25, center)
    add_solid_box("DoorLintel", lintel_position, lintel_size, trim_material)
func create_room_partitions(floor_index: int, y: float):
    # Every floor has a different arrangement around the central hall.
    if floor_index == 0:
        add_partition_x(-4.5, y, 0.0)
        add_partition_x(5.0, y, 0.0)
        add_partition_z(-4.0, y, 0.0)
        add_partition_z(5.0, y, 0.0)
    elif floor_index == 1:
        add_partition_x(-5.0, y, 3.0)
        add_partition_x(5.0, y, -3.0)
        add_partition_z(-4.5, y, -4.0)
        add_partition_z(5.0, y, 4.0)
    elif floor_index == 2:
        add_partition_x(-5.0, y, -3.0)
        add_partition_x(5.0, y, 3.0)
        add_partition_z(-5.0, y, 3.0)
        add_partition_z(5.0, y, -3.0)
    else:
        add_partition_x(-4.0, y, 0.0)
        add_partition_z(-5.0, y, 0.0)
        add_partition_z(5.0, y, 0.0)


func add_partition_x(x: float, y: float, opening_z: float):
    var half := HOUSE_DEPTH / 2.0
    var opening := 2.4
    var left_length := opening_z + half - opening / 2.0
    var right_length := half - opening_z - opening / 2.0
    var center_y := y + WALL_HEIGHT / 2.0

    if left_length > 0.1:
        add_solid_box("InteriorWall",
            Vector3(x, center_y, -half + left_length / 2.0),
            Vector3(WALL_THICKNESS, WALL_HEIGHT, left_length), wall_material)

    if right_length > 0.1:
        add_solid_box("InteriorWall",
            Vector3(x, center_y, opening_z + opening / 2.0 + right_length / 2.0),
            Vector3(WALL_THICKNESS, WALL_HEIGHT, right_length), wall_material)

    add_solid_box("InteriorLintel",
        Vector3(x, y + WALL_HEIGHT - 0.25, opening_z),
        Vector3(WALL_THICKNESS, 0.5, opening), trim_material)
    create_interior_double_door(Vector3(x, y, opening_z), false)

func add_partition_z(z: float, y: float, opening_x: float):
    var half := HOUSE_WIDTH / 2.0
    var opening := 2.4
    var left_length := opening_x + half - opening / 2.0
    var right_length := half - opening_x - opening / 2.0
    var center_y := y + WALL_HEIGHT / 2.0

    if left_length > 0.1:
        add_solid_box("InteriorWall",
            Vector3(-half + left_length / 2.0, center_y, z),
            Vector3(left_length, WALL_HEIGHT, WALL_THICKNESS), wall_material)

    if right_length > 0.1:
        add_solid_box("InteriorWall",
            Vector3(opening_x + opening / 2.0 + right_length / 2.0, center_y, z),
            Vector3(right_length, WALL_HEIGHT, WALL_THICKNESS), wall_material)

    add_solid_box("InteriorLintel",
        Vector3(opening_x, y + WALL_HEIGHT - 0.25, z),
        Vector3(opening, 0.5, WALL_THICKNESS), trim_material)
    create_interior_double_door(Vector3(opening_x, y, z), true)
func create_pillars(y: float):
    for x in [-14.5, 14.5]:
        for z in [-12.5, 12.5]:
            add_solid_box("VictorianPillar",
                Vector3(x, y + 1.8, z),
                Vector3(0.65, 3.6, 0.65), trim_material)

    for x in [-5.0, 5.0]:
        add_solid_box("HallColumn",
            Vector3(x, y + 1.8, 0),
            Vector3(0.45, 3.6, 0.45), trim_material)

func create_staircase(y: float):
    var steps := 12
    var rise := 2.2 / float(steps)
    var tread := 0.38

    # First flight
    for i in range(steps):
        var step_y := y + rise * float(i + 1) - 0.15
        var step_z := -5.0 + float(i) * tread
        add_solid_box("GrandStairLower",
            Vector3(8.0, step_y, step_z),
            Vector3(1.5, 0.30, tread), stair_material)

    # Turning landing
    add_solid_box("GrandStairLanding",
        Vector3(9.0, y + 2.08, -0.65),
        Vector3(3.8, 0.24, 1.3), trim_material)

    # Return flight
    for i in range(steps):
        var step_y := y + 2.2 + rise * float(i + 1) - 0.15
        var step_z := -0.94 - float(i) * tread
        add_solid_box("GrandStairUpper",
            Vector3(10.0, step_y, step_z),
            Vector3(1.5, 0.30, tread), stair_material)

    # Handrails
    for rail_x in [7.15, 8.85]:
        add_solid_box("GrandStairLowerRail",
            Vector3(rail_x, y + 1.1, -2.97),
            Vector3(0.12, 0.9, 4.8), trim_material)

    for rail_x in [9.15, 10.85]:
        add_solid_box("GrandStairUpperRail",
            Vector3(rail_x, y + 3.3, -2.97),
            Vector3(0.12, 0.9, 4.8), trim_material)


func create_room_furnishings(floor_index: int, y: float):
    var wood := make_material(Color(0.16, 0.075, 0.035), 0.48)
    var dark_wood := make_material(Color(0.075, 0.035, 0.018), 0.42)
    var fabric := make_material(Color(0.30, 0.22, 0.17), 0.92)
    var mattress := make_material(Color(0.58, 0.52, 0.43), 0.95)
    var metal := make_material(Color(0.22, 0.23, 0.24), 0.38)
    var red := make_material(Color(0.25, 0.025, 0.025), 0.75)

    if floor_index == 0:
        # Living room sofa and coffee table.
        add_detail_box("LivingSofaSeat", Vector3(-10, y + 0.55, 8),
            Vector3(4.0, 0.35, 1.2), fabric)
        add_detail_box("LivingSofaBack", Vector3(-10, y + 1.0, 7.5),
            Vector3(4.0, 1.0, 0.3), wood)
        add_detail_box("CoffeeTable", Vector3(-10, y + 0.45, 4.8),
            Vector3(2.2, 0.12, 1.2), wood)

        # Dining room.
        add_detail_box("DiningTable", Vector3(12, y + 0.85, 8),
            Vector3(4.0, 0.16, 2.0), wood)
        for x in [10.5, 12.0, 13.5]:
            add_detail_box("DiningChairSeat", Vector3(x, y + 0.5, 6.5),
                Vector3(0.8, 0.15, 0.8), fabric)
            add_detail_box("DiningChairBack", Vector3(x, y + 1.0, 6.9),
                Vector3(0.8, 1.0, 0.15), wood)

        # Library bookcases.
        for x in [-14.0, -11.0, -8.0]:
            add_detail_box("LibraryBookcase", Vector3(x, y + 1.4, -12),
                Vector3(2.2, 2.8, 0.45), dark_wood)
            for level in range(4):
                add_detail_box("LibraryShelf", Vector3(x, y + 0.55 + level * 0.6, -11.72),
                    Vector3(2.0, 0.06, 0.5), wood)

    elif floor_index == 1:
        # Three bedroom beds and wardrobes.
        for pos in [Vector3(-10, y, 8), Vector3(12, y, 8), Vector3(-10, y, -9)]:
            add_detail_box("BedroomBedFrame", pos + Vector3(0, 0.3, 0),
                Vector3(3.0, 0.35, 4.0), wood)
            add_detail_box("BedroomMattress", pos + Vector3(0, 0.55, 0),
                Vector3(2.8, 0.25, 3.8), mattress)
            add_detail_box("BedroomHeadboard", pos + Vector3(0, 1.1, -1.85),
                Vector3(3.0, 1.2, 0.2), dark_wood)
            add_detail_box("BedroomWardrobe", pos + Vector3(2.8, 1.3, -0.5),
                Vector3(0.8, 2.6, 1.8), wood)

    elif floor_index == 2:
        # Abandoned hospital beds and medical workbenches.
        for pos in [Vector3(-10, y, 8), Vector3(12, y, 8), Vector3(-10, y, -9)]:
            add_detail_box("HospitalBedFrame", pos + Vector3(0, 0.35, 0),
                Vector3(2.4, 0.3, 4.0), metal)
            add_detail_box("HospitalMattress", pos + Vector3(0, 0.58, 0),
                Vector3(2.3, 0.2, 3.8), mattress)
            add_detail_box("HospitalPillow", pos + Vector3(0, 0.75, -1.45),
                Vector3(1.2, 0.18, 0.7), fabric)

        add_detail_box("LaboratoryBench", Vector3(12, y + 0.9, -9),
            Vector3(4.5, 0.18, 1.5), dark_wood)
        add_detail_box("MedicalStorage", Vector3(14, y + 1.2, -12),
            Vector3(1.5, 2.4, 0.8), metal)

    else:
        # Attic storage and ritual chamber.
        for pos in [Vector3(-11, y, 8), Vector3(-8, y, 9),
                    Vector3(13, y, -9), Vector3(14, y, -7)]:
            add_detail_box("AtticStorageCrate", pos + Vector3(0, 0.55, 0),
                Vector3(1.8, 1.1, 1.5), wood)

        add_detail_box("RitualAltar", Vector3(0, y + 0.9, -10),
            Vector3(3.5, 0.2, 2.0), dark_wood)
        add_detail_box("RitualRedCloth", Vector3(0, y + 1.02, -10),
            Vector3(3.4, 0.05, 1.9), red)



func create_architectural_details(floor_index: int, y: float):
    var frame := make_material(Color(0.10, 0.045, 0.02), 0.4)
    var gold := make_material(Color(0.55, 0.34, 0.12), 0.35)
    var glass := make_material(Color(0.12, 0.22, 0.29), 0.2)
    glass.albedo_color.a = 0.65
    glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

    # Decorative window panels along the exterior walls.
    for z in [-9.0, -3.0, 3.0, 9.0]:
        add_detail_box("LeftWindowGlass",
            Vector3(-15.79, y + 2.0, z),
            Vector3(0.06, 1.8, 2.2), glass)
        add_detail_box("LeftWindowFrame",
            Vector3(-15.72, y + 2.0, z),
            Vector3(0.10, 2.0, 2.4), gold)

        add_detail_box("RightWindowGlass",
            Vector3(15.79, y + 2.0, z),
            Vector3(0.06, 1.8, 2.2), glass)
        add_detail_box("RightWindowFrame",
            Vector3(15.72, y + 2.0, z),
            Vector3(0.10, 2.0, 2.4), gold)

    # Accessible balconies with collision-enabled floors and railings.
    if floor_index > 0:
        add_solid_box("BalconyFloor",
            Vector3(0, y - 0.125, 14.9),
            Vector3(12.0, 0.25, 2.4), frame)

        add_solid_box("BalconyFrontRail",
            Vector3(0, y + 0.85, 16.0),
            Vector3(12.0, 1.5, 0.12), gold)

        # Front railing balusters.
        for x in range(-5, 6):
            add_solid_box("BalconyBaluster",
                Vector3(float(x), y + 0.85, 16.0),
                Vector3(0.09, 1.4, 0.09), frame)

        # Side railings.
        for side_x in [-5.94, 5.94]:
            add_solid_box("BalconySideRail",
                Vector3(side_x, y + 0.85, 14.9),
                Vector3(0.12, 1.5, 2.4), gold)

    if floor_index > 0:
        create_balcony_door(y)

    # Decorative chandelier and warm lights.
    add_detail_box("ChandelierStem",
        Vector3(0, y + 3.0, 0),
        Vector3(0.12, 0.9, 0.12), gold)

    add_detail_box("ChandelierBody",
        Vector3(0, y + 2.5, 0),
        Vector3(1.2, 0.16, 1.2), gold)

    for x in [-0.8, 0.8]:
        add_detail_box("ChandelierArm",
            Vector3(x * 0.65, y + 2.5, 0),
            Vector3(0.8, 0.10, 0.10), gold)

    var lamp := OmniLight3D.new()
    lamp.name = "FloorChandelierLight_%d" % floor_index
    lamp.position = Vector3(0, y + 2.35, 0)
    lamp.omni_range = 9.0
    lamp.shadow_enabled = false

    if floor_index == 2:
        lamp.light_color = Color(0.42, 0.62, 1.0)
        lamp.light_energy = 0.85
    elif floor_index == 3:
        lamp.light_color = Color(1.0, 0.16, 0.12)
        lamp.light_energy = 0.55
    elif floor_index == 1:
        lamp.light_color = Color(1.0, 0.62, 0.34)
        lamp.light_energy = 0.8
    else:
        lamp.light_color = Color(1.0, 0.68, 0.36)
        lamp.light_energy = 1.15

    add_child(lamp)

    if floor_index == 3:
        var ritual_glow := OmniLight3D.new()
        ritual_glow.name = "RitualRedGlow"
        ritual_glow.position = Vector3(0, y + 1.3, -5.0)
        ritual_glow.light_color = Color(1.0, 0.025, 0.035)
        ritual_glow.light_energy = 0.7
        ritual_glow.omni_range = 6.0
        ritual_glow.shadow_enabled = false
        add_child(ritual_glow)


func create_interior_double_door(center: Vector3, along_x: bool):
    for side in [-1, 1]:
        var hinge := Node3D.new()
        hinge.name = "InteriorDoorHinge"
        hinge.position = center

        var body := AnimatableBody3D.new()
        body.name = "InteriorDoorBody"
        body.sync_to_physics = true
        body.add_to_group("mansion_interior_door")
        body.set_meta("door_root", hinge)
        body.set_meta("open_angle", float(side) * PI / 2.0)

        var shape := BoxShape3D.new()

        if along_x:
            hinge.position.x += float(side) * 1.2
            body.position = Vector3(-float(side) * 0.6, 1.3, 0)
            shape.size = Vector3(1.2, 2.6, 0.12)
        else:
            hinge.position.z += float(side) * 1.2
            body.position = Vector3(0, 1.3, -float(side) * 0.6)
            shape.size = Vector3(0.12, 2.6, 1.2)

        hinge.add_child(body)
        add_child(hinge)

        var collision := CollisionShape3D.new()
        collision.shape = shape
        body.add_child(collision)

        var panel := MeshInstance3D.new()
        panel.name = "InteriorDoorPanel"
        var mesh := BoxMesh.new()
        mesh.size = shape.size
        panel.mesh = mesh
        panel.material_override = make_material(Color(0.12, 0.045, 0.025), 0.4)
        body.add_child(panel)

        hinge.set_meta("is_open", false)


func create_balcony_door(y: float):
    # Two hinged door leaves with individual collision bodies.
    for side in [-1, 1]:
        var hinge := Node3D.new()
        hinge.name = "BalconyDoorHinge_%d" % side
        hinge.position = Vector3(float(side) * 1.5, y, 14.0)
        add_child(hinge)

        var body := AnimatableBody3D.new()
        body.name = "BalconyDoorBody"
        body.sync_to_physics = true
        body.position = Vector3(-float(side) * 0.75, 1.3, 0)
        body.add_to_group("mansion_balcony_door")
        body.set_meta("door_root", hinge)
        hinge.add_child(body)

        var shape := BoxShape3D.new()
        shape.size = Vector3(1.5, 2.6, 0.12)

        var collision := CollisionShape3D.new()
        collision.shape = shape
        body.add_child(collision)

        var panel := MeshInstance3D.new()
        panel.name = "BalconyDoorPanel"
        var mesh := BoxMesh.new()
        mesh.size = shape.size
        panel.mesh = mesh
        panel.material_override = make_material(Color(0.12, 0.045, 0.025), 0.4)
        body.add_child(panel)

        hinge.set_meta("is_open", false)


func create_roof():
    add_solid_box("MansionRoof",
        Vector3(0, (generate_floor_count - 1) * FLOOR_HEIGHT + WALL_HEIGHT + 0.15, 0),
        Vector3(HOUSE_WIDTH, 0.3, HOUSE_DEPTH), trim_material)


func add_detail_box(box_name: String, position: Vector3,
        dimensions: Vector3, mat: Material):
    var node := MeshInstance3D.new()
    node.name = box_name
    var mesh := BoxMesh.new()
    mesh.size = dimensions
    node.mesh = mesh
    node.material_override = mat
    node.position = position
    add_child(node)


func create_victorian_details(floor_index: int, y: float):
    var bottom := y + 0.12
    var upper := y + WALL_HEIGHT - 0.12
    var panel_mat := make_material(Color(0.24, 0.13, 0.075), 0.55)
    var gold_mat := make_material(Color(0.48, 0.32, 0.14), 0.42)

    # Perimeter skirting boards.
    add_detail_box("BackSkirting",
        Vector3(0, bottom, -13.82),
        Vector3(31.2, 0.24, 0.10), trim_material)

    add_detail_box("LeftSkirting",
        Vector3(-15.82, bottom, 0),
        Vector3(0.10, 0.24, 27.2), trim_material)

    add_detail_box("RightSkirting",
        Vector3(15.82, bottom, 0),
        Vector3(0.10, 0.24, 27.2), trim_material)

    if floor_index == 0:
        add_detail_box("FrontSkirtingLeft",
            Vector3(-9.25, bottom, 13.82),
            Vector3(13.5, 0.24, 0.10), trim_material)
        add_detail_box("FrontSkirtingRight",
            Vector3(9.25, bottom, 13.82),
            Vector3(13.5, 0.24, 0.10), trim_material)
    else:
        add_detail_box("FrontSkirting",
            Vector3(0, bottom, 13.82),
            Vector3(31.2, 0.24, 0.10), trim_material)

    # Upper ceiling cornices.
    add_detail_box("BackCornice",
        Vector3(0, upper, -13.78),
        Vector3(31.2, 0.20, 0.16), gold_mat)

    add_detail_box("LeftCornice",
        Vector3(-15.78, upper, 0),
        Vector3(0.16, 0.20, 27.2), gold_mat)

    add_detail_box("RightCornice",
        Vector3(15.78, upper, 0),
        Vector3(0.16, 0.20, 27.2), gold_mat)

    add_detail_box("FrontCornice",
        Vector3(0, upper, 13.78),
        Vector3(31.2, 0.20, 0.16), gold_mat)

    # Decorative wall-panel frames on the rear wall.
    for i in range(8):
        var x := -12.0 + float(i) * 3.4
        var panel_y := y + 1.65

        add_detail_box("RearWallPanel",
            Vector3(x, panel_y, -13.79),
            Vector3(2.1, 1.65, 0.045), panel_mat)

        add_detail_box("RearPanelGoldLine",
            Vector3(x, panel_y, -13.755),
            Vector3(1.85, 1.42, 0.025), gold_mat)

    # Horizontal decorative wall rail.
    add_detail_box("RearWallChairRail",
        Vector3(0, y + 1.05, -13.76),
        Vector3(31.2, 0.09, 0.10), gold_mat)
