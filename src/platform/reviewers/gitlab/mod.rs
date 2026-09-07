mod comment;
mod discussion;
mod file;

use std::ffi::OsStr;
use std::process::{Command, Output};

use super::reviewer::Reviewer;
use crate::platform::{Comment, Discussion, File, Review};
use crate::platform::util::*;

pub struct GitlabReviewer {
    origin: String,
    bin: String,
    reviews: Vec<Review>,
}

impl GitlabReviewer {
    pub fn new(origin: String) -> Result<Self, String> {
        let executable = "glab";
        let bin: String;
        match find_executable(executable) {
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
        let mut cmd = Command::new(&self.bin);
        let args = [
            "mr", "list",
            "-F", "json",
            "--jq", ".[] | [{title, iid, web_url, state}]",
        ];
        for arg in &args {
            cmd.arg(arg);
        }

        let command_string = format!(
            "{} {}",
            cmd.get_program().to_string_lossy(),
            cmd.get_args()
                .map(OsStr::to_string_lossy)
                .collect::<Vec<_>>()
                .join(" ")
        );

        let output: Output;
        match cmd.output() {
            Ok(val) => output = val,
            Err(err) => return Err(format!(
                "Failed to execute command: {}\nerror: {}",
                command_string, err
            )),
        }

        let stdout: String;
        match String::from_utf8(output.stdout) {
            Ok(val) => stdout = val,
            Err(err) => return Err(format!("failed to read stdout from command: {}", err)),
        };

        if !output.status.success() {
            let stderr: String;
            match String::from_utf8(output.stderr) {
                Ok(val) => stderr = val,
                Err(err) => return Err(format!("failed to read stderr from command: {}", err)),
            };
            return Err(format!(
                "Failed to execute command: {}\nstdout: {}\nstderr: {}",
                command_string, stdout, stderr
            ));
        }

        match serde_json::from_str(&stdout) {
            Ok(val) => self.reviews = val,
            Err(err) => return Err(format!("failed to unpack json reviews list: {}", err)),
        };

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

    fn execute_bin(&self, args: &[&str]) -> Result<String, String> {
        todo!()
    }

    fn get_comments_for_review(&self, _review: &Review) -> Result<Vec<Comment>, String> {
        todo!()
    }

    fn get_discussions_for_review(&self, _review: &Review) -> Result<Vec<Discussion>, String> {
        todo!()
    }

    fn get_files_for_review(&self, _review: &Review) -> Result<Vec<File>, String> {
        todo!()
    }
}
