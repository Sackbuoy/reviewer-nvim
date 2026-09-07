use mlua::prelude::*;

#[derive(Debug, Clone)]
pub struct Comment {
    pub author: String,
    pub body: String,
}

impl Comment {
    pub fn new(author: String, body: String) -> Self {
        Comment { author, body }
    }
}

impl IntoLua for Comment {
    fn into_lua(self, lua: &Lua) -> LuaResult<LuaValue> {
        let table = lua.create_table()?;
        table.set("author", self.author)?;
        table.set("body", self.body)?;
        Ok(LuaValue::Table(table))
    }
}
