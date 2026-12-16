#!/usr/bin/env python3
"""
Генератор пасхалки «Международный колледж сыроделия и профессиональных технологий»
(г. Барнаул, ул. Путиловская, 51):
1) Создаёт аутентичные PNG-вывески и стенды (Pillow) в assets/textures/signs/
2) Собирает в Blender 5.3 4-этажное кирпичное здание с открытым входом и интерьером:
   - Холл: вахта охраны, турникеты, гардероб, стенды, расписание
   - Левое крыло: учебная аудитория (доска, кафедра, парты)
   - Правое крыло: сыроварная лаборатория (нержавеющие чаны, стеллажи с головками сыра!)
Экспортирует в assets/blender/bld_cheese_college.glb.
"""

import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SIGNS_DIR = ROOT / "assets" / "textures" / "signs"
OUT_GLB = ROOT / "assets" / "blender" / "bld_cheese_college.glb"


def generate_sign_textures() -> None:
    from PIL import Image, ImageDraw, ImageFont

    SIGNS_DIR.mkdir(parents=True, exist_ok=True)
    font_paths = [
        "C:/Windows/Fonts/arialbd.ttf",
        "C:/Windows/Fonts/calibrib.ttf",
        "C:/Windows/Fonts/segoeui.ttf",
    ]
    font_bold = next((p for p in font_paths if os.path.exists(p)), None)

    def get_font(sz: int):
        return ImageFont.truetype(font_bold, sz) if font_bold else ImageFont.load_default()

    # 1. Главная фасадная вывеска над входом (1024x256)
    img = Image.new("RGB", (1024, 256), (16, 48, 98))
    d = ImageDraw.Draw(img)
    d.rectangle([8, 8, 1015, 247], outline=(245, 200, 56), width=6)
    # Иконка кусочка сыра слева
    d.polygon([(38, 185), (140, 185), (122, 72)], fill=(250, 208, 52), outline=(185, 130, 20))
    for cx, cy, cr in [(82, 155, 11), (108, 130, 8), (94, 108, 6)]:
        d.ellipse([cx - cr, cy - cr, cx + cr, cy + cr], fill=(215, 155, 28))
    d.text((168, 28), "КГБПОУ «МЕЖДУНАРОДНЫЙ КОЛЛЕДЖ СЫРОДЕЛИЯ", fill=(255, 232, 110), font=get_font(33))
    d.text((168, 82), "И ПРОФЕССИОНАЛЬНЫХ ТЕХНОЛОГИЙ»", fill=(255, 255, 255), font=get_font(36))
    d.line([(168, 142), (985, 142)], fill=(245, 200, 56), width=3)
    d.text((168, 162), "г. Барнаул • ул. Путиловская, 51 • ПРОФЕССИОНАЛИТЕТ", fill=(195, 224, 255), font=get_font(26))
    img.save(SIGNS_DIR / "sign_college_main.png")

    # 2. Синяя табличка у входа (512x320)
    img2 = Image.new("RGB", (512, 320), (14, 52, 115))
    d2 = ImageDraw.Draw(img2)
    d2.rectangle([10, 10, 501, 309], outline=(240, 205, 75), width=4)
    d2.text((34, 28), "МИНИСТЕРСТВО ОБРАЗОВАНИЯ", fill=(215, 230, 255), font=get_font(22))
    d2.text((34, 58), "И НАУКИ АЛТАЙСКОГО КРАЯ", fill=(215, 230, 255), font=get_font(22))
    d2.line([(34, 96), (478, 96)], fill=(240, 205, 75), width=2)
    d2.text((34, 114), "МЕЖДУНАРОДНЫЙ КОЛЛЕДЖ", fill=(255, 232, 110), font=get_font(26))
    d2.text((34, 150), "СЫРОДЕЛИЯ И ПРОФТЕХНОЛОГИЙ", fill=(255, 255, 255), font=get_font(23))
    d2.text((34, 212), "ул. Путиловская, 51", fill=(255, 240, 180), font=get_font(26))
    d2.text((34, 256), "Пн-Сб: 08:00 - 18:00", fill=(180, 215, 250), font=get_font(22))
    img2.save(SIGNS_DIR / "sign_college_plaque.png")

    # 3. Учебная доска в аудитории (512x256)
    img3 = Image.new("RGB", (512, 256), (24, 66, 44))
    d3 = ImageDraw.Draw(img3)
    d3.rectangle([6, 6, 505, 249], outline=(140, 98, 56), width=8)
    d3.text((32, 32), "ТЕМА: ТЕХНОЛОГИЯ СЫРОДЕЛИЯ", fill=(242, 248, 240), font=get_font(24))
    d3.text((32, 76), "1. Пастеризация молока: 72°C", fill=(220, 240, 225), font=get_font(20))
    d3.text((32, 110), "2. Закваска и сычужный фермент", fill=(220, 240, 225), font=get_font(20))
    d3.text((32, 144), "3. Созревание «Алтайского» сыра", fill=(255, 242, 175), font=get_font(20))
    d3.text((32, 192), "Группа МКСиПТ — Барнаул!", fill=(180, 235, 255), font=get_font(22))
    img3.save(SIGNS_DIR / "sign_college_board.png")

    # 4. Информационный стенд в холле (512x320)
    img4 = Image.new("RGB", (512, 320), (240, 242, 246))
    d4 = ImageDraw.Draw(img4)
    d4.rectangle([0, 0, 511, 64], fill=(18, 58, 120))
    d4.text((28, 18), "РАСПИСАНИЕ ЗАНЯТИЙ • МКСиПТ", fill=(255, 230, 95), font=get_font(24))
    rows = [
        "1 пара 08:30 — Технология сыра (каб. 101)",
        "2 пара 10:15 — Лаборатория молока (маст. 102)",
        "3 пара 12:15 — Оборудование пищепрома",
        "4 пара 14:00 — Практика «Профессионалитет»",
        "ВНИМАНИЕ: Дегустация сыра в правом крыле!",
    ]
    y = 86
    for idx, r in enumerate(rows):
        col = (180, 40, 30) if idx == 4 else (25, 35, 50)
        d4.text((24, y), r, fill=col, font=get_font(19))
        y += 42
    img4.save(SIGNS_DIR / "sign_college_stand.png")
    print("Generated 4 college sign PNG textures in", SIGNS_DIR)


