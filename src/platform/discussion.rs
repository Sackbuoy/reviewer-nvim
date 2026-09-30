use mlua::prelude::*;

use crate::platform::Comment;

#[derive(Debug, Clone)]
pub struct Discussion {
    pub path: String,
    pub line: i32,
    pub start_line: i32,
    pub original_line: i32,
    pub original_start_line: Option<i32>,
    pub discussion_id: String,
    pub comments: Vec<Comment>,
}

impl Discussion {
    pub fn new(
        path: String,
        line: i32,
        start_line: i32,
        original_line: i32,
        original_start_line: Option<i32>,
        discussion_id: String,
        comments: Vec<Comment>,
    ) -> Self {
        Discussion { path, line, start_line, original_line, original_start_line, discussion_id, comments }
    }
}

impl IntoLua for Discussion {
    fn into_lua(self, lua: &Lua) -> LuaResult<LuaValue> {
        let table = lua.create_table()?;
        table.set("path", self.path)?;
        table.set("line", self.line)?;
        table.set("start_line", self.start_line)?;
        table.set("original_line", self.original_line)?;
        table.set("original_start_line", self.original_start_line)?;
        table.set("discussion_id", self.discussion_id)?;
        table.set("comments", self.comments)?;
        Ok(LuaValue::Table(table))
    }
}
