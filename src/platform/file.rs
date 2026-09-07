use mlua::prelude::*;
use serde::Deserialize;

#[derive(Debug, Deserialize)]
pub struct File {
    path: String,
    additions: i32,
    deletions: i32,
    #[serde(alias = "changeType")]
    change_type: String,
}

impl IntoLua for File {
    fn into_lua(self, lua: &Lua) -> LuaResult<LuaValue> {
        let table = lua.create_table()?;
        table.set("path", self.path)?;
        table.set("additions", self.additions)?;
        table.set("deletions", self.deletions)?;
        table.set("change_type", self.change_type)?;
        Ok(LuaValue::Table(table))
    }
}
