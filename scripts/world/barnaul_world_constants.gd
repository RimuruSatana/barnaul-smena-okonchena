class_name BarnaulWorldConstants
extends RefCounted
## Константы путей к 3D-моделям (.glb) и их точные габариты застройки Барнаула 3.0.

const PATH_PINE := "res://assets/blender/prop_pine.glb"
const PATH_BIRCH := "res://assets/blender/prop_birch.glb"
const PATH_BUSH := "res://assets/blender/prop_bush.glb"
const PATH_LAMP := "res://assets/blender/prop_streetlight.glb"
const PATH_BENCH := "res://assets/blender/prop_bench.glb"
const PATH_TRASHBIN := "res://assets/blender/prop_trashbin.glb"
const PATH_YARD_FENCE := "res://assets/blender/prop_yard_fence.glb"
const PATH_FENCE_PO2 := "res://assets/blender/prop_fence_po2.glb"
const PATH_POWER_POLE := "res://assets/blender/prop_power_pole.glb"
const PATH_DUMPSTER := "res://assets/blender/prop_dumpster.glb"
const PATH_TRAFFIC_LIGHT := "res://assets/blender/prop_traffic_light.glb"
const PATH_ROAD_FENCE := "res://assets/blender/prop_road_fence.glb"
const PATH_CROSSWALK_SIGN := "res://assets/blender/prop_crosswalk_sign.glb"
const PATH_VILLA_FENCE := "res://assets/blender/prop_villa_fence.glb"
const PATH_BARRIER := "res://assets/blender/prop_barrier.glb"
const PATH_GAZEBO := "res://assets/blender/prop_gazebo.glb"
const PATH_PLAYGROUND := "res://assets/blender/prop_playground.glb"
const PATH_COURTYARD_SPORTS := "res://assets/blender/prop_courtyard_sports.glb"
const PATH_YARD_ARCH := "res://assets/blender/prop_yard_arch.glb"
const PATH_FOUNTAIN := "res://assets/blender/prop_fountain.glb"
const PATH_KIOSK_NEWS := "res://assets/blender/prop_kiosk_news.glb"

# Существующие 26 зданий
const BLD_BARNAULMASH := "res://assets/blender/bld_barnaulmash.glb"
const BLD_WAREHOUSE := "res://assets/blender/bld_factory_warehouse.glb"
const BLD_GARAGE := "res://assets/blender/bld_garage.glb"
const BLD_HOSPITAL := "res://assets/blender/bld_hospital.glb"
const BLD_HOUSE_WOOD := "res://assets/blender/bld_house_wood.glb"
const BLD_KHRUSH := "res://assets/blender/bld_khrushchyovka.glb"
const BLD_OLD_BRICK := "res://assets/blender/bld_old_brick.glb"
const BLD_PANEL9 := "res://assets/blender/bld_panel9.glb"
const BLD_POLICE := "res://assets/blender/bld_police_station.glb"
const BLD_STALINKA := "res://assets/blender/bld_stalinka.glb"
const BLD_STALINKA_ARCH := "res://assets/blender/bld_stalinka_arch.glb"
const BLD_TSUM := "res://assets/blender/bld_tsum.glb"
const BLD_DOM_SHPIL := "res://assets/blender/bld_dom_shpil.glb"
const BLD_RECHNOY := "res://assets/blender/bld_rechnoy.glb"
const BLD_STO := "res://assets/blender/bld_sto.glb"
const BLD_VILLA := "res://assets/blender/bld_villa_silicon.glb"
const BLD_CHEESE_COLLEGE := "res://assets/blender/bld_cheese_college.glb"
const BLD_NAGORNY_TERRACE := "res://assets/blender/bld_nagorny_terrace.glb"
const BLD_NAGORNY_LETTERS := "res://assets/blender/bld_nagorny_letters.glb"
const BLD_SHOP_MARIA := "res://assets/blender/bld_shop_maria.glb"
const BLD_SHOP_SEVEN := "res://assets/blender/bld_shop_seven.glb"
const BLD_SHOP_YARCHE := "res://assets/blender/bld_shop_yarche.glb"
const BLD_SHOP_GRILNITSA := "res://assets/blender/bld_shop_grilnitsa.glb"
const BLD_SHOP_LENTA := "res://assets/blender/bld_shop_lenta.glb"

