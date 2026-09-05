use serde::Deserialize;
use mlua::prelude::*;

#[derive(Debug, Deserialize)]
pub struct Review {
    #[serde(alias = "iid")]
    #[serde(alias = "number")]
    pub review_id: i32,
    pub state: String,
    pub title: String,
    #[serde(alias = "web_url")]
    pub url: String,
    pub discussions: Option<Vec<Discussion>>,
    pub comments: Option<Vec<Comment>>,
    pub files: Option<Vec<File>>,
}

impl Review {
    fn set_comments(&self) -> Result<(), String> {
        todo!()
    }
    fn get_comments(&self) -> &Vec<Comment> {
        todo!()
    }
    fn set_discussions(&self) -> Result<(), String> {
        todo!()
    }
    fn get_discussions(&self) -> &Vec<Comment> {
        todo!()
    }
    fn get_files(&self) -> &Vec<File> {
        todo!()
    }
    fn set_files(&self) -> &Vec<File> {
        todo!()
    }
}

#[derive(Debug, Deserialize)]
pub struct Discussion {
    path: String,
    line: i32,
    startline: i32,
    originalLine: i32,
    originalStartLine: i32,
    comments: Vec<Comment>,
}

#[derive(Debug, Deserialize)]
#[derive(Clone)]
pub struct Comment {
    author: String,
    body: String,
}

#[derive(Debug, Deserialize)]
pub struct File {
    path: String,
    additions: i32,
    deletions: i32,
    #[serde(alias = "changeType")]
    change_type: String, 
}


impl IntoLua for Comment {
   fn into_lua(self, lua: &Lua) -> LuaResult<LuaValue> {
       let table = lua.create_table()?;
       table.set("author", self.author)?;
       table.set("body", self.body)?;
       Ok(LuaValue::Table(table))
   }
}

