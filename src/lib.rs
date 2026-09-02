mod platform;

use platform::{ReviewerKind, Reviewer};

use mlua::prelude::*;
use mlua::Error::RuntimeError;

#[mlua::lua_module]
fn libreviewer_native(lua: &Lua) -> LuaResult<LuaTable> {
    let exports = lua.create_table()?;
    exports.set("list_reviews", lua.create_function(list_reviews)?)?;
    Ok(exports)
}

fn list_reviews(_: &Lua, origin: String) -> LuaResult<()> {
    let reviewer_result = platform::new_reviewer(origin);
    let r: ReviewerKind;
    match reviewer_result {
        Ok(val) => r = val,
        Err(err) => return Err(RuntimeError(err)),
    }

    println!("{}", r.get_origin());
    Ok(())
}

