use super::{github, gitlab};
use crate::platform::Review;
use mlua::prelude::*;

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
        Err(format!("unsupported git host in remote URL {} (only GitHub and GitLab are supported)", origin))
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
    fn get_review_by_id(&self, id: i32) -> Option<&Review> {
       match self {
           ReviewerKind::Github(r) => r.get_review_by_id(id),
           ReviewerKind::Gitlab(r) => r.get_review_by_id(id),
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
               tbl.set(i + 1, lua.create_userdata(review.clone())?)?;
           }
           Ok(tbl)
       });
       methods.add_method("get_comments_for_review", |_, this, review_id: i32| {
           match this.get_review_by_id(review_id) {
               Some(review) => review.fetch_comments().map_err(LuaError::RuntimeError),
               None => Err(LuaError::RuntimeError(format!("no review found with id {}", review_id))),
           }
       });
       methods.add_method("get_discussions_for_review", |_, this, review_id: i32| {
           match this.get_review_by_id(review_id) {
               Some(review) => review.fetch_discussions().map_err(LuaError::RuntimeError),
               None => Err(LuaError::RuntimeError(format!("no review found with id {}", review_id))),
           }
       });
       methods.add_method("get_files_for_review", |_, this, review_id: i32| {
           match this.get_review_by_id(review_id) {
               Some(review) => review.fetch_changed_files().map_err(LuaError::RuntimeError),
               None => Err(LuaError::RuntimeError(format!("no review found with id {}", review_id))),
           }
       });
   }
}

pub trait Reviewer {
    fn get_origin(&self) -> &str;
    fn get_review_by_id(&self, id: i32) -> Option<&Review>;
    fn get_reviews(&self) -> &Vec<Review>;
    fn set_reviews(&mut self) -> Result<(), String>;
}
