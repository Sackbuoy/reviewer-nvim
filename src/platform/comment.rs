use mlua::prelude::*;

#[derive(Debug, Clone)]
pub struct Comment {
    pub author: String,
    pub body: String,
    /// GitLab only: the discussion ID this comment belongs to, used for
    /// targeted replies to individual (top-level) notes on the description page.
    pub discussion_id: Option<String>,
}

impl Comment {
    pub fn new(author: String, body: String) -> Self {
        Comment { author, body, discussion_id: None }
    }

    pub fn new_with_discussion_id(author: String, body: String, id: String) -> Self {
        Comment { author, body, discussion_id: Some(id) }
    }
}

impl IntoLua for Comment {
    fn into_lua(self, lua: &Lua) -> LuaResult<LuaValue> {
        let table = lua.create_table()?;
        table.set("author", self.author)?;
        table.set("body", self.body)?;
        table.set("discussion_id", self.discussion_id)?;
        Ok(LuaValue::Table(table))
    }
}
