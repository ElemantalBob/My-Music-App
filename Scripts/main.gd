extends Node
@onready var audio_player: AudioStreamPlayer = $MusicPlaylist
var playlist: Array[AudioStream] = []
var current_index: int = 0
@onready var song_title_label: Label = $SongTitle
var pause_cooldown: float = 0.0
var is_dragging_slider: bool = false
@onready var clock_timer: Timer = Timer.new()
@onready var timer_label: Label = $TimerLabel  # Make sure you have a Label named TimerLabel in your scene
@onready var music_slider: HSlider = $MusicTimer
@onready var play_pause_button: Button = $Pause
var input_cooldown_time: float = 0.0
var elapsed_seconds: int = 0
var total_seconds: int = 0

# Spotify-Style Playlist Logic
# Playlist Storage Data
var master_track_library: Array[AudioStream] = []
var custom_playlists: Dictionary = {} 
var active_playlist_name: String = "" 

# Tracks the globally active playing song across menu swaps
var current_playing_stream: AudioStream = null

@onready var master_list_ui: ItemList = $MasterListUI
@onready var custom_list_ui: ItemList = $CustomListUI
const SAVE_PATH: String = "user://music_playlists.cfg"


func _ready() -> void:
	pass
func _process(delta: float) -> void:
	# Keep the headphone quick-tap shield counting down smoothly
	if input_cooldown_time > 0.0:
		input_cooldown_time -= delta
		
	
func _on_pause_pressed() -> void:
		
	if playlist.is_empty():
		return
		
	_toggle_pause_state()


func _on_skip_pressed() -> void:
	# If our playlist array is empty, do nothing
	if playlist.is_empty():
		return
		
	current_index = (current_index + 1) % playlist.size()
	_load_and_play_active_index()


func _on_rewind_pressed() -> void:
	if playlist.is_empty():
		return
	current_index = (current_index - 1 + playlist.size()) % playlist.size()
	_load_and_play_active_index()

func _on_song_finished_naturally() -> void: 
	if playlist.is_empty():
		return
	
	current_index = (current_index + 1) % playlist.size()
	_load_and_play_active_index()
	
func _load_and_play_active_index() -> void:
	if playlist.is_empty():
		return
	current_playing_stream = playlist[current_index] # Cache the global track stream reference
	audio_player.stream = current_playing_stream
	_reset_and_start_timer()
	audio_player.play()
	_update_song_label()

# Completely new function to handle deleting a playlist from code and disk memory

	
func _update_song_label() -> void:
	if playlist.is_empty() or playlist[current_index] == null:
		song_title_label.text = "No Song Playing"
		return
	var full_path: String = playlist[current_index].resource_path
	var clean_name: String = full_path.get_file().get_basename().replace(" ", " ")
	
	song_title_label.text = "Now Playing: " + clean_name
	$Pause.text = '⏸️'
	


func _toggle_pause_state() -> void:
	if get_tree().paused:
		get_tree().paused = false
		$Pause.text = '⏸️'
		if elapsed_seconds < total_seconds:
			clock_timer.start()
	else:
		get_tree().paused = true
		$Pause.text = '▶️'
		clock_timer.stop()

func _reset_and_start_timer() -> void:
	clock_timer.stop()
	elapsed_seconds = 0
	
	if playlist[current_index] != null:
		total_seconds = int(playlist[current_index].get_length())
	else:
		total_seconds = 0
		
	if has_node("MusicTimer"):
		$MusicTimer.min_value = 0
		$MusicTimer.max_value = total_seconds
		$MusicTimer.value = 0
		
	_update_timer_ui()
	
	if not get_tree().paused:
		clock_timer.start()

func _on_timer_timeout() -> void:
	# 1. Stop gate: If the engine is paused, freeze immediately!
	if audio_player == null or audio_player.stream_paused:
		clock_timer.stop()
		return
		
	if elapsed_seconds >= total_seconds:
		clock_timer.stop()
		return
	# Cleanly add 1 second to our elapsed play time every tick
	elapsed_seconds += 1
	_update_timer_ui()

