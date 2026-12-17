@tool
extends EditorPlugin

var exporter: AutoPackExporter

func _enter_tree() -> void:
	exporter = AutoPackExporter.new()
	add_export_plugin(exporter)

func _exit_tree() -> void:
	remove_export_plugin(exporter)
	exporter = null

# Internal helper class that handles the copying process safely
class AutoPackExporter extends EditorExportPlugin:
	# Corrected perfectly based on your Windows system screenshot!
	const DESTINATION_PATH = "C:/Users/Adcoo/Documents/Music App test.pck"

	func _get_name() -> String:
		return "AutoPackExporter"

	func _export_end() -> void:
		# This function runs instantly when Godot finishes compiling
		var source_pck = ProjectSettings.globalize_path("res://").get_base_dir() + "/.godot/exported/pack.pck"
		
		if FileAccess.file_exists(source_pck):
			var dir = DirAccess.open("C:/")
			var error = dir.copy(source_pck, DESTINATION_PATH)
			if error == OK:
				print("Auto-Export Success: Updated PCK copied to Documents!")
			else:
				print("Auto-Export Failed: Could not copy file. Error code: ", error)
