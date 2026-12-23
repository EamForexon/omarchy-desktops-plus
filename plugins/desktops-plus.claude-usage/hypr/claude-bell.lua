-- Going to the terminal of a Claude Code session that waits for you counts as seeing it: its notice leaves
-- the bar and the bell stops (../bin/claude-bell, which adds the line that loads this file).

local WAITING = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/claude-bell/waiting.json"
local BELL = os.getenv("HOME") .. "/.config/omarchy/plugins/desktops-plus.claude-usage/bin/claude-bell"

hl.on("window.active", function(window)
  if not window or not window.address then
    return
  end
  local address = tostring(window.address):gsub("^0x", "")
  -- Reading the file is cheap; starting the script on every focus change is not.
  local file = io.open(WAITING, "r")
  if not file then
    return
  end
  local waiting = file:read("a") or ""
  file:close()
  if waiting:find(address, 1, true) then
    hl.exec_cmd(BELL .. " seen " .. address)
  end
end)
