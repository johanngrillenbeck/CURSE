-- Reusable mock-API tests for CURSE track routing scripts.
-- Execute inside REAPER only after explicit user authorization (see AGENTS.md).
-- The test replaces the global `reaper` table with a mock before loading the
-- scripts under test, so it does not modify the active REAPER project.

local real_reaper = reaper

local result_path = (os.getenv("TEMP") or ".") .. "/jg_CURSE_route_tracks_test_result.txt"

local failures = {}
local checks = 0
local passed_tests = 0

local function check(cond, msg)
  checks = checks + 1
  if not cond then failures[#failures + 1] = msg end
end

local function new_track(name, channels, selected, master_send)
  return {
    name = name,
    channels = channels or 2,
    selected = selected or false,
    masterSend = master_send == nil and 1 or master_send,
    sends = {},
    color = nil,
  }
end

local function make_state(tracks, master_channels)
  return {
    tracks = tracks,
    master = new_track("MASTER", master_channels or 2, false, 1),
    messages = {},
    deferred = nil,
    imgui = {
      input_value = "",
      press_enter = false,
      click_buttons = {},
      click_selectable = nil,
      status_texts = {},
    },
  }
end

local function make_mock(state)
  local r = {}

  local function track_index(track)
    if track == state.master then return -1 end
    for i, t in ipairs(state.tracks) do
      if t == track then return i end
    end
    return nil
  end

  local function selected_tracks()
    local list = {}
    for _, t in ipairs(state.tracks) do
      if t.selected then list[#list + 1] = t end
    end
    return list
  end

  r.APIExists = function(name) return name == "ImGui_GetVersion" end
  r.ShowMessageBox = function(msg, title)
    state.messages[#state.messages + 1] = tostring(title) .. ": " .. tostring(msg)
  end
  r.GetMousePosition = function() return 100, 200 end
  r.defer = function(fn) state.deferred = fn end
  r.Undo_BeginBlock = function() end
  r.Undo_EndBlock = function() end
  r.PreventUIRefresh = function() end
  r.UpdateArrange = function() end
  r.TrackList_AdjustWindows = function() end

  r.CountTracks = function() return #state.tracks end
  r.GetTrack = function(_, i) return state.tracks[i + 1] end
  r.GetMasterTrack = function() return state.master end
  r.CountSelectedTracks = function() return #selected_tracks() end
  r.GetSelectedTrack = function(_, i) return selected_tracks()[i + 1] end

  r.InsertTrackAtIndex = function(index, _)
    table.insert(state.tracks, index + 1, new_track("", 2, false, 1))
  end

  r.GetTrackName = function(track)
    if track == state.master then return true, "MASTER" end
    return true, track.name
  end
  r.GetSetMediaTrackInfo_String = function(track, key, value, set)
    if key == "P_NAME" then
      if set then track.name = value end
      return true, track.name
    end
    return false, ""
  end

  r.GetMediaTrackInfo_Value = function(track, key)
    if key == "IP_TRACKNUMBER" then
      if track == state.master then return -1 end
      return track_index(track) or 0
    end
    if key == "I_NCHAN" then return track.channels end
    if key == "B_MAINSEND" then return track.masterSend end
    return 0
  end

  r.SetMediaTrackInfo_Value = function(track, key, value)
    if key == "I_NCHAN" then track.channels = math.floor(value) end
    if key == "B_MAINSEND" then track.masterSend = value ~= 0 and 1 or 0 end
    return true
  end

  r.GetTrackNumSends = function(track, category)
    if category == 0 then return #track.sends end
    return 0
  end

  r.CreateTrackSend = function(src, dest)
    src.sends[#src.sends + 1] = { dest = dest, src = 0, dst = 0, vol = 1 }
    return #src.sends - 1
  end

  r.SetTrackSendInfo_Value = function(track, category, send_index, key, value)
    local send = track.sends[send_index + 1]
    if not send then return false end
    if key == "I_SRCCHAN" then send.src = value end
    if key == "I_DSTCHAN" then send.dst = value end
    if key == "D_VOL" then send.vol = value end
    return true
  end

  r.GetTrackSendInfo_Value = function(track, category, send_index, key)
    local send = track.sends[send_index + 1]
    if send and key == "P_DESTTRACK" then return send.dest end
    return nil
  end

  r.ColorToNative = function(red, green, blue)
    return (math.floor(red) << 16) | (math.floor(green) << 8) | math.floor(blue)
  end

  r.SetTrackColor = function(track, color)
    track.color = color
  end

  r.ImGui_CreateContext = function() return "mock_ctx" end
  r.ImGui_SetNextWindowPos = function() end
  r.ImGui_SetNextWindowSize = function() end
  r.ImGui_WindowFlags_NoCollapse = function() return 1 end
  r.ImGui_WindowFlags_NoSavedSettings = function() return 2 end
  r.ImGui_Cond_Once = function() return 1 end
  r.ImGui_Cond_Always = function() return 2 end
  r.ImGui_Begin = function() return true, true end
  r.ImGui_End = function() end
  r.ImGui_GetContentRegionAvail = function() return 380, 300 end
  r.ImGui_Text = function() end
  r.ImGui_TextDisabled = function() end
  r.ImGui_SetKeyboardFocusHere = function() end
  r.ImGui_SetNextItemWidth = function() end
  r.ImGui_InputTextWithHint = function(_, _, _, buf, _)
    local ret = state.imgui.press_enter
    state.imgui.press_enter = false
    local value = state.imgui.input_value ~= nil and state.imgui.input_value or buf
    return ret, value
  end
  r.ImGui_InputTextFlags_EnterReturnsTrue = function() return 1 end
  r.ImGui_PushStyleColor = function() end
  r.ImGui_PopStyleColor = function() end
  r.ImGui_Col_Button = function() return 1 end
  r.ImGui_Col_ButtonHovered = function() return 2 end
  r.ImGui_Col_ButtonActive = function() return 3 end
  r.ImGui_Col_Text = function() return 4 end
  r.ImGui_ColorConvertDouble4ToU32 = function() return 1 end
  r.ImGui_Button = function(_, label)
    local clicked = state.imgui.click_buttons[label] == true
    if clicked then state.imgui.click_buttons[label] = nil end
    return clicked
  end
  r.ImGui_SameLine = function() end
  r.ImGui_Separator = function() end
  r.ImGui_BeginListBox = function() return true end
  r.ImGui_EndListBox = function() end
  r.ImGui_PushID = function() end
  r.ImGui_PopID = function() end
  r.ImGui_Selectable = function(_, label, selected)
    local clicked = state.imgui.click_selectable == label
    if clicked then state.imgui.click_selectable = nil end
    return clicked, selected
  end
  r.ImGui_BeginDisabled = function() end
  r.ImGui_EndDisabled = function() end
  r.ImGui_Spacing = function() end
  r.ImGui_TextWrapped = function(_, text)
    state.imgui.status_texts[#state.imgui.status_texts + 1] = text
  end
  r.ImGui_IsKeyPressed = function() return false end
  r.ImGui_Key_Escape = function() return 1 end

  return r
end

local function load_script(state, script_path)
  _G.reaper = make_mock(state)
  local ok, err = pcall(dofile, script_path)
  if not ok then
    failures[#failures + 1] = "dofile error (" .. script_path .. "): " .. tostring(err)
  end
end

local function next_frame(state)
  local fn = state.deferred
  state.deferred = nil
  if fn then fn() end
end

local function sends_to(track, dest)
  local list = {}
  for _, s in ipairs(track.sends) do
    if s.dest == dest then list[#list + 1] = s end
  end
  return list
end

local function check_pair_sends(label, track, dest, channels)
  local sends = sends_to(track, dest)
  local expected = math.floor(channels / 2)
  check(#sends == expected, label .. ": expected " .. expected .. " sends, got " .. #sends)
  for i, s in ipairs(sends) do
    local offset = (i - 1) * 2
    check(s.src == offset, label .. ": send " .. i .. " src channel expected " .. offset .. ", got " .. tostring(s.src))
    check(s.dst == offset, label .. ": send " .. i .. " dst channel expected " .. offset .. ", got " .. tostring(s.dst))
  end
end

local function run_test(name, fn)
  local before = #failures
  fn()
  if #failures == before then
    passed_tests = passed_tests + 1
  else
    failures[#failures + 1] = "Test failed: " .. name
  end
end

local info = debug.getinfo(1, 'S')
local test_path = info.source:match("^@(.+)$") or ""
local tests_dir = test_path:match("^(.*)[/\\][^/\\]+$") or "."
local repo_root = tests_dir:match("^(.*)[/\\][^/\\]+$") or tests_dir
local fx_script = repo_root .. "/Tracks/jg_CURSE_Route selected tracks to new send FX track.lua"
local bus_script = repo_root .. "/Tracks/jg_CURSE_Route selected tracks to new bus track.lua"

run_test("FX create next to selected, name 0", function()
  local drums = new_track("Drums", 6, true, 1)
  local bass = new_track("Bass", 2, true, 1)
  local existing_fx = new_track("FX Old", 2, false, 1)
  local state = make_state({ drums, bass, existing_fx }, 2)
  load_script(state, fx_script)
  check(state.deferred ~= nil, "FX create: script should defer first frame")
  state.imgui.input_value = "0"
  state.imgui.press_enter = true
  next_frame(state)

  check(#state.tracks == 4, "FX create: expected 4 tracks, got " .. #state.tracks)
  local new_fx = state.tracks[1]
  check(new_fx.name == "FX 0", "FX create: expected 'FX 0', got '" .. tostring(new_fx.name) .. "'")
  check(new_fx.channels == 6, "FX create: expected 6 channels, got " .. tostring(new_fx.channels))
  check(new_fx.color ~= nil, "FX create: expected color set")
  check(new_fx.masterSend == 1, "FX create: expected master send enabled")
  check(#new_fx.sends == 0, "FX create: new FX track should have no sends")
  check_pair_sends("FX create drums->FX", drums, new_fx, 6)
  check_pair_sends("FX create bass->FX", bass, new_fx, 2)
  check(state.deferred == nil, "FX create: window should close after success")
end)

run_test("FX create next to busses, routed to bus", function()
  local bus = new_track("B Drums", 4, false, 1)
  local keys = new_track("Keys", 4, true, 0)
  keys.sends[#keys.sends + 1] = { dest = bus, src = 0, dst = 0, vol = 1 }
  keys.sends[#keys.sends + 1] = { dest = bus, src = 2, dst = 2, vol = 1 }
  local old_fx = new_track("FX Old", 2, false, 1)
  local state = make_state({ bus, keys, old_fx }, 2)
  load_script(state, fx_script)
  state.imgui.input_value = "Reverb"
  state.imgui.click_buttons["Create next to busses"] = true
  next_frame(state)

  check(#state.tracks == 4, "FX busses: expected 4 tracks, got " .. #state.tracks)
  local new_fx = state.tracks[4]
  check(new_fx.name == "FX Reverb", "FX busses: expected 'FX Reverb'")
  check(new_fx.channels == 4, "FX busses: expected 4 channels")
  check(new_fx.masterSend == 0, "FX busses: expected master send disabled")
  check_pair_sends("FX busses FX->Bus", new_fx, bus, 4)
  check_pair_sends("FX busses Keys->FX", keys, new_fx, 4)
  check(#keys.sends == 4, "FX busses: keys should keep 2 bus sends and add 2 FX sends")
end)

run_test("FX abort on bus plus master send", function()
  local bus = new_track("B Vocals", 2, false, 1)
  local source = new_track("Vocal", 2, true, 1)
  source.sends[#source.sends + 1] = { dest = bus, src = 0, dst = 0, vol = 1 }
  local state = make_state({ bus, source }, 2)
  load_script(state, fx_script)
  state.imgui.input_value = "Parallel"
  state.imgui.press_enter = true
  next_frame(state)
  check(#state.tracks == 2, "FX abort: should not create track")
  check(#source.sends == 1, "FX abort: should not add sends")
  next_frame(state)
  local status = table.concat(state.imgui.status_texts, "\n")
  check(status:find("Master/Parent", 1, true) ~= nil, "FX abort: expected Master/Parent status, got: " .. status)
end)

run_test("FX route existing via stripped display name", function()
  local existing_fx = new_track("FX Reverb", 2, false, 1)
  local big = new_track("Big", 6, true, 1)
  local small = new_track("Small", 2, true, 1)
  local state = make_state({ existing_fx, big, small }, 2)
  load_script(state, fx_script)
  state.imgui.click_selectable = "Reverb"
  next_frame(state)
  state.imgui.click_buttons["Send to track"] = true
  next_frame(state)

  check(#state.tracks == 3, "FX existing: should not create tracks")
  check(existing_fx.channels == 6, "FX existing: expected FX expanded to 6 channels")
  check_pair_sends("FX existing Big->FX", big, existing_fx, 6)
  check_pair_sends("FX existing Small->FX", small, existing_fx, 2)
  check(state.deferred == nil, "FX existing: window should close after success")
end)

run_test("Bus create right of rightmost bus and master channel count", function()
  local old_bus = new_track("B Drums", 2, false, 1)
  local source = new_track("Keys", 4, true, 1)
  local fx = new_track("FX Hall", 2, false, 1)
  local state = make_state({ old_bus, source, fx }, 4)
  load_script(state, bus_script)
  check(state.deferred ~= nil, "Bus create: script should defer first frame")
  state.imgui.input_value = "Mix"
  state.imgui.press_enter = true
  next_frame(state)

  check(#state.tracks == 4, "Bus create: expected 4 tracks, got " .. #state.tracks)
  check(state.tracks[1] == old_bus, "Bus create: old Bus should stay track 1")
  local new_bus = state.tracks[2]
  check(state.tracks[3] == source, "Bus create: source should shift to track 3")
  check(state.tracks[4] == fx, "Bus create: FX track should shift to track 4")
  check(new_bus.name == "B Mix", "Bus create: expected 'B Mix', got '" .. tostring(new_bus.name) .. "'")
  check(new_bus.channels == 4, "Bus create: bus channels should equal master (4), got " .. tostring(new_bus.channels))
  check(new_bus.color ~= nil, "Bus create: expected color set")
  check_pair_sends("Bus create Keys->Bus", source, new_bus, 4)
  check(source.masterSend == 0, "Bus create: source master send should be disabled")
  check(state.deferred == nil, "Bus create: window should close after success")
end)

run_test("Bus create via button appends when no Bus exists", function()
  local source = new_track("Pad", 2, true, 1)
  local fx = new_track("FX Hall", 2, false, 1)
  local state = make_state({ source, fx }, 2)
  load_script(state, bus_script)
  state.imgui.input_value = "Main"
  state.imgui.click_buttons["Create Bus Track"] = true
  next_frame(state)

  check(#state.tracks == 3, "Bus append: expected 3 tracks")
  local new_bus = state.tracks[3]
  check(state.tracks[1] == source and state.tracks[2] == fx, "Bus append: existing tracks should not shift")
  check(new_bus.name == "B Main", "Bus append: expected 'B Main'")
  check(new_bus.channels == 2, "Bus append: expected master channel count 2")
  check_pair_sends("Bus append Pad->Bus", source, new_bus, 2)
  check(source.masterSend == 0, "Bus append: source master send should be disabled")
end)

run_test("Bus route existing via stripped display name and channel count sync", function()
  local bus = new_track("B Drums", 2, false, 1)
  local big = new_track("Big", 6, true, 1)
  local small = new_track("Small", 2, true, 1)
  local bass_unrelated = new_track("Bass", 2, false, 1)
  local state = make_state({ bus, big, small, bass_unrelated }, 4)
  load_script(state, bus_script)
  state.imgui.click_selectable = "Drums"
  next_frame(state)
  state.imgui.click_buttons["Send to track"] = true
  next_frame(state)

  check(#state.tracks == 4, "Bus existing: should not create tracks")
  check(bus.channels == 4, "Bus existing: bus channels should equal master (4), got " .. tostring(bus.channels))
  check_pair_sends("Bus existing Big->Bus", big, bus, 6)
  check_pair_sends("Bus existing Small->Bus", small, bus, 2)
  check(big.masterSend == 0, "Bus existing: Big master send should be disabled")
  check(small.masterSend == 0, "Bus existing: Small master send should be disabled")
  check(state.deferred == nil, "Bus existing: window should close after success")
end)

_G.reaper = real_reaper

local out = assert(io.open(result_path, "w"))
out:write("passed_tests=" .. passed_tests .. "\n")
out:write("checks=" .. checks .. "\n")
out:write("failures=" .. #failures .. "\n")
for _, msg in ipairs(failures) do out:write("FAIL: " .. msg .. "\n") end
out:close()
