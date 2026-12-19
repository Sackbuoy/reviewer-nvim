use std::collections::HashMap;

use mlua::prelude::*;
use serde::Deserialize;
use serde_json::Value;

use crate::platform::{Comment, Discussion, File, FileDiff};
use crate::platform::diff::{parse_unified_diff, resolve_new_line};
use crate::platform::git::Git;
use crate::platform::util;

/// Deserialize a JSON string-or-null as String, treating null as ""
fn null_as_empty<'de, D: serde::Deserializer<'de>>(d: D) -> Result<String, D::Error> {
    Ok(Option::<String>::deserialize(d)?.unwrap_or_default())
}

#[derive(Debug, Default, Clone, Copy)]
pub enum Platform {
    #[default]
    Github,
    Gitlab,
}

#[derive(Debug, Clone, Deserialize)]
pub struct Review {
    #[serde(alias = "iid")]
    #[serde(alias = "number")]
    pub review_id: i32,
    pub state: String,
    pub title: String,
    #[serde(alias = "web_url")]
    pub url: String,
    #[serde(alias = "body")]
    pub description: String,
    #[serde(alias = "headRefName")]
    pub source_branch: String,
    #[serde(alias = "baseRefName")]
    pub target_branch: String,
    /// Head commit SHA. GitHub: deserialized from headRefOid. GitLab: set from
    /// diff_refs.head_sha (jq-flattened to `head_sha` in the response).
    #[serde(alias = "headRefOid", alias = "head_sha", default, deserialize_with = "null_as_empty")]
    pub head_sha: String,
    /// Display name of the PR/MR author (login for GitHub, username for GitLab).
    #[serde(default, deserialize_with = "null_as_empty")]
    pub author: String,
    /// GitLab diff refs — needed to create new line discussions.
    #[serde(alias = "base_sha", default, deserialize_with = "null_as_empty")]
    pub diff_base_sha: String,
    #[serde(alias = "start_sha", default, deserialize_with = "null_as_empty")]
    pub diff_start_sha: String,

    #[serde(skip)]
    pub bin: String,
    #[serde(skip)]
    pub platform: Platform,
    #[serde(skip)]
    pub repo_path: String,
    #[serde(skip)]
    pub comments: Vec<Comment>,
    #[serde(skip)]
    pub discussions: Vec<Discussion>,
    #[serde(skip)]
    pub changed_files: Vec<File>,
    #[serde(skip)]
    pub discussions_map: HashMap<String, Discussion>,
}

impl Review {
    pub fn fetch_comments(&self) -> Result<Vec<Comment>, String> {
        match self.platform {
            Platform::Github => {
                let id = self.review_id.to_string();
                let args = ["pr", "view", &id, "--json", "comments"];

                #[derive(Deserialize)]
                struct Author { login: String }
                #[derive(Deserialize)]
                struct GhComment { author: Author, body: String }
                #[derive(Deserialize)]
                struct CommentsResponse { comments: Vec<GhComment> }

                let stdout = util::execute_bin(&self.bin, &args)
                    .map_err(|e| format!("failed to execute command: {}", e))?;
                let resp: CommentsResponse = serde_json::from_str(&stdout)
                    .map_err(|e| format!("failed to unpack json comments data: {}", e))?;
                Ok(resp.comments.into_iter().map(|c| Comment::new(c.author.login, c.body)).collect())
            }
            Platform::Gitlab => {
                let endpoint = format!(
                    "projects/:fullpath/merge_requests/{}/discussions",
                    self.review_id
                );
                let args = ["api", &endpoint, "--paginate"];

                #[derive(Deserialize)]
                struct Author { username: String }
                #[derive(Deserialize)]
                struct Note { body: String, author: Author, system: bool }
                #[derive(Deserialize)]
                struct GlDiscussion { id: String, individual_note: bool, notes: Vec<Note> }

                let stdout = util::execute_bin(&self.bin, &args)
                    .map_err(|e| format!("failed to execute comments command: {}", e))?;
                let discussions: Vec<GlDiscussion> = serde_json::from_str(&stdout)
                    .map_err(|e| format!("failed to unpack json comments data: {}", e))?;
                Ok(discussions
                    .into_iter()
                    .filter(|d| d.individual_note)
                    .filter_map(|d| {
                        let id = d.id;
                        d.notes.into_iter().find(|n| !n.system)
                            .map(|n| Comment::new_with_discussion_id(n.author.username, n.body, id))
                    })
                    .collect())
            }
        }
    }

