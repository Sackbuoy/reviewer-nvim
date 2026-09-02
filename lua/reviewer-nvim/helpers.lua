-- Returns the upstream (origin) URL of the git repo in the current
-- working directory, or nil + error message on failure.
function get_git_upstream_url()
  local handle = io.popen("git config --get remote.origin.url 2>&1")
  if not handle then
    return nil, "failed to invoke git"
  end

  local result = handle:read("*a")
  local ok, _, code = handle:close()

  result = result:gsub("%s+$", "") -- trim trailing whitespace/newline

  if not ok or code ~= 0 or result == "" then
    return nil, "no upstream URL found (not a git repo, or no origin set): " .. result
  end

  return result
end
