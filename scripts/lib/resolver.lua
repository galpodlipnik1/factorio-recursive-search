-- Path resolver. Traverses the player blueprint inventory by slot-index path
-- to retrieve a specific blueprint or book record.

---@diagnostic disable: undefined-global
local M = {}

-- First path segment for records in the shared "Game blueprints" library.
-- Paths without it start in the player's own library.
M.GAME_ROOT = "game"

function M.resolve_record_by_path(player, path)
  local records = player.blueprints
  local first = 1
  local record = nil

  if path[1] == M.GAME_ROOT then
    records = game.blueprints
    first = 2
  end

  for depth = first, #path do
    local slot = path[depth]
    if not records then
      return nil
    end

    record = records[slot]
    if not (record and record.valid) then
      return nil
    end

    if depth < #path then
      if record.type ~= "blueprint-book" then
        return nil
      end

      records = record.contents
    end
  end

  return record
end

return M
