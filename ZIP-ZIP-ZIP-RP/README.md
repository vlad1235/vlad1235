# ZIP ZIP ZIP HUB — Skibidi RP Edition

A modular, client-side Roblox utility UI project focused on the TV Men roleplay experience.

- Target place ID: `135717153770519`
- Primary faction: TV Men
- Runtime being tested by the user: Xeno
- Development branch: `skibidi-rp`

## Structure

- `src/main.lua` — entry point and module wiring.
- `src/modules/ui.lua` — window, navigation, theme and widgets.
- `src/modules/tvmen.lua` — TV Men-specific, client-side presentation/settings.
- `src/modules/player.lua` — player list and local information.
- `src/modules/visuals.lua` — visual preferences and local overlays.
- `src/modules/movement.lua` — local movement/camera comfort settings.
- `src/modules/rp.lua` — roleplay shortcuts and text presets.
- `src/modules/settings.lua` — configuration defaults and persistence adapter.
- `dist/` — future single-file release bundle and short loader notes.

## Development approach

Keep source split into small modules. Xeno should eventually receive only a short loader that fetches a tested, versioned release bundle from GitHub Raw. Do not use the development source files as a loader until a bundling step exists.

## Safety and compatibility

This project is for client-side UI and convenience features. It must not depend on guessed game remotes, bypass server checks, impersonate other players, or claim server-side effects that the client cannot guarantee. Game-specific functionality must be based on observed, documented game behaviour and tested incrementally.
