use serde::Deserialize;

use crate::platform::{Comment, Discussion};

// GitLab shape:
// { notes: [{ body, author: { username }, position: { new_path, new_line }, system }] }
// system: true entries are GitLab activity events, filter them out.
// path and line live on each note's position rather than the thread itself,
// so we pull them off the first non-system note.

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
    notes: Vec<GitlabNote>,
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

        Discussion::new(path, line, line, line, None, comments)
    }
}
