use mlua::prelude::*;
use serde::Deserialize;

#[derive(Debug, Deserialize)]
#[derive(Clone)]
pub struct Comment {
    author: String,
    body: String,
}

impl IntoLua for Comment {
   fn into_lua(self, lua: &Lua) -> LuaResult<LuaValue> {
       let table = lua.create_table()?;
       table.set("author", self.author)?;
       table.set("body", self.body)?;
       Ok(LuaValue::Table(table))
   }
}

