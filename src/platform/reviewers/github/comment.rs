use serde::Deserialize;

use crate::platform::Comment;

#[derive(Deserialize)]
struct GithubAuthor {
    login: String,
}

#[derive(Deserialize)]
pub(super) struct GithubComment {
    author: GithubAuthor,
    body: String,
}

impl From<GithubComment> for Comment {
    fn from(c: GithubComment) -> Comment {
        Comment::new(c.author.login, c.body)
    }
}
