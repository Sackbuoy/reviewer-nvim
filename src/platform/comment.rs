use mlua::prelude::*;
use serde::{Deserialize, Deserializer};

#[derive(Deserialize)]
struct AuthorField {
    login: String,
}

fn deserialize_author<'de, D: Deserializer<'de>>(d: D) -> Result<String, D::Error> {
    AuthorField::deserialize(d).map(|a| a.login)
}

#[derive(Debug, Deserialize, Clone)]
pub struct Comment {
    #[serde(deserialize_with = "deserialize_author")]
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

