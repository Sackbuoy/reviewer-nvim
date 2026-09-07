mod platform;

use crate::platform::reviewers;
use crate::platform::reviewers::ReviewerKind;

use mlua::prelude::*;
use mlua::Error::RuntimeError;

#[mlua::lua_module]
fn libreviewer_native(lua: &Lua) -> LuaResult<LuaTable> {
    let exports = lua.create_table()?;
    exports.set("new_reviewer", lua.create_function(new_reviewer)?)?;
    Ok(exports)
}

fn new_reviewer(_: &Lua, origin: String) -> LuaResult<ReviewerKind> {
    let reviewer_result = reviewers::new_reviewer(origin);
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
