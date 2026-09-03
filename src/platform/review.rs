use serde::Deserialize;

#[derive(Debug, Deserialize)]
pub struct Review {
    #[serde(alias = "iid")]
    pub number: i32,
    pub state: String,
    pub title: String,
    #[serde(alias = "web_url")]
    pub url: String,
}
