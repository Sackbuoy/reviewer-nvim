use mlua::prelude::*;

#[derive(Debug, Clone)]
pub struct File {
    pub path: String,
    pub additions: i32,
    pub deletions: i32,
    pub change_type: String,
}

impl File {
    pub fn new(path: String, additions: i32, deletions: i32, change_type: String) -> Self {
        File { path, additions, deletions, change_type }
    }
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
