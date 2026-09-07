use serde::Deserialize;

use crate::platform::Comment;

#[derive(Debug, Deserialize)]
pub struct Discussion {
    path: String,
    line: i32,
    startline: i32,
    original_line: i32,
    original_start_line: i32,
    comments: Vec<Comment>,
}

