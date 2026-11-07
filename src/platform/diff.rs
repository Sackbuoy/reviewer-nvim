use mlua::prelude::*;

/// A character-level change within a single line.
/// `col_start` and `col_end` are 0-based byte offsets.
/// Used for both new-file (source) and old-file (target) inline highlights.
#[derive(Debug, Clone)]
pub struct InlineChange {
    pub line: i32,
    pub col_start: i32,
    pub col_end: i32,
}

impl IntoLua for InlineChange {
    fn into_lua(self, lua: &Lua) -> LuaResult<LuaValue> {
        let tbl = lua.create_table()?;
        tbl.set("line", self.line)?;
        tbl.set("col_start", self.col_start)?;
        tbl.set("col_end", self.col_end)?;
        Ok(LuaValue::Table(tbl))
    }
}

#[derive(Debug, Clone, Default)]
pub struct FileDiff {
    // ── source-file (new) fields ────────────────────────────────────────────
    /// 1-based line numbers that are pure additions (full-line DiffAdd).
    pub added_lines: Vec<i32>,
    /// 1-based line numbers in the new file where a pure deletion block begins
    /// (gitsigns-style ▾ indicator, no corresponding added line).
    pub deleted_at: Vec<i32>,
    /// Modified lines: the minimal changed byte range in the NEW file's line.
    pub changed_ranges: Vec<InlineChange>,

    // ── target-file (old) fields ────────────────────────────────────────────
    /// 1-based line numbers in the OLD file that were purely deleted
    /// (no matching addition). Rendered as full-line DiffDelete on the target.
    pub deleted_lines: Vec<i32>,
    /// Modified lines: the minimal changed byte range in the OLD file's line.
    /// Rendered as inline DiffText on the target.
    pub old_changed_ranges: Vec<InlineChange>,

    // ── hunk navigation ─────────────────────────────────────────────────────
    /// New-file start line of each diff hunk (from @@ headers), 1-based.
    pub hunk_starts: Vec<i32>,
    /// Optional context text after the second @@ on each hunk header
    /// (e.g. the enclosing function name). Parallel to `hunk_starts`.
    pub hunk_contexts: Vec<String>,
}

impl IntoLua for FileDiff {
    fn into_lua(self, lua: &Lua) -> LuaResult<LuaValue> {
        let tbl = lua.create_table()?;

        let added = lua.create_table()?;
        for (i, line) in self.added_lines.iter().enumerate() {
            added.set(i + 1, *line)?;
        }

        let deleted = lua.create_table()?;
        for (i, line) in self.deleted_at.iter().enumerate() {
            deleted.set(i + 1, *line)?;
        }

        let changed = lua.create_table()?;
        for (i, change) in self.changed_ranges.into_iter().enumerate() {
            changed.set(i + 1, change)?;
        }

        let deleted_lines = lua.create_table()?;
        for (i, line) in self.deleted_lines.iter().enumerate() {
            deleted_lines.set(i + 1, *line)?;
        }

        let old_changed = lua.create_table()?;
        for (i, change) in self.old_changed_ranges.into_iter().enumerate() {
            old_changed.set(i + 1, change)?;
        }

        let hunk_starts_tbl = lua.create_table()?;
        for (i, line) in self.hunk_starts.iter().enumerate() {
            hunk_starts_tbl.set(i + 1, *line)?;
        }
        let hunk_contexts_tbl = lua.create_table()?;
        for (i, ctx) in self.hunk_contexts.iter().enumerate() {
            hunk_contexts_tbl.set(i + 1, ctx.clone())?;
        }

        tbl.set("added_lines", added)?;
        tbl.set("deleted_at", deleted)?;
        tbl.set("changed_ranges", changed)?;
        tbl.set("deleted_lines", deleted_lines)?;
        tbl.set("old_changed_ranges", old_changed)?;
        tbl.set("hunk_starts", hunk_starts_tbl)?;
        tbl.set("hunk_contexts", hunk_contexts_tbl)?;
        Ok(LuaValue::Table(tbl))
    }
}

