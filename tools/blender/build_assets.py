#!/usr/bin/env python3
"""Blender 4.0 headless 3D modeling studio script for Operation Vanguard.
Builds detailed, UV-mapped, PBR-textured game-ready GLB assets from scratch:
  - tactical_hq_building.glb (2-story enterable HQ with doorways, stairs, balcony, roof gear)
  - armored_mrap.glb         (armored tactical vehicle with wheels, turret, .50 cal, armor plates)
  - guard_watchtower.glb     (elevated military watchtower with stairs, parapet, corrugated roof)
  - sandbag_bunker.glb       (curved sculpted sandbag emplacement + stakes)
  - realistic_tree_oak.glb   (branching trunk + alpha-cutout leaf cluster cards)
  - realistic_tree_pine.glb  (alpine conifer with layered bough cards)
  - realistic_grass_clump.glb(curved multi-card real alpha grass tuft for MultiMesh fields)
"""
import os
import sys
import math
import random
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

REPO = os.getcwd()
TEX_DIR = os.path.join(REPO, "assets", "blender_studio", "textures")
OUT_DIR = os.path.join(REPO, "assets", "blender_studio")
os.makedirs(OUT_DIR, exist_ok=True)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_pbr_mat(name: str, diff_file: str = None, nor_file: str = None, rough_file: str = None,
                 base_color=(0.5, 0.5, 0.5, 1.0), metallic: float = 0.0, roughness: float = 0.75,
                 alpha_clip: bool = False, uv_scale: float = 1.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = base_color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness

    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (uv_scale, uv_scale, uv_scale)
    nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])

    def load_img(fname, non_color=False):
        p = os.path.join(TEX_DIR, fname)
        if not os.path.exists(p):
            return None
        img = bpy.data.images.load(p, check_existing=True)
        if non_color:
            img.colorspace_settings.name = "Non-Color"
        return img

    if diff_file:
        img = load_img(diff_file, False)
        if img:
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = img
            nt.links.new(mp.outputs["Vector"], tex.inputs["Vector"])
            if base_color != (1.0, 1.0, 1.0, 1.0) and not alpha_clip:
                mix = nt.nodes.new("ShaderNodeMix")
                mix.data_type = "RGBA"
                mix.blend_type = "MULTIPLY"
                mix.inputs["Factor"].default_value = 1.0
                mix.inputs["B"].default_value = base_color
                nt.links.new(tex.outputs["Color"], mix.inputs["A"])
                nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
            else:
                nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
            if alpha_clip:
                nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
                mat.blend_method = "CLIP"
                mat.alpha_threshold = 0.45
                mat.use_backface_culling = False

    if rough_file:
        img = load_img(rough_file, True)
        if img:
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = img
            nt.links.new(mp.outputs["Vector"], tex.inputs["Vector"])
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Roughness"])

    if nor_file:
        img = load_img(nor_file, True)
        if img:
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = img
            nt.links.new(mp.outputs["Vector"], tex.inputs["Vector"])
            nrm = nt.nodes.new("ShaderNodeNormalMap")
            nrm.inputs["Strength"].default_value = 0.85
            nt.links.new(tex.outputs["Color"], nrm.inputs["Color"])
            nt.links.new(nrm.outputs["Normal"], bsdf.inputs["Normal"])

    return mat


def box_uv_project(obj, scale: float = 0.35):
    """Clean triplanar-like box UV projection directly in bmesh (works headless without viewport)."""
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x * scale, co.y * scale
            elif ax >= ay:
                u, v = co.y * scale, co.z * scale
            else:
                u, v = co.x * scale, co.z * scale
            loop[uv_layer].uv = (u, v)
    bm.to_mesh(me)
    bm.free()


def add_box(name, center, size, mat, rot=(0, 0, 0), bevel_w=0.0):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel_w > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel_w, segments=2, affect="EDGES", clamp_overlap=True)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = Vector(center)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    box_uv_project(obj, 0.25)
    return obj


def add_cyl(name, center, radius, depth, mat, segs=16, rot=(0, 0, 0), r2=None):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=radius, radius2=r2 if r2 is not None else radius, depth=depth
    )
    bm.to_mesh(mesh)
    bm.free()
    obj.location = Vector(center)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    box_uv_project(obj, 0.4)
    return obj


def export_glb(filename: str):
    out_path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=False,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="JPEG",
        export_jpeg_quality=85,
    )
    kb = os.path.getsize(out_path) / 1024.0
    print(f"[BLENDER] Exported {filename} ({kb:.1f} KB)")


