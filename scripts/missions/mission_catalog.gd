extends RefCounted
## Каталог 40 миссий кампании («Барнаул: Смена окончена») и заголовки глав/миссий.

const TOTAL_CHAPTERS := 32

const MISSION_TITLES := {
	1: "Глава 1: Последняя смена",
	2: "Глава 2: Сосед по гаражу",
	3: "Глава 3: Первый грязный рубль",
	4: "Глава 4: Чужой ларёк",
	5: "Глава 5: Заводской металл",
	6: "Глава 6: Чёрная бухгалтерия",
	7: "Глава 7: Тачка босса",
	8: "Глава 8: Стрелка на Арбате",
	9: "Глава 9: Последний счёт",
	10: "Глава 10: Смена окончена",
}

const STORY_40_CATALOG: Array[Dictionary] = [
	# Глава I: ПОСЛЕДНЯЯ СМЕНА (1-8) — Chapter1Missions
	{"id": 1, "ch": 1, "title": "1.1 Пропуск в мусорку", "poi": "oleg_spawn", "track": "starting_from_zero"},
	{"id": 2, "ch": 1, "title": "1.2 Сосед по гаражу", "poi": "oleg_yard", "track": "getaway_driver"},
	{"id": 3, "ch": 1, "title": "1.3 Первый грязный рубль", "poi": "maria_1", "track": "eyes_down_2"},
	{"id": 4, "ch": 1, "title": "1.4 Попутчица с «Галактики»", "poi": "mall_galaxy", "track": "checked_out"},
	{"id": 5, "ch": 1, "title": "1.5 Запах палёного", "poi": "miziulinskaya", "track": "bird_in_hand_1"},
	{"id": 6, "ch": 1, "title": "1.6 Чужая касса", "poi": "maria_2", "track": "eyes_down_3"},
	{"id": 7, "ch": 1, "title": "1.7 Заводской металл", "poi": "factory", "track": "heavy_lifting"},
	{"id": 8, "ch": 1, "title": "1.8 Прощай, Поток (Финал Гл. I)", "poi": "sto_1", "track": "flower_in_hurricane"},
	# Глава II: ГОРЯЧИЙ АСФАЛЬТ (9-16) — Chapter2Missions
	{"id": 9, "ch": 2, "title": "2.1 Короли Балтийской", "poi": "mall_galaxy", "track": "party_hard"},
	{"id": 10, "ch": 2, "title": "2.2 Чёрный вход в «Галактику»", "poi": "mall_galaxy", "track": "security_check"},
	{"id": 11, "ch": 2, "title": "2.3 Перехват у КПП", "poi": "cargo_terminal", "track": "train_wreck"},
	{"id": 12, "ch": 2, "title": "2.4 Подарок от Валерчика", "poi": "sto_1", "track": "heavy_lifting"},
	{"id": 13, "ch": 2, "title": "2.5 Инкассаторская «Газель»", "poi": "oktyabrya", "track": "cartel_heist_2"},
	{"id": 14, "ch": 2, "title": "2.6 Засада в Изумрудном", "poi": "park_izumrud", "track": "megamundo"},
	{"id": 15, "ch": 2, "title": "2.7 Самолёт без билета", "poi": "airport", "track": "emergency_landing"},
	{"id": 16, "ch": 2, "title": "2.8 Первый миллион (Финал Гл. II)", "poi": "oleg_yard", "track": "kidnap"},
	# Глава III: ЧЁРНЫЙ ТРАФИК (17-24) — Chapter3Missions
	{"id": 17, "ch": 3, "title": "3.1 Пепелище", "poi": "oleg_yard", "track": "pusher"},
	{"id": 18, "ch": 3, "title": "3.2 Кортеж под шпилем", "poi": "dom_shpil", "track": "bird_in_hand_2"},
	{"id": 19, "ch": 3, "title": "3.3 Штурм Промбазы", "poi": "silikon_base", "track": "savage_glory"},
	{"id": 20, "ch": 3, "title": "3.4 Скорая без мигалок", "poi": "silikon_base", "track": "ambulance_ride"},
	{"id": 21, "ch": 3, "title": "3.5 Встреча с «Щукой»", "poi": "oktyabrya", "track": "bird_in_hand_3"},
	{"id": 22, "ch": 3, "title": "3.6 Вертолётная полоса", "poi": "trakt_start", "track": "vcia_takedown"},
	{"id": 23, "ch": 3, "title": "3.7 Бумаги Семёныча", "poi": "factory", "track": "nights_coming"},
	{"id": 24, "ch": 3, "title": "3.8 Месть Хрома (Финал Гл. III)", "poi": "sto_1", "track": "savage_glory"},
	# Глава IV: ОСАДА ЦЕНТРА (25-32) — Chapter4Missions
	{"id": 25, "ch": 4, "title": "4.1 Кофе с майором", "poi": "grilnitsa", "track": "my_only_vice"},
	{"id": 26, "ch": 4, "title": "4.2 Подвал под «Семёркой»", "poi": "seven", "track": "eyes_down_4"},
	{"id": 27, "ch": 4, "title": "4.3 Заказ у ЦУМа", "poi": "tsum", "track": "precinct_2"},
	{"id": 28, "ch": 4, "title": "4.4 Свой среди чужих", "poi": "police_station", "track": "security_check"},
	{"id": 29, "ch": 4, "title": "4.5 Грязные разговоры", "poi": "riverfront", "track": "escort"},
	{"id": 30, "ch": 4, "title": "4.6 Лента под прицелом", "poi": "lenta_back_exit", "track": "from_the_vault"},
	{"id": 31, "ch": 4, "title": "4.7 Ворота на тракте", "poi": "trakt_start", "track": "pilot_pete"},
	{"id": 32, "ch": 4, "title": "4.8 Штурм виллы (Финал Гл. IV)", "poi": "villa", "track": "penthouse_1"},
	# Глава V: СМЕНА ОКОНЧЕНА (33-40)
	{"id": 33, "ch": 5, "title": "5.1 Подготовка в убежище", "poi": "miziulinskaya", "track": "vice_sunset"},
	{"id": 34, "ch": 5, "title": "5.2 Катер на Оби", "poi": "river_port", "track": "bird_in_hand_2"},
	{"id": 35, "ch": 5, "title": "5.3 Штурм виллы Силикона", "poi": "villa", "track": "penthouse_2"},
	{"id": 36, "ch": 5, "title": "5.4 Зал виллы: финал Силикона", "poi": "villa", "track": "penthouse_4"},
	{"id": 37, "ch": 5, "title": "5.5 Ограбление «Ленты-Верёвки»", "poi": "lenta", "track": "cartel_heist_4"},
	{"id": 38, "ch": 5, "title": "5.6 Ловушка Щукина на пирсе", "poi": "river_port", "track": "precinct_4"},
	{"id": 39, "ch": 5, "title": "5.7 Прорыв по Новому мосту", "poi": "new_bridge", "track": "checked_out"},
	{"id": 40, "ch": 5, "title": "5.8 Смена окончена (Финал)", "poi": "new_bridge", "track": "vice_sunrise"},
]


static func get_title(mission_id: int) -> String:
	if mission_id >= 1 and mission_id <= STORY_40_CATALOG.size():
		return str(STORY_40_CATALOG[mission_id - 1]["title"])
	return str(MISSION_TITLES.get(mission_id, "Миссия %d" % mission_id))
