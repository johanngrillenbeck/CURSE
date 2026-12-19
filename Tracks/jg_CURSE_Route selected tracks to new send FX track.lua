-- @description Route selected tracks to Send-FX track
-- @version 0.3.1
-- @author Johann Grillenbeck
-- @about
--   # Route selected tracks to Send-FX track
--   Opens a ReaImGui window at the mouse cursor for creating a new Send-FX
--   track or routing the selected tracks to an existing Send-FX track.
--   - New tracks are always named "FX <name>" and colored yellow (configurable
--     with FX_TRACK_COLOR at the top of this script).
--   - Create next to selected: inserts immediately before (to the left of) the
--     leftmost selected track.
--   - Create next to busses: inserts immediately after the rightmost track
--     prefixed with "B" (Bus) or "FX" (Send-FX), or at the end if none exist.
--   - New FX tracks are routed in parallel to the same Bus or Master/Parent as
--     the selected tracks. Ambiguous routing (multiple Bus destinations or a
--     Bus + Master/Parent send) aborts and reports the conflict.
--   - Existing FX tracks can be picked from a list of all "FX"-prefixed tracks.
--   - Track channels are expanded when needed and all source channels are sent
--     in stereo pairs (1/2 -> 1/2, 3/4 -> 3/4, 5/6 -> 5/6, ...).
-- @links
--   GitHub https://github.com/johanngrillenbeck/CURSE
-- @changelog
--   Replaced native prompts with a ReaImGui window spawned at the mouse cursor
--   Added routing to existing Send-FX tracks
--   Always prefix new FX tracks with "FX " and color them yellow (configurable)
--   Place new FX tracks left of selection or right of rightmost Bus/FX track
--   Route new FX tracks in parallel to the selected tracks' Bus or Master/Parent
--   Display existing Send-FX tracks without the redundant "FX " prefix in the list

local r = reaper

-------------------------------------------------------------------------------
-- Configuration
-------------------------------------------------------------------------------

-- Hex RGB color applied to newly created Send-FX tracks (yellow).
local FX_TRACK_COLOR = "ffff00"

-- Track naming prefixes. Prefix matching also accepts the bare prefix.
local FX_PREFIX = "FX"
local BUS_PREFIX = "B"

-------------------------------------------------------------------------------
-- Helper loading
-------------------------------------------------------------------------------

local function load_helper()
  local info = debug.getinfo(1, 'S')
  local script_path = info.source:match("^@(.+)$") or ""
  local dir = script_path:match("^(.*)[/\\]") or ""
  local root = dir:match("^(.*)[/\\][^/\\]+$") or dir
  local helper_path = root .. "/Helpers/jg_CURSE_Helper.lua"
  local ok, H = pcall(dofile, helper_path)
  if ok and type(H) == "table" then return H end
  reaper.ShowMessageBox("Failed to load helper at: " .. helper_path, "jg_CURSE", 0)
  return nil
end

local H = load_helper()
if not H then return end

-------------------------------------------------------------------------------
-- General track and prefix helpers
-------------------------------------------------------------------------------

