#include "fight_core.h"

#ifdef DEBUG_ENABLED
#include "fight_probe.h"
#endif

#include <gdextension_interface.h>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

static void initialize_fight_core(ModuleInitializationLevel p_level) {
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	GDREGISTER_CLASS(NativeConstants);
	GDREGISTER_CLASS(NativeProfile);
	GDREGISTER_CLASS(FightCore);
#ifdef DEBUG_ENABLED
	GDREGISTER_CLASS(FightProbe);
#endif
}

static void uninitialize_fight_core(ModuleInitializationLevel p_level) {
	(void)p_level;
}

extern "C" {
GDExtensionBool GDE_EXPORT fight_core_library_init(GDExtensionInterfaceGetProcAddress p_get_proc_address,
		GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_initialization) {
	GDExtensionBinding::InitObject init_obj(p_get_proc_address, p_library, r_initialization);
	init_obj.register_initializer(initialize_fight_core);
	init_obj.register_terminator(uninitialize_fight_core);
	init_obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init_obj.init();
}
}
