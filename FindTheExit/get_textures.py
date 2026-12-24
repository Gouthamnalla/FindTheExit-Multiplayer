import json, os, urllib.request

def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "FindTheExit-game"})
    return urllib.request.urlopen(req, timeout=60).read()

assets = json.loads(get("https://api.polyhaven.com/assets?t=textures"))
os.makedirs("textures", exist_ok=True)

def download(name, words):
    matches = sorted((k for k in assets if all(w in k for w in words)),
                     key=lambda k: -assets[k].get("download_count", 0))
    for slug in matches:
        files = json.loads(get("https://api.polyhaven.com/files/" + slug))
        if all(m in files for m in ("Diffuse", "nor_gl", "Rough")):
            for kind, m in (("diff", "Diffuse"), ("nor", "nor_gl"), ("rough", "Rough")):
                with open(f"textures/{name}_{kind}.jpg", "wb") as f:
                    f.write(get(files[m]["1k"]["jpg"]["url"]))
            print(name, "->", slug)
            return
    raise SystemExit("No texture found for " + name)

download("wall", ["plaster"])
download("floor", ["wood", "floor"])
download("door", ["wood", "plank"])

s = open("scripts/main.gd").read()
if "func photo_material" not in s:
    open("scripts/main.gd.before_photos", "w").write(s)
    for var, name, tint in (("floor_mat", "floor", "0.7, 0.65, 0.6"),
                            ("wall_mat", "wall", "0.55, 0.5, 0.45"),
                            ("wood_mat", "door", "0.6, 0.45, 0.35")):
        start = s.index(f"    var {var} := textured_material(", s.index("func create_level"))
        end = s.index("\n", start)
        s = s[:start] + f'    var {var} := photo_material("{name}", Color({tint}))' + s[end:]
    s += '''
func photo_material(id: String, tint: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = tint
    m.albedo_texture = load("res://textures/%s_diff.jpg" % id)
    m.normal_enabled = true
    m.normal_texture = load("res://textures/%s_nor.jpg" % id)
    m.roughness_texture = load("res://textures/%s_rough.jpg" % id)
    m.uv1_triplanar = true
    m.uv1_world_triplanar = true
    m.uv1_scale = Vector3(0.5, 0.5, 0.5)
    return m
'''
    open("scripts/main.gd", "w").write(s)
    print("main.gd updated")
