use crate::platform::review::Review;
use mlua::prelude::*;

pub mod github;
pub mod gitlab;
pub mod review;
mod util;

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
    fn set_reviews(&mut self) -> Result<(), String> {
       match self {
           ReviewerKind::Github(r) => r.set_reviews(),
           ReviewerKind::Gitlab(r) => r.set_reviews(),
       }
    }
    fn get_origin(&self) -> &str {
       match self {
           ReviewerKind::Github(r) => r.get_origin(),
           ReviewerKind::Gitlab(r) => r.get_origin(),
       }
    }
    fn get_reviews(&self) -> &Vec<Review> {
       match self {
           ReviewerKind::Github(r) => r.get_reviews(),
           ReviewerKind::Gitlab(r) => r.get_reviews(),
       }
    }
}

impl LuaUserData for ReviewerKind {
    fn add_methods<M: LuaUserDataMethods<Self>>(methods: &mut M) {
        methods.add_method_mut("set_reviews", |_, this, ()| {
            this.set_reviews().map_err(LuaError::RuntimeError)
        });
        methods.add_method("get_origin", |_, this, ()| {
            Ok(this.get_origin().to_string())
        });
        methods.add_method("get_reviews", |lua, this, ()| {
            let tbl = lua.create_table()?;
            for (i, review) in this.get_reviews().iter().enumerate() {
                let entry = lua.create_table()?;
                entry.set("title", review.title.clone())?;
                tbl.set(i + 1, entry)?;
            }
            Ok(tbl)
        });
    }
}

pub trait Reviewer {
    fn set_reviews(&mut self) -> Result<(), String>;
    fn get_origin(&self) -> &str;
    fn get_reviews(&self) -> &Vec<Review>;
}
