---
title: Route selected tracks to new bus track
layout: default
nav_order: 8
---

# Route selected tracks to new bus track

| Info and Status         |                 |
| ----------------------- | --------------- |
| Spec'd                  | ✅               |
| Implemented             | ✅               |

Opens a ReaImGui window at the mouse cursor for creating a new Bus track or routing the selected tracks to an existing Bus track.

## Create a new Bus track

- The track name is always prefixed with `B ` (e.g. `Drums` becomes `B Drums`).
- **Create Bus Track** (or pressing Enter in the name field) inserts the new track directly to the right of the rightmost track prefixed with `B`. If no Bus track exists, the new track is appended at the end of the project.
- The Bus track uses the configured Bus color.
- The Bus track's channel count is always set to the master track's channel count.
- The selected tracks get sends to the Bus track with all source channels in stereo pairs (`1/2 -> 1/2`, `3/4 -> 3/4`, `5/6 -> 5/6`, etc.). Their Master/Parent sends are disabled so audio flows through the Bus.

## Route to an existing Bus track

- Lists all existing tracks with the `B` prefix, displaying their names without the `B ` prefix.
- Routes all selected tracks to the selected Bus track the same way as above.
- The existing Bus track's channel count is set to match the master track's channel count.

## Channel behavior

All source channels are sent in stereo pairs. For example, a six-channel track is routed as `1/2 -> 1/2`, `3/4 -> 3/4`, and `5/6 -> 5/6`.
