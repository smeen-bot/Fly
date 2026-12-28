# Test Infrastructure

**Engine**: Godot 4.8
**Test Framework**: GdUnit4 6.2.3 (`addons/gdUnit4/`, capital U)
**CI**: `.github/workflows/tests.yml`
**Setup date**: 2026-12-22

## Directory Layout

```
tests/
  unit/           # Isolated unit tests (formulas, state machines, logic)
  integration/    # Cross-system and save/load tests
  smoke/          # Critical path test list for /smoke-check gate
```

```
production/qa/
  evidence/       # Screenshot logs and manual test sign-off records
```

> **Manual evidence lives under `production/qa/evidence/`, not `tests/`** — that
> is where every consumer reads it.

## Running Tests

**In the editor:** open the GdUnit panel (bottom dock), or right-click the
`tests` folder in the FileSystem dock → *Run Tests*.

**From the command line** (use the `_console` Godot build on Windows):

```bash
godot --headless --path . --import
godot --headless -s -d --remote-debug tcp://127.0.0.1:0 res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests --ignoreHeadlessMode
```

Exit codes: **0** all passed · **100** a test failed · **101** passed but leaked
nodes (warning) · **105** a test script does not parse. `No test cases found`
with exit 0 is *not* a pass. Two `ERROR:` lines about `127.0.0.1:0` are expected.

## Test Naming

- File `[system]_[feature]_test.gd`, function `test_[scenario]_[expected]`
  — `flight_model_test.gd` → `test_level_flight_at_full_throttle_settles_near_top_speed()`

## Story Type → Test Evidence

| Story Type | Required Evidence | Location |
|---|---|---|
| Logic | Automated unit test — must pass | `tests/unit/[system]/` |
| Integration | Integration test OR playtest doc | `tests/integration/[system]/` |
| Visual/Feel | Screenshot + lead sign-off | `production/qa/evidence/` |
| UI | Retained screenshot of each screen touched | `production/qa/evidence/` |
| Config/Data | Smoke check pass | `production/qa/smoke-*.md` |

## CI

Tests run automatically on every push to `main` and on every pull request.
A failed test suite blocks merging.
