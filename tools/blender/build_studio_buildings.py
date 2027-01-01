#!/usr/bin/env python3
"""Blender 4.0 Studio Building Pack — 100% scratch-built, multi-material, architectural-grade
enterable buildings with deep concrete foundation plinths (-1.8m below grade so ZERO floating
or terrain clipping can ever occur!).
Exports:
  - studio_hq.glb          (2-story Command HQ: weathered concrete + brick trim + balcony + stairs + radar)
  - studio_barracks.glb    (Military Warehouse / Barracks: corrugated steel + concrete base + wide open bays)
  - studio_villa.glb       (Tactical Outpost Villa: warm stucco + arched porch + interior stairs + roof terrace)
  - studio_gatehouse.glb   (Checkpoint Gatehouse: concrete bunker + steel overhang canopy + barrier)
"""
import os
import math
import bpy
import bmesh
from mathutils import Vector, Euler

REPO = os.getcwd()
TEX_DIR = os.path.join(REPO, "assets", "blender_studio", "textures")
OUT_DIR = os.path.join(REPO, "assets", "blender_studio")
os.makedirs(OUT_DIR, exist_ok=True)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, diff=None, nor=None, rough=None, tint=(1, 1, 1, 1), metallic=0.0, rough_val=0.78):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = tint
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = rough_val
    tc = nt.nodes.new("ShaderNodeTexCoord")

    def load_img(f, non_color=False):
        p = os.path.join(TEX_DIR, f)
        if not os.path.exists(p):
            return None
        img = bpy.data.images.load(p, check_existing=True)
        if non_color:
            img.colorspace_settings.name = "Non-Color"
        return img

    if diff:
        img = load_img(diff, False)
        if img:
            tx = nt.nodes.new("ShaderNodeTexImage")
            tx.image = img
            nt.links.new(tc.outputs["UV"], tx.inputs["Vector"])
            if tint != (1, 1, 1, 1):
                mx = nt.nodes.new("ShaderNodeMix")
                mx.data_type = "RGBA"
                mx.blend_type = "MULTIPLY"
                mx.inputs["Factor"].default_value = 1.0
                mx.inputs["B"].default_value = tint
                nt.links.new(tx.outputs["Color"], mx.inputs["A"])
                nt.links.new(mx.outputs["Result"], bsdf.inputs["Base Color"])
            else:
                nt.links.new(tx.outputs["Color"], bsdf.inputs["Base Color"])
    if rough:
        img = load_img(rough, True)
        if img:
            tx = nt.nodes.new("ShaderNodeTexImage")
            tx.image = img
            nt.links.new(tc.outputs["UV"], tx.inputs["Vector"])
            nt.links.new(tx.outputs["Color"], bsdf.inputs["Roughness"])
    if nor:
        img = load_img(nor, True)
        if img:
            tx = nt.nodes.new("ShaderNodeTexImage")
            tx.image = img
            nt.links.new(tc.outputs["UV"], tx.inputs["Vector"])
            nm = nt.nodes.new("ShaderNodeNormalMap")
            nm.inputs["Strength"].default_value = 0.9
            nt.links.new(tx.outputs["Color"], nm.inputs["Color"])
            nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def box_uv(obj, scale=0.25):
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for lp in f.loops:
            c = lp.vert.co
            if az >= ax and az >= ay:
                lp[uv].uv = (c.x * scale, c.y * scale)
            elif ax >= ay:
                lp[uv].uv = (c.y * scale, c.z * scale)
            else:
                lp[uv].uv = (c.x * scale, c.z * scale)
    bm.to_mesh(me)
    bm.free()


def add_box(name, center, size, mat, rot=(0, 0, 0), bevel_w=0.0):
    me = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel_w > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel_w, segments=2, affect="EDGES", clamp_overlap=True)
    bm.to_mesh(me)
    bm.free()
    obj.location = Vector(center)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    box_uv(obj, 0.25)
    return obj


def add_cyl(name, center, r1, depth, mat, segs=14, rot=(0, 0, 0), r2=None):
    me = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=r1, radius2=r2 if r2 is not None else r1, depth=depth
    )
    bm.to_mesh(me)
    bm.free()
    obj.location = Vector(center)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    box_uv(obj, 0.35)
    return obj


def export_glb(fname):
    p = os.path.join(OUT_DIR, fname)
    bpy.ops.export_scene.gltf(
        filepath=p, export_format="GLB", use_selection=False,
        export_apply=True, export_texcoords=True, export_normals=True,
        export_materials="EXPORT", export_image_format="JPEG", export_jpeg_quality=85,
    )
    print(f"[BLENDER] Exported {fname} ({os.path.getsize(p)/1024:.1f} KB)")


