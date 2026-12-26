-- GUI builder and refresh logic. Constructs the search window, renders result
-- rows with icons and metadata, and syncs UI state on every refresh.

local indexer = require("scripts.index.indexer")
local state = require("scripts.index.state")
local search = require("scripts.index.search")
local util = require("scripts.lib.util")
local resolver = require("scripts.lib.resolver")

local M = {}
local LEGACY_TOP_BUTTON = "rbf_top_button"

M.names = {
  frame = "rbf_frame",
  titlebar = "rbf_titlebar",
  toolbar = "rbf_toolbar",
  query = "rbf_query",
  refresh = "rbf_refresh",
  layout_toggle = "rbf_layout_toggle",
  close = "rbf_close",
  back = "rbf_back",
  status = "rbf_status",
  results = "rbf_results",
  show_more = "rbf_show_more",
  help = "rbf_help"
}
M.shortcut_name = "rbf-shortcut"

local RESULTS_PAGE_SIZE = 50
local MIN_QUERY_LENGTH = 2
local DETAIL_WIDTH = 780
local DESCRIPTION_MAX = 300

local function get_frame(player)
  return player.gui.screen[M.names.frame]
end

local function get_results_model(player)
  local player_state = state.get_player_state(player.index)
  local entries = player_state.index.entries
  local limit = player_state.ui.result_limit or RESULTS_PAGE_SIZE

  if player_state.ui.mode == "browse" and player_state.ui.browse_path_key then
    return search.children(entries, player_state.ui.browse_path_key, limit)
  end

  if #util.normalize(player_state.ui.query) < MIN_QUERY_LENGTH then
    return {
      matches = {},
      total_matches = 0
    }
  end

  return search.query(entries, player_state.ui.query, limit)
end

local function status_state_text(index_state)
  if index_state.rebuilding then
    return {"rbf.status-rebuilding"}
  end

  if index_state.resolving_labels then
    return {"rbf.status-warming"}
  end

  if index_state.dirty then
    return {"rbf.status-stale"}
  end

  return {"rbf.status-ready"}
end

