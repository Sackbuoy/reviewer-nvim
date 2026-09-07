use std::{ffi::OsStr, process::Command};

use serde::Deserialize;
use serde_json::Value;

use super::reviewer::Reviewer;

use crate::platform::{Comment, Discussion, File, Review};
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

        Ok(GithubReviewer{
            origin: origin,
            bin: bin,
            reviews: Vec::new(),
        })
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
            Err(err) => return Err(format!("failed to read review list utf8: {}", err.to_string())),
        };

        match serde_json::from_str(&stdout) {
            Ok(val) => self.reviews = val,
            Err(err) => return Err(format!("failed to unpack review list json: {}\ndata: {}", err.to_string(), stdout)),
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
        for r in &self.reviews {
            if r.review_id == id {
                return Some(r);
            }
        }
        None
    }

    fn execute_bin(&self, args: &[&str]) -> Result<String, String> {
        let mut cmd = Command::new(&self.bin);
        for arg in args {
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

        Ok(stdout)
    }

    fn get_comments_for_review(&self, review: &Review) -> Result<Vec<Comment>, String> {
        let args = [
            "pr",
            "view",
            &review.review_id.to_string(),
            "--json",
            "comments",
        ];

        #[derive(Deserialize)]
        struct CommentsResponse {
            comments: Vec<Comment>,
        }

        let stdout: String;
        match self.execute_bin(&args) {
            Ok(val) => stdout = val,
            Err(err) => return Err(format!("failed to execute command: {}", err.to_string())),
        }

        let resp: CommentsResponse;
        match serde_json::from_str(&stdout) {
            Ok(val) => resp = val,
            Err(err) => return Err(
                format!(
                    "failed to unpack json comments data: {}\ndata: {}",
                    err.to_string(),
                    stdout
                )
            ),
        };

        Ok(resp.comments)
    }

    fn get_discussions_for_review(&self, review: &Review) -> Result<Vec<Discussion>, String> {
           let number_var = format!("number={}", review.review_id);
           let query = "query($owner: String!, $repo: String!, $number: Int!) { \
               repository(owner: $owner, name: $repo) { \
                   pullRequest(number: $number) { \
                       reviewThreads(first: 100) { \
                           nodes { \
                               path line startLine originalLine originalStartLine \
                               comments(first: 100) { \
                                   nodes { author { login } body } \
                               } \
                           } \
                       } \
                   } \
               } \
           }";
           let query_field = format!("query={}", query);

          let args = [
           "api",
           "graphql",
           "-F", "owner={owner}",
           "-F", "repo={repo}",
           "-F", &number_var,    // -F (not -f) so gh treats it as Int, not String
           "-f", &query_field,
       ];


        let stdout: String;
        match self.execute_bin(&args) {
            Ok(val) => stdout = val,
            Err(err) => return Err(format!("failed to execute command: {}", err.to_string())),
        }

        let v: Value;
        match serde_json::from_str(stdout.as_str()) {
            Ok(val) => v = val,
            Err(err) => return Err(format!("failed to deserialize discussions response: {}", err.to_string())),
        }

        let nodes = v
            .pointer("/data/repository/pullRequest/reviewThreads/nodes")
            .cloned()
            .unwrap_or(Value::Null);

        return match serde_json::from_value(nodes) {
            Ok(val) => Ok(val),
            Err(err) => return Err(format!("failed to parse discussions data: {}", err.to_string())),
        }
    }
    fn get_files_for_review(&self, review: &Review) -> Result<Vec<File>, String> {
        let args = [
            "pr",
            "view",
            &review.review_id.to_string(),
            "--json",
            "files",
        ];

        let stdout: String;
        match self.execute_bin(&args) {
            Ok(val) => stdout = val,
            Err(err) => return Err(format!("failed to execute command: {}", err.to_string())),
        }

        #[derive(Deserialize)]
        struct FilesResponse {
            files: Vec<File>,
        }

        let resp: FilesResponse;
        match serde_json::from_str(&stdout) {
            Ok(val) => resp = val,
            Err(err) => return Err(format!("failed to unpack json data: {}", err.to_string())),
        };

        Ok(resp.files)
    }
}