# ==============================================================================
# 1. TACTICAL HQ BUILDING (2-story enterable with wide doorways, stairs, balcony)
# ==============================================================================
def build_tactical_hq():
    reset_scene()
    m_wall = make_pbr_mat("HQ_Concrete", "wall_concrete_diff.jpg", "wall_concrete_nor.jpg", "wall_concrete_rough.jpg",
                          base_color=(0.94, 0.90, 0.84, 1.0))
    m_trim = make_pbr_mat("HQ_Trim", "wall_concrete_diff.jpg", "wall_concrete_nor.jpg", "wall_concrete_rough.jpg",
                          base_color=(0.45, 0.43, 0.40, 1.0))
    m_floor = make_pbr_mat("HQ_Floor", "road_asphalt_diff.jpg", "road_asphalt_nor.jpg", "road_asphalt_rough.jpg",
                           base_color=(0.75, 0.72, 0.68, 1.0))
    m_metal = make_pbr_mat("HQ_Metal", "armor_metal_diff.jpg", "armor_metal_nor.jpg", "armor_metal_rough.jpg",
                           base_color=(0.35, 0.37, 0.38, 1.0), metallic=0.65, roughness=0.45)
    m_glass = make_pbr_mat("HQ_Glass", base_color=(0.08, 0.14, 0.18, 1.0), metallic=0.1, roughness=0.12)
    m_wood = make_pbr_mat("HQ_Wood", "tree_bark_diff.jpg", "tree_bark_nor.jpg", "tree_bark_rough.jpg",
                          base_color=(0.75, 0.60, 0.44, 1.0))

    # Ground floor slab (14m wide X, 12m deep Y, Z-up in Blender -> Y-up in glTF)
    add_box("GroundSlab", (0, 0, 0.12), (14.4, 12.4, 0.24), m_floor, bevel_w=0.04)

    # Outer walls Ground Floor (height 3.8m, thickness 0.38m)
    # Front wall (Y = -6.0): wide center doorway X in [-1.4, +1.4], height 2.9m
    add_box("Wall_Front_L", (-4.2, -5.85, 2.02), (5.6, 0.38, 3.8), m_wall)
    add_box("Wall_Front_R", (4.2, -5.85, 2.02), (5.6, 0.38, 3.8), m_wall)
    add_box("Wall_Front_Lintel", (0.0, -5.85, 3.47), (2.8, 0.42, 0.90), m_trim, bevel_w=0.03)
    # Doorway pillars / frame
    add_box("DoorFrame_L", (-1.42, -5.85, 1.56), (0.16, 0.46, 2.92), m_metal)
    add_box("DoorFrame_R", (1.42, -5.85, 1.56), (0.16, 0.46, 2.92), m_metal)

    # Back wall (Y = +5.85): solid with 2 high tactical window openings
    add_box("Wall_Back_Low", (0, 5.85, 0.72), (14.0, 0.38, 1.2), m_wall)
    add_box("Wall_Back_Top", (0, 5.85, 3.32), (14.0, 0.38, 1.2), m_wall)
    for x in [-5.8, 0.0, 5.8]:
        add_box(f"Wall_Back_Pillar_{x}", (x, 5.85, 2.02), (2.4, 0.38, 1.4), m_wall)
    for wx in [-2.9, 2.9]:
        add_box(f"WinSill_B_{wx}", (wx, 5.85, 1.32), (3.4, 0.50, 0.12), m_trim)

    # Left wall (X = -6.85): wide side doorway Y in [-1.3, 1.3]
    add_box("Wall_Left_F", (-6.85, -3.6, 2.02), (0.38, 4.6, 3.8), m_wall)
    add_box("Wall_Left_B", (-6.85, 3.6, 2.02), (0.38, 4.6, 3.8), m_wall)
    add_box("Wall_Left_Lintel", (-6.85, 0.0, 3.47), (0.42, 2.6, 0.90), m_trim)

    # Right wall (X = +6.85): window cutouts
    add_box("Wall_Right_Low", (6.85, 0, 0.72), (0.38, 11.7, 1.2), m_wall)
    add_box("Wall_Right_Top", (6.85, 0, 3.32), (0.38, 11.7, 1.2), m_wall)
    for y in [-4.5, 0.0, 4.5]:
        add_box(f"Wall_Right_P_{y}", (6.85, y, 2.02), (0.38, 2.6, 1.4), m_wall)

    # Interior partition wall with wide open tactical archway
    add_box("IntWall_L", (-3.8, 0.5, 2.02), (5.8, 0.28, 3.6), m_wall)
    add_box("IntWall_Lintel", (0.5, 0.5, 3.32), (3.0, 0.28, 1.0), m_trim)

    # Climbable wide interior staircase along right-back (X = +4.6, Y from -2.2 up to +4.2, Z from 0.24 to 3.92)
    steps = 14
    z0, z1 = 0.24, 3.92
    y0, y1 = -2.2, 4.0
    dz = (z1 - z0) / steps
    dy = (y1 - y0) / steps
    for i in range(steps):
        sz = z0 + (i + 0.5) * dz
        sy = y0 + (i + 0.5) * dy
        add_box(f"Stair_{i}", (4.7, sy, sz - dz * 0.15), (2.4, dy + 0.08, dz + 0.08), m_trim)
    # Stair railing
    add_box("StairRail", (3.5, 0.9, 2.9), (0.08, 6.4, 0.10), m_metal, rot=(math.atan2(z1 - z0, y1 - y0), 0, 0))

    # 2nd Floor Slab (leaving stairwell opening at X in [3.4, 6.4], Y in [-2.6, 4.2])
    add_box("Floor2_Main", (-1.8, 0.0, 4.02), (10.4, 12.2, 0.28), m_floor)
    add_box("Floor2_FrontR", (5.1, -4.3, 4.02), (3.8, 3.4, 0.28), m_floor)
    add_box("Floor2_BackR", (5.1, 5.1, 4.02), (3.8, 2.0, 0.28), m_floor)
    # Front tactical balcony extending to Y = -7.8
    add_box("Balcony_Slab", (-1.5, -6.9, 4.02), (9.6, 2.0, 0.24), m_trim, bevel_w=0.03)
    add_box("Balcony_Wall_F", (-1.5, -7.82, 4.65), (9.6, 0.22, 1.05), m_wall, bevel_w=0.02)
    add_box("Balcony_Wall_L", (-6.2, -6.9, 4.65), (0.22, 1.8, 1.05), m_wall)
    add_box("Balcony_Wall_R", (3.2, -6.9, 4.65), (0.22, 1.8, 1.05), m_wall)

    # 2nd Floor Walls (Z from 4.16 to 7.66)
    # Front wall with open balcony doorway X in [-2.8, -0.2]
    add_box("F2_Front_L", (-4.8, -5.85, 5.9), (4.0, 0.36, 3.5), m_wall)
    add_box("F2_Front_R", (3.4, -5.85, 5.9), (7.2, 0.36, 3.5), m_wall)
    add_box("F2_Front_Lintel", (-1.5, -5.85, 7.2), (2.6, 0.40, 0.9), m_trim)
    # Back, Left, Right 2nd floor walls with sniper windows
    add_box("F2_Back_Low", (0, 5.85, 4.72), (14.0, 0.36, 1.15), m_wall)
    add_box("F2_Back_Top", (0, 5.85, 7.15), (14.0, 0.36, 1.0), m_wall)
    for x in [-5.8, 0.0, 5.8]:
        add_box(f"F2_Back_P_{x}", (x, 5.85, 5.95), (2.4, 0.36, 1.45), m_wall)
    add_box("F2_Left_Low", (-6.85, 0, 4.72), (0.36, 11.7, 1.15), m_wall)
    add_box("F2_Left_Top", (-6.85, 0, 7.15), (0.36, 11.7, 1.0), m_wall)
    for y in [-4.5, 0.0, 4.5]:
        add_box(f"F2_Left_P_{y}", (-6.85, y, 5.95), (0.36, 2.6, 1.45), m_wall)
    add_box("F2_Right", (6.85, 0, 5.9), (0.36, 11.7, 3.5), m_wall)

    # Roof Slab + Parapet walls + Tactical rooftop props (AC units, radar dish, antenna)
    add_box("Roof_Slab", (0, 0, 7.78), (14.5, 12.5, 0.30), m_floor, bevel_w=0.04)
    add_box("Parapet_F", (0, -6.1, 8.38), (14.5, 0.32, 0.90), m_trim)
    add_box("Parapet_B", (0, 6.1, 8.38), (14.5, 0.32, 0.90), m_trim)
    add_box("Parapet_L", (-7.1, 0, 8.38), (0.32, 12.0, 0.90), m_trim)
    add_box("Parapet_R", (7.1, 0, 8.38), (0.32, 12.0, 0.90), m_trim)

    # Rooftop HVAC units
    for ax, ay in [(-3.8, 2.5), (-1.8, 2.5)]:
        add_box(f"HVAC_{ax}", (ax, ay, 8.45), (1.5, 1.1, 1.0), m_metal, bevel_w=0.04)
        add_cyl(f"HVAC_Fan_{ax}", (ax, ay, 8.98), 0.38, 0.08, m_glass, segs=12)

    # Rooftop Comms Mast + Dish
    add_cyl("Mast", (4.5, 3.5, 10.6), 0.09, 5.4, m_metal, segs=8, r2=0.04)
    add_cyl("RadarDish", (4.5, 3.1, 10.8), 0.95, 0.22, m_trim, segs=16, rot=(math.radians(72), 0, 0), r2=0.25)

    # Interior tactical briefing table & crate (non-blocking)
    add_box("BriefTable", (-3.2, -2.5, 0.95), (2.2, 1.1, 0.10), m_wood)
    for lx in [-4.1, -2.3]:
        for ly in [-2.9, -2.1]:
            add_box(f"TLeg_{lx}_{ly}", (lx, ly, 0.56), (0.08, 0.08, 0.72), m_metal)

    # Exterior facade pilasters for architectural depth
    for px in [-6.9, -2.5, 2.5, 6.9]:
        add_box(f"Pilaster_F_{px}", (px, -6.08, 3.95), (0.45, 0.22, 7.6), m_trim)

    export_glb("tactical_hq_building.glb")


