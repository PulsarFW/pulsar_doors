<div align="center">

<img src="https://r2.fivemanage.com/GPYOH8Hq4GPyAY7czrgLe/pulsarbanner.png" alt="Pulsar Framework" width="100%" />

<br/>

# PULSAR-DOORS

### SQL-backed door locking — proximity lock/unlock, double-door pairing, restricted access, elevators, and lockpicking

<br/>

![Lua](https://img.shields.io/badge/Lua_5.4-2C2D72?style=flat-square&logo=lua&logoColor=white)
![FiveM](https://img.shields.io/badge/FiveM-F40552?style=flat-square)

<br/>

<sub>Enjoy the framework? A coffee helps keep active development, hardening, and support going.</sub>

<a href="https://buymeacoffee.com/pulsarframework"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" style="height: 50px !important;width: 180px !important;" /></a>

<br/>

[Overview](#overview) · [Dependencies](#dependencies)

</div>

---

## Overview

Registers `plsr.Doors`. Door definitions live entirely in a DB `doors` table, not static Lua config - import `default_doors.sql` once into your database to get the default door set, then manage doors live through the admin panel (create/edit/delete) from there. The resource only creates the table if missing on boot, it doesn't seed or migrate anything itself. Also covers elevators (still static-config-based, `shared/elevatorConfig.lua`) and lockpicking (any door with `canLockpick` set - the roll happens server-side, `config.lua`'s `Config.Lockpick` controls odds/attempts/duration).

<sub>Toggle state (locked/forced-open/disabled) stays in-memory only, resetting to the door's saved default on restart — a mid-heist unlocked vault relocking on a crash is intentional, not a bug.</sub>

---

## Dependencies

- `pulsar_core` — framework core
- `pulsar_pwnzor` — anti-cheat check loaded alongside every resource

---

## License

This resource is free to use and modify under the [Pulsar Framework License](LICENSE.md). Redistribution is welcome as long as it stays free — selling this resource or any derivative of it requires written permission from the Pulsar Framework team.

---

<div align="center">

![Pulsar Framework](https://img.shields.io/badge/Pulsar-Framework-7c3aed?style=flat-square)
![Built for FiveM](https://img.shields.io/badge/Built_for-FiveM-F40552?style=flat-square)

</div>
