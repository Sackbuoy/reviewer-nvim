use serde::Deserialize;

use crate::platform::File;

#[derive(Deserialize)]
pub(super) struct GithubFile {
    pub path: String,
    pub additions: i32,
    pub deletions: i32,
    #[serde(rename = "changeType")]
    pub change_type: String,
}

impl From<GithubFile> for File {
    fn from(f: GithubFile) -> File {
        File::new(f.path, f.additions, f.deletions, f.change_type)
    }
}
