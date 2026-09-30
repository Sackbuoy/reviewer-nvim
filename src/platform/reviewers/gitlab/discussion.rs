use serde::Deserialize;

use crate::platform::{Comment, Discussion};


// GitLab shape:
// { notes: [{ body, author: { username }, position: { new_path, new_line }, system }] }

#[derive(Deserialize)]
struct NoteAuthor {
    username: String,
}

#[derive(Deserialize)]
struct NotePosition {
    new_path: Option<String>,
    new_line: Option<i32>,
}

#[derive(Deserialize)]
struct GitlabNote {
    body: String,
    author: NoteAuthor,
    position: Option<NotePosition>,
    system: bool,
}

#[derive(Deserialize)]
pub(super) struct GitlabDiscussion {
    pub(super) individual_note: bool,
    notes: Vec<GitlabNote>,
}

// For individual_note discussions, extract the single non-system note as a Comment.
// Returns None if the note is a system note, so flat_map skips it cleanly.
impl TryFrom<GitlabDiscussion> for Comment {
    type Error = ();

    fn try_from(g: GitlabDiscussion) -> Result<Comment, ()> {
        g.notes
            .into_iter()
            .find(|n| !n.system)
            .map(|n| Comment::new(n.author.username, n.body))
            .ok_or(())
    }
}

impl From<GitlabDiscussion> for Discussion {
    fn from(g: GitlabDiscussion) -> Discussion {
        let notes: Vec<GitlabNote> = g.notes.into_iter().filter(|n| !n.system).collect();

        let path = notes.first()
            .and_then(|n| n.position.as_ref())
            .and_then(|p| p.new_path.clone())
            .unwrap_or_default();

        let line = notes.first()
            .and_then(|n| n.position.as_ref())
            .and_then(|p| p.new_line)
            .unwrap_or(0);

        let comments = notes
            .into_iter()
            .map(|n| Comment::new(n.author.username, n.body))
            .collect();

        Discussion::new(path, line, line, line, None, String::new(), comments)
    }
}