/// Parse a unified diff string into a FileDiff.
///
/// Source file (new):
///   - `added_lines`    — pure additions
///   - `deleted_at`     — deletion indicators
///   - `changed_ranges` — modified lines, byte range in the new line
///
/// Target file (old):
///   - `deleted_lines`      — purely deleted lines (unmatched `-`)
///   - `old_changed_ranges` — modified lines, byte range in the old line
///
/// NOTE: assumes standard git unified diff order (all `-` before all `+`
/// within a change group).
pub fn parse_unified_diff(diff: &str) -> FileDiff {
    let mut result = FileDiff::default();

    let mut new_line: i32 = 0;
    let mut old_line: i32 = 0;

    // Tracks the context text of the current hunk header; consumed (pushed to
    // hunk_starts/hunk_contexts) on the first actual changed line (+/-) so we
    // jump to the change itself rather than to the context lines before it.
    let mut pending_hunk: Option<String> = None;
    // Context text of the current hunk header, reused for every change group
    // inside it. A git hunk can hold several separate change groups (changes
    // closer than 2x context lines are merged); each one is a navigation stop.
    let mut hunk_ctx = String::new();

    let mut del_contents: Vec<String> = Vec::new();
    let mut del_old_lines: Vec<i32>   = Vec::new(); // old-file line numbers for each `-`
    let mut del_indicator_line: i32   = 0;
    let mut adds: Vec<(i32, String)>  = Vec::new(); // (new_file_line, content)

    for line in diff.lines() {
        if line.starts_with("@@") {
            flush_block(
                &mut del_contents, &mut del_old_lines, del_indicator_line,
                &mut adds, &mut result,
            );
            if let Some(start) = parse_hunk_new_start(line) { new_line = start; }
            if let Some(start) = parse_hunk_old_start(line) { old_line = start; }
            hunk_ctx = parse_hunk_context(line);
            pending_hunk = Some(hunk_ctx.clone());
        } else if line.starts_with("---") || line.starts_with("+++") || line.starts_with('\\') {
            // file header / "\ No newline at end of file" — skip
        } else if let Some(content) = line.strip_prefix('-') {
            if let Some(ctx) = pending_hunk.take() {
                result.hunk_starts.push(new_line);
                result.hunk_contexts.push(ctx);
            }
            if !adds.is_empty() && del_contents.is_empty() {
                flush_block(
                    &mut del_contents, &mut del_old_lines, del_indicator_line,
                    &mut adds, &mut result,
                );
            }
            if del_contents.is_empty() {
                del_indicator_line = new_line;
            }
            del_old_lines.push(old_line);
            del_contents.push(content.to_string());
            old_line += 1;
        } else if let Some(content) = line.strip_prefix('+') {
            if let Some(ctx) = pending_hunk.take() {
                result.hunk_starts.push(new_line);
                result.hunk_contexts.push(ctx);
            }
            adds.push((new_line, content.to_string()));
            new_line += 1;
        } else if line.starts_with(' ') {
            flush_block(
                &mut del_contents, &mut del_old_lines, del_indicator_line,
                &mut adds, &mut result,
            );
            // The next +/- after context starts a new change group.
            pending_hunk = Some(hunk_ctx.clone());
            new_line += 1;
            old_line += 1;
        }
    }

    flush_block(
        &mut del_contents, &mut del_old_lines, del_indicator_line,
        &mut adds, &mut result,
    );

    result
}

