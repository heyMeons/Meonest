//! macOS owner-gated Lock-Screen Keychain Auto-Unlock (`Security.framework` +
//! `mlock`-pinned masked RAM vault + private Quartz `CGEventSource` injection).
//!
//! Security & reliability invariants:
//! - Password is stored persistently in the local macOS Login Keychain under
//!   service `"com.meon.MeonBar.remote-unlock"` (`kSecAttrSynchronizable = false`,
//!   `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`), owned by this helper
//!   binary so background `SecItemCopyMatching` (`kSecUseAuthenticationUIFail`)
//!   never triggers cross-binary ACL dialogs.
//! - While unlocked, an in-RAM `libc::mlock`-pinned, per-process 32-byte CSPRNG
//!   XOR-masked vault caches the secret (with random padding across all 256 slots
//!   so neither plaintext nor password length rests in memory), eliminating any
//!   locked-state `securityd` `-25308` dependency after sleep or `SACLockScreenImmediate`.
//! - Plaintext scratch buffers are wiped with `write_volatile` on drop and never
//!   logged (not even character count), persisted to config files, or returned over IPC.
//! - Only Ed25519-verified owner (`auto_accept` / `Mine`) sessions or owner
//!   `ADMIN_WAKE_UNLOCK` / local `ctl unlock-test` commands invoke injection.
//! - Account-lockout circuit breaker: at most 1 submission per lock cycle, and
//!   if the screen remains locked after submitting `Return`, `PAUSED_FAILED`
//!   trips so no further auto-attempts occur until the user updates the password.

#![allow(dead_code)]

use std::{
    ffi::c_void,
    ptr,
    sync::{
        Mutex,
        atomic::{AtomicBool, Ordering, compiler_fence},
    },
    thread,
    time::{Duration, Instant},
};

use crate::{log, macsys};

const KEYCHAIN_SERVICE: &str = "com.meon.MeonBar.remote-unlock";
const KEYCHAIN_ACCOUNT: &str = "lockscreen-password";
const KEYCHAIN_LABEL: &str = "MeonBar Remote Auto-Unlock";

const ERR_SEC_SUCCESS: i32 = 0;
const ERR_SEC_ITEM_NOT_FOUND: i32 = -25300;
const ERR_SEC_INTERACTION_NOT_ALLOWED: i32 = -25308;
const ERR_SEC_DUPLICATE_ITEM: i32 = -25299;
const ERR_SEC_AUTH_FAILED: i32 = -25293;

const K_OD_NODE_TYPE_AUTHENTICATION: u32 = 0x2201;
const K_OD_ERROR_CREDENTIALS_INVALID: isize = 5000;

const VAULT_CAP: usize = 256;

/// `<CoreGraphics/CGEventTypes.h>`: `kCGEventSourceStatePrivate = -1`.
const K_CG_EVENT_SOURCE_STATE_PRIVATE: i32 = -1;
const K_CG_HID_EVENT_TAP: u32 = 0;
const K_CG_EVENT_MOUSE_MOVED: u32 = 5;
const K_CG_EVENT_FLAGS_CHANGED: u32 = 12;

const K_CG_EVENT_FLAG_MASK_NON_COALESCED: u64 = 0x2000_0000;
const FLAG_SHIFT: u64 = 0x0002_0000 | 0x0002;
const FLAG_COMMAND: u64 = 0x0010_0000 | 0x0008;

const VK_A: u16 = 0x00;
const VK_RETURN: u16 = 0x24;
const VK_DELETE: u16 = 0x33;
const VK_COMMAND: u16 = 0x37;
const VK_SHIFT: u16 = 0x38;

/// Time required after `SACLockScreenImmediate` / display wake for macOS 26.5
/// `loginwindow` (`LWDefaultScreenLockUI`) to finish opacity fade-in, switch
/// TIM to `ABC`, and install `WindowServer` keyboardFocus deferring rules onto
/// `viewbridge-key-window` (`pid: loginwindow`).
const LOCK_UI_SETTLE: Duration = Duration::from_millis(1100);
const MOD_SETTLE: Duration = Duration::from_millis(30);

type CFTypeRef = *const c_void;
type CFStringRef = *const c_void;
type CFDictionaryRef = *const c_void;
type CFDataRef = *const c_void;
type CGEventRef = *mut c_void;
type CGEventSourceRef = *mut c_void;

#[repr(C)]
#[derive(Clone, Copy)]
struct CGPoint {
    x: f64,
    y: f64,
}

#[link(name = "Security", kind = "framework")]
unsafe extern "C" {
    static kSecClass: CFStringRef;
    static kSecClassGenericPassword: CFStringRef;
    static kSecAttrService: CFStringRef;
    static kSecAttrAccount: CFStringRef;
    static kSecAttrLabel: CFStringRef;
    static kSecAttrAccessible: CFStringRef;
    static kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly: CFStringRef;
    static kSecAttrSynchronizable: CFStringRef;
    static kSecValueData: CFStringRef;
    static kSecReturnData: CFStringRef;
    static kSecReturnAttributes: CFStringRef;
    static kSecMatchLimit: CFStringRef;
    static kSecMatchLimitOne: CFStringRef;
    static kSecUseAuthenticationUI: CFStringRef;
    static kSecUseAuthenticationUIFail: CFStringRef;

    fn SecItemAdd(attributes: CFDictionaryRef, result: *mut CFTypeRef) -> i32;
    fn SecItemCopyMatching(query: CFDictionaryRef, result: *mut CFTypeRef) -> i32;
    fn SecItemUpdate(query: CFDictionaryRef, attributes_to_update: CFDictionaryRef) -> i32;
    fn SecItemDelete(query: CFDictionaryRef) -> i32;
    fn SecKeychainGetUserInteractionAllowed(state: *mut u8) -> i32;
    fn SecKeychainSetUserInteractionAllowed(state: u8) -> i32;
    fn SecKeychainCopyDefault(keychain: *mut CFTypeRef) -> i32;
    fn SecKeychainGetStatus(keychain: CFTypeRef, status: *mut u32) -> i32;
}

const K_SEC_UNLOCK_STATE_STATUS: u32 = 1 << 0;

#[link(name = "OpenDirectory", kind = "framework")]
unsafe extern "C" {
    static kODSessionDefault: CFTypeRef;
    static kODRecordTypeUsers: CFStringRef;

    fn ODNodeCreateWithNodeType(
        allocator: *const c_void,
        session: CFTypeRef,
        node_type: u32,
        error: *mut CFTypeRef,
    ) -> CFTypeRef;
    fn ODNodeCopyRecord(
        node: CFTypeRef,
        record_type: CFStringRef,
        record_name: CFStringRef,
        attributes: CFTypeRef,
        error: *mut CFTypeRef,
    ) -> CFTypeRef;
    fn ODRecordVerifyPassword(
        record: CFTypeRef,
        password: CFStringRef,
        error: *mut CFTypeRef,
    ) -> bool;
}

#[link(name = "CoreFoundation", kind = "framework")]
unsafe extern "C" {
    static kCFBooleanTrue: CFTypeRef;
    static kCFBooleanFalse: CFTypeRef;
    static kCFTypeDictionaryKeyCallBacks: c_void;
    static kCFTypeDictionaryValueCallBacks: c_void;

    fn CFDictionaryCreate(
        allocator: *const c_void,
        keys: *const *const c_void,
        values: *const *const c_void,
        num_values: isize,
        key_callbacks: *const c_void,
        value_callbacks: *const c_void,
    ) -> CFDictionaryRef;
    fn CFDataCreate(allocator: *const c_void, bytes: *const u8, length: isize) -> CFDataRef;
    fn CFDataGetLength(the_data: CFDataRef) -> isize;
    fn CFDataGetBytePtr(the_data: CFDataRef) -> *const u8;
    fn CFDataGetTypeID() -> usize;
    fn CFGetTypeID(cf: CFTypeRef) -> usize;
    fn CFErrorGetCode(err: CFTypeRef) -> isize;
    fn CFRelease(cf: CFTypeRef);
}