func _update_timer_ui() -> void:
	if timer_label == null: 
		return
	
	if has_node("MusicTimer") and not is_dragging_slider:
		$MusicTimer.value = elapsed_seconds
		
	# 1. Format the time elapsed (Counting Up: e.g. 0:01)
	var elapsed_mins: int = elapsed_seconds / 60
	var elapsed_secs: int = elapsed_seconds % 60
	var elapsed_str: String = str(elapsed_mins) + ":" + ("0" if elapsed_secs < 10 else "") + str(elapsed_secs)
	
	# 2. Format the time remaining (Counting Down: e.g. 3:14)
	var seconds_left: int = max(0, total_seconds - elapsed_seconds)
	var mins_left: int = seconds_left / 60
	var secs_left: int = seconds_left % 60
	var remaining_str: String = str(mins_left) + ":" + ("0" if secs_left < 10 else "") + str(secs_left)
	
	# 3. Merges them together side-by-side so they BOTH update live!
	timer_label.text = elapsed_str + " / " + remaining_str
func _on_slider_drag_ended(value_changed: bool) -> void:
	is_dragging_slider = false
	elapsed_seconds = int($MusicTimer.value)
	audio_player.seek($MusicTimer.value)
	_update_timer_ui()

func create_new_playlist(playlist_name: String) -> void:
	if not custom_playlists.has(playlist_name):
		custom_playlists[playlist_name] = [] as Array[AudioStream]
		save_playlists_to_disk()
		_update_playlist_selector_ui()

func add_song_to_playlist(playlist_name: String, song: AudioStream) -> void:
	if custom_playlists.has(playlist_name):
		var target_list = custom_playlists[playlist_name] as Array
		if not target_list.has(song):
			target_list.append(song)
			save_playlists_to_disk()
			populate_custom_ui()

# NEW: Handles erasing a specific selected index item from your custom list array
func remove_song_from_playlist(playlist_name: String, song_index: int) -> void:
	if custom_playlists.has(playlist_name):
		var target_list = custom_playlists[playlist_name] as Array
		if song_index >= 0 and song_index < target_list.size():
			target_list.remove_at(song_index) # Safely delete the row index item
			save_playlists_to_disk()
			populate_custom_ui() # Instantly updates your screen visually

func delete_playlist(playlist_name: String) -> void:
	if custom_playlists.has(playlist_name):
		custom_playlists.erase(playlist_name)
		save_playlists_to_disk()
		_update_playlist_selector_ui()

func populate_master_ui() -> void:
	if master_list_ui == null: return
	master_list_ui.clear()
	for song in master_track_library:
		if song != null:
			master_list_ui.add_item(song.resource_path.get_file().get_basename())

func populate_custom_ui() -> void:
	if custom_list_ui == null: return
	custom_list_ui.clear()
	if custom_playlists.has(active_playlist_name):
		var song_array = custom_playlists[active_playlist_name]
		for song in song_array:
			if song != null:
				custom_list_ui.add_item(song.resource_path.get_file().get_basename())

func _on_master_list_ui_item_activated(index: int) -> void:
	playlist = master_track_library 
	current_index = index
	_load_and_play_active_index()

func _on_custom_list_ui_item_activated(index: int) -> void:
	if custom_playlists.has(active_playlist_name):
		playlist = custom_playlists[active_playlist_name] 
		current_index = index
		_load_and_play_active_index()

func _update_playlist_selector_ui() -> void:
	if not has_node("PlaylistSelector"): return
	var selector = $PlaylistSelector
	selector.clear()
	
	for playlist_name in custom_playlists.keys():
		selector.add_item(playlist_name)
		
	if selector.item_count > 0:
		if active_playlist_name == "" or not custom_playlists.has(active_playlist_name):
			active_playlist_name = selector.get_item_text(0)
		for i in range(selector.item_count):
			if selector.get_item_text(i) == active_playlist_name:
				selector.selected = i
				break
	else:
		active_playlist_name = ""
		
	populate_custom_ui()

func _on_playlist_selector_item_selected(index: int) -> void:
	var selector = $PlaylistSelector
	active_playlist_name = selector.get_item_text(index)
	populate_custom_ui()


# --- Local Configuration Save & Data Recovery Logs ---

func save_playlists_to_disk() -> void:
	var config = ConfigFile.new()
	for playlist_name in custom_playlists.keys():
		var song_paths: Array[String] = []
		var song_array = custom_playlists[playlist_name]
		for song in song_array:
			if song != null: song_paths.append(song.resource_path)
		config.set_value("Playlists", playlist_name, song_paths)
	var master_paths: Array[String] = []
	for song in master_track_library:
		if song != null:
			master_paths.append(song.resource_path)
			
	# 3. Write those paths down in a separate section called "MasterLibrary"
	config.set_value("Library", "imported_tracks", master_paths)
	config.save(SAVE_PATH)

