use serde::Deserialize;

#[derive(Debug, Deserialize)]
pub struct File {
    path: String,
    additions: i32,
    deletions: i32,
    #[serde(alias = "changeType")]
    change_type: String, 
}
