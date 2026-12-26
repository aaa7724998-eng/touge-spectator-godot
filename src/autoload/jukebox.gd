extends Node

## The songs of the arcade game, each on its own pass. The files are the viewer's own and never part of this
## repository or the APK (both are public): they lie on the phone in Music/touge (see README) and are found by title.
## A file named after a slot ("akina.mp3", "menu 2.ogg") plays there, whatever song it is.

const FOLDER: String = "touge"
const MENU: StringName = &"menu"
const RESULT: StringName = &"result"
const FADE_S: float = 0.8
const LOUD_DB: float = -5.0
const PERMISSION: String = "android.permission.READ_MEDIA_AUDIO"        # Android 13 and later
const PERMISSION_OLD: String = "android.permission.READ_EXTERNAL_STORAGE"

## slot -> [title, artist]: what Sega put on each pass, Arcade Stage 1 to 3 first. Shionari and Shimonaki are ours:
## they borrow from Happogahara and from Akina in the snow.
const SONGS: Dictionary = {
	&"menu": [["Live in Tokyo", "Kelly Wright"]],
	&"result": [["The Race Is Over", "Dave Rodgers"]],
	&"akina": [["Grand Prix", "Mega NRG Man"], ["Over the Rainbow", "Powerful T."], ["Stop Your Self Control", "Marko Polo"]],
	&"myogi": [["Space Boy", "Dave Rodgers"], ["Night of Fire", "Niko"], ["Speedy Speed Boy", "Marko Polo"]],
	&"usui": [["Love Is in Danger", "Priscilla"], ["Don't Stop the Music", "Lou Grant"], ["Remember Me", "Leslie Parrish"]],
	&"akagi": [["Killing My Love", "Leslie Parrish"], ["Running in the 90's", "Max Coveri"], ["Save Me", "Leslie Parrish"]],
	&"irohazaka": [["Rock Me to the Top", "Dusty"], ["Station to Station", "Derreck Simons"], ["Crazy for Love", "Dusty"]],
	&"shomaru": [["Get Me Power", "Mega NRG Man"], ["Black Out", "Overload"]],
	&"tsubaki": [["The Top", "Ken Blast"], ["Euronight", "Eurogroove"], ["Mad Desire", "Stephy Martini"]],
	&"shionari": [["Heartbeat", "Nathalie"], ["Express Love", "Mega NRG Man"]],
	&"shimonaki": [["Prayer", "Ducky Chix"], ["Power Two", "Hotblade"]],
}

signal song_started(title: String, artist: String)
signal library_changed

var enabled: bool = true
var _found: Dictionary = {}          # slot -> Array of {path, title, artist}
var _player: AudioStreamPlayer
var _slot: StringName = &""
var _last_path: String = ""
var _fade: Tween


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	add_child(_player)
	_player.finished.connect(func() -> void:      # the next one of this pass, or the same again
		if enabled:
			_start(_slot)
	)
	if DisplayServer.get_name() == "headless":
		enabled = false
		return
	get_tree().on_request_permissions_result.connect(func(_permission: String, granted: bool) -> void:
		if granted:
			rescan()
	)
	rescan()


## Where songs are looked for: the phone's Music folder, and the app's own one (reachable over USB, no permission).
func get_folders() -> PackedStringArray:
	var out := PackedStringArray()
	for shared: bool in [true, false]:
		var folder := OS.get_system_dir(OS.SYSTEM_DIR_MUSIC, shared).path_join(FOLDER)
		if folder.is_absolute_path() and not out.has(folder):
			out.append(folder)
	return out


func count_songs() -> int:
	var paths := {}
	for list: Array in _found.values():
		for song: Dictionary in list:
			paths[song["path"]] = true
	return paths.size()


## Asked for by the viewer (the note in the hub), never by itself.
func ask_and_rescan() -> void:
	if OS.get_name() == "Android":
		OS.request_permission(PERMISSION)
		OS.request_permission(PERMISSION_OLD)
	rescan()


func rescan() -> void:
	var files := PackedStringArray()
	for folder in get_folders():
		for file in DirAccess.get_files_at(folder) if DirAccess.dir_exists_absolute(folder) else PackedStringArray():
			if file.get_extension().to_lower() in ["mp3", "ogg", "wav"]:
				files.append(folder.path_join(file))
	sort_songs(files)
	library_changed.emit()
	if enabled and _slot != &"" and not _player.playing:
		_start(_slot)


func sort_songs(files: PackedStringArray) -> void:
	_found.clear()
	for path in files:
		var song := recognise(path.get_file().get_basename())
		if song.is_empty():
			continue
		song["path"] = path
		var slot: StringName = song["slot"]
		if not _found.has(slot):
			_found[slot] = []
		(_found[slot] as Array).append(song)


## {slot, title, artist} from a file name. The longest title wins: "The Top" is also inside "Rock Me to the Top".
static func recognise(file_name: String) -> Dictionary:
	var name := _plain(file_name)
	var best := {}
	var longest := 0
	for slot: StringName in SONGS:
		if name.trim_suffix(name.right(1) if name.right(1).is_valid_int() else "") == String(slot):
			return {"slot": slot, "title": file_name, "artist": ""}
		for song: Array in SONGS[slot]:
			var title := _plain(song[0])
			if title.length() > longest and name.contains(title):
				longest = title.length()
				best = {"slot": slot, "title": song[0], "artist": song[1]}
	return best


static func _plain(text: String) -> String:
	var out := ""
	for letter in text.to_lower():
		if letter.is_valid_int() or letter.to_upper() != letter:
			out += letter
	return out


func set_enabled(on: bool) -> void:
	enabled = on
	if on:
		_start(_slot)
	else:
		_fade_out()


## Plays a song of this slot. A pass without one stays silent; menus just let the last song go on.
func play(slot: StringName) -> void:
	if slot == _slot and _player.playing:
		return
	_slot = slot
	if enabled:
		_start(slot)


func _start(slot: StringName) -> void:
	var list: Array = _found.get(slot, [])
	if list.is_empty():
		if slot != MENU and slot != RESULT:
			_fade_out()
		return
	var choice: Dictionary = list[randi() % list.size()]
	if list.size() > 1 and choice["path"] == _last_path:
		choice = list[(list.find(choice) + 1) % list.size()]
	var stream := _load(choice["path"])
	if stream == null:
		return
	_last_path = choice["path"]
	if _fade != null:
		_fade.kill()
	_player.stream = stream
	_player.volume_db = LOUD_DB
	_player.play()
	song_started.emit(choice["title"], choice["artist"])


static func _load(path: String) -> AudioStream:
	match path.get_extension().to_lower():
		"mp3":
			return AudioStreamMP3.load_from_file(path)
		"ogg":
			return AudioStreamOggVorbis.load_from_file(path)
		"wav":
			return AudioStreamWAV.load_from_file(path)
	return null


func _fade_out() -> void:
	if not _player.playing:
		return
	if _fade != null:
		_fade.kill()
	_fade = create_tween().set_ignore_time_scale(true)
	_fade.tween_property(_player, "volume_db", -50.0, FADE_S)
	_fade.tween_callback(_player.stop)