# ==============================================================================
# 2. ARMORED MRAP / HUMVEE VEHICLE
# ==============================================================================
def build_armored_mrap():
    reset_scene()
    m_armor = make_pbr_mat("MRAP_Armor", "armor_metal_diff.jpg", "armor_metal_nor.jpg", "armor_metal_rough.jpg",
                           base_color=(0.95, 0.92, 0.80, 1.0), metallic=0.25, roughness=0.62)
    m_dark = make_pbr_mat("MRAP_Steel", "armor_metal_diff.jpg", "armor_metal_nor.jpg", "armor_metal_rough.jpg",
                          base_color=(0.22, 0.23, 0.24, 1.0), metallic=0.72, roughness=0.42)
    m_tire = make_pbr_mat("MRAP_Tire", "road_asphalt_diff.jpg", "road_asphalt_nor.jpg", "road_asphalt_rough.jpg",
                          base_color=(0.14, 0.14, 0.15, 1.0), metallic=0.0, roughness=0.90)
    m_glass = make_pbr_mat("MRAP_Glass", base_color=(0.06, 0.14, 0.18, 1.0), metallic=0.15, roughness=0.08)
    m_light = make_pbr_mat("MRAP_Headlight", base_color=(1.0, 0.95, 0.80, 1.0), roughness=0.1)
    m_tail = make_pbr_mat("MRAP_Taillight", base_color=(0.85, 0.10, 0.08, 1.0), roughness=0.2)

    # Chassis & armored V-hull
    add_box("Chassis", (0, 0, 0.72), (2.15, 5.1, 0.42), m_dark, bevel_w=0.05)
    # Main crew cabin
    add_box("Cabin", (0, -0.45, 1.56), (2.28, 3.35, 1.32), m_armor, bevel_w=0.07)
    # Hood (forward +Y)
    add_box("Hood", (0, 1.85, 1.36), (1.92, 1.65, 0.78), m_armor, bevel_w=0.06)
    # Front grille + vents
    add_box("Grille", (0, 2.68, 1.30), (1.55, 0.10, 0.52), m_dark)
    for gx in [-0.55, -0.28, 0.0, 0.28, 0.55]:
        add_box(f"GrilleBar_{gx}", (gx, 2.74, 1.30), (0.06, 0.06, 0.44), m_armor)
    # Heavy front bullbar bumper
    add_box("FrontBumper", (0, 2.86, 0.88), (2.32, 0.32, 0.32), m_dark, bevel_w=0.04)
    add_box("Bullbar_Top", (0, 2.94, 1.48), (1.75, 0.08, 0.08), m_dark)
    for bx in [-0.82, -0.35, 0.35, 0.82]:
        add_box(f"Bullbar_Post_{bx}", (bx, 2.94, 1.20), (0.08, 0.08, 0.58), m_dark)
    # Rear bumper + tow shackles
    add_box("RearBumper", (0, -2.52, 0.82), (2.28, 0.28, 0.28), m_dark, bevel_w=0.03)

    # Armored windshield & side windows
    add_box("Windshield_L", (-0.48, 1.24, 1.88), (0.82, 0.08, 0.48), m_glass, rot=(math.radians(-16), 0, 0))
    add_box("Windshield_R", (0.48, 1.24, 1.88), (0.82, 0.08, 0.48), m_glass, rot=(math.radians(-16), 0, 0))
    for sy in [0.45, -0.55, -1.45]:
        add_box(f"SideWin_L_{sy}", (-1.15, sy, 1.84), (0.06, 0.68, 0.42), m_glass)
        add_box(f"SideWin_R_{sy}", (1.15, sy, 1.84), (0.06, 0.68, 0.42), m_glass)

    # Wheel arches / fenders
    for sx in [-1.14, 1.14]:
        for sy in [1.75, -1.65]:
            add_box(f"Fender_{sx}_{sy}", (sx, sy, 1.22), (0.34, 1.38, 0.14), m_armor, bevel_w=0.02)

    # 4 Detailed Wheels (rubber tire + recessed steel rim + hubcap + axle)
    for sy in [1.75, -1.65]:
        add_cyl(f"Axle_{sy}", (0, sy, 0.58), 0.11, 2.25, m_dark, segs=10, rot=(0, math.radians(90), 0))
        for sx in [-1.12, 1.12]:
            add_cyl(f"Tire_{sx}_{sy}", (sx, sy, 0.58), 0.58, 0.40, m_tire, segs=20, rot=(0, math.radians(90), 0))
            add_cyl(f"Rim_{sx}_{sy}", (sx + (0.04 if sx > 0 else -0.04), sy, 0.58), 0.31, 0.36, m_armor, segs=14, rot=(0, math.radians(90), 0))
            add_cyl(f"Hub_{sx}_{sy}", (sx + (0.08 if sx > 0 else -0.08), sy, 0.58), 0.12, 0.34, m_dark, segs=10, rot=(0, math.radians(90), 0))

    # Rear Spare Tire
    add_cyl("SpareTire", (0.0, -2.38, 1.48), 0.52, 0.34, m_tire, segs=18, rot=(math.radians(90), 0, 0))
    add_cyl("SpareRim", (0.0, -2.42, 1.48), 0.28, 0.30, m_armor, segs=12, rot=(math.radians(90), 0, 0))

    # Roof Turret Ring + Gun Shield + Mounted .50 Cal HMG
    add_cyl("TurretRing", (0.0, -0.25, 2.30), 0.62, 0.18, m_dark, segs=18)
    add_box("GunShield_F", (0.0, 0.22, 2.66), (0.86, 0.08, 0.62), m_armor, bevel_w=0.02)
    add_box("GunShield_L", (-0.48, 0.02, 2.64), (0.08, 0.48, 0.56), m_armor, rot=(0, 0, math.radians(24)))
    add_box("GunShield_R", (0.48, 0.02, 2.64), (0.08, 0.48, 0.56), m_armor, rot=(0, 0, math.radians(-24)))
    # .50 cal receiver, barrel, ammo box
    add_box("HMG_Receiver", (0.0, 0.05, 2.74), (0.16, 0.62, 0.18), m_dark, bevel_w=0.02)
    add_cyl("HMG_Barrel", (0.0, 0.88, 2.76), 0.032, 1.15, m_dark, segs=10, rot=(math.radians(90), 0, 0))
    add_box("HMG_Ammo", (-0.18, 0.08, 2.68), (0.18, 0.28, 0.22), m_armor)

    # Headlights, Taillights, Exhaust Stack, Whip Antenna
    for lx in [-0.72, 0.72]:
        add_cyl(f"Headlight_{lx}", (lx, 2.70, 1.32), 0.11, 0.08, m_light, segs=12, rot=(math.radians(90), 0, 0))
        add_box(f"Taillight_{lx}", (lx, -2.14, 1.15), (0.24, 0.08, 0.12), m_tail)
    add_cyl("ExhaustStack", (1.20, -1.25, 1.75), 0.06, 1.45, m_dark, segs=10)
    add_cyl("WhipAntenna", (-0.98, -1.95, 3.05), 0.018, 2.4, m_dark, segs=6, r2=0.006)

    export_glb("armored_mrap.glb")