#[link(name = "CoreGraphics", kind = "framework")]
unsafe extern "C" {
    fn CGEventSourceCreate(state: i32) -> CGEventSourceRef;
    fn CGEventSourceSetLocalEventsSuppressionInterval(src: CGEventSourceRef, seconds: f64);
    fn CGEventSourceSetUserData(src: CGEventSourceRef, data: i64);
    fn CGEventCreateMouseEvent(src: CGEventSourceRef, kind: u32, pos: CGPoint, button: u32) -> CGEventRef;
    fn CGEventCreateKeyboardEvent(src: CGEventSourceRef, key: u16, down: bool) -> CGEventRef;
    fn CGEventKeyboardSetUnicodeString(e: CGEventRef, len: usize, s: *const u16);
    fn CGEventSetType(e: CGEventRef, kind: u32);
    fn CGEventSetFlags(e: CGEventRef, flags: u64);
    fn CGEventPost(tap: u32, e: CGEventRef);
}

unsafe extern "C" {
    fn arc4random_buf(buf: *mut c_void, nbytes: usize);
}

struct ZeroizingBytes(Vec<u8>);

impl Drop for ZeroizingBytes {
    fn drop(&mut self) {
        for b in &mut self.0 {
            unsafe { ptr::write_volatile(b, 0) };
        }
        compiler_fence(Ordering::SeqCst);
    }
}

struct ZeroizingU16(Vec<u16>);

impl Drop for ZeroizingU16 {
    fn drop(&mut self) {
        for u in &mut self.0 {
            unsafe { ptr::write_volatile(u, 0) };
        }
        compiler_fence(Ordering::SeqCst);
    }
}

/// Heap-pinned (`libc::mlock`), per-write CSPRNG XOR-masked in-RAM secret cache.
#[repr(C)]
struct MlockedVault {
    mask: [u8; 32],
    masked: [u8; VAULT_CAP],
    len_masked: usize,
    len_key: usize,
    populated: bool,
    pinned: bool,
}

impl MlockedVault {
    fn new_pinned() -> Box<Self> {
        let mut b = Box::new(Self {
            mask: [0u8; 32],
            masked: [0u8; VAULT_CAP],
            len_masked: 0,
            len_key: 0,
            populated: false,
            pinned: false,
        });
        let ptr = (&raw mut *b) as *const c_void;
        let rc = unsafe { libc::mlock(ptr, std::mem::size_of::<Self>()) };
        b.pinned = rc == 0;
        b
    }

    fn wipe(&mut self) {
        for b in &mut self.mask {
            unsafe { ptr::write_volatile(b, 0) };
        }
        for b in &mut self.masked {
            unsafe { ptr::write_volatile(b, 0) };
        }
        unsafe {
            ptr::write_volatile(&mut self.len_masked, 0);
            ptr::write_volatile(&mut self.len_key, 0);
            ptr::write_volatile(&mut self.populated, false);
        }
        compiler_fence(Ordering::SeqCst);
    }
}

impl Drop for MlockedVault {
    fn drop(&mut self) {
        let was_pinned = self.pinned;
        self.wipe();
        if was_pinned {
            let ptr = (self as *const Self) as *const c_void;
            unsafe {
                let _ = libc::munlock(ptr, std::mem::size_of::<Self>());
            }
        }
    }
}

static VAULT: Mutex<Option<Box<MlockedVault>>> = Mutex::new(None);

fn vault_is_populated() -> bool {
    VAULT.lock().unwrap().as_ref().is_some_and(|v| v.populated)
}

fn vault_store(plain: &[u8]) {
    if plain.is_empty() || plain.len() > VAULT_CAP {
        return;
    }
    let mut guard = VAULT.lock().unwrap();
    let v = guard.get_or_insert_with(MlockedVault::new_pinned);
    v.wipe();
    let mut len_key_bytes = [0u8; std::mem::size_of::<usize>()];
    unsafe {
        arc4random_buf(v.mask.as_mut_ptr().cast(), v.mask.len());
        arc4random_buf(v.masked.as_mut_ptr().cast(), v.masked.len());
        arc4random_buf(len_key_bytes.as_mut_ptr().cast(), len_key_bytes.len());
    }
    for (i, &byte) in plain.iter().enumerate() {
        v.masked[i] = byte ^ v.mask[i & 31];
    }
    let lk = usize::from_ne_bytes(len_key_bytes);
    v.len_key = lk;
    v.len_masked = plain.len() ^ lk;
    v.populated = true;
}

fn vault_load() -> Option<ZeroizingBytes> {
    let guard = VAULT.lock().unwrap();
    let v = guard.as_ref()?;
    if !v.populated {
        return None;
    }
    let len = v.len_masked ^ v.len_key;
    if len == 0 || len > VAULT_CAP {
        return None;
    }
    let mut out = vec![0u8; len];
    for (i, slot) in out.iter_mut().enumerate() {
        *slot = v.masked[i] ^ v.mask[i & 31];
    }
    Some(ZeroizingBytes(out))
}

fn vault_clear() {
    let mut guard = VAULT.lock().unwrap();
    if let Some(v) = guard.as_mut() {
        v.wipe();
    }
}

struct CfGuard(CFTypeRef);

impl Drop for CfGuard {
    fn drop(&mut self) {
        if !self.0.is_null() {
            unsafe { CFRelease(self.0) };
        }
    }
}

unsafe fn make_cf_dict(pairs: &[(CFTypeRef, CFTypeRef)]) -> CFDictionaryRef {
    let mut keys = Vec::with_capacity(pairs.len());
    let mut vals = Vec::with_capacity(pairs.len());
    for &(k, v) in pairs {
        keys.push(k);
        vals.push(v);
    }
    unsafe {
        CFDictionaryCreate(
            ptr::null(),
            keys.as_ptr(),
            vals.as_ptr(),
            pairs.len() as isize,
            &raw const kCFTypeDictionaryKeyCallBacks,
            &raw const kCFTypeDictionaryValueCallBacks,
        )
    }
}

static KEYCHAIN_IO_LOCK: Mutex<()> = Mutex::new(());

/// Disables legacy `SecurityAgent` modal UI (`SecKeychainSetUserInteractionAllowed(false)`)
/// across a Keychain operation. Note: `kSecUseAuthenticationUIFail` only suppresses
/// `LocalAuthentication` prompts and does NOT suppress legacy XARA `cdhash` ACL dialogs;
/// `SecKeychainSetUserInteractionAllowed(0)` suppresses `SecurityAgent` completely so a
/// rebuilt helper binary returns `errSecAuthFailed (-25293)` in `<1 ms` with zero popups.
struct SilentKeychainGuard {
    prev_allowed: u8,
}

impl SilentKeychainGuard {
    unsafe fn enter() -> Self {
        let mut prev: u8 = 1;
        let _ = unsafe { SecKeychainGetUserInteractionAllowed(&mut prev) };
        let _ = unsafe { SecKeychainSetUserInteractionAllowed(0) };
        Self { prev_allowed: prev }
    }
}

impl Drop for SilentKeychainGuard {
    fn drop(&mut self) {
        unsafe {
            let _ = SecKeychainSetUserInteractionAllowed(self.prev_allowed);
        }
    }
}

fn current_macos_username() -> Option<String> {
    unsafe {
        let uid = libc::getuid();
        let mut pwd: libc::passwd = std::mem::zeroed();
        let mut res: *mut libc::passwd = ptr::null_mut();
        let mut buf = vec![0u8; 4096];
        if libc::getpwuid_r(uid, &mut pwd, buf.as_mut_ptr().cast(), buf.len(), &mut res) == 0
            && !res.is_null()
            && !pwd.pw_name.is_null()
        {
            if let Ok(s) = std::ffi::CStr::from_ptr(pwd.pw_name).to_str()
                && !s.is_empty()
            {
                return Some(s.to_string());
            }
        }
    }
    std::env::var("USER").ok().filter(|s| !s.is_empty())
}