func load_playlists_from_disk() -> void:
	var config = ConfigFile.new()
	var error = config.load(SAVE_PATH)
	if error != OK: return
	# 1. Check if our save file has a "Library" section hidden inside it
	if config.has_section("Library"):
		# 2. Grab the list of saved computer paths
		var saved_paths = config.get_value("Library", "imported_tracks", [])
		
		# 3. Loop through every single path we found
		for path in saved_paths:
			# Verify the file still exists on your computer
			if FileAccess.file_exists(path):
				# Turn the raw computer file back into playable Godot audio bytes!
				var extension = path.get_extension().to_lower()
				var imported_stream: AudioStream = null
				
				if extension == "mp3":
					var file_bytes = FileAccess.get_file_as_bytes(path)
					var mp3_stream = AudioStreamMP3.new()
					mp3_stream.data = file_bytes
					imported_stream = mp3_stream
				elif extension == "ogg":
					imported_stream = AudioStreamOggVorbis.load_from_file(path)
					
				# If it loaded correctly, slide it right back into your permanent collections!
				if imported_stream != null:
					imported_stream.resource_path = path
					# Avoid duplicates if it's already there
					if not master_track_library.has(imported_stream):
						master_track_library.append(imported_stream)
						playlist.append(imported_stream)
	if config.has_section("Playlists"):
		var saved_names = config.get_section_keys("Playlists")
		for playlist_name in saved_names:
			var song_paths = config.get_value("Playlists", playlist_name, [])
			var loaded_songs: Array[AudioStream] = []
			for path in song_paths:
				if ResourceLoader.exists(path):
					var song_resource = load(path) as AudioStream
					if song_resource != null: loaded_songs.append(song_resource)
			custom_playlists[playlist_name] = loaded_songs
	_update_playlist_selector_ui()

# This function triggers automatically when the user selects a file path in the browser
# This function automatically fires when the user selects an external file
func _on_audio_file_selected(file_path: String) -> void:
	var imported_stream: AudioStream = null
	var extension: String = file_path.get_extension().to_lower()
	
	if extension == "mp3":
		# 1. Grab the raw numbers (bytes) from the dynamic computer file path
		var file_bytes = FileAccess.get_file_as_bytes(file_path)
		
		# 2. Build a brand-new blank MP3 audio container object in memory
		var mp3_stream = AudioStreamMP3.new()
		
		# 3. Pour the raw numbers into the container so Godot can play it
		mp3_stream.data = file_bytes
		imported_stream = mp3_stream
		
	elif extension == "ogg":
		# OGG files use a different built-in translation decoder method
		imported_stream = AudioStreamOggVorbis.load_from_file(file_path)

	# 4. If the translation worked, push it into your live player databases
	if imported_stream != null:
		# Save the file path string inside the song asset so the UI can read its name
		imported_stream.resource_path = file_path
		
		# Use .append() to slide the new song into your master collection array!
		master_track_library.append(imported_stream)
		playlist.append(imported_stream)
		
		# Refresh the visual lists and save the progress permanently to disk
		populate_master_ui()
		save_playlists_to_disk()
		print("Successfully imported song: ", file_path.get_file())


func _on_shuffle_button_toggled(toggled_on: bool) -> void:
	pass # Replace with function body.
	#can prolly delete


func _toggle_play_pause() -> void:
	if playlist.is_empty():
		return
		
	# If music is running -> PAUSE IT
	if audio_player.playing and not audio_player.stream_paused:
		audio_player.stream_paused = true
		clock_timer.stop() # Freeze the counting clock
		if play_pause_button != null:
			play_pause_button.text = '▶️'
		print("Music Engine Paused")
		
	# If music is paused -> UNPAUSE IT
	else:
		audio_player.stream_paused = false
		if not audio_player.playing:
			audio_player.play()
		if elapsed_seconds < total_seconds:
			clock_timer.start() # Resume the counting clock
		if play_pause_button != null:
			play_pause_button.text = '⏸️'
		print("Music Engine Resumed")

func _update_timer_label_text() -> void:
	if audio_player == null or timer_label == null:
		return
		
	var total_seconds = int(audio_player.get_playback_position())
	var minutes = total_seconds / 60
	var seconds = total_seconds % 60
	
	# Formats the string beautifully (e.g. 3 minutes and 4 seconds becomes "3:04")
	timer_label.text = str(minutes) + ":" + ("0" if seconds < 10 else "") + str(seconds)