# ==============================================================================
# 3. GUARD WATCHTOWER (Climbable with ramp/stairs, sandbagged parapet, roof)
# ==============================================================================
def build_guard_watchtower():
    reset_scene()
    m_wood = make_pbr_mat("WT_Wood", "tree_bark_diff.jpg", "tree_bark_nor.jpg", "tree_bark_rough.jpg",
                          base_color=(0.82, 0.68, 0.50, 1.0))
    m_conc = make_pbr_mat("WT_Conc", "wall_concrete_diff.jpg", "wall_concrete_nor.jpg", "wall_concrete_rough.jpg",
                          base_color=(0.70, 0.68, 0.64, 1.0))
    m_metal = make_pbr_mat("WT_Metal", "armor_metal_diff.jpg", "armor_metal_nor.jpg", "armor_metal_rough.jpg",
                           base_color=(0.35, 0.37, 0.36, 1.0), metallic=0.65, roughness=0.48)
    m_bag = make_pbr_mat("WT_Sandbag", "wall_concrete_diff.jpg", "wall_concrete_nor.jpg", "wall_concrete_rough.jpg",
                         base_color=(0.76, 0.66, 0.48, 1.0), roughness=0.92)

    # 4 concrete footings + heavy timber corner posts (up to Z=8.4)
    for sx in [-1.85, 1.85]:
        for sy in [-1.85, 1.85]:
            add_box(f"Footing_{sx}_{sy}", (sx, sy, 0.35), (0.65, 0.65, 0.70), m_conc, bevel_w=0.04)
            add_box(f"Post_{sx}_{sy}", (sx, sy, 4.35), (0.26, 0.26, 8.1), m_wood)

    # Cross bracing between legs
    for z in [1.8, 3.8]:
        add_box(f"Beam_F_{z}", (0, -1.85, z), (3.8, 0.16, 0.18), m_wood)
        add_box(f"Beam_B_{z}", (0, 1.85, z), (3.8, 0.16, 0.18), m_wood)
        add_box(f"Beam_L_{z}", (-1.85, 0, z), (0.16, 3.8, 0.18), m_wood)
        add_box(f"Beam_R_{z}", (1.85, 0, z), (0.16, 3.8, 0.18), m_wood)

    # Guard Platform Deck at Z = 5.2
    add_box("Deck", (0, 0, 5.2), (4.5, 4.5, 0.24), m_wood, bevel_w=0.03)
    # Waist-high wooden + sandbag cover parapet (open on right-rear for stair entry)
    add_box("Parapet_F", (0, -2.1, 5.85), (4.4, 0.22, 1.1), m_wood)
    add_box("Parapet_B", (0, 2.1, 5.85), (4.4, 0.22, 1.1), m_wood)
    add_box("Parapet_L", (-2.1, 0, 5.85), (0.22, 4.0, 1.1), m_wood)
    add_box("Parapet_R_Half", (2.1, -1.0, 5.85), (0.22, 2.1, 1.1), m_wood)
    # Sandbags lining the front parapet
    for bx in [-1.4, -0.5, 0.4, 1.3]:
        add_box(f"TopBag_{bx}", (bx, -1.82, 5.55), (0.82, 0.36, 0.28), m_bag, bevel_w=0.07)
        add_box(f"TopBag2_{bx}", (bx + 0.12, -1.82, 5.82), (0.80, 0.36, 0.28), m_bag, bevel_w=0.07)

    # Sloped corrugated metal roof at Z = 8.45
    add_box("Roof", (0, 0, 8.55), (5.2, 5.2, 0.18), m_metal, rot=(math.radians(7), 0, 0), bevel_w=0.02)
    for rx in range(-5, 6):
        add_box(f"RoofRib_{rx}", (rx * 0.46, 0, 8.66), (0.08, 5.1, 0.06), m_metal, rot=(math.radians(7), 0, 0))

    # Exterior climbable staircase along +X side (X = +2.8, Y from -2.0 up to +1.8, Z 0..5.2)
    steps = 16
    for i in range(steps):
        t = (i + 0.5) / steps
        add_box(f"TowerStep_{i}", (2.75, -2.0 + t * 3.8, t * 5.2), (1.15, 0.34, 0.14), m_wood)
    add_box("TowerHandrail", (3.30, -0.1, 3.2), (0.08, 6.2, 0.08), m_metal, rot=(math.atan2(5.2, 3.8), 0, 0))

    export_glb("guard_watchtower.glb")


