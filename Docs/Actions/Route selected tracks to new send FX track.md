---
title: Route selected tracks to new send FX track
layout: default
nav_order: 9
---

# Route selected tracks to new send FX track

| Info and Status         |                 |
| ----------------------- | --------------- |
| Spec'd                  | ✅               |
| Implemented             | ✅               |

Opens a ReaImGui window at the mouse cursor for creating a new Send-FX track or routing the selected tracks to an existing Send-FX track.

## Create a new Send-FX track

- The track name is always prefixed with `FX ` (e.g. `Reverb` becomes `FX Reverb`).
- New Send-FX tracks are colored yellow. The hex RGB color is configurable with the `FX_TRACK_COLOR` variable at the top of the script.
- **Create next to selected track** inserts the new track directly to the left of (i.e. before) the leftmost selected track. Pressing Enter in the name field triggers this default button.
- **Create next to busses** inserts the new track directly to the right of the rightmost track prefixed with `B` (Bus) or `FX` (Send-FX). If neither exists, the track is appended at the end of the project.
- The new track's channel count is set to the maximum channel count found among the selected tracks.
- The new FX track is routed in parallel to the same destination as the selected tracks:
  - If the selected tracks are routed to a Bus track, the FX track is routed to that same Bus track (with its Master/Parent send disabled).
  - If the selected tracks are routed to Master/Parent, the FX track uses its Master/Parent send.
  - If a selected track has multiple Bus destinations, or both a Bus send and a Master/Parent send, the script aborts and reports the conflict. If selected tracks resolve to different destinations, the script also aborts.

## Route to an existing Send-FX track

- Lists all existing tracks with the `FX` prefix, displaying their names without the `FX ` prefix.
- Routes all selected tracks to the selected Send-FX track.
- If the existing Send-FX track has fewer channels than required, its channel count is expanded.

## Channel behavior

All source channels are sent in stereo pairs. For example, a six-channel track is routed as `1/2 -> 1/2`, `3/4 -> 3/4`, and `5/6 -> 5/6`.
