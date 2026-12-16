class_name BarnaulMapLayout
extends RefCounted
## Единый источник геометрии Барнаула 3.0 (~3.6 × 3.2 км, 5 официальных районов).
## Координаты Godot XZ: Север = -Z, Юг = +Z, Запад = -X, Восток = +X.

const WORLD_MIN_X := -1850.0
const WORLD_MAX_X := 1850.0
const WORLD_MIN_Z := -1600.0
const WORLD_MAX_Z := 1600.0

const OB_WATER_Y := -4.0
const OB_BED_Y := -7.0
const RIGHT_BANK_Y := 8.0

const NEW_BRIDGE_Z := 480.0
const NEW_BRIDGE_RAMP_X0 := 1040.0
const NEW_BRIDGE_RAMP_X1 := 1180.0
const NEW_BRIDGE_END_X := 1480.0
const NEW_BRIDGE_SPAN_COUNT := 9

## Полигон городской застройки (повторяет силуэт Барнаула с карты)
static var CITY_BOUNDARY_POLY: PackedVector2Array = PackedVector2Array([
	Vector2(-1770.0, -160.0),
	Vector2(-1280.0, -180.0),
	Vector2(-1060.0, -480.0),
	Vector2(-940.0, -940.0),
	Vector2(-780.0, -1280.0),
	Vector2(-320.0, -1380.0),
	Vector2(420.0, -1380.0),
	Vector2(860.0, -1320.0),
	Vector2(1140.0, -1080.0),
	Vector2(1240.0, -760.0),
	Vector2(1270.0, -360.0),
	Vector2(1250.0, 40.0),
	Vector2(1190.0, 420.0),
	Vector2(1100.0, 780.0),
	Vector2(920.0, 1140.0),
	Vector2(740.0, 1400.0),
	Vector2(440.0, 1440.0),
	Vector2(180.0, 1020.0),
	Vector2(-160.0, 680.0),
	Vector2(-560.0, 620.0),
	Vector2(-980.0, 660.0),
	Vector2(-1260.0, 560.0),
	Vector2(-1320.0, 200.0),
	Vector2(-1770.0, 120.0),
])

## Левый (городской) и Правый берега реки Обь (дуга СВ -> В -> ЮВ)
const OB_WEST_BANK: Array[Vector2] = [
	Vector2(740.0, -1620.0),
	Vector2(980.0, -1380.0),
	Vector2(1180.0, -1120.0),
	Vector2(1290.0, -780.0),
	Vector2(1320.0, -380.0),
	Vector2(1300.0, 40.0),
	Vector2(1230.0, 440.0),
	Vector2(1140.0, 820.0),
	Vector2(960.0, 1220.0),
	Vector2(820.0, 1620.0),
]

const OB_EAST_BANK: Array[Vector2] = [
	Vector2(1060.0, -1620.0),
	Vector2(1290.0, -1380.0),
	Vector2(1470.0, -1120.0),
	Vector2(1570.0, -780.0),
	Vector2(1600.0, -380.0),
	Vector2(1580.0, 40.0),
	Vector2(1500.0, 440.0),
	Vector2(1420.0, 820.0),
	Vector2(1260.0, 1220.0),
	Vector2(1120.0, 1620.0),
]

## Кольцевые развязки
const ROUNDABOUTS: Array[Dictionary] = [
	{"name": "OktyabryaSquare", "center": Vector2(590.0, -390.0), "radius": 44.0, "width": 14.0, "island_r": 24.0},
	{"name": "PavlovskyPopovaRing", "center": Vector2(-460.0, 60.0), "radius": 36.0, "width": 13.0, "island_r": 18.0},
	{"name": "KosmonavtovMalakhovaRing", "center": Vector2(0.0, -1180.0), "radius": 34.0, "width": 13.0, "island_r": 16.0},
]