local function trim(str)
  return ((str or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function get_track_name(track)
  if not track then return "" end
  local _, name = r.GetTrackName(track)
  return name or ""
end

-- Matches names like "FX Reverb" or "B Drums" (and the bare prefix itself),
-- but avoids matching unrelated names such as "Bass".
local function has_prefix(name, prefix)
  return name == prefix or name:sub(1, #prefix + 1) == (prefix .. " ")
end

-- Display "FX Reverb" as "Reverb" in the existing-track list.
local function strip_prefix(name, prefix)
  if name:sub(1, #prefix + 1) == (prefix .. " ") then
    local stripped = name:sub(#prefix + 2)
    if stripped ~= "" then return stripped end
  end
  return name
end

local function get_fx_tracks()
  local fx_tracks = {}
  for i = 0, r.CountTracks(0) - 1 do
    local track = r.GetTrack(0, i)
    local name = get_track_name(track)
    if has_prefix(name, FX_PREFIX) then
      fx_tracks[#fx_tracks + 1] = {
        track = track,
        name = name,
        display_name = strip_prefix(name, FX_PREFIX),
        number = i + 1,
      }
    end
  end
  return fx_tracks
end

-------------------------------------------------------------------------------
-- Placement helpers
-------------------------------------------------------------------------------

-- Insert immediately to the left of the leftmost selected track.
-- InsertTrackAtIndex uses a zero-based index.
local function get_insert_index_next_to_selected(selected_tracks)
  local leftmost_number = nil
  for _, track in ipairs(selected_tracks) do
    local number = math.floor(r.GetMediaTrackInfo_Value(track, "IP_TRACKNUMBER"))
    if number > 0 and (not leftmost_number or number < leftmost_number) then
      leftmost_number = number
    end
  end
  if not leftmost_number then return r.CountTracks(0) end
  return leftmost_number - 1
end

-- Insert immediately to the right of the rightmost Bus or FX track.
local function get_insert_index_next_to_busses()
  local total = r.CountTracks(0)
  local rightmost_index = nil
  for i = 0, total - 1 do
    local name = get_track_name(r.GetTrack(0, i))
    if has_prefix(name, BUS_PREFIX) or has_prefix(name, FX_PREFIX) then
      rightmost_index = i
    end
  end
  if not rightmost_index then return total end
  return rightmost_index + 1
end

-------------------------------------------------------------------------------
-- Routing helpers
-------------------------------------------------------------------------------

-- Return all unique Bus tracks this track sends audio to.
local function get_unique_bus_destinations(track)
  local seen = {}
  local buses = {}
  local send_count = r.GetTrackNumSends(track, 0)
  for send_index = 0, send_count - 1 do
    local dest = r.GetTrackSendInfo_Value(track, 0, send_index, "P_DESTTRACK")
    if dest and not seen[dest] then
      local dest_name = get_track_name(dest)
      if has_prefix(dest_name, BUS_PREFIX) then
        seen[dest] = true
        buses[#buses + 1] = dest
      end
    end
  end
  return buses
end

-- Resolve where a track is routed. Returns a destination table or nil, error.
-- A bus destination is returned as { kind = "bus", track = MediaTrack }.
-- Master/Parent is returned as { kind = "master" }.
local function get_track_destination(track)
  local track_name = get_track_name(track)
  local bus_destinations = get_unique_bus_destinations(track)
  local master_send = r.GetMediaTrackInfo_Value(track, "B_MAINSEND") ~= 0

  if #bus_destinations > 1 then
    return nil, string.format("Track '%s' is routed to more than one Bus track. Aborting.", track_name)
  end
  if #bus_destinations == 1 and master_send then
    return nil, string.format("Track '%s' has both a Bus send and a Master/Parent send. Aborting.", track_name)
  end
  if #bus_destinations == 1 then
    return { kind = "bus", track = bus_destinations[1] }
  end
  if master_send then
    return { kind = "master" }
  end
  return nil, string.format("Track '%s' is not routed to a Bus track or Master/Parent. Aborting.", track_name)
end

-- All selected tracks must resolve to the same destination so the new FX
-- track can be routed in parallel to it.
local function get_common_destination(selected_tracks)
  local common = nil
  for _, track in ipairs(selected_tracks) do
    local destination, err = get_track_destination(track)
    if not destination then return nil, err end
    if not common then
      common = destination
    elseif common.kind ~= destination.kind
      or (common.kind == "bus" and common.track ~= destination.track) then
      return nil, "Selected tracks are routed to different destinations. Cannot route the new Send-FX track in parallel. Aborting."
    end
  end
  return common
end

local function create_sends_to_fx(selected_tracks, fx_track)
  for _, track in ipairs(selected_tracks) do
    local channels = math.floor(r.GetMediaTrackInfo_Value(track, "I_NCHAN") or 2)
    H.create_multichannel_sends(track, fx_track, channels)
  end
end

-------------------------------------------------------------------------------
-- Actions
-------------------------------------------------------------------------------

local function create_new_send_fx_track(raw_name, placement)
  local selected_tracks = H.get_selected_tracks()
  if #selected_tracks == 0 then return false, "No tracks selected." end

  local name = trim(raw_name)
  if name == "" then return false, "Enter a name for the Send-FX track." end

  local destination, err = get_common_destination(selected_tracks)
  if not destination then return false, err end

  local max_channels = H.get_max_channels(selected_tracks)
  local insert_index
  if placement == "selected" then
    insert_index = get_insert_index_next_to_selected(selected_tracks)
  else
    insert_index = get_insert_index_next_to_busses()
  end

  r.Undo_BeginBlock()
  r.PreventUIRefresh(1)

  local fx_track = H.create_track_at(insert_index)
  if not fx_track then
    r.PreventUIRefresh(-1)
    r.Undo_EndBlock("CURSE: Create Send-FX track and route", -1)
    return false, "Failed to create the Send-FX track."
  end

  H.set_track_name(fx_track, FX_PREFIX .. " " .. name)
  H.set_track_channels(fx_track, max_channels)
  H.set_track_color_hex(fx_track, FX_TRACK_COLOR)

  -- Route the FX return in parallel to the selected tracks' destination.
  if destination.kind == "bus" then
    r.SetMediaTrackInfo_Value(fx_track, "B_MAINSEND", 0)
    H.create_multichannel_sends(fx_track, destination.track, max_channels)
  else
    r.SetMediaTrackInfo_Value(fx_track, "B_MAINSEND", 1)
  end

  create_sends_to_fx(selected_tracks, fx_track)

  r.PreventUIRefresh(-1)
  r.Undo_EndBlock("CURSE: Create Send-FX track and route", -1)
  r.UpdateArrange()
  return true
end

local function route_to_existing_send_fx_track(fx_track)
  local selected_tracks = H.get_selected_tracks()
  if #selected_tracks == 0 then return false, "No tracks selected." end
  if not fx_track then return false, "Select an existing Send-FX track." end

  for _, track in ipairs(selected_tracks) do
    if track == fx_track then
      return false, "The target Send-FX track cannot be one of the selected source tracks."
    end
  end

  local max_channels = H.get_max_channels(selected_tracks)
  local current_channels = math.floor(r.GetMediaTrackInfo_Value(fx_track, "I_NCHAN") or 2)

  r.Undo_BeginBlock()
  r.PreventUIRefresh(1)

  if current_channels < max_channels then
    H.set_track_channels(fx_track, max_channels)
  end

  create_sends_to_fx(selected_tracks, fx_track)

  r.PreventUIRefresh(-1)
  r.Undo_EndBlock("CURSE: Route to existing Send-FX track", -1)
  r.UpdateArrange()
  return true
end

-------------------------------------------------------------------------------
-- ReaImGui interface
-------------------------------------------------------------------------------

local function main()
  if not r.APIExists("ImGui_GetVersion") then
    H.msg("jg_CURSE_RouteSelectedTracksToSendFx", "ReaImGui is required. Install it through ReaPack.")
    return
  end

  if #H.get_selected_tracks() == 0 then
    H.msg("jg_CURSE_RouteSelectedTracksToSendFx", "No tracks selected.")
    return
  end

  local mouse_x, mouse_y = r.GetMousePosition()
  local ctx = r.ImGui_CreateContext("jg_CURSE_SendFX")
  if not ctx then
    H.msg("jg_CURSE_RouteSelectedTracksToSendFx", "Failed to create ReaImGui context.")
    return
  end

  local window_title = "CURSE Send-FX Routing"
  local fx_name = ""
  local focus_name_input = true
  local selected_fx_track = nil
  local status_error = nil
  local pending_action = nil
  local fx_tracks = get_fx_tracks()

  local error_color = r.ImGui_ColorConvertDouble4ToU32(1.0, 0.35, 0.35, 1.0)
  local default_button_color = r.ImGui_ColorConvertDouble4ToU32(0.20, 0.50, 0.85, 1.0)
  local default_button_hover = r.ImGui_ColorConvertDouble4ToU32(0.25, 0.58, 0.92, 1.0)
  local default_button_active = r.ImGui_ColorConvertDouble4ToU32(0.16, 0.42, 0.75, 1.0)

  local function loop()
    r.ImGui_SetNextWindowPos(ctx, mouse_x, mouse_y, r.ImGui_Cond_Once())
    r.ImGui_SetNextWindowSize(ctx, 400, 380, r.ImGui_Cond_Once())
    local window_flags = r.ImGui_WindowFlags_NoCollapse()
      | r.ImGui_WindowFlags_NoSavedSettings()
    local visible, open = r.ImGui_Begin(ctx, window_title, true, window_flags)

    if visible then
      local available_w = r.ImGui_GetContentRegionAvail(ctx)

      ---------------------------------------------------------------------
      -- Top section: create new Send-FX track
      ---------------------------------------------------------------------
      r.ImGui_Text(ctx, "Create new Send-FX Track")

      if focus_name_input then
        r.ImGui_SetKeyboardFocusHere(ctx)
        focus_name_input = false
      end
      r.ImGui_SetNextItemWidth(ctx, available_w)
      local enter_pressed, new_name = r.ImGui_InputTextWithHint(
        ctx,
        "##new_fx_name",
        "Enter name (FX prefix is added automatically)",
        fx_name,
        r.ImGui_InputTextFlags_EnterReturnsTrue()
      )
      fx_name = new_name or fx_name

      local button_spacing = 8
      local button_width = (available_w - button_spacing) / 2

      r.ImGui_PushStyleColor(ctx, r.ImGui_Col_Button(), default_button_color)
      r.ImGui_PushStyleColor(ctx, r.ImGui_Col_ButtonHovered(), default_button_hover)
      r.ImGui_PushStyleColor(ctx, r.ImGui_Col_ButtonActive(), default_button_active)
      local create_selected_clicked = r.ImGui_Button(ctx, "Create next to selected track", button_width)
      r.ImGui_PopStyleColor(ctx, 3)

      r.ImGui_SameLine(ctx)
      local create_busses_clicked = r.ImGui_Button(ctx, "Create next to busses", button_width)

      if enter_pressed or create_selected_clicked then
        pending_action = { kind = "create", placement = "selected" }
      elseif create_busses_clicked then
        pending_action = { kind = "create", placement = "busses" }
      end

      r.ImGui_Separator(ctx)

      ---------------------------------------------------------------------
      -- Bottom section: route to existing Send-FX track
      ---------------------------------------------------------------------
      r.ImGui_Text(ctx, "Route to existing Send-FX Track")

      if #fx_tracks == 0 then
        r.ImGui_TextDisabled(ctx, "No existing Send-FX tracks found.")
      elseif r.ImGui_BeginListBox(ctx, "##existing_fx_tracks", available_w, 150) then
        local row_width = r.ImGui_GetContentRegionAvail(ctx)
        for _, entry in ipairs(fx_tracks) do
          r.ImGui_PushID(ctx, entry.number)
          local selected = selected_fx_track == entry.track
          local clicked = r.ImGui_Selectable(ctx, entry.display_name, selected, 0, row_width)
          if clicked then
            selected_fx_track = entry.track
            status_error = nil
          end
          r.ImGui_PopID(ctx)
        end
        r.ImGui_EndListBox(ctx)
      end

      r.ImGui_BeginDisabled(ctx, selected_fx_track == nil)
      local send_clicked = r.ImGui_Button(ctx, "Send to track", available_w)
      r.ImGui_EndDisabled(ctx)
      if send_clicked then
        pending_action = { kind = "existing", track = selected_fx_track }
      end

      if status_error then
        r.ImGui_Spacing(ctx)
        r.ImGui_PushStyleColor(ctx, r.ImGui_Col_Text(), error_color)
        r.ImGui_TextWrapped(ctx, status_error)
        r.ImGui_PopStyleColor(ctx)
      end

      if r.ImGui_IsKeyPressed(ctx, r.ImGui_Key_Escape()) then
        open = false
      end

      r.ImGui_End(ctx)
    end

    if pending_action then
      local action = pending_action
      pending_action = nil
      local ok, err
      if action.kind == "create" then
        ok, err = create_new_send_fx_track(fx_name, action.placement)
      else
        ok, err = route_to_existing_send_fx_track(action.track)
      end
      if ok then
        open = false
        status_error = nil
      else
        status_error = err
        if action.kind == "create" then focus_name_input = true end
      end
    end

    if open then
      r.defer(loop)
    elseif r.ImGui_DestroyContext then
      -- ReaImGui 0.10+ automatically releases contexts when script ends.
      r.ImGui_DestroyContext(ctx)
    end
  end

  loop()
end

main()
