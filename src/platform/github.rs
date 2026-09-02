use crate::platform::find_executable;

use super::Reviewer;

pub struct GithubReviewer {
    origin: String,
    bin: String,
}

impl GithubReviewer {
    pub fn new(origin: String) -> Result<Self, String> {
        let bin: String;
        match find_executable("gh") {
            Some(path_val) => match path_val.to_str() {
                Some(val) => bin = val.to_string(),
                None => return Err("gh executable not found".to_string()),
            },
            None => return Err("gh executable not found".to_string())
        }

        Ok(GithubReviewer{
            origin: origin,
            bin: bin,
        })
    }
}

impl Reviewer for GithubReviewer {
    fn list_reviews(&self) -> Vec<String> {
        todo!()
    }
    fn get_origin(&self) -> &str {
        self.origin.as_str()
    }
}
