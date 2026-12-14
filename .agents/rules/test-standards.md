---
trigger: glob
globs: "**/tests/**, **/Assets/Tests/**/*.cs, **/Source/**/Tests/**/*.h, **/Source/**/Tests/**/*.cpp"
---

# Test Standards

- Test naming follows the engine's language — every name says the scenario and
  the expected result:
  - **Godot (gdUnit4):** file `[system]_[feature]_test.gd` under its permanent domain
    (`tests/unit/<domain>/`, `tests/integration/<domain>/`, or `tests/parity/`), function
    `test_[scenario]_[expected]`, and suite class MUST `extends DaoTestSuite` (always
    call `super()` in any `before()` / `before_test()` / `after_test()` / `after()` override).
    NEVER create campaign/wave/phase/polish/lane/remediation/bugfix/sprint/track-named
    test files — append regression tests to the owning domain suite instead. See
    `tests/README.md` for full tier budgets, isolation contracts, and CLI commands.
  - **Unity (NUnit):** class `[System]Tests` in a file of the same name, method
    `[Scenario]_[Expected]` in PascalCase
  - **Unreal (Automation):** class `F[System][Scenario]Test` — one per test:
    each `IMPLEMENT_SIMPLE_AUTOMATION_TEST` defines its class, so a second test
    reusing a name fails to link — test name
    `<Project>.[System].[Scenario]` — the project's test command,
    `Automation RunTests <Project>.`, runs every test whose name contains
    `<Project>.` (a substring match, not a prefix). `<Project>.` is the root
    that filter in `commands.test` uses: the project name, or the distinct root
    `/setup-engine` chose when the project's name is also an engine area
    (`Audio`, `Core`, `Input`, …) — name tests under whichever it is
  - **Web (Vitest, Playwright):** file `[module].test.ts` under `tests/unit/`
    (Vitest) or `[system].spec.ts` under `tests/integration/` (Playwright),
    test `'[scenario] [expected]'` in plain words —
    `it('keeps the square inside the field')`
- Every test must have a clear arrange/act/assert structure
- Unit tests must not depend on external state (filesystem, network, database); use `make_tmp_dir(tag)` for worker-safe `user://` temp files
- Integration tests must clean up after themselves (`track_session(s)`, `mount_control(ctrl)` / `auto_free()`, `with_locale(code, fn)`)
- Performance tests must specify acceptable thresholds and fail if exceeded; gate opt-in wall-clock performance budgets inside GdUnit4 suites behind `OS.get_environment("DAO_PERF_GATES") == "1"` (and verbose logs behind `DAO_TEST_VERBOSE`)
- Test data must be defined in the test or in dedicated fixtures, never shared mutable state: `TestFixtures.game_data()` and `TestFixtures.small_game_data()` return **frozen** (`is_frozen() == true`) instances — use `TestFixtures.small_game_data()`, `TestFixtures.minimal_world()`, or `TestFixtures.cached_small_session()` for fast tests, and `TestFixtures.mutable_game_data(...)` / `TestFixtures.clone_game_data(...)` when patching config
- Mock external dependencies — tests should be fast and deterministic: zero bare GDScript `assert(...)` in `tests/unit/` and `tests/integration/`, zero unseeded `RandomNumberGenerator.new()` (use `DaoTestSuite.rng(...)`, `ScriptedRng`, or assign `.seed =` nearby), zero empty `test_*` stubs, and zero orphan `.uid` sidecars (all enforced in CI by `tests/unit/tools/test_suite_hygiene_static.py`)
- Every bug fix must have a regression test that would have caught the original bug —
  and **you must watch it fail before you trust it.** Run the new test against the
  unfixed code, confirm it fails, then apply the fix and confirm it passes. A
  regression test that has only ever been seen passing is not known to test anything.

  > This is `.agents/rules/skill-authoring.md`'s "a gate you have not watched fail
  > is not a gate", applied to tests. It is written out here because stating the
  > *goal* is not enough. A regression test for an iteration-order defect can use
  > a fixture where no cell takes part in two transfers per tick — it then passes
  > against the very bug it was written for, and looks authoritative doing it. The
  > fixture, not the assertion, is what makes it useless, and only running it
  > against the unfixed code exposes that.

## Examples

**Correct** (proper naming + Arrange/Act/Assert) — Godot, gdUnit4:

```gdscript
extends DaoTestSuite

func test_take_damage_reduces_health() -> void:
    # Arrange — auto_free: a Node left alive is an orphan (gdUnit4 exit 101)
    var health: HealthComponent = auto_free(HealthComponent.new())
    health.max_health = 100
    health.current_health = 100

    # Act
    health.take_damage(25)

    # Assert
    assert_int(health.current_health).is_equal(75)
```

Unity, NUnit (`Assets/Tests/EditMode/HealthTests.cs`):

```csharp
using NUnit.Framework;

public class HealthTests
{
    [Test]
    public void TakeDamage_ReducesHealth()
    {
        // Arrange
        var health = new Health(maxHealth: 100);

        // Act
        health.TakeDamage(25);

        // Assert
        Assert.AreEqual(75, health.Current);
    }
}
```

Unreal, Automation (`Source/<Module>/Private/Tests/HealthTest.cpp`):

```cpp
#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FHealthTakeDamageTest, "<Project>.Health.TakeDamageReducesHealth",
    EAutomationTestFlags::EditorContext | EAutomationTestFlags::ProductFilter)

bool FHealthTakeDamageTest::RunTest(const FString& Parameters)
{
    // Arrange
    FHealthPool Health(100);

    // Act
    Health.TakeDamage(25);

    // Assert
    TestEqual(TEXT("health after 25 damage"), Health.GetCurrent(), 75);
    return true;
}

#endif
```

**Incorrect**:

```gdscript
func test1() -> void:  # VIOLATION: no descriptive name
    var h := HealthComponent.new()
    h.take_damage(25)  # VIOLATION: no arrange step, no clear assert
    assert_bool(h.current_health < 100).is_true()  # VIOLATION: imprecise assertion
```
