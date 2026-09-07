use mlua::prelude::*;
use serde::{Deserialize, Deserializer};

use crate::platform::Comment;

#[derive(Deserialize)]
struct CommentsNodes {
    nodes: Vec<Comment>,
}

fn deserialize_comments<'de, D: Deserializer<'de>>(d: D) -> Result<Vec<Comment>, D::Error> {
    CommentsNodes::deserialize(d).map(|c| c.nodes)
}

#[derive(Debug, Deserialize)]
pub struct Discussion {
    path: String,
    line: i32,
    #[serde(rename = "startLine")]
    start_line: i32,
    #[serde(rename = "originalLine")]
    original_line: i32,
    #[serde(rename = "originalStartLine")]
    original_start_line: Option<i32>,
    #[serde(deserialize_with = "deserialize_comments")]
    comments: Vec<Comment>,
}

impl IntoLua for Discussion {
   fn into_lua(self, lua: &Lua) -> LuaResult<LuaValue> {
       let table = lua.create_table()?;
       table.set("path", self.path)?;
       table.set("line", self.line)?;
       table.set("start_line", self.start_line)?;
       table.set("original_line", self.original_line)?;
       table.set("original_start_line", self.original_start_line)?;
       table.set("comments", self.comments)?;
       Ok(LuaValue::Table(table))
   }
}

