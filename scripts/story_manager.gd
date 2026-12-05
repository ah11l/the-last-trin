extends Node
class_name StoryManager

signal objective_updated(text: String, count: int, target: int)
signal chapter_changed(index: int, title: String)
signal ending_selected(ending_id: String, ending_title: String)

const FINAL_SIGNAL_ID := "platform_echo_22"

const CHAPTERS: Array[Dictionary] = [
	{"title":"Platform Zero", "subtitle":"The train arrives for passengers who were never booked.", "objective":"Find 3 echoes on the abandoned platform.", "target":3, "color":Color(0.28,0.62,1.0)},
	{"title":"The Carriage of Names", "subtitle":"Every seat remembers someone. One remembers you.", "objective":"Recover 4 passenger records.", "target":4, "color":Color(0.42,0.45,1.0)},
	{"title":"The Forest That Moves", "subtitle":"The trees shift whenever nobody is watching.", "objective":"Activate 3 signal lanterns.", "target":3, "color":Color(0.22,0.72,0.68)},
	{"title":"The Drowned Station", "subtitle":"Announcements rise from water below the rails.", "objective":"Tune 4 broken signal relays.", "target":4, "color":Color(0.25,0.52,0.82)},
	{"title":"The Clockwork City", "subtitle":"A city built from the minutes stolen from its residents.", "objective":"Restore 3 stopped clock hearts.", "target":3, "color":Color(0.9,0.58,0.25)},
	{"title":"The Last Passenger", "subtitle":"The conductor has been waiting for your answer.", "objective":"Collect 4 final memories.", "target":4, "color":Color(0.7,0.35,0.8)},
	{"title":"Beyond the Terminus", "subtitle":"The tracks end. The choices do not.", "objective":"Reach the signal chamber and choose the train's fate.", "target":1, "color":Color(1.0,0.72,0.34)}
]

const DISCOVERY_TO_CHAPTER: Dictionary = {
	"platform_echo_01": 0, "platform_echo_02": 0, "platform_echo_03": 0,
	"platform_echo_04": 1, "platform_echo_05": 1, "platform_echo_06": 1, "platform_echo_07": 1,
	"platform_echo_08": 2, "platform_echo_09": 2, "platform_echo_10": 2,
	"platform_echo_11": 3, "platform_echo_12": 3, "platform_echo_13": 3, "platform_echo_14": 3,
	"platform_echo_15": 4, "platform_echo_16": 4, "platform_echo_17": 4,
	"platform_echo_18": 5, "platform_echo_19": 5, "platform_echo_20": 5, "platform_echo_21": 5,
	"platform_echo_22": 6
}

const ENDINGS: Dictionary = {
	"free":"Free the Lost — the train releases every stolen memory and dawn breaks over Platform Zero.",
	"loop":"The Eternal Route — the fog closes in and the train keeps the world safely asleep.",
	"takeover":"The New Conductor — the shrine ignites in amber and you inherit the timetable."
}

var chapter_index := 0
var objective_progress := 0
var chapter_counts: Array[int] = [0, 0, 0, 0, 0, 0, 0]
var discovered_ids: Dictionary = {}
var chosen_ending := ""

func begin() -> void:
	discovered_ids.clear()
	chosen_ending = ""
	_recalculate_progress(false)
	chapter_changed.emit(chapter_index, CHAPTERS[chapter_index].title)
	_emit_objective()

func current_chapter() -> Dictionary:
	return CHAPTERS[clampi(chapter_index, 0, CHAPTERS.size() - 1)]

func get_discovery_chapter(discovery_id: String) -> int:
	if not DISCOVERY_TO_CHAPTER.has(discovery_id):
		return -1
	return int(DISCOVERY_TO_CHAPTER[discovery_id])

func total_discoveries() -> int:
	return discovered_ids.size()

func total_target() -> int:
	var total := 0
	for c in CHAPTERS:
		total += int(c.target)
	return total