    pub fn fetch_discussions(&self) -> Result<Vec<Discussion>, String> {
        match self.platform {
            Platform::Github => {
                let number_var = format!("number={}", self.review_id);
                let query = "query($owner: String!, $repo: String!, $number: Int!) { \
                    repository(owner: $owner, name: $repo) { \
                        pullRequest(number: $number) { \
                            reviewThreads(first: 100) { \
                                nodes { \
                                    path line startLine originalLine originalStartLine \
                                    comments(first: 100) { \
                                        nodes { databaseId author { login } body } \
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

                #[derive(Deserialize)]
                struct DiscussionAuthor { login: String }
                #[derive(Deserialize)]
                struct DiscussionComment {
                    #[serde(rename = "databaseId")]
                    database_id: i64,
                    author: DiscussionAuthor,
                    body: String,
                }
                #[derive(Deserialize)]
                struct CommentsNodes { nodes: Vec<DiscussionComment> }
                #[derive(Deserialize)]
                struct GhDiscussion {
                    path: String,
                    line: i32,
                    #[serde(rename = "startLine")]
                    start_line: i32,
                    #[serde(rename = "originalLine")]
                    original_line: i32,
                    #[serde(rename = "originalStartLine")]
                    original_start_line: Option<i32>,
                    comments: CommentsNodes,
                }

                let stdout = util::execute_bin(&self.bin, &args)
                    .map_err(|e| format!("failed to execute command: {}", e))?;
                let v: Value = serde_json::from_str(&stdout)
                    .map_err(|e| format!("failed to deserialize discussions response: {}", e))?;
                let nodes = v
                    .pointer("/data/repository/pullRequest/reviewThreads/nodes")
                    .cloned()
                    .unwrap_or(Value::Null);
                let raw: Vec<GhDiscussion> = serde_json::from_value(nodes)
                    .map_err(|e| format!("failed to parse discussions data: {}", e))?;
                Ok(raw.into_iter().map(|g| {
                    let discussion_id = g.comments.nodes.first()
                        .map(|c| c.database_id.to_string())
                        .unwrap_or_default();
                    let comments = g.comments.nodes.into_iter()
                        .map(|c| Comment::new(c.author.login, c.body))
                        .collect();
                    Discussion::new(g.path, g.line, g.start_line, g.original_line, g.original_start_line, discussion_id, comments)
                }).collect())
            }
            Platform::Gitlab => {
                let endpoint = format!(
                    "projects/:fullpath/merge_requests/{}/discussions",
                    self.review_id
                );
                let args = ["api", &endpoint, "--paginate"];

                #[derive(Deserialize)]
                struct Author { username: String }
                #[derive(Deserialize)]
                struct NotePosition { new_path: Option<String>, new_line: Option<i32> }
                #[derive(Deserialize)]
                struct Note { body: String, author: Author, position: Option<NotePosition>, system: bool }
                #[derive(Deserialize)]
                struct GlDiscussion { id: String, individual_note: bool, notes: Vec<Note> }

                let stdout = util::execute_bin(&self.bin, &args)
                    .map_err(|e| format!("failed to execute discussions command: {}", e))?;
                let raw: Vec<GlDiscussion> = serde_json::from_str(&stdout)
                    .map_err(|e| format!("failed to unpack json discussions data: {}", e))?;
                Ok(raw.into_iter().filter(|d| !d.individual_note).map(|g| {
                    let discussion_id = g.id;
                    let notes: Vec<Note> = g.notes.into_iter().filter(|n| !n.system).collect();
                    let path = notes.first()
                        .and_then(|n| n.position.as_ref())
                        .and_then(|p| p.new_path.clone())
                        .unwrap_or_default();
                    let line = notes.first()
                        .and_then(|n| n.position.as_ref())
                        .and_then(|p| p.new_line)
                        .unwrap_or(0);
                    let comments = notes.into_iter()
                        .map(|n| Comment::new(n.author.username, n.body))
                        .collect();
                    Discussion::new(path, line, line, line, None, discussion_id, comments)
                }).collect())
            }
        }
    }

