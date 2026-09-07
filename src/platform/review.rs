use serde::Deserialize;

use crate::platform::{Comment, Discussion, File};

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

