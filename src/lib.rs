mod platform;

use platform::ReviewerKind;
use platform::review::{File, Discussion, Comment};

use mlua::prelude::*;
use mlua::Error::RuntimeError;

use crate::platform::Reviewer;

#[mlua::lua_module]
fn libreviewer_native(lua: &Lua) -> LuaResult<LuaTable> {
    let exports = lua.create_table()?;
    exports.set("new_reviewer", lua.create_function(new_reviewer)?)?;
    // exports.set("get_review_comments", lua.create_function(get_review_comments)?)?;
    Ok(exports)
}

fn new_reviewer(_: &Lua, origin: String) -> LuaResult<ReviewerKind> {
    let reviewer_result = platform::new_reviewer(origin);
    let r: ReviewerKind;
    match reviewer_result {
        Ok(val) => r = val,
        Err(err) => {
            println!("error: {}", err);
            return Err(RuntimeError(err));
        }
    }

    Ok(r)
}

// fn get_review_comments(_: &Lua, (review_id, reviewer): (i32, LuaAnyUserData)) -> LuaResult<Vec<Comment>> {
//     let reviewer = reviewer.borrow::<ReviewerKind>()?;
//     match reviewer.get_review_by_id(review_id) {
//         Some(val) => return Ok(val.comments.clone()),
//         None => {
//             println!("no reviews found");
//             Ok(Vec::new())
//         },
//     }
// }