    pub fn fetch_changed_files(&self) -> Result<Vec<File>, String> {
        match self.platform {
            Platform::Github => {
                let id = self.review_id.to_string();
                let args = ["pr", "view", &id, "--json", "files"];

                #[derive(Deserialize)]
                struct GhFile {
                    path: String,
                    additions: i32,
                    deletions: i32,
                    #[serde(rename = "changeType")]
                    change_type: String,
                }
                #[derive(Deserialize)]
                struct FilesResponse { files: Vec<GhFile> }

                let stdout = util::execute_bin(&self.bin, &args)
                    .map_err(|e| format!("failed to execute command: {}", e))?;
                let resp: FilesResponse = serde_json::from_str(&stdout)
                    .map_err(|e| format!("failed to unpack json files data: {}", e))?;
                Ok(resp.files.into_iter()
                    .map(|f| File::new(f.path, f.additions, f.deletions, f.change_type))
                    .collect())
            }
            Platform::Gitlab => {
                let iid = format!("iid={}", self.review_id);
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
                struct DiffStat { path: String, additions: i32, deletions: i32 }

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

                let endpoint = format!("projects/:fullpath/merge_requests/{}/changes", self.review_id);
                let changes_args = ["api", &endpoint];

                #[derive(Deserialize)]
                struct GlFile { new_path: String, new_file: bool, renamed_file: bool, deleted_file: bool }
                #[derive(Deserialize)]
                struct ChangesResponse { changes: Vec<GlFile> }

                let changes_stdout = util::execute_bin(&self.bin, &changes_args)
                    .map_err(|e| format!("failed to execute changes command: {}", e))?;
                let changes_resp: ChangesResponse = serde_json::from_str(&changes_stdout)
                    .map_err(|e| format!("failed to unpack json changes data: {}", e))?;

                let change_type_map: HashMap<String, String> = changes_resp.changes
                    .iter()
                    .map(|f| {
                        let ct = if f.new_file { "ADDED" }
                                 else if f.deleted_file { "DELETED" }
                                 else if f.renamed_file { "RENAMED" }
                                 else { "MODIFIED" };
                        (f.new_path.clone(), ct.to_string())
                    })
                    .collect();

                Ok(diff_stats.into_iter().map(|stat| {
                    let change_type = change_type_map
                        .get(&stat.path)
                        .cloned()
                        .unwrap_or_else(|| "MODIFIED".to_string());
                    File::new(stat.path, stat.additions, stat.deletions, change_type)
                }).collect())
            }
        }
    }

    pub fn set_comments(&mut self) -> Result<(), String> {
        self.comments = self.fetch_comments()?;
        Ok(())
    }

    pub fn set_discussions(&mut self) -> Result<(), String> {
        self.discussions = self.fetch_discussions()?;
        self.discussions_map = self.discussions
        .iter()
        .cloned()
        .map(|d| (format!("{}:{}", d.path, d.line), d))
        .collect();
        Ok(())
    }

    pub fn set_changed_files(&mut self) -> Result<(), String> {
        self.changed_files = self.fetch_changed_files()?;
        Ok(())
    }

    pub fn get_comments(&self) -> &Vec<Comment> {
        &self.comments
    }

    pub fn get_discussions(&self) -> &Vec<Discussion> {
        &self.discussions
    }

    pub fn get_discussions_map(&self) -> &HashMap<String, Discussion> {
        &self.discussions_map
    }

    pub fn get_changed_files(&self) -> &Vec<File> {
        &self.changed_files
    }

    /// Diff of the working tree against the review base (merge base of the
    /// target branch and HEAD).
    pub fn fetch_file_diff(&self, file_path: &str) -> Result<FileDiff, String> {
        let stdout = Git::new().diff_worktree(&self.target_branch, file_path)?;
        Ok(parse_unified_diff(&stdout))
    }

    /// Like `fetch_file_diff` but compares the review's branches directly
    /// (merge-base..source), so the result is independent of what the caller
    /// has checked out. Used when building the full cross-file change list.
    pub fn fetch_mr_file_diff(&self, file_path: &str) -> Result<FileDiff, String> {
        let stdout = Git::new().diff_review(&self.target_branch, &self.source_branch, file_path)?;
        Ok(parse_unified_diff(&stdout))
    }

    /// Best-effort refresh of the target branch so the base is current.
    pub fn refresh_base(&self) -> bool {
        Git::new().fetch_target(&self.target_branch)
    }

