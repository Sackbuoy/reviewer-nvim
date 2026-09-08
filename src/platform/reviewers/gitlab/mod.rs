mod comment;
mod discussion;
mod file;

use std::ffi::OsStr;
use std::process::{Command, Output};

use std::collections::HashMap;

use serde::Deserialize;
use serde_json::Value;

use super::reviewer::Reviewer;
use crate::platform::{Comment, Discussion, File, Review};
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

    fn get_comments_for_review(&self, review: &Review) -> Result<Vec<Comment>, String> {
        let endpoint = format!(
            "projects/:fullpath/merge_requests/{}/discussions",
            review.review_id
        );
        let args = ["api", &endpoint, "--paginate"];

        let stdout = util::execute_bin(&self.bin, &args)
            .map_err(|e| format!("failed to execute comments command: {}", e))?;

        let discussions: Vec<discussion::GitlabDiscussion> = serde_json::from_str(&stdout)
            .map_err(|e| format!("failed to unpack json comments data: {}", e))?;

        Ok(discussions
            .into_iter()
            .filter(|d| d.individual_note)
            .flat_map(Comment::try_from)
            .collect())
    }

    fn get_discussions_for_review(&self, review: &Review) -> Result<Vec<Discussion>, String> {
        let endpoint = format!(
            "projects/:fullpath/merge_requests/{}/discussions",
            review.review_id
        );
        let args = ["api", &endpoint, "--paginate"];

        let stdout = util::execute_bin(&self.bin, &args)
            .map_err(|e| format!("failed to execute discussions command: {}", e))?;

        let raw: Vec<discussion::GitlabDiscussion> = serde_json::from_str(&stdout)
            .map_err(|e| format!("failed to unpack json discussions data: {}", e))?;

        Ok(raw
            .into_iter()
            .filter(|d| !d.individual_note)
            .map(Discussion::from)
            .collect())
    }

    fn get_files_for_review(&self, review: &Review) -> Result<Vec<File>, String> {
        // GraphQL: fetch path, additions, deletions
        let iid = format!("iid={}", review.review_id);
        let query = "query($fullPath: ID!, $iid: String!) { \
            project(fullPath: $fullPath) { \
                mergeRequest(iid: $iid) { \
                    diffStats { path additions deletions } \
                } \
            } \
        }";
        let query_field = format!("query={}", query);

        let graphql_args = [
            "api", "graphql",
            "-F", "fullPath=:fullpath",
            "-f", &iid,
            "-f", &query_field,
        ];

        #[derive(Deserialize)]
        struct DiffStat {
            path: String,
            additions: i32,
            deletions: i32,
        }

        let graphql_stdout = util::execute_bin(&self.bin, &graphql_args)
            .map_err(|e| format!("failed to execute graphql command: {}", e))?;

        let graphql_json: Value = serde_json::from_str(&graphql_stdout)
            .map_err(|e| format!("failed to deserialize graphql response: {}", e))?;

        let diff_stats_raw = graphql_json
            .pointer("/data/project/mergeRequest/diffStats")
            .cloned()
            .unwrap_or(Value::Null);

        let diff_stats: Vec<DiffStat> = serde_json::from_value(diff_stats_raw)
            .map_err(|e| format!("failed to parse diffStats: {}", e))?;

        // fetch change types
        let endpoint = format!("projects/:fullpath/merge_requests/{}/changes", review.review_id);
        let changes_args = ["api", &endpoint];

        #[derive(Deserialize)]
        struct ChangesResponse {
            changes: Vec<file::GitlabFile>,
        }

        let changes_stdout = util::execute_bin(&self.bin, &changes_args)
            .map_err(|e| format!("failed to execute changes command: {}", e))?;

        let changes_resp: ChangesResponse = serde_json::from_str(&changes_stdout)
            .map_err(|e| format!("failed to unpack json changes data: {}", e))?;

        let change_type_map: HashMap<String, String> = changes_resp.changes
            .iter()
            .map(|f| (f.new_path.clone(), f.change_type().to_string()))
            .collect();

        Ok(diff_stats
            .into_iter()
            .map(|stat| {
                let change_type = change_type_map
                    .get(&stat.path)
                    .cloned()
                    .unwrap_or_else(|| "MODIFIED".to_string());
                File::new(stat.path, stat.additions, stat.deletions, change_type)
            })
            .collect())
    }
}
