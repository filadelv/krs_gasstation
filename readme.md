# krs_gasstations (MTA) — README

A lightweight gas-station resource for Multi Theft Auto (MTA).
This resource preserves the original client/server logic (hose, fuel gun, refueling, fuel UI) and adds a small, editable XML configuration for gas stations and vehicle fuel offsets plus a debug rendering mode. The intention is to be easy to drop into a server and maintain (suitable for GitHub).

---

## Table of contents

* [Quick overview](#quick-overview)
* [Features](#features)
* [Files & structure](#files--structure)
* [Installation](#installation)
* [XML formats (examples)](#xml-formats-examples)

  * [`data/gasstations.xml`](#datagasstationsxml)
  * [`data/vehicle_fuel_offsets.xml`](#datavehicle_fuel_offsetsxml)
* [How it works — high level](#how-it-works---high-level)

  * [Server (`server.lua`)](#server-serverlua)
  * [Client (`client.lua`)](#client-clientlua)
* [Events & commands (API)](#events--commands-api)
* [Customization & extension points](#customization--extension-points)
* [Troubleshooting & notes](#troubleshooting--notes)
* [Contributing](#contributing)
* [License](#license)

---

## Quick overview

* The server reads `data/gasstations.xml` and creates colshape cuboids and markers (distributors).
* Markers are used by players to pick up / drop the fuel gun. When picked up a client event is fired and the client handles rendering the gun, hose and refueling logic.
* The client optionally loads `data/vehicle_fuel_offsets.xml` to override default per-model tank offsets.
* `/debuggs` toggles debug rendering of station cuboids and a fuel-side hitbox near the closest vehicle (visual only — does not affect logic).

---

## Features

* XML-configurable gas stations and distributors.
* Client-side hose animation and fuel gun attachment to player / vehicle.
* Server-side fuel application (safe, authoritative).
* Debug rendering via `/debuggs`.
* Optional per-vehicle tank offset XML for accurate tank positions.
* Minimal, non-invasive changes to original gameplay logic (keeps behavior identical).

---

## Files & structure

```
your-resource/
├─ client.lua
├─ server.lua
├─ meta.xml
├─ README.md             <-- (this file)
├─ data/
│  ├─ gasstations.xml
│  └─ vehicle_fuel_offsets.xml
├─ assets/
│  ├─ img/
│  │  ├─ arrow_down.png
│  │  ├─ note_station.png
│  │  └─ note_fuelgun.png
│  └─ models/
│     ├─ Model.txd
│     └─ Model.dff
```

---

## Installation

1. Put the `your-resource` folder into your server `resources/` directory.
2. Ensure `meta.xml` references the correct files (images/models).
3. Add the resource to `server.cfg`, e.g.:

   ```
   start your-resource
   ```
4. Make sure `assets/` contains the referenced images and model files or update `meta.xml` accordingly.

---

## XML formats (examples)

### `data/gasstations.xml`

Root tag: `<gasstations>` containing one or more `<gasstation>` entries.
Each `<gasstation>` has a `<colshape>` for the station area and an optional `<distributors>` block with one or more `<distributor>` nodes.

Example:

```xml
<?xml version="1.0" encoding="utf-8"?>
<gasstations>
    <gasstation id="1">
        <colshape x="1935.5" y="-1780" z="12.5" sx="12" sy="15" sz="5" />

        <distributors>
            <distributor id="fuel1">
                <lineStart x="1942" y="-1767.3" z="15.4" />
                <marker x="1943" y="-1767.3" z="12.5" />
            </distributor>
            <distributor id="fuel2">
                <lineStart x="1942" y="-1771.3" z="15.4" />
                <marker x="1943" y="-1771.3" z="12.5" />
            </distributor>
        </distributors>
    </gasstation>
</gasstations>
```

Notes:

* `<colshape>` attributes: `x,y,z` = center/base coordinates; `sx,sy,sz` = dimensions (size along axes).
* For each `<distributor>`:

  * `<lineStart>` — the starting point of the dispenser line (used to visually connect to marker and as the gun attach/back offset input on client).
  * `<marker>` — the marker position players walk into to pick up / drop the fuel gun.

### `data/vehicle_fuel_offsets.xml`

Optional: maps vehicle model IDs to tank offsets. Clients load and merge these offsets into the default `fuelOffsets` table.

Example:

```xml
<?xml version="1.0" encoding="utf-8"?>
<vehicleOffsets>
    <vehicle model="411">
        <offset x="1.05" y="-2.1" z="0.1" />
    </vehicle>

    <vehicle model="602">
        <offset x="1.05" y="-2.1" z="0.1" />
    </vehicle>
</vehicleOffsets>
```

* `model` is the numeric MTA vehicle model ID.
* `offset` provides `{x, y, z}` used in `getVehicleFuelPosition()` to compute world tank position.

---

## How it works — high level

### Server (`server.lua`)

* Loads `data/gasstations.xml`.
* For each `<gasstation>`:

  * Creates a col cuboid (via `createColCuboid`) and stores the cuboid data.
  * Iterates `<distributors>`, creates MTA markers at `<marker>` positions and stores `lineStart` coordinates for each distributor.
* On player join, sends the cuboids to the client via `triggerClientEvent("drawCuboidShape_add", ...)`.
* Listens for `gasStation:refuelVehicle` events from clients and updates the server-side `vehicle` element data (`fuel`) — server is authoritative for fuel amounts.
* Marker hit toggles: when a player hits a distributor marker the server toggles their `fuelGunTaken` element data and triggers client events:

  * `gasStation:takeFuelGun` (args: lineStart x,y,z) — client spawns the fuel gun and uses the provided coordinates for hose origin.
  * `gasStation:dropFuelGun` — client removes the gun and stops any refuel timers if active.

### Client (`client.lua`)

* Listens for `drawCuboidShape_add` from server and collects `debugCuboids` for optional rendering.
* Loads `data/gasstations.xml` for debug data and `data/vehicle_fuel_offsets.xml` to merge offsets into the local `fuelOffsets` table (optional).
* When `gasStation:takeFuelGun` fires:

  * `fuelGunTaken` = `true`, `targetX/Y/Z` are set and the fuel gun object is created and attached to the player.
* Refueling:

  * Player presses `E` to toggle refueling (`bindKey("e", ...)`).
  * If standing at correct side of tank (checked by `isPlayerAtFuelSide(vehicle)`), a repeating timer triggers `gasStation:refuelVehicle` on the server (1 liter per second in this implementation).
  * While refueling, the client draws a 3D fuel bar above the vehicle (`drawFuel3D`) and the hose is drawn between gun and the tank position (`drawHose`).
* When exiting a station colshape or dropping the gun, client ensures fuel gun object is destroyed (`destroyElement`) and timers cleared.
* Debug mode (`/debuggs`) toggles the on-screen visualization of colshapes and an axis-aligned debug hitbox near the closest vehicle.

---

## Events & commands (API)

### Server events / client events

* `drawCuboidShape_add` (server -> client)
  Arguments: `x, y, z, sx, sy, sz` — used by client to register a cuboid for debug rendering.

* `gasStation:takeFuelGun` (server -> client)
  Arguments: `lineStartX, lineStartY, lineStartZ` — client sets `targetX/Y/Z` and spawns gun.

* `gasStation:dropFuelGun` (server -> client)
  No args — client should destroy gun and stop refuel timers.

* `gasStation:refuelVehicle` (client -> server)
  Arguments: `vehicle, amount` — server increases `vehicle` `fuel` element data, capped at `fuelCapacity`.

### Client commands

* `/debuggs` — toggles debug rendering (colshapes + fuel-side debug hitbox). Visual only.
* `/cuboids_clear` — clears client-side `debugCuboids` list.
* `/cuboids_list` — prints number of loaded cuboids.
* `/stopfuel` — forcefully stops refueling and destroys the gun (client-side control).

---

## Customization & extension points

* **Add more gas stations**: edit `data/gasstations.xml`. Add `<gasstation>` blocks and multiple `<distributor>`s as needed.
* **Adjust refuel rate**: change the timer call in `client.lua` where `triggerServerEvent("gasStation:refuelVehicle", ...)` is set (the current implementation triggers every 1000ms with amount `1`).
* **Switch to authoritative server refueling**: currently the client requests refuel and server updates fuel — you can add checks on server (e.g. money deduction or proximity verification).
* **Vehicle offsets**: edit `data/vehicle_fuel_offsets.xml` to correct tank positions for specific models.
* **Visuals**: replace `assets/img/*` or `assets/models/*` and update `meta.xml`.

---

## Troubleshooting & notes

* If markers or cuboids do not appear:

  * Verify `data/gasstations.xml` is in `data/` and has correct structure.
  * Check server console for `outputDebugString` messages.
* If fuel gun object persists after player disconnect/death:

  * The client listens for drop events and destroys the gun. You can add additional server-side events (e.g. `onPlayerQuit`) to force `fuelGunTaken` cleanup.
* Debug visuals are client-side only and are intended for map/dev purposes. They do not affect gameplay logic.
* If the fuel bar or hose doesn't show, verify the client has `arrow_down.png`, `note_station.png`, `note_fuelgun.png` in `assets/img/` and `meta.xml` includes them.
* The `vehicle model` ids used in the offsets file are MTA model numbers (not display names). Use reference lists if unsure.

---

## Contributing

1. Fork the repository.
2. Create a feature branch (`git checkout -b feature/xyz`).
3. Commit changes with clear messages.
4. Open a PR describing the change and impact on behavior.
5. Keep logic-preserving changes separate from refactors.

If you want to add features that change gameplay (refuel rate, costs, admin permissions), note them clearly in PR description.

---

## License

This project is provided as-is. If you want a permissive license on GitHub, add an MIT license file. Example `LICENSE` (MIT) is recommended for broad reuse.