/// Flush a pending del/add block into `result`.
///
/// Greedy similarity matching pairs each `-` line with the most similar `+`
/// line.  For each matched pair:
///   - source file gets an inline `changed_ranges` entry (new-file byte range)
///   - target file gets an inline `old_changed_ranges` entry (old-file byte range)
///
/// Unmatched `-` lines:
///   - source file gets a single `deleted_at` sign indicator for the block
///   - target file gets individual `deleted_lines` entries (full-line DiffDelete)
///
/// Unmatched `+` lines become pure `added_lines` on the source file.
fn flush_block(
    del_contents: &mut Vec<String>,
    del_old_lines: &mut Vec<i32>,
    del_indicator_line: i32,
    adds: &mut Vec<(i32, String)>,
    result: &mut FileDiff,
) {
    if del_contents.is_empty() && adds.is_empty() {
        return;
    }

    let n_dels = del_contents.len();
    let n_adds = adds.len();
    let mut del_used = vec![false; n_dels];
    let mut add_used = vec![false; n_adds];
    let mut pairs: Vec<(usize, usize)> = Vec::new();

    loop {
        let mut best: Option<(usize, usize, usize)> = None;
        for i in 0..n_dels {
            if del_used[i] { continue; }
            for j in 0..n_adds {
                if add_used[j] { continue; }
                let sim = similarity(&del_contents[i], &adds[j].1);
                if sim > best.map_or(0, |(s, _, _)| s) {
                    best = Some((sim, i, j));
                }
            }
        }
        match best {
            Some((0, _, _)) | None => break,
            Some((_, i, j)) => {
                del_used[i] = true;
                add_used[j] = true;
                pairs.push((i, j));
            }
        }
    }

    // Matched pairs — inline highlights on both source and target
    for &(di, ai) in &pairs {
        let (add_line, add_content) = &adds[ai];

        // Source file: byte range in the new line
        let (col_start, col_end) = change_range(&del_contents[di], add_content);
        if col_start < col_end {
            result.changed_ranges.push(InlineChange {
                line: *add_line,
                col_start,
                col_end,
            });
        } else {
            // Identical content; treat as a pure addition on the source side
            result.added_lines.push(*add_line);
        }

        // Target file: byte range in the old line
        let (old_col_start, old_col_end) = change_range_old(&del_contents[di], add_content);
        if old_col_start < old_col_end {
            result.old_changed_ranges.push(InlineChange {
                line: del_old_lines[di],
                col_start: old_col_start,
                col_end: old_col_end,
            });
        }
    }

    // Unmatched deletions — sign on source, full-line red on target
    let has_unmatched_del = del_used.iter().any(|&u| !u);
    if has_unmatched_del {
        let indicator = if pairs.is_empty() {
            del_indicator_line
        } else {
            let last_ai = pairs.iter().map(|&(_, ai)| ai).max().unwrap();
            adds[last_ai].0 + 1
        };
        result.deleted_at.push(indicator);

        for (i, &old_ln) in del_old_lines.iter().enumerate() {
            if !del_used[i] {
                result.deleted_lines.push(old_ln);
            }
        }
    }

    // Unmatched additions — pure additions on source
    for (j, (line, _)) in adds.iter().enumerate() {
        if !add_used[j] {
            result.added_lines.push(*line);
        }
    }

    del_old_lines.clear();
    del_contents.clear();
    adds.clear();
}

/// Number of bytes two strings share (common prefix + suffix).
/// Returns 0 if either string is empty (prevents pairing empty lines).
fn similarity(a: &str, b: &str) -> usize {
    if a.is_empty() || b.is_empty() {
        return 0;
    }
    let (col_start, col_end) = change_range(a, b);
    let prefix = col_start as usize;
    let suffix = b.len() - col_end as usize;
    prefix + suffix
}

/// Minimal changed byte range [col_start, col_end) in the NEW string.
fn change_range(old: &str, new: &str) -> (i32, i32) {
    let ob = old.as_bytes();
    let nb = new.as_bytes();
    let prefix = ob.iter().zip(nb.iter()).take_while(|(a, b)| a == b).count();
    let suffix = ob[prefix..].iter().rev()
        .zip(nb[prefix..].iter().rev())
        .take_while(|(a, b)| a == b)
        .count();
    let col_start = prefix as i32;
    let col_end   = (nb.len() - suffix) as i32;
    (col_start, col_end.max(col_start))
}

/// Minimal changed byte range [col_start, col_end) in the OLD string.
fn change_range_old(old: &str, new: &str) -> (i32, i32) {
    let ob = old.as_bytes();
    let nb = new.as_bytes();
    let prefix = ob.iter().zip(nb.iter()).take_while(|(a, b)| a == b).count();
    let suffix = ob[prefix..].iter().rev()
        .zip(nb[prefix..].iter().rev())
        .take_while(|(a, b)| a == b)
        .count();
    let col_start = prefix as i32;
    let col_end   = (ob.len() - suffix) as i32;
    (col_start, col_end.max(col_start))
}

