extends SceneTree
func _init():
	var file=FileAccess.open("res://build/Aero/Godot-LICENSE.txt",FileAccess.WRITE)
	file.store_line(Engine.get_license_text())
	for component in Engine.get_copyright_info():
		file.store_line(component.name)
		for part in component.parts:
			file.store_line(str(part.copyright))
			file.store_line(str(part.license))
	for license in Engine.get_license_info():
		file.store_line(license)
		file.store_line(Engine.get_license_info()[license])
	file.close()
	quit()