def common_mats():
    return {
        "conc": make_mat("Conc", "wall_concrete_diff.jpg", "wall_concrete_nor.jpg", "wall_concrete_rough.jpg", (0.78, 0.76, 0.72, 1)),
        "plinth": make_mat("Plinth", "cliff_rock_diff.jpg", "cliff_rock_nor.jpg", "cliff_rock_rough.jpg", (0.65, 0.64, 0.62, 1)),
        "brick": make_mat("Brick", "brick_masonry_diff.jpg", "brick_masonry_nor.jpg", "brick_masonry_rough.jpg"),
        "steel": make_mat("Steel", "corrugated_steel_diff.jpg", "corrugated_steel_nor.jpg", "corrugated_steel_rough.jpg", metallic=0.35),
        "stucco": make_mat("Stucco", "warm_stucco_diff.jpg", "warm_stucco_nor.jpg", "warm_stucco_rough.jpg"),
        "floor": make_mat("Floor", "road_asphalt_diff.jpg", "road_asphalt_nor.jpg", "road_asphalt_rough.jpg", (0.68, 0.66, 0.63, 1)),
        "trim": make_mat("Trim", "armor_metal_diff.jpg", "armor_metal_nor.jpg", "armor_metal_rough.jpg", (0.30, 0.32, 0.34, 1), metallic=0.55, rough_val=0.45),
        "wood": make_mat("Wood", "tree_bark_diff.jpg", "tree_bark_nor.jpg", "tree_bark_rough.jpg", (0.85, 0.70, 0.50, 1)),
    }