# This event handler jumps awake the instant a key or headphone tap hits the app
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if input_cooldown_time > 0.0:
			return
		input_cooldown_time = 0.3
		_toggle_play_pause()


func _on_start_button_pressed() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	clock_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	clock_timer.wait_time = 1.0
	clock_timer.autostart = false
	add_child(clock_timer) # Adds the timer node safely into the scene tree
	clock_timer.timeout.connect(_on_timer_timeout)
	# 1. Grab the playlist resource from the node
	var playlist_resource = audio_player.stream as AudioStreamPlaylist
	
	# 2. Extract and back up all the songs into our script's playlist array
	if playlist_resource != null:
		for i in range(playlist_resource.stream_count):
			var song = playlist_resource.get_list_stream(i)
			playlist.append(song)
			
	audio_player.finished.connect(_on_song_finished_naturally)
	if not playlist.is_empty():
		audio_player.stream = playlist[0]
	
		# 1. Back up the master songs into our clean library collection array
		# 1. Back up all original tracks into our permanent master library collection
	for song in playlist:
		if song != null:
			master_track_library.append(song)

	# 2. Wire up the double-click actions for BOTH of your text listing panels
	if master_list_ui != null:
		master_list_ui.item_activated.connect(_on_master_list_ui_item_activated)
	if custom_list_ui != null:
		custom_list_ui.item_activated.connect(_on_custom_list_ui_item_activated)

	# 3. Connect your typing text field layout creation button
	if has_node("CreatePlaylistButton") and has_node("PlaylistNameInput"):
		$CreatePlaylistButton.pressed.connect(func():
			var new_name = $PlaylistNameInput.text.strip_edges()
			if new_name != "":
				create_new_playlist(new_name)
				$PlaylistNameInput.clear()
		)

	# 4. FIXED: Connect the Add button to grab whatever song you are currently listening to
	if has_node("AddToPlaylistButton"):
		$AddToPlaylistButton.pressed.connect(func():
			if master_list_ui != null and active_playlist_name != "":
				# Get the index of whichever row you have clicked/selected
				var selected_indices = master_list_ui.get_selected_items()
				if not selected_indices.is_empty():
					var target_index = selected_indices[0]
					var selected_song = master_track_library[target_index]
					add_song_to_playlist(active_playlist_name, selected_song)
		)

	# 5. Connect your deletion utility component button
	if has_node("DeletePlaylistButton"):
		$DeletePlaylistButton.pressed.connect(func():
			if active_playlist_name != "":
				delete_playlist(active_playlist_name)
		)
	
		# NEW: Connect the Remove from Playlist button handler
	if has_node("RemoveFromPlaylistButton"):
		$RemoveFromPlaylistButton.pressed.connect(func():
			if custom_list_ui != null and active_playlist_name != "":
				# Get the index of whichever row you selected in your custom list box
				var selected_indices = custom_list_ui.get_selected_items()
				if not selected_indices.is_empty():
					var target_index = selected_indices[0]
					remove_song_from_playlist(active_playlist_name, target_index)
		)
	
	# 6. Connect the dropdown list selector component
	if has_node("PlaylistSelector"):
		$PlaylistSelector.item_selected.connect(_on_playlist_selector_item_selected)

	# 7. Securely recover saved folders and render your screen boxes
	load_playlists_from_disk()
	populate_master_ui()
	
		# Wire up the manual file browser import utility systems
	if has_node("ImportSongButton") and has_node("AudioFileDialog"):
		$ImportSongButton.pressed.connect(func():
			# --- ADD THIS CRITICAL LINE BELOW ---
			# Tells Godot to force the file manager out to your real C:/ drive path!
			$AudioFileDialog.current_dir = "C:/" 
			
			$AudioFileDialog.popup_centered(Vector2i(700, 500))
		)
		
	if has_node("AudioFileDialog"):
		$AudioFileDialog.file_selected.connect(_on_audio_file_selected)

		
		# Paste this inside your _ready() function with your other connections
	if has_node("Pause"): 
		$Pause.pressed.connect(_toggle_play_pause)
	
	
	
	
	# 3. Start the first song
	_reset_and_start_timer()
	audio_player.play()
	_update_song_label()
	
	

	if has_node("MusicTimer"):
		$MusicTimer.drag_started.connect(func():
			is_dragging_slider = true
		)
		$MusicTimer.drag_ended.connect(_on_slider_drag_ended)

	$StartButton.queue_free()