# ==============================================================================
# 4. SCULPTED SANDBAG BUNKER (Crouch-cover tactical emplacement)
# ==============================================================================
def build_sandbag_bunker():
    reset_scene()
    m_bag = make_pbr_mat("SB_Cloth", "wall_concrete_diff.jpg", "wall_concrete_nor.jpg", "wall_concrete_rough.jpg",
                         base_color=(0.74, 0.65, 0.48, 1.0), roughness=0.95)
    m_wood = make_pbr_mat("SB_Stake", "tree_bark_diff.jpg", "tree_bark_nor.jpg", "tree_bark_rough.jpg",
                          base_color=(0.60, 0.46, 0.32, 1.0))
    m_crate = make_pbr_mat("SB_Ammo", "armor_metal_diff.jpg", "armor_metal_nor.jpg", "armor_metal_rough.jpg",
                           base_color=(0.35, 0.42, 0.26, 1.0), metallic=0.2, roughness=0.65)

    rng = random.Random(42)
    radius = 2.6
    for row in range(4):
        n_bags = 9 - (row % 2)
        z = 0.14 + row * 0.25
        for i in range(n_bags):
            ang = math.radians(-62 + (i + (0.5 if row % 2 else 0.0)) * (124.0 / (n_bags - 0.5)))
            px = math.sin(ang) * radius
            py = math.cos(ang) * radius - radius * 0.72
            yaw = -ang + rng.uniform(-0.04, 0.04)
            add_box(f"Bag_{row}_{i}", (px, py, z), (0.68, 0.42, 0.27), m_bag, rot=(0, 0, yaw), bevel_w=0.09)

    # Timber reinforcement stakes along inner curve
    for i in range(5):
        ang = math.radians(-52 + i * 26)
        px = math.sin(ang) * (radius - 0.32)
        py = math.cos(ang) * (radius - 0.32) - radius * 0.72
        add_cyl(f"Stake_{i}", (px, py, 0.58), 0.045, 1.18, m_wood, segs=8)

    # Tactical ammo box tucked behind sandbags
    add_box("AmmoCrate", (0.85, -0.35, 0.26), (0.72, 0.42, 0.48), m_crate, rot=(0, 0, 0.25), bevel_w=0.03)

    export_glb("sandbag_bunker.glb")