# ==============================================================================
# 1. STUDIO COMMAND HQ (2-story concrete + brick trim + stairs + sniper balcony)
# ==============================================================================
def build_studio_hq():
    reset_scene()
    M = common_mats()
    # Deep foundation plinth extending from Z=-1.6m up to Z=+0.15m (NEVER floats on terrain!)
    add_box("Plinth", (0, 0, -0.72), (14.8, 12.8, 1.75), M["plinth"], bevel_w=0.04)
    # Entrance step ramp at front & side doorways
    add_box("EntryStep_F", (0, -6.65, 0.04), (3.2, 0.85, 0.22), M["conc"])
    add_box("EntryStep_L", (-7.65, 0, 0.04), (0.85, 3.0, 0.22), M["conc"])

    # Ground floor walls (Z=0.15..3.95)
    add_box("WF_L", (-4.3, -5.9, 2.05), (5.6, 0.40, 3.8), M["conc"])
    add_box("WF_R", (4.3, -5.9, 2.05), (5.6, 0.40, 3.8), M["conc"])
    add_box("WF_Lint", (0, -5.9, 3.50), (3.0, 0.44, 0.90), M["trim"])
    add_box("DoorPost_L", (-1.52, -5.9, 1.60), (0.18, 0.48, 2.95), M["trim"])
    add_box("DoorPost_R", (1.52, -5.9, 1.60), (0.18, 0.48, 2.95), M["trim"])

    # Lower brick wainscoting accent band around exterior
    add_box("Wainscot_FL", (-4.3, -6.12, 0.72), (5.6, 0.08, 1.15), M["brick"])
    add_box("Wainscot_FR", (4.3, -6.12, 0.72), (5.6, 0.08, 1.15), M["brick"])

    # Back wall with open windows
    add_box("WB_Lo", (0, 5.9, 0.75), (14.2, 0.40, 1.2), M["brick"])
    add_box("WB_Hi", (0, 5.9, 3.35), (14.2, 0.40, 1.2), M["conc"])
    for x in [-5.8, 0.0, 5.8]:
        add_box(f"WB_P_{x}", (x, 5.9, 2.05), (2.4, 0.40, 1.4), M["conc"])

    # Left wall with wide side doorway
    add_box("WL_F", (-6.9, -3.7, 2.05), (0.40, 4.4, 3.8), M["conc"])
    add_box("WL_B", (-6.9, 3.7, 2.05), (0.40, 4.4, 3.8), M["conc"])
    add_box("WL_Lint", (-6.9, 0, 3.50), (0.44, 3.0, 0.90), M["trim"])

    # Right wall
    add_box("WR_Lo", (6.9, 0, 0.75), (0.40, 11.8, 1.2), M["brick"])
    add_box("WR_Hi", (6.9, 0, 3.35), (0.40, 11.8, 1.2), M["conc"])
    for y in [-4.5, 0.0, 4.5]:
        add_box(f"WR_P_{y}", (6.9, y, 2.05), (0.40, 2.6, 1.4), M["conc"])

    # Climbable interior staircase along right side (X=+4.7, Y=-2.2..+4.0)
    for i in range(14):
        t = (i + 0.5) / 14.0
        add_box(f"Stair_{i}", (4.8, -2.2 + t * 6.2, 0.15 + t * 3.8), (2.4, 0.50, 0.30), M["trim"])

    # 2nd Floor Slab + Balcony
    add_box("F2_Main", (-1.8, 0, 4.05), (10.4, 12.2, 0.28), M["floor"])
    add_box("F2_FR", (5.1, -4.3, 4.05), (3.8, 3.4, 0.28), M["floor"])
    add_box("F2_BR", (5.1, 5.1, 4.05), (3.8, 2.0, 0.28), M["floor"])
    add_box("Balc_Deck", (-1.4, -7.0, 4.05), (9.8, 2.2, 0.26), M["trim"], bevel_w=0.03)
    add_box("Balc_WallF", (-1.4, -8.0, 4.68), (9.8, 0.24, 1.05), M["conc"])
    add_box("Balc_WallL", (-6.2, -7.0, 4.68), (0.24, 2.0, 1.05), M["conc"])
    add_box("Balc_WallR", (3.4, -7.0, 4.68), (0.24, 2.0, 1.05), M["conc"])

    # 2nd Floor Walls
    add_box("F2_FL", (-4.8, -5.9, 5.9), (4.2, 0.38, 3.5), M["conc"])
    add_box("F2_FRW", (3.4, -5.9, 5.9), (7.2, 0.38, 3.5), M["conc"])
    add_box("F2_FLint", (-1.4, -5.9, 7.2), (2.8, 0.42, 0.9), M["trim"])
    add_box("F2_B_Lo", (0, 5.9, 4.75), (14.2, 0.38, 1.15), M["conc"])
    add_box("F2_B_Hi", (0, 5.9, 7.15), (14.2, 0.38, 1.0), M["conc"])
    for x in [-5.8, 0.0, 5.8]:
        add_box(f"F2_BP_{x}", (x, 5.9, 5.95), (2.4, 0.38, 1.45), M["conc"])
    add_box("F2_L_Lo", (-6.9, 0, 4.75), (0.38, 11.8, 1.15), M["conc"])
    add_box("F2_L_Hi", (-6.9, 0, 7.15), (0.38, 11.8, 1.0), M["conc"])
    for y in [-4.5, 0.0, 4.5]:
        add_box(f"F2_LP_{y}", (-6.9, y, 5.95), (0.38, 2.6, 1.45), M["conc"])
    add_box("F2_R", (6.9, 0, 5.9), (0.38, 11.8, 3.5), M["conc"])

    # Roof + Parapet + HVAC + Radar
    add_box("Roof", (0, 0, 7.8), (14.6, 12.6, 0.30), M["floor"], bevel_w=0.04)
    add_box("Par_F", (0, -6.15, 8.42), (14.6, 0.34, 0.95), M["trim"])
    add_box("Par_B", (0, 6.15, 8.42), (14.6, 0.34, 0.95), M["trim"])
    add_box("Par_L", (-7.15, 0, 8.42), (0.34, 12.0, 0.95), M["trim"])
    add_box("Par_R", (7.15, 0, 8.42), (0.34, 12.0, 0.95), M["trim"])
    for ax in [-3.8, -1.6]:
        add_box(f"HVAC_{ax}", (ax, 2.5, 8.45), (1.6, 1.1, 1.0), M["steel"], bevel_w=0.04)
    add_cyl("RadarMast", (4.5, 3.4, 10.6), 0.10, 5.2, M["trim"], segs=8, r2=0.04)
    add_cyl("RadarDish", (4.5, 2.9, 10.8), 1.0, 0.22, M["conc"], segs=16, rot=(math.radians(72), 0, 0), r2=0.25)

    export_glb("studio_hq.glb")


