use serde::Deserialize;

use crate::platform::Comment;

#[derive(Deserialize)]
struct GitlabAuthor {
    username: String,
}

#[derive(Deserialize)]
pub(super) struct GitlabComment {
    author: GitlabAuthor,
    body: String,
}

impl From<GitlabComment> for Comment {
    fn from(c: GitlabComment) -> Comment {
        Comment::new(c.author.username, c.body)
    }
}