func total_non_final_discoveries() -> int:
	var count := 0
	for id in discovered_ids.keys():
		if str(id) != FINAL_SIGNAL_ID:
			count += 1
	return count

func can_activate_final_signal() -> bool:
	return total_non_final_discoveries() >= (total_target() - 1)

func can_activate_discovery(discovery_id: String) -> bool:
	if not DISCOVERY_TO_CHAPTER.has(discovery_id):
		return false
	if discovered_ids.has(discovery_id):
		return false
	var required_chapter := int(DISCOVERY_TO_CHAPTER[discovery_id])
	if required_chapter != chapter_index:
		return false
	if discovery_id == FINAL_SIGNAL_ID and not can_activate_final_signal():
		return false
	return true

func remaining_before_final() -> int:
	return maxi(0, (total_target() - 1) - total_non_final_discoveries())

func is_final_ready() -> bool:
	return discovered_ids.has(FINAL_SIGNAL_ID) and can_activate_final_signal()

func is_valid_ending(ending_id: String) -> bool:
	return ENDINGS.has(ending_id)

func get_chapter_progress(idx: int) -> int:
	return chapter_counts[clampi(idx, 0, chapter_counts.size() - 1)]

func register_discovery(discovery_id: String) -> bool:
	if not can_activate_discovery(discovery_id):
		return false
	var prev_chapter := chapter_index
	discovered_ids[discovery_id] = true
	_recalculate_progress(false)
	if chapter_index != prev_chapter:
		chapter_changed.emit(chapter_index, current_chapter().title)
	_emit_objective()
	return true

func _recalculate_progress(emit_signals: bool) -> void:
	chapter_counts = [0, 0, 0, 0, 0, 0, 0]
	for id in discovered_ids.keys():
		var key := str(id)
		if DISCOVERY_TO_CHAPTER.has(key):
			var ch := int(DISCOVERY_TO_CHAPTER[key])
			chapter_counts[ch] += 1
	var active := CHAPTERS.size() - 1
	for i in range(CHAPTERS.size()):
		if chapter_counts[i] < int(CHAPTERS[i].target):
			active = i
			break
	chapter_index = active
	objective_progress = mini(chapter_counts[chapter_index], int(CHAPTERS[chapter_index].target))
	if emit_signals:
		chapter_changed.emit(chapter_index, current_chapter().title)
		_emit_objective()

func choose_ending(ending_id: String) -> bool:
	if not is_final_ready():
		return false
	if not ENDINGS.has(ending_id):
		return false
	chosen_ending = ending_id
	ending_selected.emit(ending_id, str(ENDINGS[ending_id]))
	return true

func _emit_objective() -> void:
	var c := current_chapter()
	objective_updated.emit(str(c.objective), objective_progress, int(c.target))

func export_state() -> Dictionary:
	var ids: Array[String] = []
	for id in discovered_ids.keys():
		ids.append(str(id))
	ids.sort()
	return {
		"version": 1,
		"chapter_index": chapter_index,
		"objective_progress": objective_progress,
		"discovered_ids": ids,
		"chosen_ending": chosen_ending
	}

func load_state(data: Dictionary) -> void:
	if data.is_empty() or int(data.get("version", -1)) != 1:
		return
	discovered_ids.clear()
	var ids: Variant = data.get("discovered_ids", [])
	if ids is Array:
		for id in ids:
			var key := str(id)
			if DISCOVERY_TO_CHAPTER.has(key):
				discovered_ids[key] = true
	_recalculate_progress(false)
	var candidate_ending := str(data.get("chosen_ending", ""))
	if ENDINGS.has(candidate_ending) and is_final_ready():
		chosen_ending = candidate_ending
	else:
		chosen_ending = ""
	chapter_changed.emit(chapter_index, current_chapter().title)
	_emit_objective()

func has_discovery(discovery_id: String) -> bool:
	return discovered_ids.has(discovery_id)

func reset_state() -> void:
	begin()