# ==============================================================================
# 5. REALISTIC 3D TREES (Branching trunk + alpha-cutout leaf cluster cards)
# ==============================================================================
def add_foliage_card(name, pos, size, rot, mat):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    hw, hh = size[0] * 0.5, size[1] * 0.5
    v0 = bm.verts.new((-hw, 0, -hh))
    v1 = bm.verts.new((hw, 0, -hh))
    v2 = bm.verts.new((hw, 0, hh))
    v3 = bm.verts.new((-hw, 0, hh))
    # Slight organic bend
    v0.co.y += 0.12 * hw
    v1.co.y += 0.12 * hw
    f = bm.faces.new((v0, v1, v2, v3))
    uv = bm.loops.layers.uv.verify()
    coords = [(0, 0), (1, 0), (1, 1), (0, 1)]
    for loop, c in zip(f.loops, coords):
        loop[uv].uv = c
    bm.to_mesh(mesh)
    bm.free()
    obj.location = Vector(pos)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    return obj


def build_realistic_oak():
    reset_scene()
    m_bark = make_pbr_mat("Oak_Bark", "tree_bark_diff.jpg", "tree_bark_nor.jpg", "tree_bark_rough.jpg",
                          base_color=(1.0, 1.0, 1.0, 1.0))
    m_leaf = make_pbr_mat("Oak_Leaves", "foliage_leaves.png", alpha_clip=True, roughness=0.82)

    # Tapered trunk + flared root base
    add_cyl("Trunk_Base", (0, 0, 1.4), 0.38, 2.8, m_bark, segs=10, r2=0.24)
    add_cyl("Trunk_Mid", (0.12, 0.05, 3.6), 0.24, 2.0, m_bark, segs=8, rot=(0.08, -0.06, 0), r2=0.14)

    # 5 primary angled branches + alpha-textured leaf clusters at each branch tip
    rng = random.Random(7)
    branch_specs = [
        (0.0, 3.2, 2.6, 0.65),
        (1.25, 3.5, 2.4, 0.70),
        (2.50, 3.1, 2.5, 0.62),
        (3.75, 3.6, 2.3, 0.68),
        (5.05, 3.3, 2.4, 0.64),
    ]
    for bi, (az, z_base, length, tilt) in enumerate(branch_specs):
        dir_v = Vector((math.cos(az) * math.sin(tilt), math.sin(az) * math.sin(tilt), math.cos(tilt)))
        mid = Vector((0, 0, z_base)) + dir_v * (length * 0.5)
        rot_q = Vector((0, 0, 1)).rotation_difference(dir_v).to_euler()
        add_cyl(f"Branch_{bi}", mid, 0.13, length, m_bark, segs=7, rot=rot_q, r2=0.05)

        tip = Vector((0, 0, z_base)) + dir_v * length
        # Place 5 crossed/angled foliage cards per branch tip
        for ci in range(5):
            off = Vector((rng.uniform(-0.85, 0.85), rng.uniform(-0.85, 0.85), rng.uniform(-0.45, 0.75)))
            add_foliage_card(
                f"Leaf_{bi}_{ci}",
                tip + off,
                (rng.uniform(2.2, 3.0), rng.uniform(2.0, 2.8)),
                (rng.uniform(-0.45, 0.45), rng.uniform(-0.35, 0.35), ci * 1.25 + rng.uniform(-0.3, 0.3)),
                m_leaf,
            )
    # Crown center foliage cards
    for ci in range(6):
        add_foliage_card(
            f"Crown_{ci}",
            (rng.uniform(-0.9, 0.9), rng.uniform(-0.9, 0.9), rng.uniform(5.2, 6.4)),
            (2.8, 2.6),
            (rng.uniform(-0.4, 0.4), rng.uniform(-0.3, 0.3), ci * 1.05),
            m_leaf,
        )

    export_glb("realistic_tree_oak.glb")


