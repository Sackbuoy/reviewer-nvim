mod comment;
mod discussion;
mod file;

use super::reviewer::Reviewer;
use crate::platform::Review;
use crate::platform::review::Platform;
use crate::platform::util;

pub struct GitlabReviewer {
    origin: String,
    bin: String,
    reviews: Vec<Review>,
}

impl GitlabReviewer {
    pub fn new(origin: String) -> Result<Self, String> {
        let executable = "glab";
        let bin: String;
        match util::find_executable(executable) {
            Some(path_val) => match path_val.to_str() {
                Some(val) => bin = val.to_string(),
                None => return Err(format!("{} executable not found", executable)),
            },
            None => return Err(format!("{} executable not found", executable)),
        }

        Ok(GitlabReviewer {
            origin,
            bin,
            reviews: Vec::new(),
        })
    }
}

impl Reviewer for GitlabReviewer {
    fn set_reviews(&mut self) -> Result<(), String> {
        let args = [
            "mr",
            "list",
            "--per-page",
            "100",
            "-F",
            "json",
            "--jq",
            "[.[] | {title, iid, web_url, state, description, source_branch, target_branch, author: (.author.username // \"\"), head_sha: .diff_refs.head_sha, base_sha: .diff_refs.base_sha, start_sha: .diff_refs.start_sha}]",
        ];

        let stdout = util::execute_bin(&self.bin, &args)
            .map_err(|e| format!("failed to execute reviews command: {}", e))?;

        match serde_json::from_str(&stdout) {
            Ok(val) => self.reviews = val,
            Err(err) => {
                return Err(format!("failed to unpack json reviews list: {}", err));
            }
        };

        for review in &mut self.reviews {
            review.bin = self.bin.clone();
            review.platform = Platform::Gitlab;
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