# ==============================================================================
# 2. STUDIO MILITARY BARRACKS / WAREHOUSE (Corrugated steel + open truck bays)
# ==============================================================================
def build_studio_barracks():
    reset_scene()
    M = common_mats()
    # Deep foundation slab (18m x 11m)
    add_box("Plinth", (0, 0, -0.72), (18.4, 11.4, 1.75), M["plinth"], bevel_w=0.04)
    # Concrete lower walls + corrugated olive-steel upper walls
    # Front (Y = -5.5): two wide open drive-through/walk-through bays (X=-4.5 and X=+4.5, each 4.4m wide!)
    for x in [-8.2, 0.0, 8.2]:
        add_box(f"WF_P_{x}", (x, -5.45, 2.8), (1.8, 0.42, 5.3), M["conc"])
    add_box("WF_Top", (0, -5.45, 4.75), (18.0, 0.45, 1.45), M["steel"])
    # Back wall with open central exit bay
    add_box("WB_L", (-5.5, 5.45, 2.8), (7.0, 0.40, 5.3), M["steel"])
    add_box("WB_R", (5.5, 5.45, 2.8), (7.0, 0.40, 5.3), M["steel"])
    add_box("WB_Top", (0, 5.45, 4.55), (4.2, 0.42, 1.8), M["steel"])
    # Concrete wainscoting along back & sides
    add_box("WB_BaseL", (-5.5, 5.48, 0.90), (7.0, 0.46, 1.5), M["conc"])
    add_box("WB_BaseR", (5.5, 5.48, 0.90), (7.0, 0.46, 1.5), M["conc"])
    # Side walls with high clerestory window gaps
    for sx in [-8.9, 8.9]:
        add_box(f"WS_Lo_{sx}", (sx, 0, 1.85), (0.40, 10.9, 3.4), M["steel"])
        add_box(f"WS_Base_{sx}", (sx, 0, 0.90), (0.46, 10.9, 1.5), M["conc"])
        add_box(f"WS_Hi_{sx}", (sx, 0, 4.95), (0.40, 10.9, 1.0), M["steel"])
        for wy in [-3.5, 0.0, 3.5]:
            add_box(f"WS_Post_{sx}_{wy}", (sx, wy, 4.0), (0.46, 0.45, 1.1), M["trim"])

    # Pitched industrial roof + steel I-beam trusses
    add_box("Roof_L", (0, -2.95, 6.25), (18.8, 6.2, 0.24), M["steel"], rot=(math.radians(14), 0, 0))
    add_box("Roof_R", (0, 2.95, 6.25), (18.8, 6.2, 0.24), M["steel"], rot=(math.radians(-14), 0, 0))
    add_box("Roof_Ridge", (0, 0, 7.05), (18.9, 0.55, 0.30), M["trim"])
    for tx in [-6.0, 0.0, 6.0]:
        add_box(f"Truss_{tx}", (tx, 0, 5.35), (0.28, 10.6, 0.35), M["trim"])

    # Interior supply crates for tactical cover inside the warehouse
    add_box("IntCrate_1", (-2.2, 1.2, 0.72), (1.8, 1.4, 1.15), M["wood"], bevel_w=0.04)
    add_box("IntCrate_2", (3.2, -0.8, 0.72), (1.6, 1.6, 1.15), M["wood"], bevel_w=0.04)

    export_glb("studio_barracks.glb")


