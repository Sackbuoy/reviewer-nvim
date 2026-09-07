mod comment;
mod discussion;
mod file;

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
        let mut cmd = Command::new(&self.bin);
        let args = [
            "pr", "list",
            "--json", "url",
            "--json", "number",
            "--json", "state",
            "--json", "title",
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

        let output = cmd
            .output()
            .expect(format!("Failed to execute command: {}", command_string).as_str());

        if !output.status.success() {
            return Err(format!("Failed to execute command: {}", command_string));
        }

        let stdout: String;
        match String::from_utf8(output.stdout) {
            Ok(val) => stdout = val,
            Err(err) => return Err(format!("failed to read review list utf8: {}", err)),
        };

        match serde_json::from_str(&stdout) {
            Ok(val) => self.reviews = val,
            Err(err) => return Err(format!("failed to unpack review list json: {}", err)),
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
        let mut cmd = Command::new(&self.bin);
        for arg in args {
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

        let output = cmd
            .output()
            .expect(format!("Failed to execute command: {}", command_string).as_str());

        if !output.status.success() {
            return Err(format!("Failed to execute command: {}", command_string));
        }

        match String::from_utf8(output.stdout) {
            Ok(val) => Ok(val),
            Err(err) => Err(format!("failed to read utf8: {}", err)),
        }
    }

    fn get_comments_for_review(&self, review: &Review) -> Result<Vec<Comment>, String> {
        let id = review.review_id.to_string();
        let args = ["pr", "view", &id, "--json", "comments"];

        #[derive(Deserialize)]
        struct CommentsResponse {
            comments: Vec<comment::GithubComment>,
        }

        let stdout = self.execute_bin(&args)
            .map_err(|e| format!("failed to execute command: {}", e))?;

        let resp: CommentsResponse = serde_json::from_str(&stdout)
            .map_err(|e| format!("failed to unpack json comments data: {}", e))?;

        Ok(resp.comments.into_iter().map(Comment::from).collect())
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
            "api", "graphql",
            "-F", "owner={owner}",
            "-F", "repo={repo}",
            "-F", &number_var,
            "-f", &query_field,
        ];

        let stdout = self.execute_bin(&args)
            .map_err(|e| format!("failed to execute command: {}", e))?;

        let v: Value = serde_json::from_str(&stdout)
            .map_err(|e| format!("failed to deserialize discussions response: {}", e))?;

        let nodes = v
            .pointer("/data/repository/pullRequest/reviewThreads/nodes")
            .cloned()
            .unwrap_or(Value::Null);

        let raw: Vec<discussion::GithubDiscussion> = serde_json::from_value(nodes)
            .map_err(|e| format!("failed to parse discussions data: {}", e))?;

        Ok(raw.into_iter().map(Discussion::from).collect())
    }

    fn get_files_for_review(&self, review: &Review) -> Result<Vec<File>, String> {
        let id = review.review_id.to_string();
        let args = ["pr", "view", &id, "--json", "files"];

        #[derive(Deserialize)]
        struct FilesResponse {
            files: Vec<file::GithubFile>,
        }

        let stdout = self.execute_bin(&args)
            .map_err(|e| format!("failed to execute command: {}", e))?;

        let resp: FilesResponse = serde_json::from_str(&stdout)
            .map_err(|e| format!("failed to unpack json files data: {}", e))?;

        Ok(resp.files.into_iter().map(File::from).collect())
    }
}