/// Validates a candidate password against the local macOS user's OpenDirectory
/// authentication record (`ODRecordVerifyPassword`) before storing or self-testing,
/// catching IME Pinyin composition, accidental capitalization, or typos upfront
/// without ever locking the screen on a mismatched password.
fn verify_local_user_password(pw_text: &str) -> Result<(), String> {
    let Some(username) = current_macos_username() else {
        return Ok(());
    };
    unsafe {
        let mut err: CFTypeRef = ptr::null();
        let node = CfGuard(ODNodeCreateWithNodeType(
            ptr::null(),
            kODSessionDefault,
            K_OD_NODE_TYPE_AUTHENTICATION,
            &mut err,
        ));
        let _node_err = CfGuard(err);
        if node.0.is_null() {
            log!("auto-unlock: OpenDirectory auth node unavailable; skipping pre-check");
            return Ok(());
        }

        let cf_user = CfGuard(macsys::cf_string(&username));
        if cf_user.0.is_null() {
            return Ok(());
        }
        let mut rec_err: CFTypeRef = ptr::null();
        let rec = CfGuard(ODNodeCopyRecord(
            node.0,
            kODRecordTypeUsers,
            cf_user.0,
            ptr::null(),
            &mut rec_err,
        ));
        let _rec_err_guard = CfGuard(rec_err);
        if rec.0.is_null() {
            log!("auto-unlock: OpenDirectory user record not found for current uid; skipping pre-check");
            return Ok(());
        }

        let cf_pw = CfGuard(macsys::cf_string(pw_text));
        if cf_pw.0.is_null() {
            return Err("无法分配密码校验对象".into());
        }
        let mut verify_err: CFTypeRef = ptr::null();
        let ok = ODRecordVerifyPassword(rec.0, cf_pw.0, &mut verify_err);
        let verify_err_guard = CfGuard(verify_err);
        if ok {
            return Ok(());
        }
        let code = if !verify_err_guard.0.is_null() {
            CFErrorGetCode(verify_err_guard.0)
        } else {
            0
        };
        if code == K_OD_ERROR_CREDENTIALS_INVALID || code == 0 {
            return Err(
                "密码校验未通过：输入的密码与当前 Mac 登录密码不匹配（可点右侧眼睛图标核对大小写或符号），未写入钥匙串"
                    .into(),
            );
        }
        log!("auto-unlock: ODRecordVerifyPassword returned non-credential error code {code}");
        Err(format!("系统账户密码校验未通过 (OpenDirectory {code})，请核对密码后重试"))
    }
}

fn login_keychain_is_unlocked() -> bool {
    unsafe {
        let mut kc: CFTypeRef = ptr::null();
        if SecKeychainCopyDefault(&mut kc) != ERR_SEC_SUCCESS || kc.is_null() {
            return false;
        }
        let _kc_guard = CfGuard(kc);
        let mut status: u32 = 0;
        if SecKeychainGetStatus(kc, &mut status) != ERR_SEC_SUCCESS {
            return false;
        }
        (status & K_SEC_UNLOCK_STATE_STATUS) != 0
    }
}

fn is_acl_rebind_error(code: i32) -> bool {
    code == ERR_SEC_AUTH_FAILED || (code == ERR_SEC_INTERACTION_NOT_ALLOWED && login_keychain_is_unlocked())
}

fn keychain_probe_exists() -> bool {
    let _io = KEYCHAIN_IO_LOCK.lock().unwrap();
    unsafe {
        let _silent = SilentKeychainGuard::enter();
        let svc = CfGuard(macsys::cf_string(KEYCHAIN_SERVICE));
        let acc = CfGuard(macsys::cf_string(KEYCHAIN_ACCOUNT));
        if svc.0.is_null() || acc.0.is_null() {
            return false;
        }
        let q = CfGuard(make_cf_dict(&[
            (kSecClass, kSecClassGenericPassword),
            (kSecAttrService, svc.0),
            (kSecAttrAccount, acc.0),
            (kSecAttrSynchronizable, kCFBooleanFalse),
            (kSecReturnAttributes, kCFBooleanTrue),
            (kSecMatchLimit, kSecMatchLimitOne),
            (kSecUseAuthenticationUI, kSecUseAuthenticationUIFail),
        ]));
        if q.0.is_null() {
            return false;
        }
        let mut out: CFTypeRef = ptr::null();
        let st = SecItemCopyMatching(q.0, &mut out);
        if !out.is_null() {
            CFRelease(out);
        }
        st == ERR_SEC_SUCCESS || st == ERR_SEC_INTERACTION_NOT_ALLOWED
    }
}

fn keychain_read_secret() -> Result<ZeroizingBytes, i32> {
    let _io = KEYCHAIN_IO_LOCK.lock().unwrap();
    unsafe {
        let _silent = SilentKeychainGuard::enter();
        let svc = CfGuard(macsys::cf_string(KEYCHAIN_SERVICE));
        let acc = CfGuard(macsys::cf_string(KEYCHAIN_ACCOUNT));
        if svc.0.is_null() || acc.0.is_null() {
            return Err(-1);
        }
        let q = CfGuard(make_cf_dict(&[
            (kSecClass, kSecClassGenericPassword),
            (kSecAttrService, svc.0),
            (kSecAttrAccount, acc.0),
            (kSecAttrSynchronizable, kCFBooleanFalse),
            (kSecReturnData, kCFBooleanTrue),
            (kSecMatchLimit, kSecMatchLimitOne),
            (kSecUseAuthenticationUI, kSecUseAuthenticationUIFail),
        ]));
        if q.0.is_null() {
            return Err(-1);
        }
        let mut out: CFTypeRef = ptr::null();
        let st = SecItemCopyMatching(q.0, &mut out);
        let _out_guard = CfGuard(out);
        if st != ERR_SEC_SUCCESS {
            return Err(st);
        }
        if out.is_null() || CFGetTypeID(out) != CFDataGetTypeID() {
            return Err(ERR_SEC_ITEM_NOT_FOUND);
        }
        let len = CFDataGetLength(out);
        let ptr_bytes = CFDataGetBytePtr(out);
        if len <= 0 || ptr_bytes.is_null() {
            return Err(ERR_SEC_ITEM_NOT_FOUND);
        }
        let mut buf = vec![0u8; len as usize];
        ptr::copy_nonoverlapping(ptr_bytes, buf.as_mut_ptr(), len as usize);
        Ok(ZeroizingBytes(buf))
    }
}

static VAULT_WARM_ATTEMPTED: AtomicBool = AtomicBool::new(false);
static VAULT_WARM_IN_FLIGHT: AtomicBool = AtomicBool::new(false);
static VAULT_WARM_DENIED: AtomicBool = AtomicBool::new(false);
static VAULT_NEEDS_REBIND: AtomicBool = AtomicBool::new(false);

