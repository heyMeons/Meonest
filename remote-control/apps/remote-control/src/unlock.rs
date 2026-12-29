//! Non-macOS stub for owner-gated lock-screen Keychain auto-unlock.

#![allow(dead_code)]

pub fn has_password() -> bool {
    false
}

pub fn set_password(_pw: &[u8]) -> Result<(), String> {
    Err("Lock-screen Keychain auto-unlock is supported on macOS only".into())
}

pub fn clear_password() -> Result<(), String> {
    Ok(())
}

pub fn is_paused_failed() -> bool {
    false
}

pub fn is_needs_rebind() -> bool {
    false
}

pub(crate) fn is_unlocking_now() -> bool {
    false
}

pub fn sync_auto_unlock_enabled(_enabled: bool) {}

pub(crate) fn is_auto_unlock_enabled() -> bool {
    false
}

pub(crate) fn observe_unlocked() {}

pub fn trigger_for_owner(_auto_unlock_enabled: bool) {}

pub fn run_live_self_test() -> Result<u64, String> {
    Err("Lock-screen Keychain auto-unlock is supported on macOS only".into())
}