/// Given a raw unified diff and a target new-file line number, returns the
/// `(new_line, old_line)` pair needed for a GitLab diff-note position:
///
/// - Added lines (`+`): `(Some(new_line), None)` — no old counterpart.
/// - Context lines (` `): `(Some(new_line), Some(old_line))` — GitLab requires
///   both for unchanged lines or the `line_code` validation fails.
/// - Returns `None` when the line is not inside any hunk (cannot be commented on).
pub fn resolve_new_line(diff: &str, target: i32) -> Option<(Option<i32>, Option<i32>)> {
    let mut new_line: i32 = 0;
    let mut old_line: i32 = 0;

    for raw in diff.lines() {
        if raw.starts_with("@@") {
            if let Some(s) = parse_hunk_new_start(raw) { new_line = s; }
            if let Some(s) = parse_hunk_old_start(raw) { old_line = s; }
        } else if raw.starts_with("---") || raw.starts_with("+++") || raw.starts_with('\\') {
            // skip file headers and "no newline" markers
        } else if raw.starts_with('+') {
            if new_line == target { return Some((Some(new_line), None)); }
            new_line += 1;
        } else if raw.starts_with('-') {
            old_line += 1;
        } else if raw.starts_with(' ') {
            if new_line == target { return Some((Some(new_line), Some(old_line))); }
            new_line += 1;
            old_line += 1;
        }
    }
    None
}

/// Optional context text after the second @@ on a hunk header.
/// "@@ -10,7 +12,9 @@ fn my_func" → "fn my_func"
fn parse_hunk_context(header: &str) -> String {
    let rest = header.strip_prefix("@@").unwrap_or("");
    if let Some(pos) = rest.find("@@") {
        return rest[pos + 2..].trim().to_string();
    }
    String::new()
}

/// New-file start line from a unified diff hunk header.
/// "@@ -10,7 +12,9 @@" → Some(12)
fn parse_hunk_new_start(header: &str) -> Option<i32> {
    let pos = header.find(" +")?;
    let rest = &header[pos + 2..];
    let end = rest.find(|c: char| c == ',' || c == ' ').unwrap_or(rest.len());
    rest[..end].parse::<i32>().ok()
}

/// Old-file start line from a unified diff hunk header.
/// "@@ -10,7 +12,9 @@" → Some(10)
fn parse_hunk_old_start(header: &str) -> Option<i32> {
    let pos = header.find(" -")?;
    let rest = &header[pos + 2..];
    let end = rest.find(|c: char| c == ',' || c == ' ').unwrap_or(rest.len());
    rest[..end].parse::<i32>().ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn each_change_group_in_one_hunk_is_a_hunk_start() {
        // One git hunk (context lines between changes are short) with two
        // separate change groups: lines 2 and 6 of the new file.
        let diff = "\
--- a/f
+++ b/f
@@ -1,7 +1,7 @@ fn ctx
 a
-b
+B
 c
 d
 e
-f
+F
 g
";
        let d = parse_unified_diff(diff);
        assert_eq!(d.hunk_starts, vec![2, 6]);
        assert_eq!(d.hunk_contexts, vec!["fn ctx".to_string(), "fn ctx".to_string()]);
    }

    #[test]
    fn contiguous_changes_are_one_start() {
        let diff = "@@ -1,3 +1,3 @@\n a\n-b\n-c\n+B\n+C\n d\n";
        assert_eq!(parse_unified_diff(diff).hunk_starts, vec![2]);
    }

    #[test]
    fn removed_line_followed_by_reformatted_lines_is_not_skipped() {
        // struct field removed, remaining fields re-aligned (all -/+ pairs)
        let diff = "@@ -10,8 +10,7 @@ struct S\n struct S {\n-    a: i32,\n-    bb: i32,\n-    ccc: i32,\n+    bb:  i32,\n+    ccc: i32,\n     d: i32,\n }\n";
        let d = parse_unified_diff(diff);
        assert_eq!(d.hunk_starts, vec![11]);
    }

    #[test]
    fn pure_deletion_group_is_a_start() {
        let diff = "@@ -1,4 +1,3 @@\n a\n-b\n c\n d\n";
        assert_eq!(parse_unified_diff(diff).hunk_starts, vec![2]);
    }
}