local function entry_breadcrumb(player_state, entry)
  local segments = {}
  local current = entry

  while current do
    segments[#segments + 1] = current.name
    if not current.parent_path_key then
      break
    end

    current = player_state.index.entry_map[current.parent_path_key]
  end

  local breadcrumb = {}
  for index = #segments, 1, -1 do
    breadcrumb[#breadcrumb + 1] = segments[index]
  end

  return table.concat(breadcrumb, " / ")
end

local function entry_display_name(entry)
  local name = util.trim(entry.name)
  if name ~= "" then
    return name
  end

  return util.fallback_name_text(entry.record_type)
end

local function entry_type_text(entry)
  if entry.record_type == "blueprint-book" then
    return {"rbf.tag-book"}
  end

  return {"rbf.tag-blueprint"}
end

local FALLBACK_SPRITE = {
  ["blueprint"] = "item/blueprint",
  ["blueprint-book"] = "item/blueprint-book"
}

local function entry_icon_sprite(entry)
  if entry.icon_sprite and entry.icon_sprite ~= false then
    return entry.icon_sprite
  end
  return FALLBACK_SPRITE[entry.record_type] or "item/blueprint"
end

local function entity_count_suffix(entry)
  if entry.record_type == "blueprint-book" or (entry.entity_count or 0) == 0 then return "" end
  return " (" .. tostring(entry.entity_count) .. ")"
end

local function add_entry_button(scroll_pane, entry, suffix)
  local is_book = entry.record_type == "blueprint-book"
  local type_label = is_book and "[Book]" or "[Blueprint]"
  if entry.path[1] == resolver.GAME_ROOT then
    type_label = type_label .. " [Shared]"
  end

  local btn = scroll_pane.add({
    type = "button",
    caption = "[img=" .. entry_icon_sprite(entry) .. "] " .. entry_display_name(entry)
      .. entity_count_suffix(entry) .. "  " .. type_label .. suffix,
    tags = { action = is_book and "open-book" or "place-blueprint", path_key = entry.path_key }
  })
  btn.style.horizontally_stretchable = true
  btn.style.horizontal_align = "left"
  btn.style.top_padding = 0
  btn.style.bottom_padding = 0
  btn.style.left_padding = 8
  btn.style.right_padding = 8
  return btn
end

local function add_compact_row(scroll_pane, player_state, entry)
  local btn = add_entry_button(scroll_pane, entry, "   " .. entry_breadcrumb(player_state, entry))
  btn.style.font = "default-small"
  btn.style.height = 24
end

-- Button captions stay on one line, so the details go in wrapping labels below.
local function add_detail_label(scroll_pane, text)
  local label = scroll_pane.add({ type = "label", caption = text })
  label.style.single_line = false
  label.style.maximal_width = DETAIL_WIDTH
  label.style.left_padding = 12
end

local function add_detailed_row(scroll_pane, player_state, entry)
  add_entry_button(scroll_pane, entry, "")
  add_detail_label(scroll_pane, entry_breadcrumb(player_state, entry))
  if entry.description ~= "" then
    add_detail_label(scroll_pane, util.truncate(entry.description, DESCRIPTION_MAX))
  end
end

local function add_result_row(scroll_pane, player_state, entry)
  if player_state.ui.layout == "detailed" then
    add_detailed_row(scroll_pane, player_state, entry)
  else
    add_compact_row(scroll_pane, player_state, entry)
  end
end

function M.show_more(player)
  local ui_state = state.get_player_state(player.index).ui
  ui_state.result_limit = (ui_state.result_limit or RESULTS_PAGE_SIZE) + RESULTS_PAGE_SIZE
  M.refresh(player)
end

function M.sync_shortcut(player)
  local player_state = state.get_player_state(player.index)
  local legacy_button = player.gui.top[LEGACY_TOP_BUTTON]
  if legacy_button then
    legacy_button.destroy()
  end
  player.set_shortcut_toggled(M.shortcut_name, player_state.ui.open)
end

function M.build(player)
  local frame = get_frame(player)
  if frame then
    return frame
  end

  frame = player.gui.screen.add({
    type = "frame",
    name = M.names.frame,
    direction = "vertical"
  })
  frame.auto_center = true
  frame.style.minimal_width = 860
  frame.style.minimal_height = 560
  frame.style.maximal_height = 700

  local titlebar = frame.add({
    type = "flow",
    name = M.names.titlebar,
    direction = "horizontal"
  })
  titlebar.drag_target = frame

  titlebar.add({
    type = "label",
    caption = {"rbf.title"},
    style = "frame_title",
    ignored_by_interaction = true
  })

  local spacer = titlebar.add({
    type = "empty-widget",
    ignored_by_interaction = true
  })
  spacer.style.horizontally_stretchable = true
  spacer.style.height = 24
  spacer.drag_target = frame

  -- This icon is black, so it needs a light button to be visible
  local refresh = titlebar.add({
    type = "sprite-button",
    name = M.names.refresh,
    sprite = "utility/refresh",
    style = "tool_button",
    tooltip = {"rbf.refresh"}
  })
  refresh.style.size = 24

  titlebar.add({
    type = "sprite-button",
    name = M.names.layout_toggle,
    sprite = "utility/expand",
    style = "frame_action_button",
    tooltip = {"rbf.layout-toggle-tooltip"}
  })

  titlebar.add({
    type = "sprite-button",
    name = M.names.close,
    sprite = "utility/close",
    style = "frame_action_button",
    tooltip = {"rbf.close"}
  })

  local toolbar = frame.add({
    type = "flow",
    name = M.names.toolbar,
    direction = "horizontal"
  })
  toolbar.style.horizontally_stretchable = true
  toolbar.style.horizontal_spacing = 8

  toolbar.add({
    type = "button",
    name = M.names.back,
    caption = {"rbf.back"}
  })

  local query = toolbar.add({
    type = "textfield",
    name = M.names.query,
    text = ""
  })
  query.style.width = 500

  frame.add({
    type = "label",
    name = M.names.status,
    caption = ""
  })

  local scroll_pane = frame.add({
    type = "scroll-pane",
    name = M.names.results,
    direction = "vertical"
  })
  scroll_pane.style.horizontally_stretchable = true
  scroll_pane.style.vertically_stretchable = true
  scroll_pane.style.minimal_height = 360
  scroll_pane.style.maximal_height = 520

  frame.add({
    type = "label",
    name = M.names.help,
    caption = {"rbf.help"}
  })

  return frame
end

function M.open(player)
  local player_state = state.get_player_state(player.index)
  local frame = M.build(player)

  player_state.ui.open = true
  M.sync_shortcut(player)
  player.opened = frame

  M.refresh(player)

  local toolbar = frame[M.names.toolbar]
  local query_field = toolbar and toolbar[M.names.query]
  if query_field and query_field.valid then
    query_field.focus()
  end
end

function M.close(player)
  local frame = get_frame(player)
  if frame then
    frame.destroy()
  end

  state.reset_ui(player.index)
  M.sync_shortcut(player)
end

function M.refresh(player)
  local frame = M.build(player)
  local player_state = state.get_player_state(player.index)
  local model = get_results_model(player)
  local toolbar = frame[M.names.toolbar]
  local query = toolbar and toolbar[M.names.query]
  local back = toolbar and toolbar[M.names.back]

  if not query or not back then
    error("Recursive Blueprint Finder UI is missing toolbar controls.")
  end

  if query.text ~= (player_state.ui.query or "") then
    query.text = player_state.ui.query or ""
  end

  back.visible = player_state.ui.mode == "browse"

  local titlebar = frame[M.names.titlebar]
  local layout_toggle = titlebar and titlebar[M.names.layout_toggle]
  if layout_toggle then
    layout_toggle.sprite = player_state.ui.layout == "detailed"
      and "utility/collapse"
      or "utility/expand"
  end

  frame[M.names.status].caption = {
    "rbf.status-line",
    tostring(player_state.index.entry_count),
    tostring(model.total_matches),
    status_state_text(player_state.index),
    util.last_rebuild_text(player_state.index.last_rebuild_tick)
  }

  indexer.prioritize_entries(player, model.matches)

  local scroll_pane = frame[M.names.results]
  scroll_pane.clear()

  if player_state.index.rebuilding then
    scroll_pane.add({
      type = "label",
      caption = {"rbf.indexing"}
    })
    return
  end

  local normalized_query = util.normalize(player_state.ui.query)
  if player_state.ui.mode == "search" and normalized_query == "" then
    scroll_pane.add({
      type = "label",
      caption = {"rbf.empty-query"}
    })
    return
  end

  if player_state.ui.mode == "search" and #normalized_query < MIN_QUERY_LENGTH then
    scroll_pane.add({
      type = "label",
      caption = {"rbf.short-query", tostring(MIN_QUERY_LENGTH)}
    })
    return
  end

  if #model.matches == 0 then
    scroll_pane.add({
      type = "label",
      caption = player_state.ui.mode == "browse" and {"rbf.browse-empty"} or {"rbf.no-results"}
    })
    return
  end

  local last_parent = nil
  for index = 1, #model.matches do
    local entry = model.matches[index]

    if player_state.ui.layout ~= "detailed" then
      local parent_key = entry.parent_path_key
      if parent_key ~= last_parent then
        local parent_entry = player_state.index.entry_map[parent_key]
        if parent_entry then
          local header = scroll_pane.add({ type = "label", caption = parent_entry.name })
          header.style.font = "default-bold"
          header.style.top_padding = 4
          header.style.left_padding = 4
        end
        last_parent = parent_key
      end
    end

    add_result_row(scroll_pane, player_state, entry)
  end

  local hidden = model.total_matches - #model.matches
  if hidden > 0 then
    scroll_pane.add({
      type = "button",
      name = M.names.show_more,
      caption = {"rbf.show-more", tostring(hidden)}
    })
  end
end

return M