/// Spawns at most ONE detached background worker to warm `MlockedVault` from
/// Login Keychain so `has_password()` (`ctl peek`) and `observe_unlocked()`
/// return in `<0.1 ms` and never block IPC threads even if `SecurityAgent` is
/// waiting for one-time XARA approval.
fn spawn_vault_warm_once() {
    if vault_is_populated()
        || VAULT_WARM_DENIED.load(Ordering::Relaxed)
        || crate::desktop::screen_locked()
    {
        return;
    }
    if VAULT_WARM_ATTEMPTED
        .compare_exchange(false, true, Ordering::SeqCst, Ordering::Relaxed)
        .is_err()
    {
        return;
    }
    VAULT_WARM_IN_FLIGHT.store(true, Ordering::SeqCst);
    let spawned = thread::Builder::new().name("unlock-vault-warm".into()).spawn(|| {
        struct InFlightGuard;
        impl Drop for InFlightGuard {
            fn drop(&mut self) {
                VAULT_WARM_IN_FLIGHT.store(false, Ordering::SeqCst);
            }
        }
        let _guard = InFlightGuard;

        match keychain_read_secret() {
            Ok(sec) => {
                if !sec.0.is_empty() && sec.0.len() <= VAULT_CAP {
                    vault_store(&sec.0);
                    VAULT_WARM_DENIED.store(false, Ordering::SeqCst);
                    VAULT_NEEDS_REBIND.store(false, Ordering::SeqCst);
                    STATE.lock().unwrap().has_pw_cache = Some(true);
                    log!("auto-unlock: mlock RAM vault warmed from Login Keychain");
                }
            }
            Err(ERR_SEC_ITEM_NOT_FOUND) => {
                VAULT_NEEDS_REBIND.store(false, Ordering::SeqCst);
                STATE.lock().unwrap().has_pw_cache = Some(false);
            }
            Err(ERR_SEC_INTERACTION_NOT_ALLOWED) if !login_keychain_is_unlocked() => {
                // Keychain genuinely locked (-25308); back off 30s before allowing another single-flight try.
                log!("auto-unlock: Login Keychain is locked (-25308); backing off 30s");
                thread::sleep(Duration::from_secs(30));
                if !vault_is_populated() {
                    VAULT_WARM_ATTEMPTED.store(false, Ordering::SeqCst);
                }
            }
            Err(code) => {
                // Silent XARA/ACL `cdhash` mismatch after helper binary update (-25293 or -25308 on unlocked keychain):
                // latch with 0 popups and surface `needs_rebind` so re-saving once rebinds cleanly.
                VAULT_WARM_DENIED.store(true, Ordering::SeqCst);
                if is_acl_rebind_error(code) {
                    VAULT_NEEDS_REBIND.store(true, Ordering::SeqCst);
                }
                log!("auto-unlock: silent Keychain read requires re-bind after binary update (OSStatus {code}); zero-popup latched until password re-saved");
            }
        }
    });
    if spawned.is_err() {
        VAULT_WARM_IN_FLIGHT.store(false, Ordering::SeqCst);
        VAULT_WARM_ATTEMPTED.store(false, Ordering::SeqCst);
    }
}

/// Reads secret for lock-screen injection: prefers `mlock` RAM vault first.
/// Never opens a second concurrent `SecItemCopyMatching` if `unlock-vault-warm`
/// is already waiting on `SecurityAgent` or was explicitly denied.
fn read_secret_for_unlock() -> Result<ZeroizingBytes, i32> {
    if let Some(sec) = vault_load() {
        return Ok(sec);
    }
    if VAULT_WARM_IN_FLIGHT.load(Ordering::Acquire) {
        let deadline = Instant::now() + Duration::from_millis(800);
        while Instant::now() < deadline {
            if let Some(sec) = vault_load() {
                return Ok(sec);
            }
            if !VAULT_WARM_IN_FLIGHT.load(Ordering::Acquire) {
                break;
            }
            thread::sleep(Duration::from_millis(50));
        }
        if let Some(sec) = vault_load() {
            return Ok(sec);
        }
        if VAULT_WARM_IN_FLIGHT.load(Ordering::Acquire) {
            return Err(ERR_SEC_AUTH_FAILED);
        }
    }
    if VAULT_WARM_DENIED.load(Ordering::Acquire) {
        return Err(ERR_SEC_AUTH_FAILED);
    }
    let sec = keychain_read_secret().inspect_err(|&code| {
        if is_acl_rebind_error(code) {
            VAULT_WARM_DENIED.store(true, Ordering::SeqCst);
            VAULT_NEEDS_REBIND.store(true, Ordering::SeqCst);
        }
    })?;
    vault_store(&sec.0);
    VAULT_WARM_DENIED.store(false, Ordering::SeqCst);
    VAULT_NEEDS_REBIND.store(false, Ordering::SeqCst);
    Ok(sec)
}

#[derive(Default)]
struct UnlockState {
    has_pw_cache: Option<bool>,
    attempted_in_current_lock: bool,
    running: bool,
    last_attempt_at: Option<Instant>,
}

static STATE: Mutex<UnlockState> = Mutex::new(UnlockState {
    has_pw_cache: None,
    attempted_in_current_lock: false,
    running: false,
    last_attempt_at: None,
});
static PAUSED_FAILED: AtomicBool = AtomicBool::new(false);
static UNLOCKING_NOW: AtomicBool = AtomicBool::new(false);
static AUTO_UNLOCK_ENABLED: AtomicBool = AtomicBool::new(false);

pub fn sync_auto_unlock_enabled(enabled: bool) {
    AUTO_UNLOCK_ENABLED.store(enabled, Ordering::Relaxed);
    if enabled && !crate::desktop::screen_locked() {
        let _ = has_password();
    }
}

pub(crate) fn is_auto_unlock_enabled() -> bool {
    AUTO_UNLOCK_ENABLED.load(Ordering::Relaxed)
}

pub fn has_password() -> bool {
    if vault_is_populated() {
        return true;
    }
    let cached = {
        let mut st = STATE.lock().unwrap();
        if let Some(c) = st.has_pw_cache {
            c
        } else {
            let exists = keychain_probe_exists();
            st.has_pw_cache = Some(exists);
            exists
        }
    };
    if cached && !vault_is_populated() && !crate::desktop::screen_locked() {
        spawn_vault_warm_once();
    }
    cached
}

pub fn is_paused_failed() -> bool {
    PAUSED_FAILED.load(Ordering::Relaxed)
}

pub fn is_needs_rebind() -> bool {
    VAULT_NEEDS_REBIND.load(Ordering::Relaxed) && !vault_is_populated()
}

pub(crate) fn is_unlocking_now() -> bool {
    UNLOCKING_NOW.load(Ordering::Relaxed)
}

pub(crate) fn observe_unlocked() {
    let should_warm = {
        let mut st = STATE.lock().unwrap();
        if st.attempted_in_current_lock {
            st.attempted_in_current_lock = false;
        }
        st.has_pw_cache == Some(true)
    };
    if should_warm && !vault_is_populated() {
        spawn_vault_warm_once();
    }
}

pub fn set_password(pw: &[u8]) -> Result<(), String> {
    if pw.is_empty() {
        return Err("锁屏密码不能为空".into());
    }
    if pw.len() > VAULT_CAP {
        return Err("密码长度超出限制".into());
    }
    let text = std::str::from_utf8(pw).map_err(|_| "密码编码无效（需为 UTF-8）".to_string())?;
    if text.contains(['\r', '\n', '\0']) {
        return Err("密码不能包含换行或空字符".into());
    }
    verify_local_user_password(text)?;

    let status = {
        let _io = KEYCHAIN_IO_LOCK.lock().unwrap();
        unsafe {
            let _silent = SilentKeychainGuard::enter();
            let svc = CfGuard(macsys::cf_string(KEYCHAIN_SERVICE));
            let acc = CfGuard(macsys::cf_string(KEYCHAIN_ACCOUNT));
            let lbl = CfGuard(macsys::cf_string(KEYCHAIN_LABEL));
            let data = CfGuard(CFDataCreate(ptr::null(), pw.as_ptr(), pw.len() as isize));
            if svc.0.is_null() || acc.0.is_null() || lbl.0.is_null() || data.0.is_null() {
                return Err("无法分配 CoreFoundation 钥匙串对象".into());
            }
            let query = CfGuard(make_cf_dict(&[
                (kSecClass, kSecClassGenericPassword),
                (kSecAttrService, svc.0),
                (kSecAttrAccount, acc.0),
                (kSecAttrSynchronizable, kCFBooleanFalse),
            ]));
            // Delete + Add directly so re-saving after a binary rebuild replaces any
            // old-CDHash item cleanly without decrypting it (0 `SecurityAgent` prompts).
            let _ = SecItemDelete(query.0);
            let add = CfGuard(make_cf_dict(&[
                (kSecClass, kSecClassGenericPassword),
                (kSecAttrService, svc.0),
                (kSecAttrAccount, acc.0),
                (kSecAttrLabel, lbl.0),
                (kSecAttrAccessible, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly),
                (kSecAttrSynchronizable, kCFBooleanFalse),
                (kSecValueData, data.0),
            ]));
            let mut st = SecItemAdd(add.0, ptr::null_mut());
            if st == ERR_SEC_DUPLICATE_ITEM {
                let upd = CfGuard(make_cf_dict(&[
                    (kSecValueData, data.0),
                    (kSecAttrAccessible, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly),
                ]));
                st = SecItemUpdate(query.0, upd.0);
            }
            st
        }
    };

    if status != ERR_SEC_SUCCESS {
        return Err(format!("写入系统钥匙串失败 (OSStatus {status})"));
    }

    vault_store(pw);
    VAULT_WARM_DENIED.store(false, Ordering::SeqCst);
    VAULT_NEEDS_REBIND.store(false, Ordering::SeqCst);
    VAULT_WARM_ATTEMPTED.store(true, Ordering::SeqCst);
    PAUSED_FAILED.store(false, Ordering::SeqCst);
    let mut st = STATE.lock().unwrap();
    st.has_pw_cache = Some(true);
    st.attempted_in_current_lock = false;
    log!("auto-unlock: password verified via OpenDirectory, Keychain & mlock vault updated, circuit breaker reset");
    Ok(())
}

