use serde::Deserialize;

use crate::platform::File;

// GitLab diffs API uses new_path and boolean flags instead of a changeType string.
// additions/deletions are not included in the diffs endpoint.

#[derive(Deserialize)]
pub(super) struct GitlabFile {
    pub new_path: String,
    pub new_file: bool,
    pub renamed_file: bool,
    pub deleted_file: bool,
}

impl GitlabFile {
    pub(super) fn change_type(&self) -> &'static str {
        if self.new_file {
            "ADDED"
        } else if self.deleted_file {
            "DELETED"
        } else if self.renamed_file {
            "RENAMED"
        } else {
            "MODIFIED"
        }
    }
}

impl From<GitlabFile> for File {
    fn from(f: GitlabFile) -> File {
        let change_type = f.change_type().to_string();
        File::new(f.new_path, 0, 0, change_type)
    }
}
