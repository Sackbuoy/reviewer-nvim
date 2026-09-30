mod comment;
mod discussion;
mod file;

use super::reviewer::Reviewer;

// Parses "owner/repo" from a GitHub PR URL like https://github.com/owner/repo/pull/123
fn parse_repo_path(url: &str) -> String {
    let parts: Vec<&str> = url.split('/').collect();
    if parts.len() >= 5 {
        format!("{}/{}", parts[3], parts[4])
    } else {
        String::new()
    }
}
use crate::platform::Review;
use crate::platform::review::Platform;
use crate::platform::util;

pub struct GithubReviewer {
    origin: String,
    bin: String,
    reviews: Vec<Review>,
}

impl GithubReviewer {
    pub fn new(origin: String) -> Result<Self, String> {
        let bin: String;
        match util::find_executable("gh") {
            Some(path_val) => match path_val.to_str() {
                Some(val) => bin = val.to_string(),
                None => return Err("gh executable not found".to_string()),
            },
            None => return Err("gh executable not found".to_string()),
        }

        Ok(GithubReviewer {
            origin,
            bin,
            reviews: Vec::new(),
        })
    }
}

impl Reviewer for GithubReviewer {
    fn set_reviews(&mut self) -> Result<(), String> {
        let args = [
            "pr",
            "list",
            "--json",
            "url",
            "--json",
            "number",
            "--json",
            "state",
            "--json",
            "title",
            "--json",
            "body",
            "--json",
            "headRefName",
            "--json",
            "headRefOid",
            "--json",
            "baseRefName",
        ];

        let stdout: String;
        match util::execute_bin(&self.bin, &args) {
            Ok(val) => stdout = val,
            Err(err) => return Err(err),
        }

        match serde_json::from_str(&stdout) {
            Ok(val) => self.reviews = val,
            Err(err) => {
                return Err(format!("failed to unpack review list json: {}", err));
            }
        };

        for review in &mut self.reviews {
            review.bin = self.bin.clone();
            review.platform = Platform::Github;
            review.repo_path = parse_repo_path(&review.url);
        }

        Ok(())
    }

    fn get_origin(&self) -> &str {
        self.origin.as_str()
    }

    fn get_reviews(&self) -> &Vec<Review> {
        &self.reviews
    }

    fn get_review_by_id(&self, id: i32) -> Option<&Review> {
        self.reviews.iter().find(|r| r.review_id == id)
    }
}
