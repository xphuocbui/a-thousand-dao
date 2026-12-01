#ifndef FIGHT_C_API_H
#define FIGHT_C_API_H

#include <stdint.h>

#if defined(_WIN32)
  #if defined(FC_BUILDING_DLL)
    #define FC_API __declspec(dllexport)
  #else
    #define FC_API __declspec(dllimport)
  #endif
#else
  #define FC_API __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

#define FC_API_VERSION 1

/* Bitmask flags for fc_run_json and fc_probe_create. */
#define FC_FLAG_LOG       1
#define FC_FLAG_TELEMETRY 2
#define FC_FLAG_REPLAY    4

typedef struct FcConstants FcConstants;
typedef struct FcProfile FcProfile;
typedef struct FcProbe FcProbe;

typedef struct FcSideSummary {
	double hp;
	double hp_max;
	double qi;
	double qi_max;
	double qi_base;
	double dealt;
	double spent;
	double fat;
	double healed;
	double ward_paid;
	int64_t dry_at;
	int32_t down;
	int32_t fled;
	int32_t crossed;
	int32_t pb_charges_used;
	double pb_blood_hp_paid;
} FcSideSummary;

typedef struct FcRunSummary {
	int32_t winner;         /* 0 = A, 1 = B, 2 = draw */
	int32_t ending;         /* 0 = knockout, 1 = draw, 2 = flight */
	int32_t timed_out;      /* 0 or 1 */
	int32_t fled_side;      /* 0 = none, 1 = a, 2 = b, 3 = both */
	int32_t deciding_layer; /* -1 or 0..4 */
	int64_t t_ms;
	FcSideSummary a;
	FcSideSummary b;
} FcRunSummary;

typedef struct FcBatchStats {
	int32_t n_fights;
	int32_t wins_a;
	int32_t wins_b;
	int32_t draws;
	int32_t timeouts;
	int32_t flights;
	double sum_t_sec;
	double sum_hp_left_share_a;
	double sum_fat_a;
} FcBatchStats;

/* Returns FC_API_VERSION. */
FC_API int32_t fc_api_version(void);

/* Frees any string returned by fc_run_json, fc_probe_call, or via *err_out. NULL-safe. */
FC_API void fc_free_str(char *s);

/* Packs constants JSON into an immutable handle. Returns NULL on error and sets *err_out. */
FC_API FcConstants *fc_pack_constants_json(const char *json, char **err_out);
FC_API void fc_free_constants(FcConstants *k);

/* Packs profile JSON against constants handle. Returns NULL on error and sets *err_out. */
FC_API FcProfile *fc_pack_profile_json(const FcConstants *k, const char *json, char **err_out);
FC_API void fc_free_profile(FcProfile *p);

/* Runs a single fight without JSON serialization overhead. Returns 0 on success, -1 on error. */
FC_API int32_t fc_run_fast(
		const FcProfile *a,
		const FcProfile *b,
		const FcConstants *k,
		int64_t seed,
		int32_t fixed_order,
		const char *setup_json,
		FcRunSummary *out,
		char **err_out);

/* Runs count fights (seeds seed0 .. seed0+count-1), aggregating stats from A's perspective.
 * When alternate_sides != 0, odd-indexed fights swap (b, a) and remap wins/hp/fat back to A.
 * Returns 0 on success, -1 on error. */
FC_API int32_t fc_run_batch(
		const FcProfile *a,
		const FcProfile *b,
		const FcConstants *k,
		int64_t seed0,
		int32_t count,
		int32_t alternate_sides,
		int32_t fixed_order,
		const char *setup_json,
		FcBatchStats *out,
		char **err_out);

/* Runs a single fight and returns a heap-allocated JSON result (free with fc_free_str).
 * flags is a bitmask of FC_FLAG_LOG | FC_FLAG_TELEMETRY | FC_FLAG_REPLAY.
 * Returns NULL on error and sets *err_out. */
FC_API char *fc_run_json(
		const FcProfile *a,
		const FcProfile *b,
		const FcConstants *k,
		int64_t seed,
		int32_t fixed_order,
		const char *setup_json,
		int32_t flags,
		char **err_out);

/* Creates an interactive probe handle over a live fc::Fight instance.
 * Callers must keep a, b, and k alive for the lifetime of the probe.
 * Returns NULL on error and sets *err_out. */
FC_API FcProbe *fc_probe_create(
		const FcProfile *a,
		const FcProfile *b,
		const FcConstants *k,
		int64_t seed,
		int32_t fixed_order,
		const char *setup_json,
		int32_t flags,
		char **err_out);

/* Executes a JSON-RPC command on the probe and returns a heap-allocated JSON response (free with fc_free_str).
 * Returns NULL on error and sets *err_out. */
FC_API char *fc_probe_call(FcProbe *h, const char *cmd_json, char **err_out);
FC_API void fc_probe_free(FcProbe *h);

#ifdef __cplusplus
}
#endif

#endif /* FIGHT_C_API_H */