    pub fn create_discussion(&self, path: &str, line: i32, body: &str) -> Result<String, String> {
        match self.platform {
            Platform::Github => {
                let endpoint = format!("repos/{}/pulls/{}/comments", self.repo_path, self.review_id);
                let body_field   = format!("body={}", body);
                let commit_field = format!("commit_id={}", self.head_sha);
                let path_field   = format!("path={}", path);
                let line_field   = format!("line={}", line);
                let args = [
                    "api", "--method", "POST", &endpoint,
                    "-f", &body_field,
                    "-f", &commit_field,
                    "-f", &path_field,
                    "-f", "side=RIGHT",
                    "-F", &line_field,
                ];
                let stdout = util::execute_bin(&self.bin, &args)
                    .map_err(|e| format!("failed to create discussion: {}", e))?;
                let v: Value = serde_json::from_str(&stdout)
                    .map_err(|e| format!("failed to parse create_discussion response: {}", e))?;
                Ok(v["id"].as_i64().unwrap_or(0).to_string())
            }
            Platform::Gitlab => {
                // `glab mr list` does not include diff_refs — fetch from the single-MR
                // endpoint which always exposes diff_refs.{base,head,start}_sha.
                let detail_endpoint = format!("projects/:fullpath/merge_requests/{}", self.review_id);
                let detail_stdout = util::execute_bin(&self.bin, &["api", &detail_endpoint])
                    .map_err(|e| format!("failed to fetch MR details for diff_refs: {}", e))?;
                let detail: Value = serde_json::from_str(&detail_stdout)
                    .map_err(|e| format!("failed to parse MR detail response: {}", e))?;
                let base_sha  = detail.pointer("/diff_refs/base_sha") .and_then(|v| v.as_str()).unwrap_or("");
                let head_sha  = detail.pointer("/diff_refs/head_sha") .and_then(|v| v.as_str()).unwrap_or("");
                let start_sha = detail.pointer("/diff_refs/start_sha").and_then(|v| v.as_str()).unwrap_or("");

                // Parse the local diff to resolve old_line.
                // GitLab requires old_line alongside new_line for unchanged context lines;
                // without it the line_code validation fails.
                let raw_diff = Git::new()
                    .diff_worktree(&self.target_branch, path)
                    .map_err(|e| format!("failed to run git diff for line resolution: {}", e))?;
                let (resolved_new_line, resolved_old_line) = resolve_new_line(&raw_diff, line)
                    .ok_or_else(|| format!("line {} of {} is not inside a diff hunk and cannot be commented on", line, path))?;

                // Build position object; only include *_line fields that are present.
                // glab api -f flags don't support nested objects (bracket notation is sent
                // as literal flat keys), so pipe a proper JSON body via --input -.
                let mut position = serde_json::json!({
                    "position_type": "text",
                    "base_sha":  base_sha,
                    "head_sha":  head_sha,
                    "start_sha": start_sha,
                    "new_path":  path,
                    "old_path":  path,
                });
                if let Some(n) = resolved_new_line {
                    position["new_line"] = serde_json::json!(n);
                }
                if let Some(o) = resolved_old_line {
                    position["old_line"] = serde_json::json!(o);
                }
                let json_body = serde_json::json!({ "body": body, "position": position }).to_string();

                let endpoint = format!("projects/:fullpath/merge_requests/{}/discussions", self.review_id);
                let stdout = util::execute_bin_with_stdin(
                    &self.bin,
                    &["api", "--method", "POST", &endpoint, "--input", "-", "-H", "Content-Type: application/json"],
                    &json_body,
                ).map_err(|e| format!("failed to create discussion: {}\nrequest body: {}", e, json_body))?;

                let v: Value = serde_json::from_str(&stdout)
                    .map_err(|e| format!("failed to parse create_discussion response: {}", e))?;
                Ok(v["id"].as_str().unwrap_or("").to_string())
            }
        }
    }

    pub fn reply_to_discussion(&self, discussion_id: &str, body: &str) -> Result<(), String> {
        match self.platform {
            Platform::Github => {
                let endpoint = format!("repos/{}/pulls/{}/comments/{}/replies", self.repo_path, self.review_id, discussion_id);
                let body_field = format!("body={}", body);
                let args = ["api", "--method", "POST", &endpoint, "-f", &body_field];
                util::execute_bin(&self.bin, &args).map(|_| ())
                    .map_err(|e| format!("failed to post reply: {}", e))
            }
            Platform::Gitlab => {
                let endpoint = format!(
                    "projects/:fullpath/merge_requests/{}/discussions/{}/notes",
                    self.review_id, discussion_id
                );
                let body_field = format!("body={}", body);
                let args = ["api", "--method", "POST", &endpoint, "-f", &body_field];
                util::execute_bin(&self.bin, &args).map(|_| ())
                    .map_err(|e| format!("failed to post reply: {}", e))
            }
        }
    }

