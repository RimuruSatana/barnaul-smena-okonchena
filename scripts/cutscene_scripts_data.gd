class_name CutsceneScriptsData
extends RefCounted
## Реестр кинематографической режиссуры всех 19 сюжетных кат-сцен (10 глав).
## Каждая кат-сцена содержит:
##  - entry: естественный подход Олега (player_start -> player_stand), установочный план и начальные жесты актёров
##  - actors / props: состав сцены и предметный реквизит
##  - steps: реплики с оригинальными voice_id/speaker/text, набором sub_shots (минимум 2-3 ракурса на сцену),
##    базовыми анимациями, процедурной жестикуляцией (CutsceneGestureModifier) и направлением взгляда/указаний.


static func get_all_story_cutscene_ids() -> Array[String]:
	return [
		"cs_1a", "cs_1b",
		"cs_ch2_yard", "cs_ch2_garage",
		"cs_2a", "cs_2b",
		"cs_3a", "cs_3b",
		"cs_4a", "cs_4b",
		"cs_5a", "cs_5b",
		"cs_6a", "cs_6b",
		"cs_7a", "cs_7b",
		"cs_ch9_plan",
		"cs_8a", "cs_8b",
	]


static func get_cutscene_data(id: String) -> Dictionary:
	match id:
		# ======================================================================
		# ГЛАВА 1: ПОСЛЕДНЯЯ СМЕНА
		# ======================================================================
		"cs_1a":
			return {
				"zone_center": Vector3(-418.5, 0.2, -596.0),
				"zone_radius": 38.0,
				"entry": {
					"player_start": Vector3(-422.4, 0.2, -596.8),
					"player_stand": Vector3(-419.7, 0.2, -596.0),
					"player_face": Vector3(-417.5, 0.2, -596.0),
					"duration": 1.35,
					"cam_from": Vector3(-414.2, 2.55, -603.2),
					"cam_to": Vector3(-415.4, 2.25, -600.8),
					"look_from": Vector3(-420.5, 1.45, -596.3),
					"look_to": Vector3(-418.6, 1.45, -596.0),
					"fov": 50.0,
					"actor_gestures": {"semyonych": "crossed_arms"},
				},
				"actors": [
					{"id": "semyonych", "npc_id": "semyonych", "name": "Семёныч", "pos": Vector3(-417.5, 0.2, -596.0), "look_at": Vector3(-419.7, 0.2, -596.0)},
				],
				"props": [
					{"kind": "crate_table", "pos": Vector3(-416.8, 0.0, -595.1)},
					{"kind": "paper_act", "pos": Vector3(-416.8, 0.72, -595.1), "rot": Vector3(0.0, 18.0, 0.0)},
				],
				"steps": [
					{
						"voice_id": "m1_sem1",
						"speaker": "Семёныч",
						"text": "Слышь, Олег... Цех встал. Начальство денег не даёт, иди домой, смена окончена.",
						"duration": 3.4,
						"anims": {"semyonych": "Talk_Gesture", "player": "Idle"},
						"gestures": {"semyonych": "talk_explain", "player": "listen_nod"},
						"gaze": {"semyonych": "player", "player": "semyonych"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(-421.2, 1.82, -594.3),
								"cam_to": Vector3(-420.7, 1.76, -594.6),
								"look_from": Vector3(-417.6, 1.48, -596.0),
								"look_to": Vector3(-417.5, 1.50, -596.0),
								"fov": 44.0,
								"sway": 0.018,
							},
							{
								"t": 0.56,
								"cam_from": Vector3(-418.3, 1.72, -594.2),
								"cam_to": Vector3(-418.0, 1.70, -594.4),
								"look_from": Vector3(-419.7, 1.50, -596.0),
								"look_to": Vector3(-419.6, 1.50, -596.0),
								"fov": 42.0,
								"sway": 0.016,
								"gestures": {"semyonych": "shrug", "player": "combat_tense"},
							},
						],
					},
					{
						"voice_id": "m1_oleg1",
						"speaker": "Олег",
						"text": "Три месяца без зарплаты, Семёныч! Чем мне за хату на Потоке платить?!",
						"duration": 2.8,
						"anims": {"semyonych": "Idle", "player": "Talk_Gesture"},
						"gestures": {"semyonych": "crossed_arms", "player": "talk_emphatic"},
						"gaze": {"semyonych": "player", "player": "semyonych"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(-416.2, 1.78, -594.3),
								"cam_to": Vector3(-416.8, 1.75, -594.6),
								"look_from": Vector3(-419.6, 1.50, -596.0),
								"look_to": Vector3(-419.7, 1.52, -596.0),
								"fov": 43.0,
								"sway": 0.022,
							},
							{
								"t": 0.58,
								"cam_from": Vector3(-418.7, 1.92, -592.9),
								"cam_to": Vector3(-418.4, 1.88, -593.4),
								"look_from": Vector3(-418.5, 1.46, -596.0),
								"look_to": Vector3(-418.4, 1.46, -596.0),
								"fov": 47.0,
								"sway": 0.018,
							},
						],
					},
					{
						"voice_id": "m1_sem2",
						"speaker": "Семёныч",
						"text": "Заводи свою «девятку», парень. Слышал, в магазине на Потоке твои долги уже коллекторы трусят.",
						"duration": 3.2,
						"anims": {"semyonych": "Talk_Gesture", "player": "Idle"},
						"gestures": {"semyonych": "point_left", "player": "listen_nod"},
						"gaze": {"semyonych": "player", "player": "semyonych"},
						"point_targets": {"semyonych": Vector3(-406.0, 1.2, -592.0)},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(-420.9, 1.78, -597.4),
								"cam_to": Vector3(-420.1, 1.78, -597.2),
								"look_from": Vector3(-417.5, 1.50, -596.0),
								"look_to": Vector3(-417.3, 1.48, -595.8),
								"fov": 44.0,
								"sway": 0.018,
							},
							{
								"t": 0.52,
								"cam_from": Vector3(-415.2, 2.35, -599.6),
								"cam_to": Vector3(-411.2, 3.25, -596.2),
								"look_from": Vector3(-414.0, 1.35, -594.8),
								"look_to": Vector3(-406.0, 1.15, -592.0),
								"fov": 52.0,
								"sway": 0.014,
								"gaze": {"semyonych": Vector3(-406.0, 1.2, -592.0), "player": Vector3(-406.0, 1.2, -592.0)},
							},
						],
					},
				],
			}

		"cs_1b":
			return {
				"zone_center": Vector3(-117.5, 0.2, -477.5),
				"zone_radius": 38.0,
				"entry": {
					"player_start": Vector3(-121.2, 0.2, -475.5),
					"player_stand": Vector3(-118.2, 0.2, -477.2),
					"player_face": Vector3(-116.0, 0.2, -478.0),
					"duration": 1.35,
					"cam_from": Vector3(-122.4, 2.45, -471.4),
					"cam_to": Vector3(-119.8, 2.15, -472.8),
					"look_from": Vector3(-119.5, 1.45, -476.6),
					"look_to": Vector3(-117.1, 1.45, -477.6),
					"fov": 50.0,
					"actor_gestures": {"kolya": "idle_alive"},
				},
				"actors": [
					{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "pos": Vector3(-116.0, 0.2, -478.0), "look_at": Vector3(-118.2, 0.2, -477.2)},
				],
				"steps": [
					{
						"voice_id": "m1_kolya1",
						"speaker": "Дядя Коля",
						"text": "Вовремя ты, Олежка! Эти коллекторы весь Поток зашугали. Но с ментами шутки плохи — молодец, что оторвался.",
						"duration": 3.0,
						"anims": {"kolya": "Talk_Gesture", "player": "Idle"},
						"gestures": {"kolya": "talk_emphatic", "player": "listen_nod"},
						"gaze": {"kolya": "player", "player": "kolya"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(-120.2, 1.82, -475.8),
								"cam_to": Vector3(-119.5, 1.76, -476.1),
								"look_from": Vector3(-116.0, 1.50, -478.0),
								"look_to": Vector3(-116.0, 1.52, -478.0),
								"fov": 44.0,
								"sway": 0.018,
							},
							{
								"t": 0.55,
								"cam_from": Vector3(-116.8, 1.74, -475.5),
								"cam_to": Vector3(-116.4, 1.72, -475.8),
								"look_from": Vector3(-118.2, 1.48, -477.2),
								"look_to": Vector3(-118.2, 1.50, -477.2),
								"fov": 42.0,
								"sway": 0.016,
								"gestures": {"kolya": "talk_explain", "player": "listen_nod"},
							},
						],
					},
					{
						"voice_id": "m1_oleg2",
						"speaker": "Олег",
						"text": "Копейки в кармане, дядь Коль. Завод накрылся. Надо где-то бабки поднимать.",
						"duration": 2.6,
						"anims": {"kolya": "Idle", "player": "Talk_Gesture"},
						"gestures": {"kolya": "listen_nod", "player": "shrug"},
						"gaze": {"kolya": "player", "player": "kolya"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(-114.6, 1.78, -476.6),
								"cam_to": Vector3(-115.2, 1.75, -476.9),
								"look_from": Vector3(-118.2, 1.50, -477.2),
								"look_to": Vector3(-118.2, 1.52, -477.2),
								"fov": 43.0,
								"sway": 0.020,
							},
							{
								"t": 0.55,
								"cam_from": Vector3(-117.6, 1.92, -473.6),
								"cam_to": Vector3(-117.0, 1.88, -474.2),
								"look_from": Vector3(-117.1, 1.45, -477.6),
								"look_to": Vector3(-117.0, 1.46, -477.6),
								"fov": 46.0,
								"sway": 0.018,
								"gestures": {"kolya": "listen_nod", "player": "talk_explain"},
							},
						],
					},
					{
						"voice_id": "m1_kolya2",
						"speaker": "Дядя Коля",
						"text": "Заезжай ко мне в бокс «На Коленке» в гаражах Потока. Есть одно дельце по твоей части.",
						"duration": 3.0,
						"anims": {"kolya": "Talk_Gesture", "player": "Idle"},
						"gestures": {"kolya": "point_right", "player": "listen_nod"},
						"gaze": {"kolya": "player", "player": "kolya"},
						"point_targets": {"kolya": Vector3(160.0, 1.5, -490.0)},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(-119.8, 1.82, -475.4),
								"cam_to": Vector3(-119.2, 1.80, -475.8),
								"look_from": Vector3(-116.0, 1.50, -478.0),
								"look_to": Vector3(-115.8, 1.50, -478.0),
								"fov": 44.0,
								"sway": 0.018,
							},
							{
								"t": 0.54,
								"cam_from": Vector3(-119.5, 2.25, -473.2),
								"cam_to": Vector3(-115.5, 2.85, -472.2),
								"look_from": Vector3(-116.8, 1.45, -477.8),
								"look_to": Vector3(-112.0, 1.55, -478.5),
								"fov": 50.0,
								"sway": 0.015,
							},
						],
					},
				],
			}

		# ======================================================================
		# ГЛАВА 2: СОСЕД ПО ГАРАЖУ
		# ======================================================================
		"cs_ch2_yard":
			return {
				"zone_center": Vector3(-119.2, 0.2, -476.0),
				"zone_radius": 38.0,
				"entry": {
					"player_start": Vector3(-123.3, 0.2, -476.3),
					"player_stand": Vector3(-120.3, 0.2, -476.0),
					"player_face": Vector3(-118.0, 0.2, -476.0),
					"duration": 1.35,
					"cam_from": Vector3(-113.4, 2.85, -469.5),
					"cam_to": Vector3(-116.2, 2.10, -472.2),
					"look_from": Vector3(-121.0, 1.42, -476.1),
					"look_to": Vector3(-119.1, 1.46, -476.0),
					"fov": 50.0,
					"actor_gestures": {"kolya": "idle_alive"},
				},
				"actors": [
					{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "pos": Vector3(-118.0, 0.2, -476.0), "look_at": Vector3(-120.3, 0.2, -476.0)},
				],
				"props": [
					{"kind": "crate_table", "pos": Vector3(-117.7, 0.0, -475.1)},
					{"kind": "coffee_mug", "pos": Vector3(-117.7, 0.72, -475.1)},
				],
				"steps": [
					{
						"voice_id": "ch2_kolya1",
						"speaker": "Дядя Коля",
						"text": "Доброе утро, Олежка. Слышал, как Семёныч тебя подставил... Не кисни, есть честная халтура.",
						"duration": 3.4,
						"anims": {"kolya": "Talk_Gesture", "player": "Idle"},
						"gestures": {"kolya": "talk_calm", "player": "listen_nod"},
						"gaze": {"kolya": "player", "player": "kolya"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(-121.6, 1.80, -474.2),
								"cam_to": Vector3(-121.0, 1.76, -474.6),
								"look_from": Vector3(-118.0, 1.48, -476.0),
								"look_to": Vector3(-118.0, 1.50, -476.0),
								"fov": 44.0,
								"sway": 0.018,
							},
							{
								"t": 0.56,
								"cam_from": Vector3(-116.9, 1.76, -474.4),
								"cam_to": Vector3(-117.3, 1.74, -474.7),
								"look_from": Vector3(-120.3, 1.48, -476.0),
								"look_to": Vector3(-120.2, 1.50, -476.0),
								"fov": 42.0,
								"sway": 0.016,
								"gestures": {"kolya": "talk_explain", "player": "listen_nod"},
							},
						],
					},
					{
						"voice_id": "ch2_kolya2",
						"speaker": "Дядя Коля",
						"text": "Отгони клиентский седан из Старого города ко мне на СТО, заодно с Валерчиком из 14-го гаража познакомлю.",
						"duration": 3.2,
						"anims": {"kolya": "Talk_Gesture", "player": "Idle"},
						"gestures": {"kolya": "point_left", "player": "listen_nod"},
						"gaze": {"kolya": "player", "player": "kolya"},
						"point_targets": {"kolya": Vector3(-55.0, 1.5, 330.0)},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(-121.8, 1.82, -474.4),
								"cam_to": Vector3(-121.1, 1.78, -474.7),
								"look_from": Vector3(-118.0, 1.50, -476.0),
								"look_to": Vector3(-118.0, 1.48, -476.0),
								"fov": 43.0,
								"sway": 0.018,
							},
							{
								"t": 0.55,
								"cam_from": Vector3(-119.5, 2.02, -472.2),
								"cam_to": Vector3(-118.4, 2.15, -471.6),
								"look_from": Vector3(-119.1, 1.46, -476.0),
								"look_to": Vector3(-118.8, 1.46, -476.0),
								"fov": 48.0,
								"sway": 0.015,
								"gestures": {"kolya": "talk_explain", "player": "listen_nod"},
							},
						],
					},
				],
			}

		"cs_ch2_garage":
			return {
				"zone_center": Vector3(199.1, 0.2, -494.5),
				"zone_radius": 32.0,
				"entry": {
					"player_start": Vector3(199.1, 0.2, -490.8),
					"player_stand": Vector3(199.1, 0.2, -493.8),
					"player_face": Vector3(199.1, 0.2, -496.0),
					"duration": 1.3,
					"cam_from": Vector3(197.4, 2.05, -489.6),
					"cam_to": Vector3(197.8, 1.88, -491.8),
					"look_from": Vector3(199.1, 1.45, -493.5),
					"look_to": Vector3(199.1, 1.46, -495.5),
					"fov": 50.0,
					"actor_gestures": {"valerchik": "crossed_arms"},
				},
				"actors": [
					{"id": "valerchik", "npc_id": "valerchik", "name": "Валерчик", "pos": Vector3(199.1, 0.2, -496.0), "look_at": Vector3(199.1, 0.2, -493.8)},
				],
				"props": [
					{"kind": "cash_bundle", "pos": Vector3(200.2, 0.95, -496.8)},
				],
				"steps": [
					{
						"voice_id": "ch2_val1",
						"speaker": "Валерчик",
						"text": "Значит, ты и есть Олег с «Барнаулмаша». Коля говорил — руки у тебя прямые, а башка на месте.",
						"duration": 3.4,
						"anims": {"valerchik": "Talk_Gesture", "player": "Idle"},
						"gestures": {"valerchik": "talk_calm", "player": "listen_nod"},
						"gaze": {"valerchik": "player", "player": "valerchik"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(197.8, 1.76, -492.5),
								"cam_to": Vector3(198.1, 1.72, -493.2),
								"look_from": Vector3(199.1, 1.50, -496.0),
								"look_to": Vector3(199.1, 1.52, -496.0),
								"fov": 44.0,
								"sway": 0.016,
							},
							{
								"t": 0.56,
								"cam_from": Vector3(200.3, 1.74, -495.3),
								"cam_to": Vector3(200.0, 1.72, -495.0),
								"look_from": Vector3(199.1, 1.48, -493.8),
								"look_to": Vector3(199.1, 1.50, -493.8),
								"fov": 42.0,
								"sway": 0.015,
								"gestures": {"valerchik": "talk_explain", "player": "listen_nod"},
							},
						],
					},
					{
						"voice_id": "ch2_val2",
						"speaker": "Валерчик",
						"text": "Запиши мой номер. Когда коллекторы прижмут — звони, найдётся работа поинтереснее гаек.",
						"duration": 3.0,
						"anims": {"valerchik": "Phone_Call", "player": "Idle"},
						"gestures": {"valerchik": "talk_calm", "player": "listen_nod"},
						"gaze": {"valerchik": "player", "player": "valerchik"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(197.6, 1.72, -493.6),
								"cam_to": Vector3(198.0, 1.70, -494.1),
								"look_from": Vector3(199.1, 1.52, -496.0),
								"look_to": Vector3(199.1, 1.52, -496.0),
								"fov": 40.0,
								"sway": 0.016,
							},
							{
								"t": 0.58,
								"cam_from": Vector3(200.6, 1.85, -491.8),
								"cam_to": Vector3(200.2, 1.82, -492.4),
								"look_from": Vector3(199.1, 1.48, -495.2),
								"look_to": Vector3(199.1, 1.48, -495.0),
								"fov": 46.0,
								"sway": 0.014,
							},
						],
					},
				],
			}

		# ======================================================================
		# ГЛАВА 3: ПЕРВЫЙ ГРЯЗНЫЙ РУБЛЬ
		# ======================================================================
		"cs_2a":
			return {
				"zone_center": Vector3(157.0, 0.2, -485.0),
				"zone_radius": 38.0,
				"entry": {
					"player_start": Vector3(159.6, 0.2, -487.8),
					"player_stand": Vector3(157.4, 0.2, -485.9),
					"player_face": Vector3(156.0, 0.2, -484.0),
					"duration": 1.3,
					"cam_from": Vector3(151.6, 2.65, -478.6),
					"cam_to": Vector3(154.0, 2.18, -480.8),
					"look_from": Vector3(158.0, 1.42, -486.0),
					"look_to": Vector3(156.7, 1.46, -484.9),
					"fov": 50.0,
					"actor_gestures": {"kolya": "idle_alive"},
				},
				"actors": [
					{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "pos": Vector3(156.0, 0.2, -484.0), "look_at": Vector3(157.4, 0.2, -485.9)},
				],
				"steps": [
					{
						"voice_id": "m2_kolya1",
						"speaker": "Дядя Коля",
						"text": "Слушай расклад: в «Марии-Два» на Потоке сегодня инкассация задерживается, в кассе наличка лежит.",
						"duration": 3.2,
						"anims": {"kolya": "Talk_Gesture", "player": "Idle"},
						"gestures": {"kolya": "talk_explain", "player": "listen_nod"},
						"gaze": {"kolya": "player", "player": "kolya"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(159.0, 1.80, -486.8),
								"cam_to": Vector3(158.6, 1.76, -486.2),
								"look_from": Vector3(156.0, 1.50, -484.0),
								"look_to": Vector3(156.0, 1.50, -484.0),
								"fov": 44.0,
								"sway": 0.018,
							},
							{
								"t": 0.56,
								"cam_from": Vector3(154.6, 1.78, -482.5),
								"cam_to": Vector3(155.1, 1.74, -482.9),
								"look_from": Vector3(157.4, 1.48, -485.9),
								"look_to": Vector3(157.4, 1.50, -485.9),
								"fov": 43.0,
								"sway": 0.016,
							},
						],
					},
					{
						"voice_id": "m2_oleg1",
						"speaker": "Олег",
						"text": "А как хвост сбросить, когда сирена завоет? Меня ж на белой «девятке» каждый ДПСник знает!",
						"duration": 2.4,
						"anims": {"kolya": "Idle", "player": "Talk_Gesture"},
						"gestures": {"kolya": "crossed_arms", "player": "talk_emphatic"},
						"gaze": {"kolya": "player", "player": "kolya"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(154.8, 1.78, -483.0),
								"cam_to": Vector3(155.3, 1.75, -483.5),
								"look_from": Vector3(157.4, 1.50, -485.9),
								"look_to": Vector3(157.4, 1.52, -485.9),
								"fov": 42.0,
								"sway": 0.020,
							},
							{
								"t": 0.54,
								"cam_from": Vector3(160.2, 1.92, -483.2),
								"cam_to": Vector3(159.4, 1.88, -483.8),
								"look_from": Vector3(156.7, 1.46, -484.9),
								"look_to": Vector3(156.6, 1.46, -484.8),
								"fov": 47.0,
								"sway": 0.018,
								"gestures": {"kolya": "listen_nod", "player": "shrug"},
							},
						],
					},
					{
						"voice_id": "m2_kolya2",
						"speaker": "Дядя Коля",
						"text": "Залетай сразу ко мне на СТО! За пятьсот рублей перекрасим кузов — и мусора мимо проедут.",
						"duration": 3.0,
						"anims": {"kolya": "Talk_Gesture", "player": "Idle"},
						"gestures": {"kolya": "point_left", "player": "listen_nod"},
						"gaze": {"kolya": "player", "player": "kolya"},
						"point_targets": {"kolya": Vector3(160.0, 1.5, -492.0)},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(158.9, 1.82, -486.6),
								"cam_to": Vector3(158.3, 1.78, -486.0),
								"look_from": Vector3(156.0, 1.50, -484.0),
								"look_to": Vector3(156.2, 1.50, -484.2),
								"fov": 44.0,
								"sway": 0.018,
							},
							{
								"t": 0.52,
								"cam_from": Vector3(154.0, 2.65, -478.2),
								"cam_to": Vector3(161.5, 2.55, -479.8),
								"look_from": Vector3(157.4, 1.45, -486.2),
								"look_to": Vector3(159.6, 1.55, -489.5),
								"fov": 52.0,
								"sway": 0.015,
							},
						],
					},
				],
			}

		"cs_2b":
			return {
				"zone_center": Vector3(157.8, 0.2, -485.0),
				"zone_radius": 38.0,
				"entry": {
					"player_start": Vector3(160.2, 0.2, -487.6),
					"player_stand": Vector3(158.2, 0.2, -485.9),
					"player_face": Vector3(157.0, 0.2, -484.0),
					"duration": 1.25,
					"cam_from": Vector3(152.2, 2.55, -478.4),
					"cam_to": Vector3(155.2, 2.20, -480.2),
					"look_from": Vector3(158.8, 1.40, -486.2),
					"look_to": Vector3(157.6, 1.45, -485.0),
					"fov": 52.0,
					"actor_gestures": {"kolya": "idle_alive"},
				},
				"actors": [
					{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "pos": Vector3(157.0, 0.2, -484.0), "look_at": Vector3(158.2, 0.2, -485.9)},
				],
				"steps": [
					{
						"voice_id": "m2_kolya3",
						"speaker": "Дядя Коля",
						"text": "Красота! Чистый лист. Теперь можешь прокачивать у меня движок и броню, а заодно загляни к Валерчику в 14-й гараж.",
						"duration": 3.4,
						"anims": {"kolya": "Talk_Gesture", "player": "Idle"},
						"gestures": {"kolya": "talk_emphatic", "player": "listen_nod"},
						"gaze": {"kolya": "player", "player": "kolya"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(153.2, 2.35, -479.0),
								"cam_to": Vector3(156.2, 2.05, -480.5),
								"look_from": Vector3(157.6, 1.38, -485.0),
								"look_to": Vector3(157.4, 1.45, -484.6),
								"fov": 50.0,
								"sway": 0.018,
								"gestures": {"kolya": "talk_emphatic", "player": "listen_nod"},
							},
							{
								"t": 0.35,
								"cam_from": Vector3(159.6, 1.78, -486.8),
								"cam_to": Vector3(159.1, 1.75, -486.2),
								"look_from": Vector3(157.0, 1.50, -484.0),
								"look_to": Vector3(157.0, 1.52, -484.0),
								"fov": 43.0,
								"sway": 0.016,
								"gestures": {"kolya": "talk_explain", "player": "listen_nod"},
							},
							{
								"t": 0.68,
								"cam_from": Vector3(156.0, 1.76, -482.5),
								"cam_to": Vector3(156.6, 1.82, -482.8),
								"look_from": Vector3(158.2, 1.48, -485.9),
								"look_to": Vector3(159.2, 1.48, -486.0),
								"fov": 44.0,
								"sway": 0.015,
								"gestures": {"kolya": "point_left", "player": "listen_nod"},
								"point_targets": {"kolya": Vector3(199.1, 1.5, -490.0)},
							},
						],
					},
				],
			}

		# ======================================================================
		# ГЛАВА 4: ЧУЖОЙ ЛАРЁК
		# ======================================================================
		"cs_3a":
			return {
				"zone_center": Vector3(199.1, 0.2, -486.2),
				"zone_radius": 38.0,
				"entry": {
					"player_start": Vector3(199.1, 0.2, -489.8),
					"player_stand": Vector3(199.1, 0.2, -487.2),
					"player_face": Vector3(199.1, 0.2, -485.0),
					"duration": 1.3,
					"cam_from": Vector3(194.8, 2.40, -481.2),
					"cam_to": Vector3(196.4, 2.02, -483.0),
					"look_from": Vector3(199.1, 1.42, -488.2),
					"look_to": Vector3(199.1, 1.46, -486.1),
					"fov": 50.0,
					"actor_gestures": {"valerchik": "idle_alive"},
				},
				"actors": [
					{"id": "valerchik", "npc_id": "valerchik", "name": "Валерчик", "pos": Vector3(199.1, 0.2, -485.0), "look_at": Vector3(199.1, 0.2, -487.2)},
				],
				"props": [
					{"kind": "crate_table", "pos": Vector3(200.0, 0.0, -485.6)},
					{"kind": "pm_wrapped", "pos": Vector3(200.0, 0.72, -485.6), "rot": Vector3(0.0, 24.0, 0.0)},
				],
				"steps": [
					{
						"voice_id": "m3_val1",
						"speaker": "Валерчик",
						"text": "Коля звонил. Держи старый добрый ПМ — проверенный, без осечек. На кулаках против людей Силикона не вывезешь.",
						"duration": 3.0,
						"anims": {"valerchik": "Talk_Gesture", "player": "Idle"},
						"gestures": {"valerchik": "hand_over", "player": "listen_nod"},
						"gaze": {"valerchik": "player", "player": "valerchik"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(197.6, 1.78, -488.4),
								"cam_to": Vector3(197.9, 1.74, -487.8),
								"look_from": Vector3(199.1, 1.48, -485.0),
								"look_to": Vector3(199.1, 1.50, -485.0),
								"fov": 44.0,
								"sway": 0.018,
							},
							{
								"t": 0.56,
								"cam_from": Vector3(201.3, 1.68, -486.4),
								"cam_to": Vector3(200.9, 1.72, -486.1),
								"look_from": Vector3(199.6, 1.25, -485.6),
								"look_to": Vector3(199.1, 1.46, -486.0),
								"fov": 42.0,
								"sway": 0.015,
								"gestures": {"valerchik": "talk_explain", "player": "listen_nod"},
							},
						],
					},
					{
						"voice_id": "m3_oleg1",
						"speaker": "Олег",
						"text": "Силикон — это тот упырь, что наш завод под снос купил? Где его люди тусуются?",
						"duration": 2.4,
						"anims": {"valerchik": "Idle", "player": "Talk_Gesture"},
						"gestures": {"valerchik": "crossed_arms", "player": "talk_emphatic"},
						"gaze": {"valerchik": "player", "player": "valerchik"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(200.5, 1.76, -483.8),
								"cam_to": Vector3(200.2, 1.74, -484.3),
								"look_from": Vector3(199.1, 1.50, -487.2),
								"look_to": Vector3(199.1, 1.52, -487.2),
								"fov": 42.0,
								"sway": 0.020,
							},
							{
								"t": 0.56,
								"cam_from": Vector3(196.4, 1.88, -486.2),
								"cam_to": Vector3(196.9, 1.84, -486.0),
								"look_from": Vector3(199.1, 1.48, -486.2),
								"look_to": Vector3(199.1, 1.48, -486.1),
								"fov": 46.0,
								"sway": 0.016,
							},
						],
					},
					{
						"voice_id": "m3_val2",
						"speaker": "Валерчик",
						"text": "Возле «Ярче-Темнее» на Малахова они общак считают. Забери кейс и покажи им, чей это район.",
						"duration": 3.0,
						"anims": {"valerchik": "Talk_Gesture", "player": "Idle"},
						"gestures": {"valerchik": "point_right", "player": "combat_tense"},
						"gaze": {"valerchik": "player", "player": "valerchik"},
						"point_targets": {"valerchik": Vector3(-510.0, 1.5, 110.0)},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(197.6, 1.80, -488.3),
								"cam_to": Vector3(198.0, 1.76, -487.7),
								"look_from": Vector3(199.1, 1.50, -485.0),
								"look_to": Vector3(199.1, 1.50, -485.0),
								"fov": 44.0,
								"sway": 0.018,
							},
							{
								"t": 0.55,
								"cam_from": Vector3(196.8, 2.25, -481.2),
								"cam_to": Vector3(201.4, 2.48, -481.6),
								"look_from": Vector3(199.1, 1.45, -485.8),
								"look_to": Vector3(198.6, 1.48, -486.2),
								"fov": 49.0,
								"sway": 0.016,
							},
						],
					},
				],
			}

		"cs_3b":
			# ИСПРАВЛЕНО: сцена запускается у СТО №1 (POS_STO_1), раньше ошибочно стояла во дворе Олега!
			return {
				"zone_center": Vector3(157.8, 0.2, -485.0),
				"zone_radius": 38.0,
				"entry": {
					"player_start": Vector3(160.5, 0.2, -487.8),
					"player_stand": Vector3(158.3, 0.2, -485.9),
					"player_face": Vector3(157.0, 0.2, -484.0),
					"duration": 1.25,
					"cam_from": Vector3(152.5, 2.45, -479.0),
					"cam_to": Vector3(155.0, 2.10, -480.8),
					"look_from": Vector3(159.0, 1.44, -486.5),
					"look_to": Vector3(157.6, 1.46, -484.9),
					"fov": 50.0,
					"actor_gestures": {"kolya": "idle_alive"},
				},
				"actors": [
					{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "pos": Vector3(157.0, 0.2, -484.0), "look_at": Vector3(158.3, 0.2, -485.9)},
				],
				"steps": [
					{
						"voice_id": "m3_kolya1",
						"speaker": "Дядя Коля",
						"text": "Шуму ты на Малахова навёл знатно! Силикон уже ищет тебя по всему городу. Готовься — следующая цель в Центре.",
						"duration": 3.2,
						"anims": {"kolya": "Talk_Gesture", "player": "Idle"},
						"gestures": {"kolya": "talk_emphatic", "player": "listen_nod"},
						"gaze": {"kolya": "player", "player": "kolya"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(159.8, 1.80, -486.9),
								"cam_to": Vector3(159.2, 1.76, -486.2),
								"look_from": Vector3(157.0, 1.50, -484.0),
								"look_to": Vector3(157.0, 1.52, -484.0),
								"fov": 44.0,
								"sway": 0.018,
								"gestures": {"kolya": "talk_emphatic", "player": "listen_nod"},
							},
							{
								"t": 0.36,
								"cam_from": Vector3(155.8, 1.76, -482.7),
								"cam_to": Vector3(156.2, 1.74, -483.1),
								"look_from": Vector3(158.3, 1.50, -485.9),
								"look_to": Vector3(158.3, 1.52, -485.9),
								"fov": 41.0,
								"sway": 0.016,
								"gestures": {"kolya": "talk_explain", "player": "combat_tense"},
							},
							{
								"t": 0.70,
								"cam_from": Vector3(153.6, 2.25, -480.8),
								"cam_to": Vector3(152.2, 2.85, -478.6),
								"look_from": Vector3(157.5, 1.48, -484.9),
								"look_to": Vector3(155.5, 1.55, -484.2),
								"fov": 52.0,
								"sway": 0.015,
								"gestures": {"kolya": "point_right", "player": "listen_nod"},
								"point_targets": {"kolya": Vector3(0.0, 1.5, -200.0)},
							},
						],
					},
				],
			}

		# ======================================================================
		# ГЛАВА 5: ЗАВОДСКОЙ МЕТАЛЛ
		# ======================================================================
		"cs_4a":
			return {
				"zone_center": Vector3(16.5, 0.2, -208.5),
				"zone_radius": 45.0,
				"entry": {
					"player_start": Vector3(14.5, 0.2, -205.8),
					"player_stand": Vector3(16.4, 0.2, -208.1),
					"player_face": Vector3(18.0, 0.2, -210.0),
					"duration": 1.35,
					"cam_from": Vector3(31.0, 9.2, -228.0),
					"cam_to": Vector3(21.5, 4.2, -217.0),
					"look_from": Vector3(10.0, 1.8, -204.0),
					"look_to": Vector3(17.2, 1.45, -209.0),
					"fov": 54.0,
					"actor_gestures": {"valerchik": "idle_alive"},
				},
				"actors": [
					{"id": "valerchik", "npc_id": "valerchik", "name": "Валерчик", "pos": Vector3(18.0, 0.2, -210.0), "look_at": Vector3(16.4, 0.2, -208.1)},
				],
				"steps": [
					{
						"voice_id": "m4_val1",
						"speaker": "Валерчик",
						"text": "Олег, по проспекту Ленина мимо трамваев сейчас идёт «ГАЗель» Силикона с оружейным грузом! Подбей её, но не взорви!",
						"duration": 3.6,
						"anims": {"valerchik": "Talk_Gesture", "player": "Idle"},
						"gestures": {"valerchik": "talk_emphatic", "player": "listen_nod"},
						"gaze": {"valerchik": "player", "player": "valerchik"},
						"point_targets": {"valerchik": Vector3(0.0, 1.5, -165.0)},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(14.9, 1.82, -207.2),
								"cam_to": Vector3(15.5, 1.78, -207.7),
								"look_from": Vector3(18.0, 1.50, -210.0),
								"look_to": Vector3(18.0, 1.52, -210.0),
								"fov": 44.0,
								"sway": 0.018,
							},
							{
								"t": 0.52,
								"cam_from": Vector3(21.2, 3.2, -214.0),
								"cam_to": Vector3(13.5, 4.6, -212.0),
								"look_from": Vector3(16.5, 1.4, -208.0),
								"look_to": Vector3(0.0, 1.4, -185.0),
								"fov": 54.0,
								"sway": 0.016,
								"gestures": {"valerchik": "point_left", "player": "listen_nod"},
								"gaze": {"valerchik": Vector3(0.0, 1.5, -175.0), "player": Vector3(0.0, 1.5, -175.0)},
							},
						],
					},
					{
						"voice_id": "m4_oleg1",
						"speaker": "Олег",
						"text": "Понял! Сейчас прижму их между рельсами на Ленина!",
						"duration": 2.4,
						"anims": {"valerchik": "Idle", "player": "Talk_Gesture"},
						"gestures": {"valerchik": "listen_nod", "player": "talk_emphatic"},
						"gaze": {"valerchik": "player", "player": "valerchik"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(19.2, 1.76, -211.0),
								"cam_to": Vector3(18.7, 1.74, -210.5),
								"look_from": Vector3(16.4, 1.50, -208.1),
								"look_to": Vector3(16.4, 1.52, -208.1),
								"fov": 42.0,
								"sway": 0.020,
							},
							{
								"t": 0.56,
								"cam_from": Vector3(12.2, 2.6, -211.5),
								"cam_to": Vector3(5.0, 3.2, -205.0),
								"look_from": Vector3(8.0, 1.4, -196.0),
								"look_to": Vector3(0.0, 1.3, -162.0),
								"fov": 52.0,
								"sway": 0.015,
							},
						],
					},
				],
			}

		"cs_4b":
			return {
				"zone_center": Vector3(199.1, 0.2, -486.2),
				"zone_radius": 38.0,
				"entry": {
					"player_start": Vector3(199.1, 0.2, -489.8),
					"player_stand": Vector3(199.1, 0.2, -487.2),
					"player_face": Vector3(199.1, 0.2, -485.0),
					"duration": 1.25,
					"cam_from": Vector3(194.2, 2.45, -480.2),
					"cam_to": Vector3(196.4, 2.10, -482.4),
					"look_from": Vector3(199.1, 1.40, -487.8),
					"look_to": Vector3(199.1, 1.45, -486.0),
					"fov": 50.0,
					"actor_gestures": {"valerchik": "idle_alive"},
				},
				"actors": [
					{"id": "valerchik", "npc_id": "valerchik", "name": "Валерчик", "pos": Vector3(199.1, 0.2, -485.0), "look_at": Vector3(199.1, 0.2, -487.2)},
				],
				"props": [
					{"kind": "crate_table", "pos": Vector3(200.2, 0.0, -485.4)},
					{"kind": "briefcase", "pos": Vector3(200.2, 0.72, -485.4), "rot": Vector3(0.0, -16.0, 0.0)},
				],
				"steps": [
					{
						"voice_id": "m4_val2",
						"speaker": "Валерчик",
						"text": "Вот это улов! Обрезы БМ-16 и свежие АКС-74У! Забирай один ствол в подарок, остальное в моей лавке бери в любое время.",
						"duration": 3.6,
						"anims": {"valerchik": "Talk_Gesture", "player": "Idle"},
						"gestures": {"valerchik": "talk_emphatic", "player": "listen_nod"},
						"gaze": {"valerchik": "player", "player": "valerchik"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(194.8, 2.25, -481.6),
								"cam_to": Vector3(196.8, 1.98, -483.4),
								"look_from": Vector3(199.2, 1.40, -485.4),
								"look_to": Vector3(199.1, 1.48, -485.2),
								"fov": 49.0,
								"sway": 0.018,
								"gestures": {"valerchik": "talk_emphatic", "player": "listen_nod"},
							},
							{
								"t": 0.36,
								"cam_from": Vector3(197.6, 1.78, -488.4),
								"cam_to": Vector3(198.0, 1.75, -487.7),
								"look_from": Vector3(199.1, 1.50, -485.0),
								"look_to": Vector3(199.1, 1.50, -485.0),
								"fov": 42.0,
								"sway": 0.016,
								"gestures": {"valerchik": "hand_over", "player": "listen_nod"},
							},
							{
								"t": 0.70,
								"cam_from": Vector3(200.6, 1.76, -483.8),
								"cam_to": Vector3(200.9, 1.82, -484.2),
								"look_from": Vector3(199.1, 1.48, -487.2),
								"look_to": Vector3(199.2, 1.46, -486.6),
								"fov": 44.0,
								"sway": 0.015,
								"gestures": {"valerchik": "talk_calm", "player": "listen_nod"},
							},
						],
					},
				],
			}

		# ======================================================================
		# ГЛАВА 6: ЧЁРНАЯ БУХГАЛТЕРИЯ
		# ======================================================================
		"cs_5a":
			return {
				"zone_center": Vector3(47.2, 0.2, 91.2),
				"zone_radius": 42.0,
				"entry": {
					"player_start": Vector3(44.2, 0.2, 88.6),
					"player_stand": Vector3(46.3, 0.2, 90.5),
					"player_face": Vector3(48.0, 0.2, 92.0),
					"duration": 1.3,
					"cam_from": Vector3(40.2, 3.1, 84.5),
					"cam_to": Vector3(43.8, 2.35, 87.6),
					"look_from": Vector3(49.5, 1.8, 94.0),
					"look_to": Vector3(47.5, 1.5, 91.5),
					"fov": 52.0,
					"actor_gestures": {"kolya": "idle_alive"},
				},
				"actors": [
					{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "pos": Vector3(48.0, 0.2, 92.0), "look_at": Vector3(46.3, 0.2, 90.5)},
				],
				"steps": [
					{
						"voice_id": "m5_kolya1",
						"speaker": "Дядя Коля",
						"text": "Вот она, «Семёрочка» в самом центре. Внутри серьёзная охрана и сейф с электронным замком — придётся держать оборону!",
						"duration": 3.2,
						"anims": {"kolya": "Talk_Gesture", "player": "Idle"},
						"gestures": {"kolya": "point_left", "player": "listen_nod"},
						"gaze": {"kolya": "player", "player": "kolya"},
						"point_targets": {"kolya": Vector3(58.0, 2.0, 100.0)},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(44.6, 1.85, 89.2),
								"cam_to": Vector3(45.2, 1.80, 89.8),
								"look_from": Vector3(48.0, 1.50, 92.0),
								"look_to": Vector3(48.2, 1.52, 92.2),
								"fov": 45.0,
								"sway": 0.018,
							},
							{
								"t": 0.54,
								"cam_from": Vector3(45.5, 2.55, 88.2),
								"cam_to": Vector3(49.8, 2.75, 90.2),
								"look_from": Vector3(52.0, 1.8, 96.0),
								"look_to": Vector3(58.0, 2.1, 100.0),
								"fov": 52.0,
								"sway": 0.016,
								"gaze": {"kolya": Vector3(58.0, 2.0, 100.0), "player": Vector3(58.0, 2.0, 100.0)},
							},
						],
					},
					{
						"voice_id": "m5_oleg1",
						"speaker": "Олег",
						"text": "Прорвёмся. Передавай привет Силикону!",
						"duration": 2.4,
						"anims": {"kolya": "Idle", "player": "Talk_Gesture"},
						"gestures": {"kolya": "listen_nod", "player": "combat_tense"},
						"gaze": {"kolya": "player", "player": "kolya"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(49.3, 1.76, 93.1),
								"cam_to": Vector3(48.7, 1.74, 92.6),
								"look_from": Vector3(46.3, 1.50, 90.5),
								"look_to": Vector3(46.3, 1.52, 90.5),
								"fov": 41.0,
								"sway": 0.020,
							},
							{
								"t": 0.58,
								"cam_from": Vector3(48.5, 2.15, 88.0),
								"cam_to": Vector3(51.5, 2.35, 91.5),
								"look_from": Vector3(52.0, 1.5, 95.0),
								"look_to": Vector3(58.0, 1.8, 100.0),
								"fov": 48.0,
								"sway": 0.016,
							},
						],
					},
				],
			}

		"cs_5b":
			return {
				"zone_center": Vector3(157.8, 0.2, -485.0),
				"zone_radius": 38.0,
				"entry": {
					"player_start": Vector3(160.4, 0.2, -487.6),
					"player_stand": Vector3(158.2, 0.2, -485.8),
					"player_face": Vector3(157.0, 0.2, -484.0),
					"duration": 1.25,
					"cam_from": Vector3(152.2, 2.50, -478.6),
					"cam_to": Vector3(155.2, 2.12, -480.8),
					"look_from": Vector3(158.8, 1.42, -486.0),
					"look_to": Vector3(157.4, 1.46, -484.8),
					"fov": 50.0,
					"actor_gestures": {"kolya": "idle_alive"},
				},
				"actors": [
					{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "pos": Vector3(157.0, 0.2, -484.0), "look_at": Vector3(158.2, 0.2, -485.8)},
				],
				"props": [
					{"kind": "crate_table", "pos": Vector3(156.1, 0.0, -484.5)},
					{"kind": "cash_bundle", "pos": Vector3(156.1, 0.72, -484.5), "rot": Vector3(0.0, 28.0, 0.0)},
				],
				"steps": [
					{
						"voice_id": "m5_kolya2",
						"speaker": "Дядя Коля",
						"text": "Семь тысяч чистыми! Теперь Силикон в бешенстве, заперся на вилле за Змеиногорским трактом. Но машина у него там бронированная — нам пригодится.",
						"duration": 3.4,
						"anims": {"kolya": "Talk_Gesture", "player": "Idle"},
						"gestures": {"kolya": "talk_emphatic", "player": "listen_nod"},
						"gaze": {"kolya": "player", "player": "kolya"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(154.0, 2.05, -481.2),
								"cam_to": Vector3(155.6, 1.88, -482.2),
								"look_from": Vector3(156.6, 1.25, -484.3),
								"look_to": Vector3(157.0, 1.48, -484.1),
								"fov": 46.0,
								"sway": 0.018,
								"gestures": {"kolya": "talk_emphatic", "player": "listen_nod"},
							},
							{
								"t": 0.38,
								"cam_from": Vector3(159.6, 1.78, -486.8),
								"cam_to": Vector3(159.1, 1.76, -486.2),
								"look_from": Vector3(157.0, 1.50, -484.0),
								"look_to": Vector3(157.0, 1.52, -484.0),
								"fov": 42.0,
								"sway": 0.016,
								"gestures": {"kolya": "talk_explain", "player": "listen_nod"},
							},
							{
								"t": 0.72,
								"cam_from": Vector3(155.8, 1.76, -482.8),
								"cam_to": Vector3(156.2, 1.80, -483.1),
								"look_from": Vector3(158.2, 1.50, -485.8),
								"look_to": Vector3(158.1, 1.50, -485.7),
								"fov": 41.0,
								"sway": 0.015,
								"gestures": {"kolya": "talk_calm", "player": "combat_tense"},
							},
						],
					},
				],
			}

		# ======================================================================
		# ГЛАВА 7: ТАЧКА БОССА
		# ======================================================================
		"cs_6a":
			return {
				"zone_center": Vector3(-334.4, 0.2, 335.2),
				"zone_radius": 45.0,
				"entry": {
					"player_start": Vector3(-331.4, 0.2, 332.2),
					"player_stand": Vector3(-333.5, 0.2, 334.4),
					"player_face": Vector3(-335.0, 0.2, 336.0),
					"duration": 1.35,
					"cam_from": Vector3(-326.5, 4.6, 327.0),
					"cam_to": Vector3(-330.2, 2.7, 330.8),
					"look_from": Vector3(-334.5, 1.5, 335.5),
					"look_to": Vector3(-334.4, 1.48, 335.2),
					"fov": 54.0,
					"actor_gestures": {"kolya": "idle_alive"},
				},
				"actors": [
					{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "pos": Vector3(-335.0, 0.2, 336.0), "look_at": Vector3(-333.5, 0.2, 334.4)},
				],
				"steps": [
					{
						"voice_id": "m6_oleg1",
						"speaker": "Олег",
						"text": "Сосны, грязь и Змеиногорский тракт. Если резина слабая — завязнем по уши.",
						"duration": 3.2,
						"anims": {"kolya": "Idle", "player": "Talk_Gesture"},
						"gestures": {"kolya": "listen_nod", "player": "talk_calm"},
						"gaze": {"kolya": "player", "player": Vector3(-460.0, 2.0, 450.0)},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(-336.5, 1.82, 337.2),
								"cam_to": Vector3(-336.0, 1.78, 336.7),
								"look_from": Vector3(-333.5, 1.50, 334.4),
								"look_to": Vector3(-333.5, 1.52, 334.4),
								"fov": 44.0,
								"sway": 0.018,
							},
							{
								"t": 0.54,
								"cam_from": Vector3(-329.0, 4.2, 330.0),
								"cam_to": Vector3(-338.0, 5.4, 339.0),
								"look_from": Vector3(-430.0, 2.0, 425.0),
								"look_to": Vector3(-510.0, 2.2, 495.0),
								"fov": 56.0,
								"sway": 0.014,
								"gaze": {"kolya": Vector3(-480.0, 2.0, 470.0), "player": Vector3(-480.0, 2.0, 470.0)},
							},
						],
					},
					{
						"voice_id": "m6_kolya1",
						"speaker": "Дядя Коля",
						"text": "Вали охрану на вилле, бери его чёрный внедорожник и гони по тракту прямиком в наш второй бокс СТО!",
						"duration": 3.2,
						"anims": {"kolya": "Talk_Gesture", "player": "Idle"},
						"gestures": {"kolya": "point_right", "player": "listen_nod"},
						"gaze": {"kolya": "player", "player": "kolya"},
						"point_targets": {"kolya": Vector3(-560.0, 2.0, 540.0)},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(-331.8, 1.80, 333.1),
								"cam_to": Vector3(-332.4, 1.78, 333.7),
								"look_from": Vector3(-335.0, 1.50, 336.0),
								"look_to": Vector3(-335.0, 1.50, 336.0),
								"fov": 44.0,
								"sway": 0.018,
							},
							{
								"t": 0.56,
								"cam_from": Vector3(-332.5, 2.5, 333.0),
								"cam_to": Vector3(-337.2, 2.9, 338.2),
								"look_from": Vector3(-450.0, 1.8, 440.0),
								"look_to": Vector3(-560.0, 2.0, 540.0),
								"fov": 54.0,
								"sway": 0.015,
							},
						],
					},
				],
			}

		"cs_6b":
			return {
				"zone_center": Vector3(-356.8, 0.2, 415.8),
				"zone_radius": 38.0,
				"entry": {
					"player_start": Vector3(-359.8, 0.2, 418.4),
					"player_stand": Vector3(-357.6, 0.2, 416.6),
					"player_face": Vector3(-356.0, 0.2, 415.0),
					"duration": 1.25,
					"cam_from": Vector3(-351.2, 2.65, 409.5),
					"cam_to": Vector3(-353.8, 2.15, 411.8),
					"look_from": Vector3(-358.0, 1.40, 417.0),
					"look_to": Vector3(-356.8, 1.46, 415.8),
					"fov": 50.0,
					"actor_gestures": {"kolya": "idle_alive"},
				},
				"actors": [
					{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "pos": Vector3(-356.0, 0.2, 415.0), "look_at": Vector3(-357.6, 0.2, 416.6)},
				],
				"steps": [
					{
						"voice_id": "m6_kolya2",
						"speaker": "Дядя Коля",
						"text": "Мощный зверь! Броня держит очередь. Я перекушу пока в «Грильнице» на Мало-Тобольской — встретимся через час.",
						"duration": 3.2,
						"anims": {"kolya": "Talk_Gesture", "player": "Idle"},
						"gestures": {"kolya": "talk_emphatic", "player": "listen_nod"},
						"gaze": {"kolya": "player", "player": "kolya"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(-351.8, 2.35, 411.2),
								"cam_to": Vector3(-354.5, 2.15, 411.5),
								"look_from": Vector3(-357.0, 1.38, 416.0),
								"look_to": Vector3(-356.6, 1.46, 415.6),
								"fov": 50.0,
								"sway": 0.018,
								"gestures": {"kolya": "talk_emphatic", "player": "listen_nod"},
							},
							{
								"t": 0.36,
								"cam_from": Vector3(-359.1, 1.80, 417.8),
								"cam_to": Vector3(-358.5, 1.76, 417.2),
								"look_from": Vector3(-356.0, 1.50, 415.0),
								"look_to": Vector3(-356.0, 1.52, 415.0),
								"fov": 43.0,
								"sway": 0.016,
								"gestures": {"kolya": "talk_calm", "player": "listen_nod"},
							},
							{
								"t": 0.70,
								"cam_from": Vector3(-354.8, 1.76, 413.7),
								"cam_to": Vector3(-355.2, 1.80, 414.1),
								"look_from": Vector3(-357.6, 1.50, 416.6),
								"look_to": Vector3(-357.5, 1.50, 416.4),
								"fov": 42.0,
								"sway": 0.015,
								"gestures": {"kolya": "point_left", "player": "listen_nod"},
								"point_targets": {"kolya": Vector3(-80.0, 1.5, 355.0)},
							},
						],
					},
				],
			}

		# ======================================================================
		# ГЛАВА 8: СТРЕЛКА НА АРБАТЕ
		# ======================================================================
		"cs_7a":
			return {
				"zone_center": Vector3(-79.0, 0.2, 357.5),
				"zone_radius": 42.0,
				"entry": {
					"player_start": Vector3(-80.2, 0.2, 349.6),
					"player_stand": Vector3(-80.0, 0.2, 353.2),
					"player_face": Vector3(-78.0, 0.2, 359.0),
					"duration": 1.25,
					"cam_from": Vector3(-71.5, 2.75, 346.5),
					"cam_to": Vector3(-74.2, 2.25, 351.0),
					"look_from": Vector3(-79.2, 1.42, 356.0),
					"look_to": Vector3(-78.8, 1.46, 358.8),
					"fov": 50.0,
					"actor_gestures": {"kolya": "hands_up_nervous", "thug": "combat_tense"},
				},
				"actors": [
					{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "pos": Vector3(-80.0, 0.2, 362.0), "look_at": Vector3(-76.5, 0.2, 357.5), "init_anim": "Hands_Up"},
					{"id": "thug", "kind": "enemy", "enemy_type": "bandit", "pos": Vector3(-76.5, 0.2, 357.5), "look_at": Vector3(-80.0, 0.2, 362.0)},
				],
				"steps": [
					{
						"voice_id": "m7_thug1",
						"speaker": "Бандит",
						"text": "Старый, где твой дружок-заводчанин?! Сейчас ты у нас вместо шаурмы пойдёшь!",
						"duration": 3.0,
						"anims": {"kolya": "Hands_Up", "thug": "Talk_Gesture", "player": "Idle_CombatReady"},
						"gestures": {"kolya": "hands_up_nervous", "thug": "talk_emphatic", "player": "combat_tense"},
						"gaze": {"kolya": "thug", "thug": "kolya", "player": "thug"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(-74.6, 2.15, 353.8),
								"cam_to": Vector3(-75.4, 1.92, 355.2),
								"look_from": Vector3(-79.2, 1.48, 360.8),
								"look_to": Vector3(-79.8, 1.52, 361.8),
								"fov": 45.0,
								"sway": 0.024,
							},
							{
								"t": 0.52,
								"cam_from": Vector3(-79.2, 1.62, 360.4),
								"cam_to": Vector3(-78.7, 1.58, 359.8),
								"look_from": Vector3(-76.5, 1.52, 357.5),
								"look_to": Vector3(-76.5, 1.54, 357.5),
								"fov": 40.0,
								"sway": 0.026,
							},
						],
					},
					{
						"voice_id": "m7_oleg1",
						"speaker": "Олег",
						"text": "Отвалите от Коли, мрази! Сейчас будет горячо!",
						"duration": 2.4,
						"anims": {"kolya": "Hands_Up", "thug": "Idle_CombatReady", "player": "Talk_Gesture"},
						"gestures": {"kolya": "hands_up_nervous", "thug": "combat_tense", "player": "talk_emphatic"},
						"gaze": {"kolya": "player", "thug": "player", "player": "thug"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(-78.4, 1.72, 355.8),
								"cam_to": Vector3(-78.8, 1.68, 355.2),
								"look_from": Vector3(-80.0, 1.50, 353.2),
								"look_to": Vector3(-80.0, 1.54, 353.2),
								"fov": 40.0,
								"sway": 0.026,
							},
							{
								"t": 0.55,
								"cam_from": Vector3(-81.8, 2.05, 351.2),
								"cam_to": Vector3(-81.2, 2.15, 352.2),
								"look_from": Vector3(-78.0, 1.48, 358.8),
								"look_to": Vector3(-78.5, 1.48, 360.0),
								"fov": 48.0,
								"sway": 0.022,
							},
						],
					},
				],
			}

		"cs_7b":
			return {
				"zone_center": Vector3(39.2, 0.25, 559.4),
				"zone_radius": 45.0,
				"entry": {
					"player_start": Vector3(35.8, 0.25, 556.8),
					"player_stand": Vector3(38.2, 0.25, 558.8),
					"player_face": Vector3(40.0, 0.25, 560.0),
					"duration": 1.35,
					"cam_from": Vector3(31.8, 3.4, 552.0),
					"cam_to": Vector3(35.4, 2.45, 555.2),
					"look_from": Vector3(42.0, 1.7, 562.0),
					"look_to": Vector3(39.4, 1.5, 559.6),
					"fov": 54.0,
					"actor_gestures": {"kolya": "idle_alive"},
				},
				"actors": [
					{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "pos": Vector3(40.0, 0.25, 560.0), "look_at": Vector3(38.2, 0.25, 558.8)},
				],
				"steps": [
					{
						"voice_id": "m7_kolya1",
						"speaker": "Дядя Коля",
						"text": "Весь Барнаул и Обь как на ладони... А вон там — «Лента-Верёвка». Силикон туда всю кассу города свёз перед отъездом.",
						"duration": 3.4,
						"anims": {"kolya": "Talk_Gesture", "player": "Idle"},
						"gestures": {"kolya": "talk_calm", "player": "listen_nod"},
						"gaze": {"kolya": Vector3(240.0, 6.0, 680.0), "player": Vector3(240.0, 6.0, 680.0)},
						"point_targets": {"kolya": Vector3(152.0, 3.0, 448.0)},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(36.0, 3.85, 557.2),
								"cam_to": Vector3(41.2, 4.35, 558.4),
								"look_from": Vector3(52.0, 2.2, 572.0),
								"look_to": Vector3(95.0, 4.5, 615.0),
								"fov": 58.0,
								"sway": 0.014,
							},
							{
								"t": 0.48,
								"cam_from": Vector3(36.8, 1.82, 557.8),
								"cam_to": Vector3(37.4, 1.80, 558.2),
								"look_from": Vector3(40.0, 1.52, 560.0),
								"look_to": Vector3(40.2, 1.52, 559.8),
								"fov": 44.0,
								"sway": 0.018,
								"gestures": {"kolya": "point_right", "player": "listen_nod"},
								"gaze": {"kolya": "player", "player": "kolya"},
							},
						],
					},
					{
						"voice_id": "m7_oleg2",
						"speaker": "Олег",
						"text": "Значит, забираем свою зарплату с процентами. И заканчиваем эту смену навсегда.",
						"duration": 2.6,
						"anims": {"kolya": "Idle", "player": "Talk_Gesture"},
						"gestures": {"kolya": "listen_nod", "player": "talk_calm"},
						"gaze": {"kolya": "player", "player": "kolya"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(41.4, 1.80, 561.0),
								"cam_to": Vector3(40.8, 1.78, 560.6),
								"look_from": Vector3(38.2, 1.52, 558.8),
								"look_to": Vector3(38.2, 1.54, 558.8),
								"fov": 40.0,
								"sway": 0.016,
							},
							{
								"t": 0.56,
								"cam_from": Vector3(35.2, 2.05, 561.8),
								"cam_to": Vector3(35.8, 2.25, 563.0),
								"look_from": Vector3(39.4, 1.50, 559.4),
								"look_to": Vector3(41.0, 1.65, 558.2),
								"fov": 48.0,
								"sway": 0.015,
								"gestures": {"kolya": "listen_nod", "player": "talk_emphatic"},
							},
						],
					},
				],
			}

		# ======================================================================
		# ГЛАВА 9: ПОСЛЕДНИЙ СЧЁТ
		# ======================================================================
		"cs_ch9_plan":
			return {
				"zone_center": Vector3(199.2, 0.2, -489.8),
				"zone_radius": 38.0,
				"entry": {
					"player_start": Vector3(199.2, 0.2, -485.6),
					"player_stand": Vector3(199.2, 0.2, -488.4),
					"player_face": Vector3(199.2, 0.2, -490.5),
					"duration": 1.3,
					"cam_from": Vector3(195.2, 2.75, -484.4),
					"cam_to": Vector3(197.6, 2.25, -486.0),
					"look_from": Vector3(199.2, 1.35, -488.8),
					"look_to": Vector3(199.2, 1.25, -490.5),
					"fov": 50.0,
					"actor_gestures": {"kolya": "idle_alive", "valerchik": "crossed_arms"},
				},
				"actors": [
					{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "pos": Vector3(197.5, 0.2, -490.5), "look_at": Vector3(199.2, 0.2, -489.5)},
					{"id": "valerchik", "npc_id": "valerchik", "name": "Валерчик", "pos": Vector3(201.0, 0.2, -490.5), "look_at": Vector3(199.2, 0.2, -489.5)},
				],
				"props": [
					{"kind": "crate_table", "pos": Vector3(199.2, 0.0, -490.5)},
					{"kind": "plan_sheet", "pos": Vector3(199.2, 0.72, -490.5), "rot": Vector3(0.0, 8.0, 0.0)},
				],
				"steps": [
					{
						"voice_id": "ch9_kolya1",
						"speaker": "Дядя Коля",
						"text": "Силикон и Семёныч сегодня выводят всю заводскую кассу через «Ленту-Верёвку» у Речного вокзала.",
						"duration": 3.8,
						"anims": {"kolya": "Talk_Gesture", "valerchik": "Idle", "player": "Idle"},
						"gestures": {"kolya": "talk_explain", "valerchik": "listen_nod", "player": "listen_nod"},
						"gaze": {"kolya": "player", "valerchik": "kolya", "player": "kolya"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(199.2, 2.55, -486.0),
								"cam_to": Vector3(200.6, 2.25, -486.8),
								"look_from": Vector3(199.2, 1.15, -490.5),
								"look_to": Vector3(199.0, 1.35, -490.5),
								"fov": 50.0,
								"sway": 0.016,
							},
							{
								"t": 0.50,
								"cam_from": Vector3(200.4, 1.82, -488.0),
								"cam_to": Vector3(199.8, 1.78, -488.3),
								"look_from": Vector3(197.5, 1.50, -490.5),
								"look_to": Vector3(197.6, 1.48, -490.5),
								"fov": 42.0,
								"sway": 0.018,
								"gestures": {"kolya": "point_right", "valerchik": "listen_nod", "player": "listen_nod"},
								"point_targets": {"kolya": Vector3(199.2, 0.72, -490.5)},
							},
						],
					},
					{
						"voice_id": "ch9_val1",
						"speaker": "Валерчик",
						"text": "Сначала без шума: поставь машину отхода у запасного выхода «Ленты», а оттуда — прямой рывок на Новый мост.",
						"duration": 3.4,
						"anims": {"kolya": "Idle", "valerchik": "Talk_Gesture", "player": "Idle"},
						"gestures": {"kolya": "listen_nod", "valerchik": "talk_emphatic", "player": "listen_nod"},
						"gaze": {"kolya": "valerchik", "valerchik": "player", "player": "valerchik"},
						"point_targets": {"valerchik": Vector3(320.0, 4.0, 680.0)},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(198.0, 1.82, -487.8),
								"cam_to": Vector3(198.5, 1.78, -488.2),
								"look_from": Vector3(201.0, 1.50, -490.5),
								"look_to": Vector3(200.9, 1.50, -490.5),
								"fov": 42.0,
								"sway": 0.018,
							},
							{
								"t": 0.55,
								"cam_from": Vector3(199.8, 1.80, -492.4),
								"cam_to": Vector3(199.2, 1.82, -492.0),
								"look_from": Vector3(199.2, 1.50, -488.4),
								"look_to": Vector3(199.2, 1.50, -488.4),
								"fov": 44.0,
								"sway": 0.015,
								"gestures": {"kolya": "listen_nod", "valerchik": "point_left", "player": "combat_tense"},
							},
						],
					},
				],
			}

		# ======================================================================
		# ГЛАВА 10: СМЕНА ОКОНЧЕНА (ШТУРМ И ФИНАЛ НА НОВОМ МОСТУ)
		# ======================================================================
		"cs_8a":
			return {
				"zone_center": Vector3(152.0, 0.2, 445.0),
				"zone_radius": 48.0,
				"entry": {
					"player_start": Vector3(152.0, 0.2, 439.0),
					"player_stand": Vector3(152.0, 0.2, 442.8),
					"player_face": Vector3(152.0, 0.2, 448.0),
					"duration": 1.3,
					"cam_from": Vector3(144.8, 3.2, 436.0),
					"cam_to": Vector3(148.6, 2.25, 440.5),
					"look_from": Vector3(152.0, 1.65, 445.0),
					"look_to": Vector3(152.0, 1.55, 447.2),
					"fov": 50.0,
					"actor_gestures": {"silikon": "crossed_arms"},
				},
				"actors": [
					{"id": "silikon", "kind": "enemy", "enemy_type": "boss_silikon", "boss": true, "pos": Vector3(152.0, 0.2, 448.0), "look_at": Vector3(152.0, 0.2, 442.8)},
				],
				"steps": [
					{
						"voice_id": "m8_silikon1",
						"speaker": "Силикон",
						"text": "Ты глянь, слесарь припёрся! Хочешь свою получку?! Получай свинцом, нищеброд!",
						"duration": 3.2,
						"anims": {"silikon": "Talk_Gesture", "player": "Idle_CombatReady"},
						"gestures": {"silikon": "talk_emphatic", "player": "combat_tense"},
						"gaze": {"silikon": "player", "player": "silikon"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(150.2, 1.55, 444.2),
								"cam_to": Vector3(150.7, 1.52, 445.2),
								"look_from": Vector3(152.0, 1.62, 448.0),
								"look_to": Vector3(152.0, 1.58, 448.0),
								"fov": 44.0,
								"sway": 0.024,
							},
							{
								"t": 0.54,
								"cam_from": Vector3(153.4, 1.48, 445.4),
								"cam_to": Vector3(153.0, 1.50, 446.0),
								"look_from": Vector3(152.0, 1.60, 448.0),
								"look_to": Vector3(152.0, 1.62, 448.0),
								"fov": 39.0,
								"sway": 0.026,
								"gestures": {"silikon": "point_right", "player": "combat_tense"},
								"point_targets": {"silikon": Vector3(152.0, 1.5, 442.8)},
							},
						],
					},
					{
						"voice_id": "m8_oleg1",
						"speaker": "Олег",
						"text": "Это тебе за завод, за Колю и за весь Поток!",
						"duration": 2.4,
						"anims": {"silikon": "Idle_CombatReady", "player": "Talk_Gesture"},
						"gestures": {"silikon": "combat_tense", "player": "talk_emphatic"},
						"gaze": {"silikon": "player", "player": "silikon"},
						"sub_shots": [
							{
								"t": 0.0,
								"cam_from": Vector3(153.6, 1.76, 446.6),
								"cam_to": Vector3(153.2, 1.74, 445.8),
								"look_from": Vector3(152.0, 1.52, 442.8),
								"look_to": Vector3(152.0, 1.54, 442.8),
								"fov": 42.0,
								"sway": 0.022,
							},
							{
								"t": 0.56,
								"cam_from": Vector3(150.6, 1.72, 444.8),
								"cam_to": Vector3(150.9, 1.70, 444.3),
								"look_from": Vector3(152.0, 1.54, 442.8),
								"look_to": Vector3(152.0, 1.56, 442.8),
								"fov": 38.0,
								"sway": 0.020,
								"gestures": {"silikon": "combat_tense", "player": "combat_tense"},
							},
						],
					},
				],
			}

		"cs_8b":
			# Метаданные финальной кат-сцены на Новом мосту (исполняется динамическим режиссёром play_finale_bridge_cutscene)
			return {
				"custom_director": "finale_bridge",
				"zone_center": Vector3(320.0, 8.0, 820.0),
				"zone_radius": 260.0,
				"actors": [
					{"id": "kolya", "npc_id": "kolya", "name": "Дядя Коля", "pos": Vector3(316.8, 8.2, 850.0), "look_at": Vector3(316.8, 8.2, 920.0)},
				],
				"steps": [
					{
						"voice_id": "m8_kolya1",
						"speaker": "Дядя Коля",
						"text": "Сделали мы их, Олежка! Новый мост за нами, Обь шумит, а в багажнике — на всю оставшуюся жизнь хватит!",
						"duration": 7.224,
						"anims": {"kolya": "Sit_Tram_Window", "player": "Drive_Idle"},
						"gestures": {"kolya": "drive_passenger_talk", "player": "drive_driver"},
						"sub_shots": [
							{"t": 0.0, "label": "bridge_flyby", "cam_from": Vector3(321.0, 9.6, 705.0), "cam_to": Vector3(321.5, 10.2, 742.0), "look_from": Vector3(316.8, 9.0, 700.0), "look_to": Vector3(316.8, 9.0, 738.0), "fov": 54.0},
							{"t": 0.28, "label": "hood_windshield", "cam_from": Vector3(316.85, 9.34, 734.0), "cam_to": Vector3(316.65, 9.30, 785.0), "look_from": Vector3(316.75, 9.14, 732.0), "look_to": Vector3(316.75, 9.14, 783.0), "fov": 44.0},
							{"t": 0.65, "label": "cabin_side_twoshot", "cam_from": Vector3(314.8, 9.28, 792.0), "cam_to": Vector3(315.0, 9.24, 835.0), "look_from": Vector3(317.0, 9.16, 791.5), "look_to": Vector3(317.0, 9.16, 834.5), "fov": 42.0},
						],
					},
					{
						"voice_id": "m8_oleg2",
						"speaker": "Олег",
						"text": "Вот теперь — смена точно окончена. Погнали кататься по нашему Барнаулу!",
						"duration": 5.92,
						"anims": {"kolya": "Sit_Tram_Window", "player": "Drive_Idle"},
						"gestures": {"kolya": "drive_passenger_listen", "player": "drive_driver"},
						"sub_shots": [
							{"t": 0.0, "label": "rear_window_police_uturn", "cam_from": Vector3(316.8, 9.60, 836.0), "cam_to": Vector3(317.2, 10.15, 892.0), "look_from": Vector3(317.2, 9.0, 818.0), "look_to": Vector3(322.5, 9.0, 838.0), "fov": 50.0},
							{"t": 0.45, "label": "oleg_closeup", "cam_from": Vector3(315.9, 9.27, 898.0), "cam_to": Vector3(316.2, 9.24, 926.0), "look_from": Vector3(317.1, 9.20, 896.8), "look_to": Vector3(317.1, 9.20, 924.8), "fov": 38.0},
							{"t": 0.72, "label": "farewell_crane", "cam_from": Vector3(319.8, 10.8, 924.0), "cam_to": Vector3(320.0, 17.8, 916.0), "look_from": Vector3(316.8, 9.0, 932.0), "look_to": Vector3(316.8, 8.9, 968.0), "fov": 56.0},
						],
					},
				],
			}
	return {}
