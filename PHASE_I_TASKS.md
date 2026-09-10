# Phase I Tasks — Read-Only Review Experience

**Goal:** User can select a review → see description + comments in a scratch buffer →
select a changed file → jump to that file → select a discussion → jump to the relevant line.

---

## 1. Rust — Add `body` / description field to `Review`

- [x] Add `body: String` field to the `Review` struct in `src/platform/review.rs`
  (deserialize as `body` for GitHub and `description` for GitLab via `#[serde(alias)]`)
- [x] Expose `body` to Lua: add `fields.add_field_method_get("body", ...)` in `Review`'s
  `LuaUserData` impl
- [x] Verify GitHub `pr view --json body` and GitLab `mr list` jq query both include the description

---

## 2. Lua — State module

- [x] Create `lua/reviewer-nvim/state.lua` to hold:
  - `active_review` — the currently selected `Review` userdata object
  - `comments` — top-level comments table
  - `discussions` — discussions table
  - `files` — changed files table
- [x] Expose `M.set(review, comments, discussions, files)` and `M.get()` helpers

---

## 3. Lua — Complete `select_review` flow

- [x] After the picker resolves, call `reviewer:get_comments_for_review(review.review_id)`,
  `get_discussions_for_review`, and `get_files_for_review` on the reviewer
- [x] Store results in `state`
- [x] Open the review description buffer (see task 4)

---

## 4. Lua — Review description buffer

- [x] Create `lua/reviewer-nvim/ui/description.lua`
- [x] `M.open(review, comments)` opens a scratch buffer (unlisted, `nofile`, read-only)
  and renders:
  - Title, state, URL as a header
  - `body` (review description / MR description)
  - Separator
  - Each top-level comment: author + body
- [x] Set the buffer name to something identifiable (e.g. `reviewer://description`)
- [x] Re-use the buffer if it already exists (don't open duplicates)

---

## 5. Lua — `select_review_file` (`M.select_review_file`)

- [x] Implement `M.select_review_file()` in `init.lua`
- [x] Guard: error/notify if no active review is set in state
- [x] Feed `state.files` into the configured picker; display entries as
  `[+A/-D] path` (additions/deletions counts)
- [x] On selection, open the file with `vim.cmd("edit " .. file.path)` (or equivalent)
- [x] After opening, apply discussion indicators for that file (see task 7)

---

## 6. Lua — `select_review_discussion` (`M.select_review_discussion`)

- [ ] Implement `M.select_review_discussion()` in `init.lua`
- [ ] Guard: error/notify if no active review is set in state
- [ ] Feed `state.discussions` into the configured picker; display each entry as
  `path:line — <first comment preview>`
- [ ] On selection:
  1. Open the file at `discussion.path` with `vim.cmd("edit")`
  2. Jump to `discussion.line` with `vim.api.nvim_win_set_cursor`
  3. Apply discussion indicators for that file (see task 7)

---

## 7. Lua — Discussion line indicators

- [ ] Create `lua/reviewer-nvim/ui/indicators.lua`
- [ ] `M.apply(bufnr, discussions)` iterates discussions for the given file path and
  sets `nvim_buf_set_extmark` virtual text (e.g. `💬 N`) on each discussion line
- [ ] Clear existing indicator extmarks before re-applying (use a named namespace)
- [ ] Call `apply` after opening a file from `select_review_file` and `select_review_discussion`

---

## 8. Lua — Register Neovim user commands

- [ ] Create `lua/reviewer-nvim/commands.lua` (or add to `init.lua` `M.setup`)
- [ ] Register the following commands, all calling the corresponding `M.*` functions:
  - `:SelectReview`
  - `:SelectReviewFile`
  - `:SelectReviewDiscussion`
  - `:ShowReviewDescription`  → opens/re-focuses the description buffer from state

---

## 9. Lua — `show_review_description` (`M.show_review_description`)

- [ ] Implement `M.show_review_description()` in `init.lua`
- [ ] Guard: notify if no active review
- [ ] Re-open / switch to the description buffer (from state or re-render)

---

## 10. Polish / validation

- [ ] Confirm `cargo build` still passes with the new `body` field
- [ ] Re-run `test.sh` to verify the Lua path still loads the `.so` correctly
- [ ] Manually test the full flow end-to-end in a real repo (GitLab or GitHub):
  1. `:SelectReview` → description buffer appears
  2. `:SelectReviewFile` → file opens
  3. Discussion indicators visible on correct lines
  4. `:SelectReviewDiscussion` → jumps to correct file + line
  5. `:ShowReviewDescription` → returns to description buffer