## Основные магистрали города (в точности по карте Барнаула)
const ARTERIAL_ROADS: Array[Dictionary] = [
	{
		"name": "Kosmonavtov",
		"points": [Vector2(-900.0, -1180.0), Vector2(-420.0, -1180.0), Vector2(-34.0, -1180.0)],
		"width": 15.0, "major": true, "boulevard": false, "lane_offset": 3.4, "sidewalks": true, "gravel": false,
	},
	{
		"name": "KosmonavtovEast",
		"points": [Vector2(34.0, -1180.0), Vector2(280.0, -1180.0), Vector2(760.0, -1180.0), Vector2(1100.0, -1120.0)],
		"width": 15.0, "major": true, "boulevard": false, "lane_offset": 3.4, "sidewalks": true, "gravel": false,
	},
	{
		"name": "LeninaNorth",
		"points": [Vector2(280.0, -1180.0), Vector2(366.0, -960.0), Vector2(476.0, -680.0), Vector2(574.0, -431.0)],
		"width": 26.0, "major": true, "boulevard": true, "lane_offset": 9.5, "sidewalks": true, "gravel": false,
	},
	{
		"name": "LeninaSouth",
		"points": [Vector2(606.0, -349.0), Vector2(700.0, -110.0), Vector2(805.0, 160.0), Vector2(908.0, 420.0), Vector2(963.0, 560.0), Vector2(1020.0, 710.0)],
		"width": 26.0, "major": true, "boulevard": true, "lane_offset": 9.5, "sidewalks": true, "gravel": false,
	},
	{
		"name": "PopovaNorth",
		"points": [Vector2(-420.0, -1180.0), Vector2(-420.0, -960.0), Vector2(-420.0, -740.0), Vector2(-420.0, -500.0), Vector2(-446.0, -180.0), Vector2(-460.0, 24.0)],
		"width": 14.0, "major": true, "boulevard": false, "lane_offset": 3.2, "sidewalks": true, "gravel": false,
	},
	{
		"name": "PopovaSouth",
		"points": [Vector2(-460.0, 96.0), Vector2(-500.0, 320.0), Vector2(-660.0, 460.0), Vector2(-960.0, 560.0), Vector2(-1180.0, 520.0)],
		"width": 14.0, "major": true, "boulevard": false, "lane_offset": 3.2, "sidewalks": true, "gravel": false,
	},
	{
		"name": "MalakhovaNorth",
		"points": [Vector2(0.0, -1146.0), Vector2(-10.0, -960.0), Vector2(-20.0, -760.0), Vector2(-40.0, -420.0), Vector2(-100.0, 100.0), Vector2(-140.0, 380.0), Vector2(-80.0, 560.0)],
		"width": 15.0, "major": true, "boulevard": false, "lane_offset": 3.4, "sidewalks": true, "gravel": false,
	},
	{
		"name": "PavlovskyWest",
		"points": [Vector2(-1740.0, -40.0), Vector2(-1340.0, -10.0), Vector2(-1180.0, 0.0), Vector2(-920.0, 20.0), Vector2(-496.0, 57.0)],
		"width": 22.0, "major": true, "boulevard": true, "lane_offset": 8.0, "sidewalks": true, "gravel": false,
	},
	{
		"name": "PavlovskyEast",
		"points": [Vector2(-424.0, 63.0), Vector2(-100.0, 100.0), Vector2(260.0, 140.0), Vector2(540.0, 160.0), Vector2(805.0, 160.0), Vector2(1160.0, 160.0)],
		"width": 20.0, "major": true, "boulevard": true, "lane_offset": 7.5, "sidewalks": true, "gravel": false,
	},
	{
		"name": "Traktovaya",
		"points": [Vector2(-1180.0, 0.0), Vector2(-1180.0, 260.0), Vector2(-1180.0, 520.0)],
		"width": 13.0, "major": true, "boulevard": false, "lane_offset": 3.1, "sidewalks": true, "gravel": false,
	},
	{
		"name": "Vlasikhinskaya",
		"points": [Vector2(-920.0, 20.0), Vector2(-840.0, 240.0), Vector2(-660.0, 380.0), Vector2(-500.0, 320.0), Vector2(-140.0, 380.0), Vector2(240.0, 420.0), Vector2(560.0, 460.0)],
		"width": 14.0, "major": true, "boulevard": false, "lane_offset": 3.2, "sidewalks": true, "gravel": false,
	},
	{
		"name": "Yurina",
		"points": [Vector2(-760.0, -780.0), Vector2(-420.0, -740.0), Vector2(-20.0, -640.0), Vector2(300.0, -520.0), Vector2(552.0, -412.0)],
		"width": 13.5, "major": true, "boulevard": false, "lane_offset": 3.1, "sidewalks": true, "gravel": false,
	},
	{
		"name": "PetraSukhova",
		"points": [Vector2(-420.0, -960.0), Vector2(-10.0, -960.0), Vector2(366.0, -960.0), Vector2(820.0, -960.0), Vector2(1140.0, -920.0)],
		"width": 13.0, "major": true, "boulevard": false, "lane_offset": 3.1, "sidewalks": true, "gravel": false,
	},
	{
		"name": "StroiteleyWest",
		"points": [Vector2(-100.0, 100.0), Vector2(140.0, -60.0), Vector2(350.0, -220.0), Vector2(554.0, -364.0)],
		"width": 14.5, "major": true, "boulevard": false, "lane_offset": 3.3, "sidewalks": true, "gravel": false,
	},
	{
		"name": "StroiteleyEast",
		"points": [Vector2(634.0, -390.0), Vector2(980.0, -390.0), Vector2(1220.0, -340.0)],
		"width": 14.0, "major": true, "boulevard": false, "lane_offset": 3.2, "sidewalks": true, "gravel": false,
	},
	{
		"name": "KalininaProm",
		"points": [Vector2(760.0, -1180.0), Vector2(820.0, -960.0), Vector2(980.0, -390.0), Vector2(1160.0, 160.0), Vector2(1040.0, 480.0)],
		"width": 14.0, "major": true, "boulevard": false, "lane_offset": 3.2, "sidewalks": true, "gravel": false,
	},
	{
		"name": "Gogolya",
		"points": [Vector2(560.0, 460.0), Vector2(760.0, 440.0), Vector2(908.0, 420.0), Vector2(1100.0, 380.0)],
		"width": 12.5, "major": true, "boulevard": false, "lane_offset": 3.0, "sidewalks": true, "gravel": false,
	},
	{
		"name": "MaloTobolskaya",
		"points": [Vector2(620.0, 580.0), Vector2(820.0, 540.0), Vector2(963.0, 500.0), Vector2(1040.0, 480.0)],
		"width": 13.0, "major": true, "boulevard": false, "lane_offset": 3.0, "sidewalks": true, "gravel": false,
	},
	{
		"name": "Kutuzova",
		"points": [Vector2(180.0, 740.0), Vector2(460.0, 680.0), Vector2(720.0, 700.0), Vector2(860.0, 740.0), Vector2(1020.0, 710.0)],
		"width": 13.0, "major": true, "boulevard": false, "lane_offset": 3.1, "sidewalks": true, "gravel": false,
	},
	{
		"name": "ZmeinogorskyTrakt",
		"points": [Vector2(860.0, 740.0), Vector2(760.0, 960.0), Vector2(660.0, 1180.0), Vector2(560.0, 1380.0)],
		"width": 13.0, "major": true, "boulevard": false, "lane_offset": 3.1, "sidewalks": true, "gravel": false,
	},
	{
		"name": "LentochnyBor",
		"points": [Vector2(-80.0, 560.0), Vector2(180.0, 740.0), Vector2(380.0, 960.0), Vector2(540.0, 1180.0), Vector2(660.0, 1180.0)],
		"width": 13.0, "major": true, "boulevard": false, "lane_offset": 3.1, "sidewalks": false, "gravel": false,
	},
	{
		"name": "NewBridgeHighway",
		"points": [Vector2(1040.0, 480.0), Vector2(1180.0, 480.0), Vector2(1480.0, 480.0), Vector2(1740.0, 480.0)],
		"width": 12.4, "major": true, "boulevard": false, "lane_offset": 3.0, "sidewalks": false, "gravel": false, "bridge": true,
	},
]