def build_realistic_pine():
    reset_scene()
    m_bark = make_pbr_mat("Pine_Bark", "tree_bark_diff.jpg", "tree_bark_nor.jpg", "tree_bark_rough.jpg",
                          base_color=(0.82, 0.76, 0.72, 1.0))
    m_needle = make_pbr_mat("Pine_Needles", "foliage_leaves.png", alpha_clip=True,
                            base_color=(0.75, 0.92, 0.88, 1.0), roughness=0.80)

    add_cyl("Pine_Trunk", (0, 0, 4.4), 0.28, 8.8, m_bark, segs=9, r2=0.05)
    # Layered conifer boughs from Z=2.0 up to Z=8.6
    for tier in range(7):
        t = tier / 6.0
        z = 2.0 + t * 6.4
        rad = 2.4 * (1.0 - t * 0.72)
        n_cards = 6 if tier < 4 else 4
        for c in range(n_cards):
            az = (c / n_cards) * math.tau + tier * 0.45
            px = math.cos(az) * rad * 0.52
            py = math.sin(az) * rad * 0.52
            add_foliage_card(
                f"PineBough_{tier}_{c}",
                (px, py, z),
                (rad * 1.35, rad * 1.15),
                (math.radians(58), 0.0, az + math.pi * 0.5),
                m_needle,
            )

    export_glb("realistic_tree_pine.glb")