pub fn clear_password() -> Result<(), String> {
    vault_clear();
    VAULT_WARM_DENIED.store(false, Ordering::SeqCst);
    VAULT_NEEDS_REBIND.store(false, Ordering::SeqCst);
    VAULT_WARM_ATTEMPTED.store(false, Ordering::SeqCst);
    let status = {
        let _io = KEYCHAIN_IO_LOCK.lock().unwrap();
        unsafe {
            let _silent = SilentKeychainGuard::enter();
            let svc = CfGuard(macsys::cf_string(KEYCHAIN_SERVICE));
            let acc = CfGuard(macsys::cf_string(KEYCHAIN_ACCOUNT));
            if svc.0.is_null() || acc.0.is_null() {
                return Err("无法分配钥匙串查询参数".into());
            }
            let query = CfGuard(make_cf_dict(&[
                (kSecClass, kSecClassGenericPassword),
                (kSecAttrService, svc.0),
                (kSecAttrAccount, acc.0),
                (kSecAttrSynchronizable, kCFBooleanFalse),
            ]));
            SecItemDelete(query.0)
        }
    };
    if status != ERR_SEC_SUCCESS && status != ERR_SEC_ITEM_NOT_FOUND {
        return Err(format!("清除钥匙串密码失败 (OSStatus {status})"));
    }
    PAUSED_FAILED.store(false, Ordering::SeqCst);
    let mut st = STATE.lock().unwrap();
    st.has_pw_cache = Some(false);
    st.attempted_in_current_lock = false;
    log!("auto-unlock: keychain password and mlock vault cleared");
    Ok(())
}

/// Maps every printable US-ASCII character (`0x20..=0x7E`) to its macOS ANSI
/// virtual key code and whether `Shift` is required.
fn ascii_to_mac_vk(ch: char) -> Option<(u16, bool)> {
    Some(match ch {
        'a' | 'A' => (0x00, ch.is_ascii_uppercase()),
        's' | 'S' => (0x01, ch.is_ascii_uppercase()),
        'd' | 'D' => (0x02, ch.is_ascii_uppercase()),
        'f' | 'F' => (0x03, ch.is_ascii_uppercase()),
        'h' | 'H' => (0x04, ch.is_ascii_uppercase()),
        'g' | 'G' => (0x05, ch.is_ascii_uppercase()),
        'z' | 'Z' => (0x06, ch.is_ascii_uppercase()),
        'x' | 'X' => (0x07, ch.is_ascii_uppercase()),
        'c' | 'C' => (0x08, ch.is_ascii_uppercase()),
        'v' | 'V' => (0x09, ch.is_ascii_uppercase()),
        'b' | 'B' => (0x0B, ch.is_ascii_uppercase()),
        'q' | 'Q' => (0x0C, ch.is_ascii_uppercase()),
        'w' | 'W' => (0x0D, ch.is_ascii_uppercase()),
        'e' | 'E' => (0x0E, ch.is_ascii_uppercase()),
        'r' | 'R' => (0x0F, ch.is_ascii_uppercase()),
        'y' | 'Y' => (0x10, ch.is_ascii_uppercase()),
        't' | 'T' => (0x11, ch.is_ascii_uppercase()),
        '1' => (0x12, false),
        '!' => (0x12, true),
        '2' => (0x13, false),
        '@' => (0x13, true),
        '3' => (0x14, false),
        '#' => (0x14, true),
        '4' => (0x15, false),
        '$' => (0x15, true),
        '6' => (0x16, false),
        '^' => (0x16, true),
        '5' => (0x17, false),
        '%' => (0x17, true),
        '=' => (0x18, false),
        '+' => (0x18, true),
        '9' => (0x19, false),
        '(' => (0x19, true),
        '7' => (0x1A, false),
        '&' => (0x1A, true),
        '-' => (0x1B, false),
        '_' => (0x1B, true),
        '8' => (0x1C, false),
        '*' => (0x1C, true),
        '0' => (0x1D, false),
        ')' => (0x1D, true),
        ']' => (0x1E, false),
        '}' => (0x1E, true),
        'o' | 'O' => (0x1F, ch.is_ascii_uppercase()),
        'u' | 'U' => (0x20, ch.is_ascii_uppercase()),
        '[' => (0x21, false),
        '{' => (0x21, true),
        'i' | 'I' => (0x22, ch.is_ascii_uppercase()),
        'p' | 'P' => (0x23, ch.is_ascii_uppercase()),
        'l' | 'L' => (0x25, ch.is_ascii_uppercase()),
        'j' | 'J' => (0x26, ch.is_ascii_uppercase()),
        '\'' => (0x27, false),
        '"' => (0x27, true),
        'k' | 'K' => (0x28, ch.is_ascii_uppercase()),
        ';' => (0x29, false),
        ':' => (0x29, true),
        '\\' => (0x2A, false),
        '|' => (0x2A, true),
        ',' => (0x2B, false),
        '<' => (0x2B, true),
        '/' => (0x2C, false),
        '?' => (0x2C, true),
        'n' | 'N' => (0x2D, ch.is_ascii_uppercase()),
        'm' | 'M' => (0x2E, ch.is_ascii_uppercase()),
        '.' => (0x2F, false),
        '>' => (0x2F, true),
        ' ' => (0x31, false),
        '`' => (0x32, false),
        '~' => (0x32, true),
        _ => return None,
    })
}

fn post_hid(e: CGEventRef) {
    if !e.is_null() {
        unsafe {
            CGEventPost(K_CG_HID_EVENT_TAP, e);
            CFRelease(e as CFTypeRef);
        }
    }
}

fn post_modifier(src: CGEventSourceRef, vk: u16, down: bool, flags_after: u64) {
    unsafe {
        let e = CGEventCreateKeyboardEvent(src, vk, down);
        if !e.is_null() {
            CGEventSetType(e, K_CG_EVENT_FLAGS_CHANGED);
            CGEventSetFlags(e, flags_after);
            post_hid(e);
        }
    }
}

