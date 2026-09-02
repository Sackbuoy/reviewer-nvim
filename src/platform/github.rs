use std::{ffi::OsStr, process::Command};

use super::Reviewer;

use crate::platform::review::Review;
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
            None => return Err("gh executable not found".to_string())
        }

        let mut r = GithubReviewer{
            origin: origin,
            bin: bin,
            reviews: Vec::new(),
        };

        // todo: async?
        match r.set_reviews() {
            Ok(_) => {},
            Err(err) => return Err(format!("error setting reviews: {}", err.to_string())),
        }
        
        Ok(r)
    }
}

impl Reviewer for GithubReviewer {
    fn set_reviews(&mut self) -> Result<(), String> {
        let mut cmd = Command::new(&self.bin);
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
        ];
        for arg in &args {
            cmd.arg(arg);
        }

        let command_string = format!("{} {}",
            cmd.get_program().to_string_lossy(),
            cmd.get_args()
                .map(OsStr::to_string_lossy)
                .collect::<Vec<_>>()
                .join(" ")
        );

        let output = cmd.output()
            .expect(format!("Failed to execute command: {}", command_string).as_str());

        if !output.status.success() {
            return Err(format!("Failed to execute command: {}", command_string));
        }

        let stdout: String;
        match String::from_utf8(output.stdout) {
            Ok(val) => stdout = val,
            Err(err) => return Err(format!("failed to read utf8: {}", err.to_string())),
        };

        match serde_json::from_str(&stdout) {
            Ok(val) => self.reviews = val,
            Err(err) => return Err(format!("failed to unpack json data: {}", err.to_string())),
        };

        Ok(())
    }
    fn get_origin(&self) -> &str {
        self.origin.as_str()
    }

    fn get_reviews(&self) -> &Vec<Review> {
        &self.reviews
    }
}