    pub fn add_comment(&self, body: &str) -> Result<(), String> {
        match self.platform {
            Platform::Github => {
                let endpoint = format!("repos/{}/issues/{}/comments", self.repo_path, self.review_id);
                let body_field = format!("body={}", body);
                let args = ["api", "--method", "POST", &endpoint, "-f", &body_field];
                util::execute_bin(&self.bin, &args).map(|_| ())
                    .map_err(|e| format!("failed to add comment: {}", e))
            }
            Platform::Gitlab => {
                let endpoint = format!("projects/:fullpath/merge_requests/{}/notes", self.review_id);
                let body_field = format!("body={}", body);
                let args = ["api", "--method", "POST", &endpoint, "-f", &body_field];
                util::execute_bin(&self.bin, &args).map(|_| ())
                    .map_err(|e| format!("failed to add comment: {}", e))
            }
        }
    }

    pub fn fetch_approval_status(&self) -> Result<String, String> {
        match self.platform {
            Platform::Github => {
                let id = self.review_id.to_string();
                let args = ["pr", "view", &id, "--json", "reviewDecision"];
                let stdout = util::execute_bin(&self.bin, &args)
                    .map_err(|e| format!("failed to fetch review decision: {}", e))?;
                let v: Value = serde_json::from_str(&stdout)
                    .map_err(|e| format!("failed to parse review decision: {}", e))?;
                Ok(v["reviewDecision"].as_str().unwrap_or("").to_string())
            }
            Platform::Gitlab => {
                let endpoint = format!("projects/:fullpath/merge_requests/{}/approvals", self.review_id);
                let stdout = util::execute_bin(&self.bin, &["api", &endpoint])
                    .map_err(|e| format!("failed to fetch approvals: {}", e))?;
                let v: Value = serde_json::from_str(&stdout)
                    .map_err(|e| format!("failed to parse approvals: {}", e))?;
                // `approved` is true whenever all approval *rules* are satisfied,
                // which includes the trivial case of zero required approvals on an
                // unprotected branch. Check `approved_by` instead so we only report
                // APPROVED when at least one person has explicitly clicked Approve.
                let has_approver = v["approved_by"]
                    .as_array()
                    .map_or(false, |a| !a.is_empty());
                if has_approver {
                    Ok("APPROVED".to_string())
                } else {
                    Ok("UNAPPROVED".to_string())
                }
            }
        }
    }

    /// Check out the review's source branch with the forge CLI, which fetches
    /// the branch first and handles forks (plain `git checkout` does neither).
    pub fn checkout(&self) -> Result<(), String> {
        let id = self.review_id.to_string();
        let args: [&str; 3] = match self.platform {
            Platform::Github => ["pr", "checkout", &id],
            Platform::Gitlab => ["mr", "checkout", &id],
        };
        util::execute_bin(&self.bin, &args).map(|_| ())
    }

    pub fn approve(&self) -> Result<(), String> {
        match self.platform {
            Platform::Github => {
                let id = self.review_id.to_string();
                let args = ["pr", "review", &id, "--approve"];
                util::execute_bin(&self.bin, &args).map(|_| ())
                    .map_err(|e| format!("failed to approve: {}", e))
            }
            Platform::Gitlab => {
                let id = self.review_id.to_string();
                let args = ["mr", "approve", &id];
                util::execute_bin(&self.bin, &args).map(|_| ())
                    .map_err(|e| format!("failed to approve: {}", e))
            }
        }
    }

    /// Whether the file exists at the review base (false for added files).
    pub fn base_has_file(&self, file_path: &str) -> bool {
        Git::new().base_has_file(&self.target_branch, &self.source_branch, file_path)
    }

    /// Whether the file still exists at the tip of the target branch.
    pub fn target_has_file(&self, file_path: &str) -> bool {
        Git::new().target_has_file(&self.target_branch, file_path)
    }