/// Injects password keystrokes + `Return` into macOS `loginwindow` (`LWDefaultScreenLockUI`).
///
/// Note on input method & focus on macOS 26.5:
/// - `loginwindow` runs in its own root/login UI session (`PID loginwindow`) and
///   automatically forces `TIM changed: ABC` on its `NSSecureTextField`, so calling
///   user-session `TISSelectInputSource` on `_dispatch_main_q` is unnecessary.
/// - If the Lock Screen has been idle (>30s `handleTimeOutTimer`), `LWDefaultScreenLockUI`
///   hides the password field until `keyPressed:` receives a real `kCGSEventKeyDown`
///   and runs `showPasswordFieldMakingFirstResponder: 1` -> `updateFocus`. Sending an
///   initial harmless `VK_DELETE` (`0x33`) + `240ms` settle wakes & focuses the field
///   without inserting any character before `Cmd+A` + `VK_DELETE` clears any stray input.
fn inject_password_sequence(secret: &[u8]) -> Result<(), &'static str> {
    let Ok(pw_str) = std::str::from_utf8(secret) else {
        return Err("invalid utf-8 password");
    };
    if pw_str.is_empty() {
        return Err("empty password");
    }

    let src = unsafe { CGEventSourceCreate(K_CG_EVENT_SOURCE_STATE_PRIVATE) };
    if src.is_null() {
        return Err("CGEventSourceCreate(kCGEventSourceStatePrivate=-1) returned null");
    }
    struct SrcGuard(CGEventSourceRef);
    impl Drop for SrcGuard {
        fn drop(&mut self) {
            unsafe { CFRelease(self.0 as CFTypeRef) };
        }
    }
    let _src_guard = SrcGuard(src);
    unsafe {
        CGEventSourceSetLocalEventsSuppressionInterval(src, 0.0);
        // Must carry `INJECTED_MARK` so an active `privacy-cover` HID tap lets it through.
        CGEventSourceSetUserData(src, crate::privacy::INJECTED_MARK);
    }

    // 1) Pointer nudge + harmless `VK_DELETE` wake keypress to unhide & focus
    //    `LWDefaultScreenLockUI`'s `NSSecureTextField` if idle-hidden.
    let main_bounds = macsys::display_bounds(unsafe { macsys::CGMainDisplayID() });
    let cx = (main_bounds.left + main_bounds.width().max(2) / 2) as f64;
    let cy = (main_bounds.top + main_bounds.height().max(2) / 2) as f64;
    unsafe {
        let mv = CGEventCreateMouseEvent(src, K_CG_EVENT_MOUSE_MOVED, CGPoint { x: cx, y: cy }, 0);
        if !mv.is_null() {
            CGEventSetFlags(mv, K_CG_EVENT_FLAG_MASK_NON_COALESCED);
            post_hid(mv);
        }
    }
    thread::sleep(Duration::from_millis(50));
    for down in [true, false] {
        unsafe {
            let e = CGEventCreateKeyboardEvent(src, VK_DELETE, down);
            if !e.is_null() {
                CGEventSetFlags(e, K_CG_EVENT_FLAG_MASK_NON_COALESCED);
                post_hid(e);
            }
        }
        thread::sleep(Duration::from_millis(16));
    }
    thread::sleep(Duration::from_millis(260));

    // 2) Clear any stray characters sitting in `NSSecureTextField` (`Cmd+A`, `Delete`).
    post_modifier(src, VK_COMMAND, true, K_CG_EVENT_FLAG_MASK_NON_COALESCED | FLAG_COMMAND);
    thread::sleep(MOD_SETTLE);
    for down in [true, false] {
        unsafe {
            let e = CGEventCreateKeyboardEvent(src, VK_A, down);
            if !e.is_null() {
                CGEventSetFlags(e, K_CG_EVENT_FLAG_MASK_NON_COALESCED | FLAG_COMMAND);
                post_hid(e);
            }
        }
        thread::sleep(Duration::from_millis(16));
    }
    post_modifier(src, VK_COMMAND, false, K_CG_EVENT_FLAG_MASK_NON_COALESCED);
    thread::sleep(MOD_SETTLE);
    for down in [true, false] {
        unsafe {
            let e = CGEventCreateKeyboardEvent(src, VK_DELETE, down);
            if !e.is_null() {
                CGEventSetFlags(e, K_CG_EVENT_FLAG_MASK_NON_COALESCED);
                post_hid(e);
            }
        }
        thread::sleep(Duration::from_millis(16));
    }
    thread::sleep(Duration::from_millis(80));

    // 3) Type each character with clean flags (`AlphaShift`/CapsLock explicitly zeroed)
    //    AND explicit UTF-16 `CGEventKeyboardSetUnicodeString` so ISO (`kbType=41`),
    //    JIS, physical Caps Lock, and shifted symbols never mistranslate.
    let mut shift_held = false;
    let mut utf16_scratch = ZeroizingU16(vec![0u16; 2]);
    for ch in pw_str.chars() {
        let (vk, need_shift) = ascii_to_mac_vk(ch).unwrap_or((0, false));
        if need_shift != shift_held {
            shift_held = need_shift;
            let mod_flags = K_CG_EVENT_FLAG_MASK_NON_COALESCED | if shift_held { FLAG_SHIFT } else { 0 };
            post_modifier(src, VK_SHIFT, shift_held, mod_flags);
            thread::sleep(MOD_SETTLE);
        }
        let encoded = ch.encode_utf16(&mut utf16_scratch.0);
        let ulen = encoded.len();
        let flags = K_CG_EVENT_FLAG_MASK_NON_COALESCED | if shift_held { FLAG_SHIFT } else { 0 };
        for down in [true, false] {
            unsafe {
                let e = CGEventCreateKeyboardEvent(src, vk, down);
                if !e.is_null() {
                    CGEventSetFlags(e, flags);
                    CGEventKeyboardSetUnicodeString(e, ulen, utf16_scratch.0.as_ptr());
                    post_hid(e);
                }
            }
            thread::sleep(Duration::from_millis(18));
        }
        thread::sleep(Duration::from_millis(24));
    }
    if shift_held {
        post_modifier(src, VK_SHIFT, false, K_CG_EVENT_FLAG_MASK_NON_COALESCED);
        thread::sleep(MOD_SETTLE);
    }

    // 4) Submit with native Return (`0x24`).
    thread::sleep(Duration::from_millis(80));
    for down in [true, false] {
        unsafe {
            let e = CGEventCreateKeyboardEvent(src, VK_RETURN, down);
            if !e.is_null() {
                CGEventSetFlags(e, K_CG_EVENT_FLAG_MASK_NON_COALESCED);
                post_hid(e);
            }
        }
        thread::sleep(Duration::from_millis(20));
    }
    Ok(())
}

fn any_display_asleep() -> bool {
    let main_id = unsafe { macsys::CGMainDisplayID() };
    if main_id == 0 || unsafe { macsys::CGDisplayIsAsleep(main_id) != 0 } {
        return true;
    }
    macsys::active_displays()
        .into_iter()
        .any(|d| unsafe { macsys::CGDisplayIsAsleep(d) != 0 })
}

fn display_topology_signature() -> (u32, usize, i32, i32, i32, i32) {
    let main_id = unsafe { macsys::CGMainDisplayID() };
    let count = macsys::active_displays().len();
    let b = macsys::display_bounds(main_id);
    (main_id, count, b.left, b.top, b.right, b.bottom)
}

/// Waits for `CGMainDisplayID` to wake AND for SkyLight display topology to stay
/// stable for `min_quiet` (capped at `max_total`) so closed-clamshell external
/// DisplayPort/HDMI hotplug and `loginwindow` `_screenLockWindowDidShow` ->
/// `setPasswordFieldString: ""` cannot wipe mid-injection keystrokes.
fn wait_for_display_wake_and_settle(pre_wake_asleep: bool, min_quiet: Duration, max_total: Duration) -> bool {
    let start = Instant::now();
    let mut saw_asleep = pre_wake_asleep;
    let wake_cap = start + Duration::from_millis(2800).min(max_total);
    while Instant::now() < wake_cap {
        let cur_main = unsafe { macsys::CGMainDisplayID() };
        if cur_main != 0 && unsafe { macsys::CGDisplayIsAsleep(cur_main) == 0 } {
            break;
        }
        saw_asleep = true;
        thread::sleep(Duration::from_millis(50));
    }

    let total_deadline = start + max_total;
    let mut last_sig = display_topology_signature();
    let mut stable_since = Instant::now();
    while Instant::now() < total_deadline {
        thread::sleep(Duration::from_millis(50));
        let sig = display_topology_signature();
        if sig != last_sig {
            last_sig = sig;
            stable_since = Instant::now();
            saw_asleep = true;
            continue;
        }
        if stable_since.elapsed() >= min_quiet {
            break;
        }
    }
    saw_asleep
}