# Новые модели Барнаула 3.0 (Blender MCP)
const BLD_PANEL12 := "res://assets/blender/bld_panel12_modern.glb"
const BLD_PANEL5_BRICK := "res://assets/blender/bld_panel5_brick.glb"
const BLD_CARGO_TERMINAL := "res://assets/blender/bld_factory_warehouse.glb"
const BLD_MALL_GALAXY := "res://assets/blender/bld_mall_galaxy.glb"
const BLD_SCHOOL := "res://assets/blender/bld_school_kindergarten.glb"
const BLD_CHIMNEY_PLANT := "res://assets/blender/bld_industrial_chimney_plant.glb"
const BLD_COTTAGE := "res://assets/blender/bld_house_cottage.glb"
const BLD_AIRPORT := "res://assets/blender/bld_airport_terminal.glb"


static func get_building_footprint(path: String, yaw_deg: float) -> Vector2:
	var base := Vector2(22.0, 14.0)
	if "airport_terminal" in path:
		base = Vector2(44.0, 24.0)
	elif "barnaulmash" in path:
		base = Vector2(33.0, 26.5)
	elif "cheese_college" in path:
		base = Vector2(29.0, 17.8)
	elif "dom_shpil" in path:
		base = Vector2(27.8, 28.0)
	elif "factory_warehouse" in path:
		base = Vector2(25.0, 15.0)
	elif "garage" in path:
		base = Vector2(17.0, 8.0)
	elif "hospital" in path:
		base = Vector2(27.0, 20.4)
	elif "house_cottage" in path:
		base = Vector2(16.5, 13.8)
	elif "house_wood" in path:
		base = Vector2(15.4, 12.8)
	elif "industrial_chimney_plant" in path:
		base = Vector2(37.0, 25.0)
	elif "khrushchyovka" in path:
		base = Vector2(27.2, 14.8)
	elif "mall_galaxy" in path:
		base = Vector2(55.0, 40.5)
	elif "nagorny_terrace" in path:
		base = Vector2(96.5, 92.5)
	elif "nagorny_letters" in path:
		base = Vector2(45.5, 3.5)
	elif "old_brick" in path:
		base = Vector2(19.2, 14.6)
	elif "panel12_modern" in path:
		base = Vector2(27.2, 21.5)
	elif "panel5_brick" in path:
		base = Vector2(29.2, 17.6)
	elif "panel9" in path:
		base = Vector2(29.2, 15.8)
	elif "police_station" in path:
		base = Vector2(23.0, 18.6)
	elif "railway_station" in path:
		base = Vector2(47.2, 25.6)
	elif "rechnoy" in path:
		base = Vector2(32.4, 20.6)
	elif "school_kindergarten" in path:
		base = Vector2(39.0, 25.0)
	elif "shop_grilnitsa" in path:
		base = Vector2(11.0, 11.8)
	elif "shop_lenta" in path:
		base = Vector2(44.6, 30.6)
	elif "shop_maria" in path:
		base = Vector2(13.0, 11.0)
	elif "shop_seven" in path:
		base = Vector2(23.0, 18.6)
	elif "shop_yarche" in path:
		base = Vector2(11.0, 9.0)
	elif "stalinka_arch" in path:
		base = Vector2(27.4, 16.2)
	elif "stalinka" in path:
		base = Vector2(25.5, 16.8)
	elif "sto" in path:
		base = Vector2(17.0, 15.0)
	elif "tsum" in path:
		base = Vector2(33.0, 25.4)
	elif "villa_silicon" in path:
		base = Vector2(23.2, 17.0)

	var ang := deg_to_rad(yaw_deg)
	var ca := absf(cos(ang))
	var sa := absf(sin(ang))
	return Vector2(base.x * ca + base.y * sa, base.x * sa + base.y * ca)
