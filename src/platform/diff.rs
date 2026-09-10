use mlua::prelude::*;

#[derive(Debug, Clone, Default)]
pub struct FileDiff {
    pub added_lines: Vec<i32>,
    pub deleted_at: Vec<i32>,
}

impl FileDiff {
    pub fn new(added_lines: Vec<i32>, deleted_at: Vec<i32>) -> Self {
        FileDiff { added_lines, deleted_at }
    }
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

        tbl.set("added_lines", added)?;
        tbl.set("deleted_at", deleted)?;
        Ok(LuaValue::Table(tbl))
    }
}

pub fn parse_unified_diff(diff: &str) -> FileDiff {
    let mut added_lines: Vec<i32> = Vec::new();
    let mut deleted_at: Vec<i32> = Vec::new();
    let mut new_line: i32 = 0;
    let mut in_deletion = false;

    for line in diff.lines() {
        if line.starts_with("@@") {
            if let Some(start) = parse_hunk_new_start(line) {
                new_line = start;
            }
            in_deletion = false;
        } else if line.starts_with("---") || line.starts_with("+++") || line.starts_with('\\') {
            // file header lines and "No newline at end of file" — skip
            continue;
        } else if line.starts_with('+') {
            in_deletion = false;
            added_lines.push(new_line);
            new_line += 1;
        } else if line.starts_with('-') {
            if !in_deletion {
                deleted_at.push(new_line);
                in_deletion = true;
            }
            // do not advance new_line: deleted lines don't exist in the new file
        } else if line.starts_with(' ') {
            in_deletion = false;
            new_line += 1;
        }
    }

    FileDiff::new(added_lines, deleted_at)
}

/// Extract the new-file start line from a unified diff hunk header.
/// e.g. "@@ -10,7 +12,9 @@ some context" → Some(12)
fn parse_hunk_new_start(header: &str) -> Option<i32> {
    let pos = header.find(" +")?;
    let rest = &header[pos + 2..];
    let end = rest.find(|c: char| c == ',' || c == ' ').unwrap_or(rest.len());
    rest[..end].parse::<i32>().ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_basic_diff() {
        let diff = "\
@@ -1,5 +1,5 @@
 line 1
-old line 2
+new line 2
 line 3
 line 4
 line 5
";
        let fd = parse_unified_diff(diff);
        assert_eq!(fd.added_lines, vec![2]);
        assert_eq!(fd.deleted_at, vec![2]);
    }

    #[test]
    fn test_pure_addition() {
        let diff = "\
@@ -3,3 +3,5 @@
 line 3
+added a
+added b
 line 4
 line 5
";
        let fd = parse_unified_diff(diff);
        assert_eq!(fd.added_lines, vec![4, 5]);
        assert!(fd.deleted_at.is_empty());
    }

    #[test]
    fn test_pure_deletion() {
        let diff = "\
@@ -1,4 +1,2 @@
 line 1
 line 2
-old line 3
-old line 4
";
        let fd = parse_unified_diff(diff);
        assert!(fd.added_lines.is_empty());
        // deletion block at the end: new_line was 3 when first '-' was seen
        assert_eq!(fd.deleted_at, vec![3]);
    }

    #[test]
    fn test_top_of_file_deletion() {
        let diff = "\
@@ -1,3 +1,2 @@
-deleted first line
 line 1
 line 2
";
        let fd = parse_unified_diff(diff);
        assert!(fd.added_lines.is_empty());
        assert_eq!(fd.deleted_at, vec![1]);
    }
}
