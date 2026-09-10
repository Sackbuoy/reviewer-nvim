use mlua::prelude::*;

/// A character-level change within a single line.
/// `col_start` and `col_end` are 0-based byte offsets into the new file's line.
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
    /// 1-based line numbers that are pure additions (full-line green highlight).
    pub added_lines: Vec<i32>,
    /// 1-based line numbers in the new file where a pure deletion block begins
    /// (gitsigns-style indicator, no corresponding added line).
    pub deleted_at: Vec<i32>,
    /// Lines that were modified: only the changed byte range is highlighted.
    pub changed_ranges: Vec<InlineChange>,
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

        tbl.set("added_lines", added)?;
        tbl.set("deleted_at", deleted)?;
        tbl.set("changed_ranges", changed)?;
        Ok(LuaValue::Table(tbl))
    }
}

/// Parse a unified diff string into a FileDiff.
///
/// Consecutive `-`/`+` line pairs are treated as modifications and produce an
/// `InlineChange` covering only the bytes that differ.  Unmatched `-` lines
/// produce a deletion indicator; unmatched `+` lines produce a full-line
/// addition highlight.
///
/// NOTE: assumes standard git unified diff order (all `-` before all `+`
/// within a change group).
pub fn parse_unified_diff(diff: &str) -> FileDiff {
    let mut result = FileDiff::default();

    let mut new_line: i32 = 0;

    // Pending block buffers — flushed on every context line or hunk header.
    let mut del_contents: Vec<String> = Vec::new();
    let mut del_indicator_line: i32 = 0; // new_line when the first `-` was seen
    let mut adds: Vec<(i32, String)> = Vec::new(); // (new_file_line, content)

    for line in diff.lines() {
        if line.starts_with("@@") {
            flush_block(
                &mut del_contents, del_indicator_line,
                &mut adds,
                &mut result,
            );
            if let Some(start) = parse_hunk_new_start(line) {
                new_line = start;
            }
        } else if line.starts_with("---") || line.starts_with("+++") || line.starts_with('\\') {
            // file header lines and "\ No newline at end of file" — skip
        } else if let Some(content) = line.strip_prefix('-') {
            // If we already have pending additions and no deletions yet, the
            // additions are standalone (unusual diff order) — flush them first.
            if !adds.is_empty() && del_contents.is_empty() {
                flush_block(&mut del_contents, del_indicator_line, &mut adds, &mut result);
            }
            if del_contents.is_empty() {
                del_indicator_line = new_line;
            }
            del_contents.push(content.to_string());
        } else if let Some(content) = line.strip_prefix('+') {
            adds.push((new_line, content.to_string()));
            new_line += 1;
        } else if line.starts_with(' ') {
            flush_block(
                &mut del_contents, del_indicator_line,
                &mut adds,
                &mut result,
            );
            new_line += 1;
        }
    }

    flush_block(&mut del_contents, del_indicator_line, &mut adds, &mut result);

    result
}

/// Flush a pending del/add block into `result`.
///
/// Rather than naively pairing del[0]↔add[0], we score every (del, add)
/// combination by the number of bytes they share (common prefix + suffix)
/// and greedily match the highest-scoring pairs.  A score of zero means the
/// lines have nothing in common (e.g. an empty deleted line vs. a non-empty
/// added line) and those are left unpaired as pure del/add.
fn flush_block(
    del_contents: &mut Vec<String>,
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

    // Greedy: repeatedly pick the highest-similarity available (del, add) pair.
    loop {
        let mut best: Option<(usize, usize, usize)> = None; // (sim, del_idx, add_idx)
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
            Some((0, _, _)) | None => break, // nothing useful left to pair
            Some((_, i, j)) => {
                del_used[i] = true;
                add_used[j] = true;
                pairs.push((i, j));
            }
        }
    }

    // Emit modifications for each matched pair
    for &(di, ai) in &pairs {
        let (add_line, add_content) = &adds[ai];
        let (col_start, col_end) = change_range(&del_contents[di], add_content);
        if col_start < col_end {
            result.changed_ranges.push(InlineChange {
                line: *add_line,
                col_start,
                col_end,
            });
        } else {
            // Identical content somehow; treat as pure addition.
            result.added_lines.push(*add_line);
        }
    }

    // Unmatched deletions → one indicator
    if del_used.iter().any(|&u| !u) {
        let indicator = if pairs.is_empty() {
            del_indicator_line
        } else {
            // Place the indicator after the last matched addition
            let last_ai = pairs.iter().map(|&(_, ai)| ai).max().unwrap();
            adds[last_ai].0 + 1
        };
        result.deleted_at.push(indicator);
    }

    // Unmatched additions → pure additions
    for (j, (line, _)) in adds.iter().enumerate() {
        if !add_used[j] {
            result.added_lines.push(*line);
        }
    }

    del_contents.clear();
    adds.clear();
}

/// Number of bytes two strings share (common prefix length + common suffix length).
/// Returns 0 if either string is empty, ensuring empty lines are never paired.
fn similarity(a: &str, b: &str) -> usize {
    if a.is_empty() || b.is_empty() {
        return 0;
    }
    let (col_start, col_end) = change_range(a, b);
    let prefix = col_start as usize;
    let suffix = b.len() - col_end as usize;
    prefix + suffix
}

/// Find the minimal changed byte range [col_start, col_end) in `new` relative to `old`.
/// Uses longest-common-prefix/suffix on bytes (Neovim highlight APIs use byte offsets).
fn change_range(old: &str, new: &str) -> (i32, i32) {
    let ob = old.as_bytes();
    let nb = new.as_bytes();

    let prefix = ob.iter().zip(nb.iter()).take_while(|(a, b)| a == b).count();
    let suffix = ob[prefix..].iter().rev()
        .zip(nb[prefix..].iter().rev())
        .take_while(|(a, b)| a == b)
        .count();

    let col_start = prefix as i32;
    let col_end = (nb.len() - suffix) as i32;

    (col_start, col_end.max(col_start))
}

/// Extract the new-file start line from a unified diff hunk header.
/// e.g. "@@ -10,7 +12,9 @@ some context" → Some(12)
fn parse_hunk_new_start(header: &str) -> Option<i32> {
    let pos = header.find(" +")?;
    let rest = &header[pos + 2..];
    let end = rest.find(|c: char| c == ',' || c == ' ').unwrap_or(rest.len());
    rest[..end].parse::<i32>().ok()
}
