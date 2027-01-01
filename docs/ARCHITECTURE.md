# Cat Control architecture

SwiftUI on top of a small C and Objective-C core, compiled by one shell script. There are no third-party dependencies.

## Files

| File | Job |
| --- | --- |
| `Sources/scarlett.c` | USB control requests. No policy |
| `Sources/engine.m` | The Core Audio callback: EQ, plug-in chains, starting and stopping |
| `Sources/plugin.m`, `Plugin.h` | Hosts one Audio Unit: load, format, render, state, window view |
| `Sources/Bridge.h`, `AppBridge.h` | The C interface Swift sees |
| `Sources/Settings.swift` | The saved state and all level maths. Pure, so it is unit tested |
| `Sources/Model.swift` | Turns settings into USB values, sends them, undo, presets, engine control, polling |
| `Sources/Rack.swift` | Plug-in loading, windows, crash protection, plug-in panel |
| `Sources/Views.swift` | Mixer, routing, monitor and EQ screens |
| `Sources/App.swift` | Entry point, windows, menus, snapshot mode |

## From a click to the hardware

1. A view calls `Model.edit { ... }`, or changes `s` and calls `push()` while dragging and `commit()` at the end.
2. `desired(...)` works out the complete hardware state as a dictionary of (unit, value) to number.
3. `push()` compares it with `sent`, what the Scarlett was last told, and queues only the differences.
4. A serial queue sends them. A failed send is forgotten so that it is tried again.

Nothing sends a single control directly, so the app can't drift from its own idea of the state. `resend()` clears `sent` and sends everything; it runs on every reconnect.

## Audio paths

Without EQ or plug-ins, all audio stays inside the Scarlett and the app only sends control messages.

### Plug-ins

```mermaid
flowchart LR
  I[Input 3] --> R[Recording channel 3] --> P[Plug-ins on the Mac] --> D[DAW 7, or 7 and 9] --> M[Mixer strip] --> O[Outputs]
  R --> L[Your DAW records dry]
```

- The mixer strip's source switches from the input to the return only while the chain is really running (`Model.live`). Otherwise it stays on the direct input.
- Left returns are DAW 5-8 for inputs 1-4. A linked pair uses two of them.
- A mono input with stereo output needs another channel for its right side: DAW 3, 4, 9, 10 for inputs 1-4 (`Settings.wideReturn`). Its gain is set on that DAW channel's own strip, copied from the input's fader.
- `Settings.reserved(strip)` hides those DAW channels and keeps them out of every mix.
- Recording channels feeding plug-ins are fixed to their own input.

### Headphone EQ

The chosen jack's mix loops back on recording channels 5/6, is equalised, and returns on DAW 11/12, which then feeds that jack. DAW 11/12 must never be in a mix or it would feed back.

### Engine rules

- One IOProc handles everything. Two in one process overwrite each other's output.
- The audio thread takes no locks and allocates nothing. New coefficients and chains are written to a spare slot and published with an atomic index.
- `eng_set_chains` waits until the audio thread has moved on, so removed plug-ins can then be closed safely.
- Order matters: switch the hardware to the direct path, wait for the USB queue (`afterSend`), then change the chain. `syncPlugins()` does this.
- `poll()` runs 15 times a second for meters. Once a second it also restarts a stalled engine, for example after sleep or a sample-rate change.

## Staying audible

- **Guard process.** While the engine runs, the app starts itself with `--guard` and gives it the direct routing. If the app dies without saying goodbye, the helper sends that routing and exits.
- **Plug-in blocklist.** A plug-in's ID is noted while it opens. If the app dies then, the plug-in is skipped until **Retry**.
- A plug-in that fails to render passes the audio through.

## Saved files

In `~/Library/Application Support/cat-control/`. Before 4.3 this folder was called `Scarlett Control`; the app moves it on first launch.

| Path | Contents |
| --- | --- |
| `settings.json` | Current state |
| `my-defaults.json` | Presets > Restore my defaults |
| `Presets/` | Named presets, same format |
| `Profiles/` | Imported EQ files |

`Settings` is plain `Codable`. **Any new field must be optional in storage**, as `insertStore` is, or every existing file fails to load. `Settings.load` also reads the older version 2 format.

Plug-in state is held by the live plug-in and written into the file only when saving (`Model.write`), then moved back out when loading (`unpack`).

The blocklist and window options are in the `local.cat-control` user defaults.