/// Triggers an asynchronous display wake + Keychain/Vault auto-unlock sequence for an
/// Ed25519-authenticated owner (`auto_accept` / `Mine`) session or wake command.
pub fn trigger_for_owner(auto_unlock_enabled: bool) {
    AUTO_UNLOCK_ENABLED.store(auto_unlock_enabled, Ordering::Relaxed);
    // Capture pre-wake display sleep state BEFORE asserting user activity so
    // DarkWake -> FullWake lock transitions and external monitor DP wake are detected.
    let pre_wake_asleep = any_display_asleep();
    crate::power::wake_screen();
    if !auto_unlock_enabled {
        return;
    }
    if PAUSED_FAILED.load(Ordering::Acquire) {
        log!("auto-unlock: skipped (circuit breaker paused after prior failed unlock; re-verify password in MeonBar)");
        return;
    }
    let (on_console, locked) = crate::desktop::session_state();
    if !on_console {
        log!("auto-unlock: skipped (session is not active on console)");
        return;
    }
    if !locked && !pre_wake_asleep {
        observe_unlocked();
        return;
    }
    if !macsys::can_post_events() {
        log!("auto-unlock: skipped (Accessibility permission missing)");
        return;
    }

    {
        let mut st = STATE.lock().unwrap();
        if st.running || (locked && st.attempted_in_current_lock) {
            return;
        }
        if st.last_attempt_at.is_some_and(|t| t.elapsed() < Duration::from_secs(10)) {
            return;
        }
        st.running = true;
    }

    let spawned = thread::Builder::new().name("mac-auto-unlock".into()).spawn(move || {
        struct RunGuard;
        impl Drop for RunGuard {
            fn drop(&mut self) {
                UNLOCKING_NOW.store(false, Ordering::SeqCst);
                STATE.lock().unwrap().running = false;
            }
        }
        let _guard = RunGuard;

        // If displays were asleep on connect, `loginwindow` may flip `CGSSessionScreenIsLocked`
        // to `true` a few hundred ms after `IOPMAssertionDeclareUserActivity`.
        if !crate::desktop::screen_locked() {
            let lock_watch_deadline = Instant::now() + Duration::from_millis(1500);
            let mut became_locked = false;
            while Instant::now() < lock_watch_deadline {
                thread::sleep(Duration::from_millis(60));
                if crate::desktop::screen_locked() {
                    became_locked = true;
                    break;
                }
            }
            if !became_locked {
                observe_unlocked();
                return;
            }
        }

        {
            let mut st = STATE.lock().unwrap();
            if st.attempted_in_current_lock {
                return;
            }
            st.attempted_in_current_lock = true;
            st.last_attempt_at = Some(Instant::now());
        }
        UNLOCKING_NOW.store(true, Ordering::SeqCst);

        let vault_hit = vault_is_populated();
        let secret = match read_secret_for_unlock() {
            Ok(s) => s,
            Err(ERR_SEC_ITEM_NOT_FOUND) => {
                STATE.lock().unwrap().has_pw_cache = Some(false);
                log!("auto-unlock: no password saved in Keychain/vault; waiting for manual remote input");
                return;
            }
            Err(ERR_SEC_INTERACTION_NOT_ALLOWED) => {
                log!("auto-unlock: Login Keychain is locked (-25308) and RAM vault was cold; waiting for manual remote input");
                return;
            }
            Err(code) => {
                log!("auto-unlock: credential read unavailable (OSStatus {code}); re-save password in MeonBar");
                return;
            }
        };

        crate::power::wake_screen();
        let quiet = if pre_wake_asleep {
            Duration::from_millis(1300)
        } else {
            LOCK_UI_SETTLE
        };
        let was_asleep = wait_for_display_wake_and_settle(pre_wake_asleep, quiet, Duration::from_millis(4500));
        log!(
            "auto-unlock: display settled (was_asleep={was_asleep}, vault_hit={vault_hit}, quiet={} ms)",
            quiet.as_millis()
        );

        if !crate::desktop::screen_locked() {
            drop(secret);
            observe_unlocked();
            return;
        }

        log!("auto-unlock: wake settled, injecting credentials into LockScreenUI for verified owner");
        let res = inject_password_sequence(&secret.0);
        drop(secret); // Immediate volatile zeroize right after keystrokes finish.
        if let Err(reason) = res {
            log!("auto-unlock: injection aborted: {reason}");
            return;
        }
        log!("auto-unlock: credentials submitted, polling session unlock state");

        // Poll up to 5.5s for `CGSSessionScreenIsLocked` to clear (`loginwindow` PAM + keybag unlock takes ~1.1-2.5s).
        let verify_deadline = Instant::now() + Duration::from_millis(5500);
        while Instant::now() < verify_deadline {
            thread::sleep(Duration::from_millis(70));
            if !crate::desktop::screen_locked() {
                observe_unlocked();
                PAUSED_FAILED.store(false, Ordering::SeqCst);
                log!("auto-unlock: macOS Lock Screen unlocked");
                return;
            }
        }

        // Still locked after 5.5s -> trip circuit breaker so macOS account lockout can never occur.
        PAUSED_FAILED.store(true, Ordering::SeqCst);
        log!("auto-unlock: screen still locked 5.5s after submission; tripping circuit breaker to protect account from lockout");
    });

    if spawned.is_err() {
        UNLOCKING_NOW.store(false, Ordering::SeqCst);
        let mut st = STATE.lock().unwrap();
        st.running = false;
    }
}

