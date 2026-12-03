# 06: Locked screen rule

**What to build:** Once the owner approves a screen it becomes a Locked screen: its reference captures are frozen, any pixel diff blocks integration unless the active Ticket reopens that screen, and a Theme change reopens every Locked screen. The main menu is the first Locked screen.

**Blocked by:** 05 (UI kit, Theme and menu shell in the house candy look)

**Status:** built — Studio runs and owner approval pending

- [ ] Agents cannot re-record a locked reference; trying fails with a clear message
- [ ] A diff on a locked screen fails the run unless the Ticket names that screen as reopened
- [ ] Changing the Theme marks every Locked screen as reopened and requires owner re-approval
- [ ] The main menu references are locked after owner approval