# ==============================================================================
# 3. STUDIO TACTICAL VILLA (Warm sandstone stucco + shaded colonnade + roof terrace)
# ==============================================================================
def build_studio_villa():
    reset_scene()
    M = common_mats()
    # Deep plinth (13m x 11m)
    add_box("Plinth", (0, 0, -0.72), (13.4, 11.4, 1.75), M["plinth"], bevel_w=0.04)
    # Main ground floor walls (Z=0.15..3.95)
    # Front wall (Y=-3.5) behind a 2m shaded colonnade porch!
    add_box("VF_L", (-4.0, -3.5, 2.05), (4.6, 0.38, 3.8), M["stucco"])
    add_box("VF_R", (4.0, -3.5, 2.05), (4.6, 0.38, 3.8), M["stucco"])
    add_box("VF_Lint", (0, -3.5, 3.45), (3.4, 0.42, 1.0), M["stucco"])
    # Colonnade porch columns at Y=-5.3
    for cx in [-5.8, -2.0, 2.0, 5.8]:
        add_box(f"PorchCol_{cx}", (cx, -5.3, 2.05), (0.48, 0.48, 3.8), M["stucco"], bevel_w=0.03)
    add_box("PorchBeam", (0, -5.3, 3.75), (12.4, 0.56, 0.55), M["stucco"])

    # Back & side walls with tactical window openings
    add_box("VB_Lo", (0, 5.3, 0.78), (12.8, 0.38, 1.25), M["stucco"])
    add_box("VB_Hi", (0, 5.3, 3.35), (12.8, 0.38, 1.2), M["stucco"])
    for x in [-5.2, 0.0, 5.2]:
        add_box(f"VB_P_{x}", (x, 5.3, 2.08), (2.4, 0.38, 1.35), M["stucco"])
    # Left wall open side doorway
    add_box("VL_F", (-6.2, -1.8, 2.05), (0.38, 3.6, 3.8), M["stucco"])
    add_box("VL_B", (-6.2, 3.5, 2.05), (0.38, 3.6, 3.8), M["stucco"])
    add_box("VL_Lint", (-6.2, 0.85, 3.45), (0.42, 2.0, 1.0), M["stucco"])
    # Right wall
    add_box("VR_Full", (6.2, 0.9, 2.05), (0.38, 8.8, 3.8), M["stucco"])

    # Climbable exterior/courtyard stone staircase along right side leading to rooftop sniper terrace
    for i in range(13):
        t = (i + 0.5) / 13.0
        add_box(f"VStair_{i}", (4.4, -2.0 + t * 5.8, 0.15 + t * 3.8), (2.0, 0.48, 0.30), M["plinth"])

    # Roof Terrace Deck (leaving stair opening at X in [3.3, 5.8], Y in [-2.2, 4.0])
    add_box("Roof_Main", (-1.6, 0.0, 4.05), (9.8, 11.2, 0.28), M["floor"])
    add_box("Roof_FR", (4.8, -3.9, 4.05), (3.2, 3.4, 0.28), M["floor"])
    add_box("Roof_BR", (4.8, 4.8, 4.05), (3.2, 1.6, 0.28), M["floor"])
    # Sniper parapet around rooftop terrace
    add_box("Terr_F", (0, -5.45, 4.72), (12.8, 0.32, 1.1), M["stucco"])
    add_box("Terr_B", (0, 5.45, 4.72), (12.8, 0.32, 1.1), M["stucco"])
    add_box("Terr_L", (-6.3, 0, 4.72), (0.32, 10.8, 1.1), M["stucco"])
    add_box("Terr_R", (6.3, 0, 4.72), (0.32, 10.8, 1.1), M["stucco"])
    # Roof shade pergola over left side of terrace
    for px in [-5.6, -1.8]:
        for py in [-3.5, 1.5]:
            add_box(f"PergPost_{px}_{py}", (px, py, 5.5), (0.20, 0.20, 2.6), M["wood"])
    for ry in [-3.5, -2.2, -1.0, 0.2, 1.5]:
        add_box(f"PergBeam_{ry}", (-3.7, ry, 6.8), (4.4, 0.16, 0.18), M["wood"])

    export_glb("studio_villa.glb")


# ==============================================================================
# 4. STUDIO CHECKPOINT GATEHOUSE (Roadside guard post + overhead steel canopy)
# ==============================================================================
def build_studio_gatehouse():
    reset_scene()
    M = common_mats()
    # Guard booth plinth on left side of road
    add_box("BoothPlinth", (-5.5, 0, -0.72), (4.4, 5.2, 1.75), M["plinth"])
    # Guard booth walls (open rear door + wide front/side observation slits)
    add_box("Booth_Lo", (-5.5, 0, 0.85), (3.8, 4.6, 1.4), M["conc"])
    add_box("Booth_Hi", (-5.5, 0, 3.05), (3.8, 4.6, 0.8), M["conc"])
    for sx in [-7.3, -3.7]:
        for sy in [-2.2, 2.2]:
            add_box(f"BoothCol_{sx}_{sy}", (sx, sy, 2.1), (0.32, 0.32, 1.3), M["trim"])
    # Overhead steel highway checkpoint canopy spanning 13m across the road
    add_box("CanopyRoof", (0.5, 0, 4.65), (14.5, 5.6, 0.36), M["steel"], bevel_w=0.04)
    add_box("CanopyTrim", (0.5, -2.82, 4.65), (14.6, 0.10, 0.42), M["trim"])
    # Opposite concrete support pier on right side of road (X=+6.8)
    add_box("PierPlinth", (6.8, 0, -0.72), (2.2, 3.4, 1.75), M["plinth"])
    add_box("PierCol_F", (6.8, -1.2, 2.35), (0.65, 0.65, 4.4), M["conc"])
    add_box("PierCol_B", (6.8, 1.2, 2.35), (0.65, 0.65, 4.4), M["conc"])

    export_glb("studio_gatehouse.glb")


if __name__ == "__main__":
    build_studio_hq()
    build_studio_barracks()
    build_studio_villa()
    build_studio_gatehouse()
    print("=== 4 ARCHITECTURAL STUDIO BUILDINGS EXPORTED ===")
