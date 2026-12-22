#include "dao_do_allocator.h"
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
	fc_bridge::init_godot_key_cache();
	fc_bridge::init_runtime_services();
	GDREGISTER_CLASS(NativeConstants);
	GDREGISTER_CLASS(NativeProfile);
	GDREGISTER_CLASS(NativeLibrary);
	GDREGISTER_CLASS(NativeLadder);
	GDREGISTER_CLASS(NativeBatchCancel);
	GDREGISTER_CLASS(FightCore);
	GDREGISTER_CLASS(NativeDaoDoGraph);
	GDREGISTER_CLASS(NativeDaoDoConfig);
	GDREGISTER_CLASS(DaoDoAllocator);
#ifdef DEBUG_ENABLED
	GDREGISTER_CLASS(FightProbe);
#endif
}

static void uninitialize_fight_core(ModuleInitializationLevel p_level) {
	if (p_level == MODULE_INITIALIZATION_LEVEL_SCENE) {
		fc_bridge::shutdown_runtime_services();
		fc_bridge::clear_godot_key_cache();
	}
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
