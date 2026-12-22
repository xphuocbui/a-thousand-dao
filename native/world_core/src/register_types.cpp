#include "register_types.h"
#include "world_sim_core.h"

#include <gdextension_interface.h>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

void initialize_world_core_module(ModuleInitializationLevel p_level) {
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	wc_bridge::init_godot_key_cache();
	GDREGISTER_CLASS(NativeWorldGeo);
	GDREGISTER_CLASS(WorldSimCore);
	GDREGISTER_CLASS(NativeDaoDoTree);
}

void uninitialize_world_core_module(ModuleInitializationLevel p_level) {
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	wc_bridge::clear_godot_key_cache();
}

extern "C" {
GDExtensionBool GDE_EXPORT world_core_library_init(GDExtensionInterfaceGetProcAddress p_get_proc_address,
		GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_initialization) {
	GDExtensionBinding::InitObject init_obj(p_get_proc_address, p_library, r_initialization);
	init_obj.register_initializer(initialize_world_core_module);
	init_obj.register_terminator(uninitialize_world_core_module);
	init_obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init_obj.init();
}
}
