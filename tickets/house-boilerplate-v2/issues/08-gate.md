# 08: Gate, affected scenarios and UI contract in check

**What to build:** Integration is protected by the gate: affected-scenario selection, a core-scenario list, a perf budget, and the UI contract scan actually wired into `check`.

**Blocked by:** 03 (Studio scenario runner with a boot-to-menu scenario), 06 (Locked screen rule)

**Status:** built — Studio runs and owner approval pending

- [ ] `--affected` runs the core scenarios plus those the diff touches
- [ ] The gate fails on a Locked screen diff, a failed scenario or a busted perf budget
- [ ] The UI contract scan runs inside `check` and fails on a kit violation
- [ ] Workers can run `check` and affected scenarios; only the integrator runs the full suite and the gate
