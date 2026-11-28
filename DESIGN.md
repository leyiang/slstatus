# Design Notes

This document tracks product and architecture ideas that are not implemented
yet, but should guide future changes.


## Goals

1. We need a way to inspect component states like a Storybook for frontend
   components.
2. We can draw icons as part of the status rendering layer.


## Storybook-Like Component Preview

Today, most components read live system state directly. That makes it hard to
preview rare conditions such as:

- battery below a threshold
- CPU or RAM crossing warning levels
- charging vs discharging vs full
- missing or invalid data

Future work should make these conditions easy to inspect on demand.


## Desired Capabilities

- Preview a single component with mocked input data.
- Preview multiple predefined states for one component side by side.
- Preview the full status line with a mix of mocked and live components.
- Re-run previews quickly during iteration without needing the real machine
  state to match the target scenario.


## Possible Design Direction

Split each component into two logical layers:

- collector: reads data from the real system
- formatter: converts normalized state into the final rendered string

With that split, we can build a preview mode that bypasses the collector and
feeds fixture data directly into the formatter.

Examples:

- battery: 100, 81, 80, 50, 10
- RAM: 20%, 40%, 75%, invalid
- CPU: 5%, 39%, 40%, 95%


## Preview Interfaces

Possible future interfaces:

- environment-variable overrides for quick local testing
- a dedicated preview CLI mode
- snapshot-like text fixtures for regression checks

Examples of possible commands:

- `SLSTATUS_BATTERY_PERC=73 ./slstatus -s -1`
- `./slstatus --preview battery`
- `./slstatus --preview all`

The exact interface can be decided later. The important point is that preview
must be easy and fast.


## Icons

Icons should be treated as first-class rendering elements instead of ad-hoc
string fragments.

Future icon support should allow:

- selecting icons by component state
- drawing different icons for different battery ranges
- combining icons with color and text conditions
- keeping icon decisions close to formatter logic

Possible battery examples:

- full battery icon when percentage is high
- warning battery icon when percentage is low
- charging icon while plugged in


## Constraints

- Keep the runtime path simple and efficient for normal usage.
- Preview tooling must not make the default hot path slower.
- Prefer small composable C functions over large dynamic frameworks.
- Keep generated output compatible with the current status text / color markup.


## Non-Goals

- Do not turn this project into a full GUI framework.
- Do not require a browser or heavyweight external tooling for basic preview.
- Do not duplicate formatter logic between runtime and preview paths.
