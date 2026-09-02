use super::Reviewer;
use crate::platform::find_executable;

pub struct GitlabReviewer{
    pub origin: String,
    pub bin: String,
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

        Ok(GitlabReviewer{
            origin: origin,
            bin: bin, 
        })
    }
}

impl Reviewer for GitlabReviewer {
    fn list_reviews(&self) -> Vec<String> {
        todo!()
    }
    fn get_origin(&self) -> &str {
        self.origin.as_str()
    }
}
