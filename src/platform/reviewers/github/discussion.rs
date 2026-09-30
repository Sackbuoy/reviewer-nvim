use serde::{Deserialize, Deserializer};

use crate::platform::{Comment, Discussion};

// Private helper structs for the GitHub JSON shape:
// comments: { nodes: [{ author: { login }, body }] }

#[derive(Deserialize)]
struct DiscussionAuthor {
    login: String,
}

#[derive(Deserialize)]
struct DiscussionComment {
    author: DiscussionAuthor,
    body: String,
}

#[derive(Deserialize)]
struct CommentsNodes {
    nodes: Vec<DiscussionComment>,
}

fn deserialize_comments<'de, D: Deserializer<'de>>(d: D) -> Result<Vec<Comment>, D::Error> {
    CommentsNodes::deserialize(d).map(|cn| {
        cn.nodes
            .into_iter()
            .map(|c| Comment::new(c.author.login, c.body))
            .collect()
    })
}

#[derive(Deserialize)]
pub(super) struct GithubDiscussion {
    pub path: String,
    pub line: i32,
    #[serde(rename = "startLine")]
    pub start_line: i32,
    #[serde(rename = "originalLine")]
    pub original_line: i32,
    #[serde(rename = "originalStartLine")]
    pub original_start_line: Option<i32>,
    #[serde(deserialize_with = "deserialize_comments")]
    pub comments: Vec<Comment>,
}

impl From<GithubDiscussion> for Discussion {
    fn from(g: GithubDiscussion) -> Discussion {
        Discussion::new(
            g.path,
            g.line,
            g.start_line,
            g.original_line,
            g.original_start_line,
            String::new(),
            g.comments,
        )
    }
}
