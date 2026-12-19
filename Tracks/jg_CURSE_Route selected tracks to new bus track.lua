-- @description Route selected tracks to new bus track
-- @version 0.3
-- @author Johann Grillenbeck
-- @about
--   # Route selected tracks to Bus tracks
--   Opens a ReaImGui window at the mouse cursor for creating a new Bus track
--   or routing the selected tracks to an existing Bus track.
--   - New tracks are always named "B <name>" and use the configured Bus color.
--   - New Bus tracks are always inserted to the right of the rightmost track
--     prefixed with "B" (or at the end if no Bus track exists).
--   - Bus track channel count always matches the master track's channel count.
--   - Routed source tracks get all channels sent in stereo pairs (1/2 -> 1/2,
--     3/4 -> 3/4, 5/6 -> 5/6, ...), and their Master/Parent send is disabled
--     so audio flows through the Bus.
--   - Existing Bus tracks can be picked from a list of all "B"-prefixed tracks
--     (displayed without the "B " prefix).
-- @links
--   GitHub https://github.com/johanngrillenbeck/CURSE
-- @changelog
--   Replaced native prompts with a ReaImGui window spawned at the mouse cursor
--   Added routing to existing Bus tracks
--   Always prefix new Bus tracks with "B " and place after rightmost Bus track
--   Match Bus channel count to the master track channel count
--   Display existing Bus tracks without the redundant "B " prefix

local r = reaper

-------------------------------------------------------------------------------
-- Configuration
-------------------------------------------------------------------------------

-- Track naming prefixes. Prefix matching also accepts the bare prefix.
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