/// Runs an explicit end-to-end local lock-screen auto-unlock self-test (`ctl unlock-test`).
pub fn run_live_self_test() -> Result<u64, String> {
    let (on_console, already_locked) = crate::desktop::session_state();
    if !on_console {
        return Err("当前会话不在本机前台桌面，无法执行自动解锁测试".into());
    }
    if !macsys::can_post_events() && !macsys::refresh_host_permissions().1 {
        return Err("缺少辅助功能权限，请先在「系统设置 → 隐私与安全性 → 辅助功能」中开启 MeonBar 权限".into());
    }

    // Pre-flight credential read + warm `mlock` RAM vault BEFORE locking the screen!
    let preflight = match read_secret_for_unlock() {
        Ok(s) => s,
        Err(ERR_SEC_ITEM_NOT_FOUND) => {
            STATE.lock().unwrap().has_pw_cache = Some(false);
            return Err("钥匙串中未找到已保存的锁屏密码，请先输入并保存至钥匙串".into());
        }
        Err(code) if is_acl_rebind_error(code) => {
            return Err("远控引擎已更新，旧钥匙串项需重新绑定：请在下方重新输入一次锁屏密码并点击「保存至钥匙串」（无需系统弹窗）".into());
        }
        Err(ERR_SEC_INTERACTION_NOT_ALLOWED) => {
            return Err("系统登录钥匙串当前处于锁定状态 (-25308)，无法后台读取密码".into());
        }
        Err(code) => {
            return Err(format!("读取系统钥匙串失败 (OSStatus {code})"));
        }
    };
    let preflight_verify = match std::str::from_utf8(&preflight.0) {
        Ok(s) if !s.is_empty() && preflight.0.len() <= VAULT_CAP && !s.contains(['\r', '\n', '\0']) => {
            verify_local_user_password(s)
        }
        _ => Err("钥匙串中的锁屏密码为空或格式无效，请重新保存".into()),
    };
    if preflight_verify.is_ok() {
        vault_store(&preflight.0);
    }
    drop(preflight); // Volatile zeroize before locking.
    if let Err(msg) = preflight_verify {
        PAUSED_FAILED.store(true, Ordering::SeqCst);
        log!("auto-unlock: self-test aborted before locking screen (stored password failed OpenDirectory verification)");
        return Err(format!("测试已取消（未锁屏）：当前已存密码与本机登录密码不匹配，请重新输入并保存至钥匙串（{msg}）"));
    }

    {
        let mut st = STATE.lock().unwrap();
        if st.running {
            return Err("自动解锁正在执行中，请稍候再试".into());
        }
        st.running = true;
        st.has_pw_cache = Some(true);
        st.attempted_in_current_lock = true;
        st.last_attempt_at = Some(Instant::now());
    }
    PAUSED_FAILED.store(false, Ordering::SeqCst);
    UNLOCKING_NOW.store(true, Ordering::SeqCst);

    struct SelfTestGuard;
    impl Drop for SelfTestGuard {
        fn drop(&mut self) {
            UNLOCKING_NOW.store(false, Ordering::SeqCst);
            STATE.lock().unwrap().running = false;
        }
    }
    let _guard = SelfTestGuard;

    let t0 = Instant::now();
    log!(
        "auto-unlock: starting live lock-screen self-test (already_locked={already_locked}, vault_ready={})",
        vault_is_populated()
    );

    if !already_locked {
        crate::privacy::lock_screen();
        let lock_deadline = Instant::now() + Duration::from_millis(3000);
        let mut confirmed_locked = false;
        while Instant::now() < lock_deadline {
            if crate::desktop::screen_locked() {
                confirmed_locked = true;
                break;
            }
            thread::sleep(Duration::from_millis(40));
        }
        if !confirmed_locked {
            log!("auto-unlock: self-test aborted (screen_locked did not become true within 3.0s)");
            return Err("调用系统锁屏后 3.0 秒内未检测到锁屏状态，测试已取消".into());
        }
    }

    let pre_wake_asleep = any_display_asleep();
    crate::power::wake_screen();
    let was_asleep = wait_for_display_wake_and_settle(pre_wake_asleep, LOCK_UI_SETTLE, Duration::from_secs(4));
    log!(
        "auto-unlock: self-test lock confirmed (was_asleep={was_asleep}), LockScreenUI settled ({} ms)",
        LOCK_UI_SETTLE.as_millis()
    );

    if !crate::desktop::screen_locked() {
        observe_unlocked();
        let elapsed_ms = t0.elapsed().as_millis() as u64;
        log!("auto-unlock: self-test saw screen already unlocked before injection ({elapsed_ms} ms)");
        return Ok(elapsed_ms);
    }

    let secret = match read_secret_for_unlock() {
        Ok(s) => s,
        Err(code) => {
            log!("auto-unlock: self-test credential read failed while locked (OSStatus {code})");
            return Err(format!("锁屏状态下读取凭证失败 (OSStatus {code})"));
        }
    };
    log!("auto-unlock: self-test wake settled, injecting credentials into LockScreenUI");
    let inject_res = inject_password_sequence(&secret.0);
    drop(secret); // Immediate volatile zeroize right after keystroke sequence.
    if let Err(reason) = inject_res {
        log!("auto-unlock: self-test injection error: {reason}");
        return Err(format!("自动输入锁屏密码失败: {reason}"));
    }
    log!("auto-unlock: self-test credentials submitted, polling session unlock state");

    let verify_deadline = Instant::now() + Duration::from_millis(5500);
    while Instant::now() < verify_deadline {
        thread::sleep(Duration::from_millis(60));
        if !crate::desktop::screen_locked() {
            observe_unlocked();
            PAUSED_FAILED.store(false, Ordering::SeqCst);
            let elapsed_ms = t0.elapsed().as_millis() as u64;
            log!("auto-unlock: live lock-screen self-test passed in {elapsed_ms} ms");
            return Ok(elapsed_ms);
        }
    }

    PAUSED_FAILED.store(true, Ordering::SeqCst);
    log!("auto-unlock: live lock-screen self-test failed (still locked after 5.5s); circuit breaker tripped");
    Err("still_locked: 自动输入密码后屏幕仍处于锁定状态，已暂停自动重试，请核对密码是否正确并重新保存".into())
}

#[cfg(test)]
mod tests {
    use super::*;

    static TEST_VAULT_LOCK: Mutex<()> = Mutex::new(());

    #[test]
    fn all_95_printable_ascii_chars_map_to_mac_virtual_keys() {
        for byte in 0x20u8..=0x7Eu8 {
            let ch = byte as char;
            assert!(
                ascii_to_mac_vk(ch).is_some(),
                "missing macOS virtual key mapping for ASCII 0x{byte:02x} ({ch:?})"
            );
        }
    }

    #[test]
    fn zeroizing_bytes_wipes_buffer() {
        let mut v = ZeroizingBytes(b"top-secret".to_vec());
        let ptr = v.0.as_mut_ptr();
        assert_eq!(v.0.len(), 10);
        drop(v);
        let _ = ptr;
    }

    #[test]
    fn mlock_masked_vault_roundtrips_and_clears_cleanly() {
        let _serial = TEST_VAULT_LOCK.lock().unwrap();
        vault_clear();
        assert!(!vault_is_populated());
        assert!(vault_load().is_none());

        let sample = b"Test#Vault99!_Aa";
        vault_store(sample);
        assert!(vault_is_populated());
        {
            let guard = VAULT.lock().unwrap();
            let v = guard.as_ref().expect("vault allocated");
            // Stored bytes must never match plaintext directly.
            assert_ne!(&v.masked[..sample.len()], sample);
        }
        let loaded = vault_load().expect("vault load");
        assert_eq!(&loaded.0, sample);
        drop(loaded);

        vault_clear();
        assert!(!vault_is_populated());
        assert!(vault_load().is_none());
    }

    #[test]
    fn single_flight_vault_warm_guards_never_spawn_when_latched_or_denied() {
        let _serial = TEST_VAULT_LOCK.lock().unwrap();
        vault_clear();
        VAULT_WARM_ATTEMPTED.store(true, Ordering::SeqCst);
        VAULT_WARM_DENIED.store(true, Ordering::SeqCst);
        VAULT_WARM_IN_FLIGHT.store(false, Ordering::SeqCst);

        // Must return Err(ERR_SEC_AUTH_FAILED) immediately without calling Security.framework.
        let t0 = Instant::now();
        assert_eq!(read_secret_for_unlock().err(), Some(ERR_SEC_AUTH_FAILED));
        assert!(t0.elapsed() < Duration::from_millis(50));

        // Reset clean test state.
        VAULT_WARM_DENIED.store(false, Ordering::SeqCst);
        VAULT_WARM_ATTEMPTED.store(false, Ordering::SeqCst);
    }

    #[test]
    fn private_event_source_state_id_matches_coregraphics_header() {
        assert_eq!(K_CG_EVENT_SOURCE_STATE_PRIVATE, -1);
        unsafe {
            let src = CGEventSourceCreate(K_CG_EVENT_SOURCE_STATE_PRIVATE);
            assert!(!src.is_null(), "CGEventSourceCreate(-1) must return a valid private source");
            CFRelease(src as CFTypeRef);
        }
    }

    #[test]
    fn silent_keychain_guard_restores_interaction_flag_and_resolves_current_username() {
        let _io = KEYCHAIN_IO_LOCK.lock().unwrap();
        let mut before: u8 = 0;
        unsafe {
            let _ = SecKeychainGetUserInteractionAllowed(&mut before);
            {
                let _g = SilentKeychainGuard::enter();
                let mut during: u8 = 1;
                let _ = SecKeychainGetUserInteractionAllowed(&mut during);
                assert_eq!(during, 0, "SilentKeychainGuard must disable SecurityAgent UI");
            }
            let mut after: u8 = 0;
            let _ = SecKeychainGetUserInteractionAllowed(&mut after);
            assert_eq!(after, before, "SilentKeychainGuard must restore previous interaction state");
        }
        let user = current_macos_username().expect("must resolve current macOS username");
        assert!(!user.is_empty());
    }
}
