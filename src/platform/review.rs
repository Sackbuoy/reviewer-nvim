use serde::Deserialize;

#[derive(Debug, Deserialize)]
pub struct Review{
    pub number: i32,
    pub state: String,
    pub title: String,
    pub url: String,
}