# ==============================================================================
# 6. REALISTIC 3D GRASS CLUMP (Curved multi-card alpha tuft for MultiMesh fields)
# ==============================================================================
def build_realistic_grass_clump():
    reset_scene()
    m_grass = make_pbr_mat("RealGrass_Mat", "grass_blades_albedo.png", alpha_clip=True, roughness=0.85)
    rng = random.Random(303)
    mesh = bpy.data.meshes.new("GrassClump")
    obj = bpy.data.objects.new("GrassClump", mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()

    # 5 intersecting curved grass cards in one compact mesh (60 tris total -> fast for thousands of instances!)
    for i in range(5):
        ang = (i / 5.0) * math.pi + rng.uniform(-0.18, 0.18)
        w = rng.uniform(0.68, 0.95)
        h = rng.uniform(0.42, 0.68)
        ox = rng.uniform(-0.16, 0.16)
        oy = rng.uniform(-0.16, 0.16)
        dx, dy = math.cos(ang), math.sin(ang)
        nx, ny = -dy, dx
        # 2-segment vertically curved quad (gives natural bend in wind)
        rows = []
        for r in range(3):
            tr = r / 2.0
            bend = (tr * tr) * rng.uniform(0.06, 0.15)
            z = tr * h
            vl = bm.verts.new((ox - dx * w * 0.5 + nx * bend, oy - dy * w * 0.5 + ny * bend, z))
            vr = bm.verts.new((ox + dx * w * 0.5 + nx * bend, oy + dy * w * 0.5 + ny * bend, z))
            rows.append((vl, vr, tr))
        for r in range(2):
            v0, v1, t0 = rows[r]
            v3, v2, t1 = rows[r + 1]
            f = bm.faces.new((v0, v1, v2, v3))
            uvs = [(0.0, t0), (1.0, t0), (1.0, t1), (0.0, t1)]
            for loop, c in zip(f.loops, uvs):
                loop[uv].uv = c

    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(m_grass)
    export_glb("realistic_grass_clump.glb")


if __name__ == "__main__":
    build_tactical_hq()
    build_armored_mrap()
    build_guard_watchtower()
    build_sandbag_bunker()
    build_realistic_oak()
    build_realistic_pine()
    build_realistic_grass_clump()
    print("=== ALL BLENDER STUDIO ASSETS BUILT SUCCESSFULLY ===")
