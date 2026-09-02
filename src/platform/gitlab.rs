use super::Reviewer;
use crate::platform::review::Review;
use crate::platform::util::find_executable;

pub struct GitlabReviewer {
    pub origin: String,
    pub bin: String,
    pub reviews: Vec<Review>,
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
            None => return Err(format!("{} executable not found", executable))
        }

        let mut r = GitlabReviewer{
            origin: origin,
            bin: bin,
            reviews: Vec::new(),
        };

        // todo: async?
        match r.set_reviews() {
            Ok(_) => {},
            Err(err) => return Err(err.to_string()),
        }
        
        Ok(r)
    }
}

impl Reviewer for GitlabReviewer {
    fn set_reviews(&mut self) -> Result<(), String> {
        todo!()
    }
    fn get_origin(&self) -> &str {
        self.origin.as_str()
    }
    fn get_reviews(&self) -> &Vec<Review> {
        &self.reviews
    }
}
