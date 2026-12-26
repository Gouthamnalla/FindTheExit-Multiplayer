extends SceneTree

func _initialize():
    var scene = load("res://models/imported/ghost-woman-in-white-dress.glb")
    var model = scene.instantiate()

    print("===== FEMALE GHOST MATERIAL INSPECTION =====")

    for mesh in model.find_children("*", "MeshInstance3D", true, false):
        print("MESH: ", mesh.name)
        print("SURFACE COUNT: ", mesh.mesh.get_surface_count())

        for i in range(mesh.mesh.get_surface_count()):
            var mat = mesh.get_active_material(i)
            print("SURFACE: ", i)
            print("MATERIAL: ", mat)

            if mat is StandardMaterial3D:
                print("ALBEDO: ", mat.albedo_color)
                print("ROUGHNESS: ", mat.roughness)
                print("METALLIC: ", mat.metallic)
                print("TRANSPARENCY: ", mat.transparency)

    model.free()
    quit()
