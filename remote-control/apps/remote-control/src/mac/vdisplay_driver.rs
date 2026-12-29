//! macOS: virtual displays use CoreGraphics' built-in `CGVirtualDisplay` API,
//! so no third-party kernel/user-space driver package needs to be installed.

#![allow(dead_code)]

use std::ffi::{CStr, c_char, c_void};

use anyhow::{Result, bail};

#[link(name = "objc")]
unsafe extern "C" {
    fn objc_getClass(name: *const c_char) -> *mut c_void;
}

fn has_class(name: &CStr) -> bool {
    !unsafe { objc_getClass(name.as_ptr()) }.is_null()
}

pub fn is_elevated() -> bool {
    true
}

pub fn driver_installed() -> bool {
    has_class(c"CGVirtualDisplay")
        && has_class(c"CGVirtualDisplayDescriptor")
        && has_class(c"CGVirtualDisplaySettings")
        && has_class(c"CGVirtualDisplayMode")
}

pub fn install_driver() -> Result<()> {
    if driver_installed() {
        Ok(())
    } else {
        bail!("当前 macOS 系统不支持 CoreGraphics CGVirtualDisplay 虚拟屏接口")
    }
}

pub fn uninstall_driver() -> Result<()> {
    Ok(())
}