## Межквартальные и районные улицы (разбивают районы на компактные кварталы 160-220 м)
const SECONDARY_ROADS: Array[Dictionary] = [
	# Ленинский и Поток
	{"name": "SolnechnayaPolyana", "points": [Vector2(-680.0, -1180.0), Vector2(-720.0, -780.0), Vector2(-760.0, -380.0), Vector2(-920.0, 20.0)], "width": 10.0, "major": false, "boulevard": false, "lane_offset": 2.6, "sidewalks": true, "gravel": false},
	{"name": "Entuziastov", "points": [Vector2(-760.0, -380.0), Vector2(-435.0, -360.0), Vector2(-40.0, -320.0)], "width": 9.5, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": true, "gravel": false},
	{"name": "AntonaPetrova", "points": [Vector2(-750.0, -560.0), Vector2(-420.0, -500.0), Vector2(-40.0, -420.0), Vector2(280.0, -360.0)], "width": 10.5, "major": false, "boulevard": false, "lane_offset": 2.7, "sidewalks": true, "gravel": false},
	{"name": "Gushchina", "points": [Vector2(-420.0, -860.0), Vector2(-15.0, -860.0), Vector2(405.0, -860.0)], "width": 9.5, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": true, "gravel": false},
	{"name": "GeorgiyaIsakova", "points": [Vector2(-740.0, -640.0), Vector2(-420.0, -620.0), Vector2(-20.0, -540.0), Vector2(360.0, -480.0)], "width": 9.5, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": true, "gravel": false},
	{"name": "SeveroZapadnaya", "points": [Vector2(180.0, -1180.0), Vector2(200.0, -960.0), Vector2(240.0, -680.0), Vector2(280.0, -360.0), Vector2(350.0, -220.0)], "width": 10.5, "major": false, "boulevard": false, "lane_offset": 2.6, "sidewalks": true, "gravel": false},
	{"name": "SmirnovskayaPotok", "points": [Vector2(560.0, -1180.0), Vector2(580.0, -960.0), Vector2(660.0, -680.0), Vector2(760.0, -390.0)], "width": 9.5, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": true, "gravel": false},
	{"name": "PotokZ1070", "points": [Vector2(-420.0, -1070.0), Vector2(0.0, -1070.0), Vector2(325.0, -1070.0), Vector2(790.0, -1070.0)], "width": 9.0, "major": false, "boulevard": false, "lane_offset": 2.4, "sidewalks": true, "gravel": false},
	{"name": "PromCosmonautovN", "points": [Vector2(-760.0, -1300.0), Vector2(0.0, -1300.0), Vector2(760.0, -1300.0)], "width": 9.5, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": false, "gravel": false},
	{"name": "PromCosmonautovLink1", "points": [Vector2(-420.0, -1300.0), Vector2(-420.0, -1180.0)], "width": 9.5, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": false, "gravel": false},
	{"name": "PromCosmonautovLink2", "points": [Vector2(0.0, -1300.0), Vector2(0.0, -1214.0)], "width": 9.5, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": false, "gravel": false},
	{"name": "PromCosmonautovLink3", "points": [Vector2(560.0, -1300.0), Vector2(560.0, -1180.0)], "width": 9.5, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": false, "gravel": false},
	# Октябрьский восток и Железнодорожный центр
	{"name": "KalininaSouth", "points": [Vector2(820.0, -960.0), Vector2(960.0, -680.0)], "width": 9.5, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": true, "gravel": false},
	{"name": "OktyabrEastLink", "points": [Vector2(660.0, -680.0), Vector2(960.0, -680.0), Vector2(1180.0, -640.0)], "width": 9.5, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": true, "gravel": false},
	{"name": "SovetskayaCenter", "points": [Vector2(350.0, -220.0), Vector2(520.0, -120.0), Vector2(700.0, -110.0), Vector2(1080.0, -110.0)], "width": 10.0, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": true, "gravel": false},
	{"name": "Molodezhnaya", "points": [Vector2(140.0, -60.0), Vector2(440.0, 20.0), Vector2(750.0, 20.0), Vector2(1120.0, 20.0)], "width": 10.0, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": true, "gravel": false},
	{"name": "Krasnoarmeysky", "points": [Vector2(350.0, -220.0), Vector2(450.0, -80.0), Vector2(540.0, 160.0), Vector2(560.0, 460.0), Vector2(620.0, 580.0), Vector2(460.0, 680.0)], "width": 12.0, "major": false, "boulevard": false, "lane_offset": 2.8, "sidewalks": true, "gravel": false},
	{"name": "Putilovskaya", "points": [Vector2(260.0, 140.0), Vector2(240.0, 420.0), Vector2(180.0, 740.0)], "width": 9.5, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": true, "gravel": false},
	{"name": "Partizanskaya", "points": [Vector2(240.0, 300.0), Vector2(550.0, 300.0), Vector2(860.0, 300.0), Vector2(1140.0, 280.0)], "width": 9.5, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": true, "gravel": false},
	# Индустриальный район
	{"name": "IndusShumakova", "points": [Vector2(-680.0, -180.0), Vector2(-680.0, 40.0), Vector2(-660.0, 380.0), Vector2(-660.0, 460.0)], "width": 10.5, "major": false, "boulevard": false, "lane_offset": 2.6, "sidewalks": true, "gravel": false},
	{"name": "IndusBalktic", "points": [Vector2(-840.0, 240.0), Vector2(-500.0, 200.0), Vector2(-120.0, 240.0), Vector2(250.0, 260.0)], "width": 10.0, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": true, "gravel": false},
	{"name": "IndusWest1400", "points": [Vector2(-1460.0, -20.0), Vector2(-1460.0, 120.0), Vector2(-1180.0, 140.0)], "width": 9.0, "major": false, "boulevard": false, "lane_offset": 2.4, "sidewalks": false, "gravel": false},
	{"name": "IndusPromGrid", "points": [Vector2(-1180.0, 260.0), Vector2(-840.0, 240.0)], "width": 10.0, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": false, "gravel": false},
	{"name": "IndusSouthLink", "points": [Vector2(-960.0, 560.0), Vector2(-560.0, 580.0), Vector2(-80.0, 560.0)], "width": 10.0, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": true, "gravel": false},
	# Центральный и южный обход
	{"name": "CenterRiverfront", "points": [Vector2(963.0, 560.0), Vector2(1140.0, 620.0), Vector2(1020.0, 710.0)], "width": 10.0, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": true, "gravel": false},
	{"name": "ZmeinogorskySpur", "points": [Vector2(380.0, 960.0), Vector2(760.0, 960.0)], "width": 9.0, "major": false, "boulevard": false, "lane_offset": 2.4, "sidewalks": false, "gravel": true},
	{"name": "RightBankLoop", "points": [Vector2(1740.0, 480.0), Vector2(1740.0, 320.0), Vector2(1580.0, 320.0), Vector2(1580.0, 480.0)], "width": 10.0, "major": false, "boulevard": false, "lane_offset": 2.5, "sidewalks": false, "gravel": false, "bridge": true},
]

## Парки, рощи и скверы (строго вне дорог!)
const PARKS: Array[Dictionary] = [
	{"name": "Мизюлинская роща", "center": Vector2(-580.0, -970.0), "size": Vector2(180.0, 150.0), "kind": "grove"},
	{"name": "Парк на Потоке", "center": Vector2(95.0, -760.0), "size": Vector2(115.0, 110.0), "kind": "park"},
	{"name": "Парк Изумрудный", "center": Vector2(735.0, -805.0), "size": Vector2(125.0, 105.0), "kind": "park"},
	{"name": "Сквер у ЦУМа", "center": Vector2(635.0, 88.0), "size": Vector2(56.0, 54.0), "kind": "square"},
	{"name": "Нагорный парк", "center": Vector2(1065.0, 855.0), "size": Vector2(120.0, 130.0), "kind": "nagorny"},
	{"name": "Парк Индустриальный", "center": Vector2(-560.0, -195.0), "size": Vector2(110.0, 110.0), "kind": "park"},
]

## Ключевые сюжетные и ориентирные точки (все строго вне дорог)
const POIS: Dictionary = {
	"factory": Vector3(-560.0, 0.0, -1245.0),
	"oleg_spawn": Vector3(-560.0, 0.5, -1218.0),
	"home_car_spawn": Vector3(-544.0, 0.6, -1216.0),
	"oleg_yard": Vector3(440.0, 0.0, -1020.0),
	"maria_1": Vector3(320.0, 0.0, -935.0),
	"maria_2": Vector3(-480.0, 0.0, -665.0),
	"sto_1": Vector3(680.0, 0.0, -1040.0),
	"valerchik": Vector3(722.0, 0.0, -1040.0),
	"yarche_mal": Vector3(-536.0, 0.0, 174.0),
	"yarche_center": Vector3(668.0, 0.0, -52.0),
	"oktyabrya": Vector3(590.0, 0.0, -390.0),
	"dom_shpil": Vector3(658.0, 0.0, -468.0),
	"tsum": Vector3(722.0, 0.0, 80.0),
	"seven": Vector3(846.0, 0.0, 120.0),
	"cheese_college": Vector3(295.0, 0.0, 232.0),
	"hospital": Vector3(415.0, 0.0, -225.0),
	"cargo_terminal": Vector3(240.0, 0.0, -195.0),
	"mall_galaxy": Vector3(-280.0, 0.0, 12.0),
	"airport": Vector3(-1720.0, 0.0, -105.0),
	"silikon_base": Vector3(985.0, 0.0, -560.0),
	"grilnitsa": Vector3(780.0, 0.0, 505.0),
	"old_town_client": Vector3(845.0, 0.6, 515.0),
	"riverfront": Vector3(1045.0, 0.25, 532.0),
	"lenta": Vector3(905.0, 0.0, 635.0),
	"lenta_back_exit": Vector3(948.0, 0.0, 635.0),
	"trakt_start": Vector3(825.0, 0.0, 795.0),
	"sto_2": Vector3(745.0, 0.0, 910.0),
	"villa": Vector3(525.0, 0.0, 1345.0),
	"new_bridge_ramp": Vector3(1045.0, 0.0, 480.0),
	"new_bridge": Vector3(1330.0, 8.0, 480.0),
	"right_bank": Vector3(1620.0, 8.0, 480.0),
	"miziulinskaya": Vector3(-580.0, 0.0, -970.0),
	"park_potok": Vector3(95.0, 0.0, -760.0),
	"park_izumrud": Vector3(735.0, 0.0, -805.0),
	"park_indus": Vector3(-560.0, 0.0, -195.0),
	"nagorny": Vector3(1065.0, 6.0, 855.0),
	"police_station": Vector3(425.0, 0.0, 62.0),
}

## 6 районных отделов полиции (строго вне дорог, со свободными выездами)
const POLICE_STATIONS: Array[Dictionary] = [
	{"name": "ОП №1 (Октябрьский / Поток)", "pos": Vector3(490.0, 0.0, -895.0), "yaw": 180.0, "spawn_pos": Vector3(490.0, 0.65, -875.0), "spawn_yaw": 0.0},
	{"name": "ОП №2 (Железнодорожный / Центр)", "pos": Vector3(425.0, 0.0, 82.0), "yaw": 0.0, "spawn_pos": Vector3(425.0, 0.65, 62.0), "spawn_yaw": 180.0},
	{"name": "ОП №3 (Ленинский)", "pos": Vector3(-360.0, 0.0, -680.0), "yaw": 180.0, "spawn_pos": Vector3(-360.0, 0.65, -660.0), "spawn_yaw": 0.0},
	{"name": "ОП №4 (Центральный / Старый город)", "pos": Vector3(980.0, 0.0, 340.0), "yaw": 0.0, "spawn_pos": Vector3(980.0, 0.65, 320.0), "spawn_yaw": 180.0},
	{"name": "ОП №5 (Змеиногорский тракт)", "pos": Vector3(680.0, 0.0, 1020.0), "yaw": 90.0, "spawn_pos": Vector3(704.0, 0.65, 1020.0), "spawn_yaw": -90.0},
	{"name": "ОП №6 (Индустриальный)", "pos": Vector3(-1010.0, 0.0, 145.0), "yaw": 0.0, "spawn_pos": Vector3(-1010.0, 0.65, 122.0), "spawn_yaw": 180.0},
]

## Маркеры для 3D-карты [M]
static func get_map_markers() -> Array[Dictionary]:
	return [
		{"name": "Завод «Барнаулмаш»", "pos": Vector2(-560.0, -1245.0), "type": "landmark"},
		{"name": "Аэропорт Барнаул", "pos": Vector2(-1720.0, -105.0), "type": "landmark"},
		{"name": "Мизюлинская роща", "pos": Vector2(-580.0, -970.0), "type": "landmark"},
		{"name": "Дом Олега (Поток)", "pos": Vector2(440.0, -1020.0), "type": "landmark"},
		{"name": "Мария-Два №1 (Поток)", "pos": Vector2(320.0, -935.0), "type": "robbery"},
		{"name": "Мария-Два №2 (Ленинский)", "pos": Vector2(-480.0, -665.0), "type": "robbery"},
		{"name": "СТО «На Коленке» №1", "pos": Vector2(680.0, -1040.0), "type": "sto"},
		{"name": "Лавка Валерчика", "pos": Vector2(722.0, -1040.0), "type": "weapon"},
		{"name": "Площадь Октября", "pos": Vector2(590.0, -390.0), "type": "landmark"},
		{"name": "Дом под шпилем", "pos": Vector2(658.0, -468.0), "type": "landmark"},
		{"name": "Промбаза Силикона", "pos": Vector2(985.0, -560.0), "type": "landmark"},
		{"name": "Грузовой автотерминал", "pos": Vector2(240.0, -195.0), "type": "landmark"},
		{"name": "Городская больница №1", "pos": Vector2(415.0, -225.0), "type": "landmark"},
		{"name": "ТРЦ «Галактика»", "pos": Vector2(-280.0, 12.0), "type": "landmark"},
		{"name": "Колледж сыроделия (Путиловская, 51)", "pos": Vector2(295.0, 232.0), "type": "landmark"},
		{"name": "ЦУМ", "pos": Vector2(722.0, 80.0), "type": "landmark"},
		{"name": "Семёрочка (пр. Ленина)", "pos": Vector2(846.0, 120.0), "type": "robbery"},
		{"name": "Ярче-Темнее №1 (Индустриальный)", "pos": Vector2(-536.0, 174.0), "type": "food"},
		{"name": "Ярче-Темнее №2 (Центр)", "pos": Vector2(668.0, -52.0), "type": "food"},
		{"name": "Грильница №0 (Арбат)", "pos": Vector2(780.0, 505.0), "type": "food"},
		{"name": "Лента-Верёвка", "pos": Vector2(905.0, 635.0), "type": "robbery"},
		{"name": "Речной вокзал", "pos": Vector2(1045.0, 532.0), "type": "landmark"},
		{"name": "Нагорный парк («БАРНАУЛ»)", "pos": Vector2(1065.0, 855.0), "type": "landmark"},
		{"name": "Новый мост через Обь", "pos": Vector2(1330.0, 480.0), "type": "landmark"},
		{"name": "СТО «На Коленке» №2", "pos": Vector2(745.0, 910.0), "type": "sto"},
		{"name": "Вилла Силикона", "pos": Vector2(525.0, 1345.0), "type": "landmark"},
	]


static func get_all_roads() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in ARTERIAL_ROADS:
		out.append(r)
	for r in SECONDARY_ROADS:
		out.append(r)
	return out


static func get_ob_west_x(z: float) -> float:
	return _sample_polyline_x_at_z(OB_WEST_BANK, z)


static func get_ob_east_x(z: float) -> float:
	return _sample_polyline_x_at_z(OB_EAST_BANK, z)


static func _sample_polyline_x_at_z(poly: Array[Vector2], z: float) -> float:
	if poly.is_empty():
		return 1300.0
	if z <= poly[0].y:
		return poly[0].x
	for i in range(poly.size() - 1):
		var a := poly[i]
		var b := poly[i + 1]
		if z >= a.y and z <= b.y:
			var dz := b.y - a.y
			if absf(dz) < 0.01:
				return a.x
			var t := (z - a.y) / dz
			return lerpf(a.x, b.x, t)
	return poly[poly.size() - 1].x


static func is_in_ob_river(pt: Vector2) -> bool:
	var wx := get_ob_west_x(pt.y)
	var ex := get_ob_east_x(pt.y)
	return pt.x >= wx and pt.x <= ex


static func is_on_right_bank(pt: Vector2) -> bool:
	return pt.x > get_ob_east_x(pt.y)


static func is_inside_city_poly(pt: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(pt, CITY_BOUNDARY_POLY)


static func estimate_road_y(x: float, z: float) -> float:
	# Новый мост через Обь (вдоль Z = 480, X = 1040..1480) и Правый берег
	if absf(z - NEW_BRIDGE_Z) < 22.0 and x > NEW_BRIDGE_RAMP_X0:
		if x >= NEW_BRIDGE_RAMP_X1:
			return RIGHT_BANK_Y + 0.05
		var t := clampf((x - NEW_BRIDGE_RAMP_X0) / (NEW_BRIDGE_RAMP_X1 - NEW_BRIDGE_RAMP_X0), 0.0, 1.0)
		return lerpf(0.05, RIGHT_BANK_Y + 0.05, t)
	if is_on_right_bank(Vector2(x, z)):
		return RIGHT_BANK_Y + 0.05
	return 0.05


static func is_on_new_bridge(pos: Vector3) -> bool:
	return absf(pos.z - NEW_BRIDGE_Z) <= 20.0 and pos.x >= NEW_BRIDGE_RAMP_X0 and pos.x <= 1520.0


static func get_water_rescue_point(pos: Vector3) -> Vector3:
	if pos.x >= get_ob_east_x(pos.z) - 40.0 and absf(pos.z - NEW_BRIDGE_Z) < 240.0:
		return Vector3(1540.0, RIGHT_BANK_Y + 0.6, NEW_BRIDGE_Z)
	var wx := get_ob_west_x(pos.z)
	var rz := clampf(pos.z, -1100.0, 900.0)
	return Vector3(wx - 28.0, 0.8, rz)


static func dist_point_to_segment_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func distance_to_nearest_road(pt: Vector2) -> float:
	var best := INF
	for r in ARTERIAL_ROADS:
		var pts: Array = r["points"]
		var hw := float(r["width"]) * 0.5
		for i in range(pts.size() - 1):
			var d := dist_point_to_segment_2d(pt, pts[i] as Vector2, pts[i + 1] as Vector2) - hw
			if d < best:
				best = d
	for r in SECONDARY_ROADS:
		var pts: Array = r["points"]
		var hw := float(r["width"]) * 0.5
		for i in range(pts.size() - 1):
			var d := dist_point_to_segment_2d(pt, pts[i] as Vector2, pts[i + 1] as Vector2) - hw
			if d < best:
				best = d
	for rb in ROUNDABOUTS:
		var c: Vector2 = rb["center"]
		var rad: float = float(rb["radius"])
		var rw: float = float(rb["width"])
		var d := absf(pt.distance_to(c) - rad) - rw * 0.5
		if d < best:
			best = d
	return best


static func is_on_roadway(pt: Vector2, extra_margin: float = 1.6) -> bool:
	return distance_to_nearest_road(pt) <= extra_margin


static func distance_to_nearest_road_with_sidewalk(pt: Vector2) -> float:
	var best := INF
	for r in ARTERIAL_ROADS:
		var pts: Array = r["points"]
		var hw := float(r["width"]) * 0.5 + (3.2 if bool(r.get("sidewalks", false)) else 0.6)
		for i in range(pts.size() - 1):
			var d := dist_point_to_segment_2d(pt, pts[i] as Vector2, pts[i + 1] as Vector2) - hw
			if d < best:
				best = d
	for r in SECONDARY_ROADS:
		var pts: Array = r["points"]
		var hw := float(r["width"]) * 0.5 + (3.2 if bool(r.get("sidewalks", false)) else 0.6)
		for i in range(pts.size() - 1):
			var d := dist_point_to_segment_2d(pt, pts[i] as Vector2, pts[i + 1] as Vector2) - hw
			if d < best:
				best = d
	for rb in ROUNDABOUTS:
		var c: Vector2 = rb["center"]
		var rad: float = float(rb["radius"])
		var rw: float = float(rb["width"])
		var d := absf(pt.distance_to(c) - rad) - rw * 0.5 - 3.0
		if d < best:
			best = d
	return best


static func is_rect_overlapping_any_road(center: Vector2, half_size: Vector2, extra_margin: float = 1.0) -> bool:
	var hx := half_size.x
	var hz := half_size.y
	var pts: Array[Vector2] = [
		center,
		center + Vector2(-hx, -hz),
		center + Vector2(hx, -hz),
		center + Vector2(-hx, hz),
		center + Vector2(hx, hz),
		center + Vector2(0.0, -hz),
		center + Vector2(0.0, hz),
		center + Vector2(-hx, 0.0),
		center + Vector2(hx, 0.0),
	]
	for p in pts:
		if distance_to_nearest_road_with_sidewalk(p) <= extra_margin:
			return true
	return false


static func get_nearest_road_edge_point(pt: Vector2) -> Dictionary:
	var best_d := INF
	var best_proj := pt
	var best_hw := 7.0
	var best_sw := true
	for r in get_all_roads():
		if bool(r.get("bridge", false)):
			continue
		var pts: Array = r["points"]
		var hw := float(r["width"]) * 0.5
		var has_sw := bool(r.get("sidewalks", false))
		for i in range(pts.size() - 1):
			var a := pts[i] as Vector2
			var b := pts[i + 1] as Vector2
			var ab := b - a
			var len_sq := ab.length_squared()
			if len_sq < 0.001:
				continue
			var t := clampf((pt - a).dot(ab) / len_sq, 0.0, 1.0)
			var proj := a + ab * t
			var d := pt.distance_to(proj) - hw
			if d < best_d:
				best_d = d
				best_proj = proj
				best_hw = hw
				best_sw = has_sw
	var to_road := best_proj - pt
	var nrm := to_road.normalized() if to_road.length_squared() > 0.001 else Vector2(0.0, 1.0)
	var edge_off := best_hw + (3.0 if best_sw else 0.0)
	var edge_pt := best_proj - nrm * edge_off
	return {
		"road_pt": best_proj,
		"edge_pt": edge_pt,
		"normal": nrm,
		"dist": best_d,
		"road_width": best_hw * 2.0,
		"has_sw": best_sw,
	}


static func get_nearest_road_direction(pt: Vector2) -> float:
	## Возвращает угол (в градусах для Godot rotation_degrees.y) ближайшей дороги, чтобы фасады стояли вдоль улицы.
	var best_d := INF
	var best_dir := Vector2(1.0, 0.0)
	for r in get_all_roads():
		var pts: Array = r["points"]
		for i in range(pts.size() - 1):
			var a := pts[i] as Vector2
			var b := pts[i + 1] as Vector2
			var d := dist_point_to_segment_2d(pt, a, b)
			if d < best_d:
				best_d = d
				best_dir = (b - a).normalized()
	return rad_to_deg(atan2(best_dir.x, best_dir.y))


static func get_zone_type(pt: Vector2) -> String:
	## Определяет архитектурный тип застройки в точке (для квартального генератора без пустот).
	if not is_inside_city_poly(pt) or is_in_ob_river(pt):
		return "OUTSIDE"
	# 1. Промзоны: Север пр. Космонавтов / Барнаулмаш, Промзона Востока, Трактовая ул.
	if pt.y < -1080.0 and (pt.x < -120.0 or pt.x > 460.0):
		return "INDUSTRIAL"
	if pt.x > 800.0 and pt.y > -920.0 and pt.y < 140.0:
		return "INDUSTRIAL"
	if pt.x < -860.0 and pt.y > 40.0 and pt.y < 540.0:
		return "INDUSTRIAL"
	# 2. Частный сектор: запад Павловского тракта, Змеиногорский тракт / Кутузова, СЗ край Ленинского
	if pt.x < -1260.0:
		return "PRIVATE_SECTOR"
	if pt.y > 640.0 and pt.x < 920.0:
		return "PRIVATE_SECTOR"
	if pt.x < -760.0 and pt.y < -480.0:
		return "PRIVATE_SECTOR"
	# 3. Старый город / Арбат: юг Центрального района (Гоголя, Мало-Тобольская, Речной)
	if pt.x > 520.0 and pt.y > 320.0 and pt.y <= 700.0:
		return "OLD_TOWN"
	# 4. Центр / красная линия сталинок: вдоль пр. Ленина и пр. Строителей
	var lenina_d := dist_point_to_segment_2d(pt, Vector2(460.0, -680.0), Vector2(960.0, 560.0))
	if lenina_d < 210.0 and pt.y > -580.0 and pt.y < 420.0:
		return "CENTER_STALINKA"
	if pt.x > 160.0 and pt.x < 780.0 and pt.y > -460.0 and pt.y < 240.0:
		return "CENTER_STALINKA"
	# 5. Всё остальное внутри города — жилые панельные и кирпичные микрорайоны с дворами!
	return "RESIDENTIAL_PANEL"


static func get_district_name(pos: Vector3) -> String:
	var p := Vector2(pos.x, pos.z)
	if is_on_new_bridge(pos):
		return "Центральный район • Новый мост через Обь"
	if is_in_ob_river(p):
		return "Река Обь"
	if is_on_right_bank(p):
		return "Правый берег Оби"
	if p.y > 700.0 and p.x < 880.0:
		return "Центральный район • Змеиногорский тракт"
	if p.x > 500.0 and p.y > 280.0:
		return "Центральный район • Старый город"
	if p.x < -220.0 and p.y > -200.0:
		return "Индустриальный район"
	if p.x > 120.0 and p.y < -280.0:
		return "Октябрьский район • Поток"
	if p.x > 780.0 and p.y < 280.0:
		return "Октябрьский район"
	if p.y < -260.0:
		return "Ленинский район"
	return "Железнодорожный район • Центр"