def build_in_blender() -> None:
    import bpy
    import math

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene

    def make_mat(name: str, rgba, rough=0.72, metal=0.0, alpha=1.0, img_path=None):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        if img_path and os.path.exists(str(img_path)):
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = bpy.data.images.load(str(img_path))
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        else:
            bsdf.inputs["Base Color"].default_value = (rgba[0], rgba[1], rgba[2], 1.0)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        if alpha < 0.99:
            bsdf.inputs["Alpha"].default_value = alpha
            m.blend_method = "BLEND"
        return m

    mat_brick = make_mat("CollegeBrick", (0.76, 0.67, 0.56), rough=0.84)
    mat_plinth = make_mat("CollegePlinth", (0.42, 0.43, 0.45), rough=0.88)
    mat_trim = make_mat("CollegeTrim", (0.90, 0.89, 0.86), rough=0.68)
    mat_roof = make_mat("CollegeRoof", (0.28, 0.30, 0.34), rough=0.82)
    mat_blue = make_mat("CollegeBlue", (0.10, 0.26, 0.54), rough=0.45, metal=0.15)
    mat_glass = make_mat("CollegeGlass", (0.58, 0.76, 0.88), rough=0.12, metal=0.1, alpha=0.35)
    mat_floor = make_mat("HallTile", (0.78, 0.77, 0.73), rough=0.45)
    mat_wall_in = make_mat("WallInside", (0.88, 0.87, 0.82), rough=0.78)
    mat_lab_wall = make_mat("LabTile", (0.92, 0.95, 0.96), rough=0.35)
    mat_wood = make_mat("DeskWood", (0.56, 0.38, 0.22), rough=0.62)
    mat_steel = make_mat("StainlessSteel", (0.78, 0.81, 0.84), rough=0.22, metal=0.88)
    mat_cheese = make_mat("AltayCheese", (0.95, 0.76, 0.18), rough=0.52)
    mat_dark = make_mat("DarkMetal", (0.16, 0.17, 0.19), rough=0.48, metal=0.6)

    mat_sign_main = make_mat("SignMain", (1, 1, 1), rough=0.32, img_path=SIGNS_DIR / "sign_college_main.png")
    mat_sign_plaque = make_mat("SignPlaque", (1, 1, 1), rough=0.32, img_path=SIGNS_DIR / "sign_college_plaque.png")
    mat_sign_board = make_mat("SignBoard", (1, 1, 1), rough=0.55, img_path=SIGNS_DIR / "sign_college_board.png")
    mat_sign_stand = make_mat("SignStand", (1, 1, 1), rough=0.45, img_path=SIGNS_DIR / "sign_college_stand.png")

    def add_box(name, loc, size, mat):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
        obj = bpy.context.active_object
        obj.name = name
        obj.scale = size
        bpy.ops.object.transform_apply(scale=True)
        obj.data.materials.append(mat)
        return obj

    def add_cyl(name, loc, radius, depth, mat, rot=(0, 0, 0)):
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=radius, depth=depth, location=loc, rotation=rot)
        obj = bpy.context.active_object
        obj.name = name
        obj.data.materials.append(mat)
        return obj

    def add_sign_plane(name, loc, w, h, mat, rot_x=math.pi / 2, rot_z=0.0):
        bpy.ops.mesh.primitive_plane_add(size=1.0, location=loc, rotation=(rot_x, 0.0, rot_z))
        obj = bpy.context.active_object
        obj.name = name
        obj.scale = (w, h, 1.0)
        bpy.ops.object.transform_apply(scale=True)
        obj.data.materials.append(mat)
        return obj

    # === 1. ОСНОВАНИЕ И 4-ЭТАЖНЫЙ КИРПИЧНЫЙ КОРПУС (Ш=28м, Г=14м, В=14.4м) ===
    # Вход спереди по -Y (в Godot будет +Z или -Z в зависимости от поворота; делаем фасад на -Y -> в Godot +Z)
    # Пол 1-го этажа (проходимый!)
    add_box("Floor_Main", (0.0, 0.0, 0.12), (27.6, 13.6, 0.24), mat_floor)
    # Задняя стена (+Y = 6.8)
    add_box("Wall_Back", (0.0, 6.8, 7.2), (28.0, 0.45, 14.4), mat_brick)
    # Левая и правая торцевые стены (-X = -13.8, +X = 13.8)
    add_box("Wall_Left", (-13.8, 0.0, 7.2), (0.45, 14.0, 14.4), mat_brick)
    add_box("Wall_Right", (13.8, 0.0, 7.2), (0.45, 14.0, 14.4), mat_brick)
    # Передний фасад (-Y = -6.8): широкий открытый вход по центру (X in -2.6..2.6, Z in 0..3.6)
    add_box("Wall_Front_L", (-8.3, -6.8, 1.85), (11.4, 0.45, 3.7), mat_brick)
    add_box("Wall_Front_R", (8.3, -6.8, 1.85), (11.4, 0.45, 3.7), mat_brick)
    add_box("Wall_Front_Upper", (0.0, -6.8, 9.05), (28.0, 0.45, 10.7), mat_brick)
    # Межэтажное перекрытие (потолок 1-го этажа на Z=3.85) и крыша на Z=14.5
    add_box("Ceiling_Floor1", (0.0, 0.0, 3.85), (27.6, 13.6, 0.30), mat_wall_in)
    add_box("Roof_Main", (0.0, 0.0, 14.55), (28.6, 14.6, 0.40), mat_roof)
    add_box("Roof_Parapet_F", (0.0, -7.05, 15.05), (28.6, 0.35, 0.65), mat_trim)
    add_box("Roof_Parapet_B", (0.0, 7.05, 15.05), (28.6, 0.35, 0.65), mat_trim)
    # Цоколь и белые пояски этажей
    add_box("Plinth_L", (-8.3, -7.02, 0.45), (11.6, 0.16, 0.9), mat_plinth)
    add_box("Plinth_R", (8.3, -7.02, 0.45), (11.6, 0.16, 0.9), mat_plinth)
    for fz in [3.95, 7.45, 10.95, 14.25]:
        add_box(f"Belt_{fz}", (0.0, -7.04, fz), (28.2, 0.14, 0.18), mat_trim)

    # Окна 4 этажей по всему фасаду
    win_xs = [-11.5, -8.5, -5.5, -2.5, 0.0, 2.5, 5.5, 8.5, 11.5]
    for floor_i, fz in enumerate([2.0, 5.6, 9.1, 12.6]):
        for wx in win_xs:
            if floor_i == 0 and abs(wx) < 3.5:
                continue # На 1 этаже по центру вход!
            add_box(f"WinFrame_{floor_i}_{wx}", (wx, -7.03, fz), (1.95, 0.14, 1.85), mat_trim)
            add_box(f"WinGlass_{floor_i}_{wx}", (wx, -7.06, fz), (1.72, 0.08, 1.62), mat_glass)

    # === 2. ПАРАДНОЕ КРЫЛЬЦО, КОЗЫРЁК И АУТЕНТИЧНЫЕ ВЫВЕСКИ ===
    # Ступени (пологие, чтобы игрок легко заходил без прыжка!)
    add_box("Porch_Top", (0.0, -8.3, 0.12), (7.6, 2.8, 0.24), mat_plinth)
    # Козырёк и колонны входа
    add_box("Canopy_Roof", (0.0, -8.4, 3.85), (8.2, 3.2, 0.26), mat_blue)
    add_box("Canopy_Trim", (0.0, -9.98, 3.85), (8.24, 0.10, 0.30), mat_trim)
    for cx in [-3.4, 3.4]:
        add_cyl(f"PorchCol_{cx}", (cx, -9.5, 1.98), 0.16, 3.72, mat_trim)
    # Распахнутые стеклянные двери входа
    add_box("DoorFrame_L", (-2.55, -6.8, 1.8), (0.14, 0.50, 3.6), mat_blue)
    add_box("DoorFrame_R", (2.55, -6.8, 1.8), (0.14, 0.50, 3.6), mat_blue)
    # Главная вывеска НАД КОЗЫРЬКОМ (обращена на -Y -> rot_z=0, rot_x=pi/2)
    add_box("SignBack_Main", (0.0, -7.12, 4.75), (9.8, 0.14, 2.2), mat_blue)
    add_sign_plane("SignFace_Main", (0.0, -7.22, 4.75), 9.5, 2.05, mat_sign_main, rot_x=math.pi / 2, rot_z=0.0)
    # Синяя информационная табличка справа от двери
    add_box("SignBack_Plaque", (3.65, -7.06, 1.85), (1.45, 0.08, 0.95), mat_blue)
    add_sign_plane("SignFace_Plaque", (3.65, -7.12, 1.85), 1.38, 0.88, mat_sign_plaque, rot_x=math.pi / 2, rot_z=0.0)

    # === 3. ВНУТРЕННИЕ ПЕРЕГОРОДКИ 1-ГО ЭТАЖА (ХОЛЛ + АУДИТОРИЯ + СЫРОВАРНЯ) ===
    # Левая перегородка (отделяет учебную аудиторию X < -4.8) с широким дверным проёмом
    add_box("PartWall_L1", (-4.8, -4.4, 1.9), (0.24, 4.6, 3.7), mat_wall_in)
    add_box("PartWall_L2", (-4.8, 4.4, 1.9), (0.24, 4.6, 3.7), mat_wall_in)
    # Правая перегородка (отделяет сыроварную лабораторию X > 4.8) с широким проёмом
    add_box("PartWall_R1", (4.8, -4.4, 1.9), (0.24, 4.6, 3.7), mat_lab_wall)
    add_box("PartWall_R2", (4.8, 4.4, 1.9), (0.24, 4.6, 3.7), mat_lab_wall)

    # --- 3A. ЦЕНТРАЛЬНЫЙ ХОЛЛ (X in -4.6..4.6) ---
    # Пост охраны / вахта
    add_box("GuardBooth_Desk", (-3.2, 4.2, 0.65), (2.4, 1.4, 1.1), mat_wood)
    add_box("GuardBooth_Glass", (-3.2, 3.55, 1.65), (2.2, 0.06, 0.95), mat_glass)
    # Турникеты (широкий проход по центру X in -1.2..1.2 свободен!)
    for tx in [-2.2, -1.35, 1.35, 2.2]:
        add_box(f"Turnstile_{tx}", (tx, -3.2, 0.52), (0.26, 1.1, 0.95), mat_steel)
    # Информационный стенд расписания на задней стене холла
    add_box("StandBack", (1.8, 6.50, 1.85), (2.7, 0.10, 1.75), mat_blue)
    add_sign_plane("StandFace", (1.8, 6.42, 1.85), 2.55, 1.60, mat_sign_stand, rot_x=math.pi / 2, rot_z=0.0)
    # Скамейки ожидания в холле
    for bx in [-3.4, 3.4]:
        add_box(f"HallBench_{bx}", (bx, -1.2, 0.48), (0.55, 2.2, 0.10), mat_wood)
        add_box(f"HallBenchLeg_{bx}", (bx, -1.2, 0.24), (0.45, 1.8, 0.44), mat_dark)

    # --- 3B. ЛЕВОЕ КРЫЛО — УЧЕБНАЯ АУДИТОРИЯ №101 (X in -13.4..-5.0) ---
    # Зелёная доска на дальней стене (+Y = 6.5)
    add_box("BoardBack", (-9.2, 6.50, 1.85), (3.6, 0.10, 1.65), mat_wood)
    add_sign_plane("BoardFace", (-9.2, 6.42, 1.85), 3.45, 1.50, mat_sign_board, rot_x=math.pi / 2, rot_z=0.0)
    # Кафедра преподавателя
    add_box("TeacherDesk", (-9.2, 4.6, 0.52), (1.8, 0.8, 0.84), mat_wood)
    # 3 ряда студенческих парт и стульев
    for row_y in [2.2, 0.0, -2.2]:
        for col_x in [-11.5, -9.2, -6.9]:
            add_box(f"Desk_{col_x}_{row_y}", (col_x, row_y, 0.74), (1.45, 0.62, 0.07), mat_wood)
            add_box(f"DeskLeg_{col_x}_{row_y}", (col_x, row_y, 0.38), (1.30, 0.48, 0.68), mat_dark)
            add_box(f"Chair_{col_x}_{row_y}", (col_x, row_y - 0.58, 0.44), (0.95, 0.38, 0.08), mat_wood)

    # --- 3C. ПРАВОЕ КРЫЛО — СЫРОВАРНАЯ ЛАБОРАТОРИЯ «ПРОФЕССИОНАЛИТЕТ» (X in 5.0..13.4) ---
    # 2 больших нержавеющих сыроварных чана-пастеризатора
    for vx in [7.2, 10.6]:
        add_cyl(f"CheeseVat_{vx}", (vx, 3.8, 0.92), 1.05, 1.35, mat_steel)
        add_cyl(f"CheeseVatTop_{vx}", (vx, 3.8, 1.65), 1.10, 0.14, mat_dark)
        add_cyl(f"CheesePipe_{vx}", (vx, 4.9, 1.55), 0.10, 1.4, mat_steel)
    # Дегустационный / лабораторный стол из нержавейки по центру с главной головкой Алтайского сыра!
    add_box("LabTable", (9.2, 0.2, 0.82), (3.2, 1.25, 0.10), mat_steel)
    for lx in [7.8, 10.6]:
        for ly in [-0.3, 0.7]:
            add_cyl(f"LabLeg_{lx}_{ly}", (lx, ly, 0.41), 0.04, 0.80, mat_dark)
    # Свежие жёлтые головки сыра на столе!
    add_cyl("HeroCheeseWheel_1", (8.8, 0.2, 0.98), 0.34, 0.22, mat_cheese)
    add_cyl("HeroCheeseWheel_2", (9.65, 0.25, 0.96), 0.28, 0.18, mat_cheese)
    # Стеллаж созревания сыра вдоль правой стены (X = 12.8) с 12 головками Алтайского сыра!
    add_box("CheeseRack_Frame", (12.9, 0.0, 1.45), (0.75, 6.2, 2.7), mat_dark)
    for shelf_z in [0.55, 1.25, 1.95]:
        add_box(f"CheeseShelf_{shelf_z}", (12.85, 0.0, shelf_z), (0.72, 6.0, 0.06), mat_wood)
        for cy in [-2.2, -0.75, 0.75, 2.2]:
            add_cyl(f"Cheese_{shelf_z}_{cy}", (12.82, cy, shelf_z + 0.13), 0.28, 0.18, mat_cheese)

    # Потолочные светильники на 1 этаже
    for lx in [-9.2, 0.0, 9.2]:
        for ly in [-2.0, 3.0]:
            add_box(f"Lamp_{lx}_{ly}", (lx, ly, 3.66), (1.4, 0.35, 0.08), mat_trim)

    OUT_GLB.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(OUT_GLB),
        export_format="GLB",
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_apply=True,
    )
    print(f"Exported {OUT_GLB} ({OUT_GLB.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    if "--blender" in sys.argv:
        build_in_blender()
    else:
        generate_sign_textures()
