-- :checkhealth reviewer-nvim
local M = {}

local h = vim.health

local function run(cmd)
  local ok, res = pcall(function() return vim.system(cmd, { text = true }):wait(10000) end)
  if not ok then return nil, tostring(res) end
  return res
end

local function check_cli(bin, auth_args, login_hint)
  if vim.fn.executable(bin) == 0 then
    h.error(bin .. " is not installed (or not on $PATH)", { "Install it, then run " .. login_hint })
    return
  end
  local version = vim.trim((run({ bin, "--version" }) or {}).stdout or ""):match("[^\n]*")
  h.ok(bin .. " found: " .. (version ~= "" and version or bin))
  local res = run(auth_args)
  if res and res.code == 0 then
    h.ok(bin .. " is logged in")
  else
    h.error(bin .. " is not logged in for this host", { "Run " .. login_hint })
  end
end

function M.check()
  h.start("reviewer-nvim")

  if vim.fn.has("nvim-0.10") == 1 then
    h.ok("Neovim " .. tostring(vim.version()))
  else
    h.error("Neovim 0.10 or newer is required")
  end

  local ok, err = pcall(require, "libreviewer_native")
  if ok then
    h.ok("native library loaded")
  else
    h.error("native library not found or failed to load", {
      "Run ./build.sh in the plugin's directory (lazy.nvim: build = \"./build.sh\")",
      (tostring(err):match("[^\n]*")),
    })
  end

  if vim.api.nvim_get_commands({})["ReviewSelect"] then
    h.ok("setup() has been called (commands are registered)")
  else
    h.warn("commands are not registered", { "Call require(\"reviewer-nvim\").setup({}) in your config" })
  end

  local config = require("reviewer-nvim.config")
  local picker = config.options.picker
  local picker_module = ({ telescope = "telescope", ["fzf-lua"] = "fzf-lua" })[picker]
  if picker == "native" then
    h.ok("picker: native (vim.ui.select)")
  elseif picker_module and pcall(require, picker_module) then
    h.ok("picker: " .. picker)
  elseif picker_module then
    h.error("picker is \"" .. picker .. "\" but " .. picker_module .. " is not installed",
      { "Install it, or set picker = \"native\"" })
  else
    h.error("unknown picker \"" .. tostring(picker) .. "\"", { "Use \"telescope\", \"fzf-lua\" or \"native\"" })
  end

  h.start("reviewer-nvim: current repository")
  if vim.fn.executable("git") == 0 then
    h.error("git is not installed")
    return
  end
  local url, url_err = require("reviewer-nvim.helpers").get_git_upstream_url()
  if not url then
    h.info(url_err .. " (only matters when you run :ReviewSelect here)")
    return
  end
  h.ok("remote: " .. url)
  if url:find("github") then
    check_cli("gh", { "gh", "auth", "status" }, "gh auth login")
  elseif url:find("gitlab") then
    check_cli("glab", { "glab", "auth", "status" }, "glab auth login")
  else
    h.error("this remote is not GitHub or GitLab", { "Only GitHub and GitLab are supported (detected from \"github\"/\"gitlab\" in the URL)" })
  end
end

return M
