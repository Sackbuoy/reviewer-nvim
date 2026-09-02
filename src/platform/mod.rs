use std::{env, path::{Path, PathBuf}};

pub mod github;
pub mod gitlab;

pub enum ReviewerKind {
    Github(github::GithubReviewer),
    Gitlab(gitlab::GitlabReviewer),
}

pub fn new_reviewer(origin: String) -> Result<ReviewerKind, String> {
    if origin.contains("github") {
        match github::GithubReviewer::new(origin) {
            Ok(val) => Ok(ReviewerKind::Github(val)),
            Err(err) => Err(err),
        }
    } else if origin.contains("gitlab") {
        match gitlab::GitlabReviewer::new(origin) {
            Ok(val) => Ok(ReviewerKind::Gitlab(val)),
            Err(err) => Err(err),
        }
    } else {
        Err(format!("cannot detect review platform with URL: {}", origin))
    }
}

impl Reviewer for ReviewerKind {
    fn list_reviews(&self) -> Vec<String> {
       match self {
           ReviewerKind::Github(r) => r.list_reviews(),
           ReviewerKind::Gitlab(r) => r.list_reviews(),
       }
    }
    fn get_origin(&self) -> &str {
       match self {
           ReviewerKind::Github(r) => r.get_origin(),
           ReviewerKind::Gitlab(r) => r.get_origin(),
       }
    }
}

pub trait Reviewer {
    fn list_reviews(&self) -> Vec<String>;
    fn get_origin(&self) -> &str;
}

pub fn find_executable<P: AsRef<Path>>(exe_name: P) -> Option<PathBuf> {
    env::var_os("PATH").and_then(|paths| {
        env::split_paths(&paths)
            .filter_map(|dir| {
                let full_path = dir.join(&exe_name);
                if full_path.is_file() { Some(full_path) } else { None }
            })
            .next()
    })
}