-- Matches names like "B Drums" (and the bare prefix itself), but avoids
-- matching unrelated names such as "Bass".
local function has_prefix(name, prefix)
  return name == prefix or name:sub(1, #prefix + 1) == (prefix .. " ")
end

-- Display "B Drums" as "Drums" in the existing-track list.
local function strip_prefix(name, prefix)
  if name:sub(1, #prefix + 1) == (prefix .. " ") then
    local stripped = name:sub(#prefix + 2)
    if stripped ~= "" then return stripped end
  end
  return name
end

local function get_bus_tracks()
  local bus_tracks = {}
  for i = 0, r.CountTracks(0) - 1 do
    local track = r.GetTrack(0, i)
    local name = get_track_name(track)
    if has_prefix(name, BUS_PREFIX) then
      bus_tracks[#bus_tracks + 1] = {
        track = track,
        name = name,
        display_name = strip_prefix(name, BUS_PREFIX),
        number = i + 1,
      }
    end
  end
  return bus_tracks
end

-------------------------------------------------------------------------------
-- Placement and channel helpers
-------------------------------------------------------------------------------

-- Insert immediately to the right of the rightmost Bus track, or at the end
-- of the project if no Bus track exists. InsertTrackAtIndex is zero-based.
local function get_insert_index_next_to_busses()
  local total = r.CountTracks(0)
  local rightmost_index = nil
  for i = 0, total - 1 do
    local name = get_track_name(r.GetTrack(0, i))
    if has_prefix(name, BUS_PREFIX) then
      rightmost_index = i
    end
  end
  if not rightmost_index then return total end
  return rightmost_index + 1
end

local function get_master_channel_count()
  local master = r.GetMasterTrack(0)
  local channels = math.floor(r.GetMediaTrackInfo_Value(master, "I_NCHAN") or 2)
  if channels < 2 then return 2 end
  return channels
end

-------------------------------------------------------------------------------
-- Actions
-------------------------------------------------------------------------------

local function create_sends_through_bus(selected_tracks, bus_track)
  for _, track in ipairs(selected_tracks) do
    local channels = math.floor(r.GetMediaTrackInfo_Value(track, "I_NCHAN") or 2)
    H.create_multichannel_sends(track, bus_track, channels)
    H.disable_master_send(track)
  end
end

local function create_new_bus_track(raw_name)
  local selected_tracks = H.get_selected_tracks()
  if #selected_tracks == 0 then return false, "No tracks selected." end

  local name = trim(raw_name)
  if name == "" then return false, "Enter a name for the Bus track." end

  local bus_channels = get_master_channel_count()
  local insert_index = get_insert_index_next_to_busses()

  r.Undo_BeginBlock()
  r.PreventUIRefresh(1)

  local bus_track = H.create_track_at(insert_index)
  if not bus_track then
    r.PreventUIRefresh(-1)
    r.Undo_EndBlock("CURSE: Create Bus track and route", -1)
    return false, "Failed to create the Bus track."
  end

  H.set_track_name(bus_track, BUS_PREFIX .. " " .. name)
  H.set_track_channels(bus_track, bus_channels)
  H.apply_default_color(bus_track, "Bus")
  create_sends_through_bus(selected_tracks, bus_track)

  r.PreventUIRefresh(-1)
  r.Undo_EndBlock("CURSE: Create Bus track and route", -1)
  r.UpdateArrange()
  return true
end

local function route_to_existing_bus_track(bus_track)
  local selected_tracks = H.get_selected_tracks()
  if #selected_tracks == 0 then return false, "No tracks selected." end
  if not bus_track then return false, "Select an existing Bus track." end

  for _, track in ipairs(selected_tracks) do
    if track == bus_track then
      return false, "The target Bus track cannot be one of the selected source tracks."
    end
  end

  local bus_channels = get_master_channel_count()
  local current_channels = math.floor(r.GetMediaTrackInfo_Value(bus_track, "I_NCHAN") or 2)

  r.Undo_BeginBlock()
  r.PreventUIRefresh(1)

  if current_channels ~= bus_channels then
    H.set_track_channels(bus_track, bus_channels)
  end
  create_sends_through_bus(selected_tracks, bus_track)

  r.PreventUIRefresh(-1)
  r.Undo_EndBlock("CURSE: Route to existing Bus track", -1)
  r.UpdateArrange()
  return true
end

-------------------------------------------------------------------------------
-- ReaImGui interface
-------------------------------------------------------------------------------

local function main()
  if not r.APIExists("ImGui_GetVersion") then
    H.msg("jg_CURSE_RouteSelectedTracksToBus", "ReaImGui is required. Install it through ReaPack.")
    return
  end

  if #H.get_selected_tracks() == 0 then
    H.msg("jg_CURSE_RouteSelectedTracksToBus", "No tracks selected.")
    return
  end

  local mouse_x, mouse_y = r.GetMousePosition()
  local ctx = r.ImGui_CreateContext("jg_CURSE_BusRouting")
  if not ctx then
    H.msg("jg_CURSE_RouteSelectedTracksToBus", "Failed to create ReaImGui context.")
    return
  end

  local window_title = "CURSE Bus Routing"
  local bus_name = ""
  local focus_name_input = true
  local selected_bus_track = nil
  local status_error = nil
  local pending_action = nil
  local bus_tracks = get_bus_tracks()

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
      -- Top section: create new Bus track
      ---------------------------------------------------------------------
      r.ImGui_Text(ctx, "Create new Bus Track")

      if focus_name_input then
        r.ImGui_SetKeyboardFocusHere(ctx)
        focus_name_input = false
      end
      r.ImGui_SetNextItemWidth(ctx, available_w)
      local enter_pressed, new_name = r.ImGui_InputTextWithHint(
        ctx,
        "##new_bus_name",
        "Enter name (B prefix is added automatically)",
        bus_name,
        r.ImGui_InputTextFlags_EnterReturnsTrue()
      )
      bus_name = new_name or bus_name

      r.ImGui_PushStyleColor(ctx, r.ImGui_Col_Button(), default_button_color)
      r.ImGui_PushStyleColor(ctx, r.ImGui_Col_ButtonHovered(), default_button_hover)
      r.ImGui_PushStyleColor(ctx, r.ImGui_Col_ButtonActive(), default_button_active)
      local create_clicked = r.ImGui_Button(ctx, "Create Bus Track", available_w)
      r.ImGui_PopStyleColor(ctx, 3)

      if enter_pressed or create_clicked then
        pending_action = { kind = "create" }
      end

      r.ImGui_Separator(ctx)

      ---------------------------------------------------------------------
      -- Bottom section: route to existing Bus track
      ---------------------------------------------------------------------
      r.ImGui_Text(ctx, "Route to existing Bus Track")

      if #bus_tracks == 0 then
        r.ImGui_TextDisabled(ctx, "No existing Bus tracks found.")
      elseif r.ImGui_BeginListBox(ctx, "##existing_bus_tracks", available_w, 150) then
        local row_width = r.ImGui_GetContentRegionAvail(ctx)
        for _, entry in ipairs(bus_tracks) do
          r.ImGui_PushID(ctx, entry.number)
          local selected = selected_bus_track == entry.track
          local clicked = r.ImGui_Selectable(ctx, entry.display_name, selected, 0, row_width)
          if clicked then
            selected_bus_track = entry.track
            status_error = nil
          end
          r.ImGui_PopID(ctx)
        end
        r.ImGui_EndListBox(ctx)
      end

      r.ImGui_BeginDisabled(ctx, selected_bus_track == nil)
      local send_clicked = r.ImGui_Button(ctx, "Send to track", available_w)
      r.ImGui_EndDisabled(ctx)
      if send_clicked then
        pending_action = { kind = "existing", track = selected_bus_track }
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
        ok, err = create_new_bus_track(bus_name)
      else
        ok, err = route_to_existing_bus_track(action.track)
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