    pub fn fetch_target_file_content(&self, file_path: &str) -> Result<String, String> {
        let git = "git".to_string();

        // Get the repo root so we can form a repo-relative path for git show
        let root = util::execute_bin(&git, &["rev-parse", "--show-toplevel"])
            .map_err(|e| format!("failed to get git root: {}", e))?;
        let root = root.trim();

        // Strip the repo root prefix to get a path git show can use
        let rel_path = std::path::Path::new(file_path)
            .strip_prefix(root)
            .map(|p| p.to_string_lossy().into_owned())
            .unwrap_or_else(|_| file_path.to_string());

        Git::new()
            .show_review_base_file(&self.target_branch, &self.source_branch, &rel_path)
            .map_err(|e| format!("failed to fetch target branch file: {}", e))
    }
}

impl LuaUserData for Review {
    fn add_fields<F: LuaUserDataFields<Self>>(fields: &mut F) {
        fields.add_field_method_get("review_id", |_, this| Ok(this.review_id));
        fields.add_field_method_get("title", |_, this| Ok(this.title.clone()));
        fields.add_field_method_get("description", |_, this| Ok(this.description.clone()));
        fields.add_field_method_get("source_branch", |_, this| Ok(this.source_branch.clone()));
        fields.add_field_method_get("target_branch", |_, this| Ok(this.target_branch.clone()));
        fields.add_field_method_get("head_sha",       |_, this| Ok(this.head_sha.clone()));
        fields.add_field_method_get("author",          |_, this| Ok(this.author.clone()));
    }

    fn add_methods<M: LuaUserDataMethods<Self>>(methods: &mut M) {
        methods.add_method("get_review_id", |_, this, ()| Ok(this.review_id));
        methods.add_method("get_title", |_, this, ()| Ok(this.title.clone()));
        methods.add_method("get_state", |_, this, ()| Ok(this.state.clone()));
        methods.add_method("get_url", |_, this, ()| Ok(this.url.clone()));

        methods.add_method_mut("set_comments", |_, this, ()| {
            this.set_comments().map_err(LuaError::RuntimeError)
        });
        methods.add_method_mut("set_discussions", |_, this, ()| {
            this.set_discussions().map_err(LuaError::RuntimeError)
        });
        methods.add_method_mut("set_changed_files", |_, this, ()| {
            this.set_changed_files().map_err(LuaError::RuntimeError)
        });

        methods.add_method("get_comments", |_, this, ()| Ok(this.comments.clone()));
        methods.add_method("get_discussions", |_, this, ()| Ok(this.discussions.clone()));
        methods.add_method("get_discussions_map", |_, this, ()| Ok(this.discussions_map.clone()));
        methods.add_method("get_changed_files", |_, this, ()| Ok(this.changed_files.clone()));
        methods.add_method("fetch_file_diff", |_, this, file_path: String| {
            this.fetch_file_diff(&file_path).map_err(LuaError::RuntimeError)
        });
        methods.add_method("fetch_mr_file_diff", |_, this, file_path: String| {
            this.fetch_mr_file_diff(&file_path).map_err(LuaError::RuntimeError)
        });
        methods.add_method("base_has_file", |_, this, file_path: String| Ok(this.base_has_file(&file_path)));
        methods.add_method("target_has_file", |_, this, file_path: String| Ok(this.target_has_file(&file_path)));
        methods.add_method("refresh_base", |_, this, ()| Ok(this.refresh_base()));
        methods.add_method("fetch_target_file_content", |_, this, file_path: String| {
            this.fetch_target_file_content(&file_path).map_err(LuaError::RuntimeError)
        });
        methods.add_method("create_discussion", |_, this, (path, line, body): (String, i32, String)| {
            this.create_discussion(&path, line, &body).map_err(LuaError::RuntimeError)
        });
        methods.add_method("reply_to_discussion", |_, this, (discussion_id, body): (String, String)| {
            this.reply_to_discussion(&discussion_id, &body).map_err(LuaError::RuntimeError)
        });
        methods.add_method("add_comment", |_, this, body: String| {
            this.add_comment(&body).map_err(LuaError::RuntimeError)
        });
        methods.add_method("fetch_approval_status", |_, this, ()| {
            this.fetch_approval_status().map_err(LuaError::RuntimeError)
        });
        methods.add_method("approve", |_, this, ()| {
            this.approve().map_err(LuaError::RuntimeError)
        });
        methods.add_method("checkout", |_, this, ()| {
            this.checkout().map_err(LuaError::RuntimeError)
        });
    }
}
