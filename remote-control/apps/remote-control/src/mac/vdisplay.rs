//! macOS native virtual display manager backed by CoreGraphics' `CGVirtualDisplay`.
//! Exposes the same `VirtualDisplayManager` contract as Windows (`vdisplay/`),
//! supporting local persistent displays (auto-restored on launch), remote
//! temporary/auto displays with 2-minute disconnect grace expiry, and HiDPI modes.

#![allow(dead_code)]

use std::{
    collections::HashSet,
    ffi::{CStr, c_char, c_void},
    path::{Path, PathBuf},
    ptr::NonNull,
    sync::{
        Arc, Mutex, OnceLock, Weak,
        atomic::{AtomicBool, AtomicU32, AtomicU64, Ordering},
    },
    thread,
    time::{Duration, Instant},
};

use anyhow::{Result, bail};

use crate::{
    i18n::tr,
    log,
    macsys::{self, CGDirectDisplayID, CGPoint, CGSize},
    store,
};

pub const MAX_VIRTUAL_DISPLAYS: usize = 4;
pub const MIN_LONG_SIDE: u16 = 1280;
pub const MAX_LONG_SIDE: u16 = 7680;
pub const MIN_SHORT_SIDE: u16 = 720;
pub const MAX_SHORT_SIDE: u16 = 4320;
pub const MIN_HZ: u16 = 60;
pub const MAX_HZ: u16 = 240;

pub const DEFAULT_WIDTH: u16 = 3544;
pub const DEFAULT_HEIGHT: u16 = 2508;
pub const DEFAULT_HZ: u16 = 60;

pub const XIAOMI_FOLD_WIDTH: u32 = 2364;
pub const XIAOMI_FOLD_HEIGHT: u32 = 1672;
pub const XIAOMI_FOLD_125X_WIDTH: u32 = 2956;
pub const XIAOMI_FOLD_125X_HEIGHT: u32 = 2092;
pub const XIAOMI_FOLD_15X_WIDTH: u32 = 3544;
pub const XIAOMI_FOLD_15X_HEIGHT: u32 = 2508;
pub const XIAOMI_FOLD_175X_WIDTH: u32 = 4140;
pub const XIAOMI_FOLD_175X_HEIGHT: u32 = 2928;
pub const XIAOMI_FOLD_2X_WIDTH: u32 = 4728;
pub const XIAOMI_FOLD_2X_HEIGHT: u32 = 3344;

pub const VENDOR_ID: u32 = 0x5243; // "RC"
pub const PRODUCT_ID: u32 = 0x5644; // "VD" (extended virtual displays)
pub const PRODUCT_ID_MAIN_MIRROR: u32 = 0x564D; // "VM" (main display resolution mirror)

/// How long temporary/auto displays survive after the creating controller disconnects.
pub const TEMP_GRACE_DURATION: Duration = Duration::from_secs(120);

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DisplayKind {
    Persistent,
    Temporary,
    Auto,
}

impl DisplayKind {
    pub fn as_str(self) -> &'static str {
        match self {
            DisplayKind::Persistent => "persistent",
            DisplayKind::Temporary => "temporary",
            DisplayKind::Auto => "auto",
        }
    }

    pub fn to_wire(self) -> u8 {
        match self {
            DisplayKind::Persistent => crate::proto::VDISP_KIND_PERSISTENT,
            DisplayKind::Temporary => crate::proto::VDISP_KIND_TEMP,
            DisplayKind::Auto => crate::proto::VDISP_KIND_AUTO,
        }
    }

    pub fn from_str(s: &str) -> Option<Self> {
        match s.trim() {
            "persistent" => Some(DisplayKind::Persistent),
            "temporary" => Some(DisplayKind::Temporary),
            "auto" => Some(DisplayKind::Auto),
            _ => None,
        }
    }

    pub fn label_zh(self) -> &'static str {
        match self {
            DisplayKind::Persistent => "常驻",
            DisplayKind::Temporary => "临时",
            DisplayKind::Auto => "自动",
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum DisplaySource {
    Local,
    Remote { peer_id: String, peer_name: String },
}

#[derive(Clone, Debug)]
pub struct VirtualDisplayInfo {
    /// 1-based display slot ("虚拟屏 1", "虚拟屏 2", ...), taking the smallest free number.
    pub slot: u8,
    /// Stable lowercase UUID string.
    pub id: String,
    /// CoreGraphics display ID string on macOS.
    pub device_name: String,
    /// CoreGraphics `CGDirectDisplayID`.
    pub target_id: u32,
    pub width: u16,
    pub height: u16,
    pub hz: u16,
    pub dpi_percent: u16,
    pub kind: DisplayKind,
    pub source: DisplaySource,
    /// For `Remote` displays, the per-peer slot index used to derive a deterministic UUID.
    pub peer_slot: u8,
    /// Set when the creating controller disconnects; deleted once elapsed.
    pub expires_at: Option<Instant>,
}

impl VirtualDisplayInfo {
    pub fn expires_in_secs(&self) -> Option<u64> {
        self.expires_at
            .map(|t| t.saturating_duration_since(Instant::now()).as_secs())
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum DriverState {
    NotInstalled,
    Installing,
    Installed,
    Failed(String),
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SavedPersistentDisplay {
    pub slot: u8,
    pub width: u16,
    pub height: u16,
    pub hz: u16,
    pub dpi_percent: u16,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PersistentConfig {
    pub last_width: u16,
    pub last_height: u16,
    pub last_hz: u16,
    pub displays: Vec<SavedPersistentDisplay>,
}

impl Default for PersistentConfig {
    fn default() -> Self {
        Self {
            last_width: DEFAULT_WIDTH,
            last_height: DEFAULT_HEIGHT,
            last_hz: DEFAULT_HZ,
            displays: Vec::new(),
        }
    }
}

pub fn config_path(key_path: &Path) -> PathBuf {
    key_path.with_file_name("vdisplays.txt")
}

impl PersistentConfig {
    pub fn load(path: &Path) -> Self {
        let mut cfg = Self::default();
        let Ok(text) = std::fs::read_to_string(path) else {
            return cfg;
        };
        for line in text.lines() {
            let line = line.trim();
            if line.is_empty() || line.starts_with('#') {
                continue;
            }
            let mut cols = line.split('\t');
            match cols.next() {
                Some("last") => {
                    if let (Some(w), Some(h), Some(hz)) = (
                        cols.next().and_then(|s| s.parse::<u16>().ok()),
                        cols.next().and_then(|s| s.parse::<u16>().ok()),
                        cols.next().and_then(|s| s.parse::<u16>().ok()),
                    ) && let Ok((vw, vh, vhz)) = validate_spec(w, h, hz)
                    {
                        cfg.last_width = vw;
                        cfg.last_height = vh;
                        cfg.last_hz = vhz;
                    }
                }
                Some("display") => {
                    if let (Some(slot), Some(w), Some(h), Some(hz)) = (
                        cols.next().and_then(|s| s.parse::<u8>().ok()),
                        cols.next().and_then(|s| s.parse::<u16>().ok()),
                        cols.next().and_then(|s| s.parse::<u16>().ok()),
                        cols.next().and_then(|s| s.parse::<u16>().ok()),
                    ) {
                        let dpi = cols.next().and_then(|s| s.parse::<u16>().ok()).unwrap_or(0);
                        if (1..=MAX_VIRTUAL_DISPLAYS as u8).contains(&slot)
                            && let Ok((vw, vh, vhz)) = validate_spec(w, h, hz)
                            && !cfg.displays.iter().any(|d| d.slot == slot)
                        {
                            cfg.displays.push(SavedPersistentDisplay {
                                slot,
                                width: vw,
                                height: vh,
                                hz: vhz,
                                dpi_percent: dpi,
                            });
                        }
                    }
                }
                _ => {}
            }
        }
        cfg.displays.sort_by_key(|d| d.slot);
        cfg.displays.truncate(MAX_VIRTUAL_DISPLAYS);
        cfg
    }

    pub fn save(&self, path: &Path) -> Result<()> {
        let mut out = String::from("# remote-control virtual displays v1\n");
        out += &format!(
            "last\t{}\t{}\t{}\n",
            self.last_width, self.last_height, self.last_hz
        );
        for d in &self.displays {
            out += &format!(
                "display\t{}\t{}\t{}\t{}\t{}\n",
                d.slot, d.width, d.height, d.hz, d.dpi_percent
            );
        }
        store::write_atomic(path, out.as_bytes())
    }

    pub fn next_free_slot(&self) -> Option<u8> {
        (1..=MAX_VIRTUAL_DISPLAYS as u8)
            .find(|s| !self.displays.iter().any(|d| d.slot == *s))
    }
}

/// Validates and normalizes a custom virtual display specification:
/// - Long side: 1280..=3840, short side: 720..=2160 (both landscape and portrait allowed)
/// - Refresh rate: 60..=240 Hz
/// - Odd width or height is rounded down by 1 (video encoders require even dimensions)
pub fn validate_spec(width: u16, height: u16, hz: u16) -> Result<(u16, u16, u16)> {
    let long = width.max(height);
    let short = width.min(height);
    if !(MIN_LONG_SIDE..=MAX_LONG_SIDE).contains(&long)
        || !(MIN_SHORT_SIDE..=MAX_SHORT_SIDE).contains(&short)
    {
        bail!(
            "{width}×{height} 不支持：长边要 {MIN_LONG_SIDE}–{MAX_LONG_SIDE}，短边要 {MIN_SHORT_SIDE}–{MAX_SHORT_SIDE}（横竖都行）"
        );
    }
    if !(MIN_HZ..=MAX_HZ).contains(&hz) {
        bail!("刷新率范围：{} 到 {} Hz", MIN_HZ, MAX_HZ);
    }
    Ok((width & !1, height & !1, hz))
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct ReconcileReport {
    pub pruned_ephemeral: usize,
    pub restored_persistent: usize,
    pub failed_persistent: usize,
    pub refreshed_names: usize,
    pub skipped: bool,
}

impl ReconcileReport {
    pub fn changed(self) -> bool {
        self.pruned_ephemeral > 0
            || self.restored_persistent > 0
            || self.failed_persistent > 0
            || self.refreshed_names > 0
    }
}

/// The remembered displays a reconnecting controller got back.
#[derive(Debug, Default)]
pub struct RestoreOutcome {
    pub snapshot: Vec<crate::proto::VdisplayMemoryEntry>,
    pub error: Option<String>,
}

// ---- CoreGraphics CGVirtualDisplay Objective-C bridge ----

#[link(name = "objc")]
unsafe extern "C" {
    fn objc_getClass(name: *const c_char) -> *mut c_void;
    fn sel_registerName(name: *const c_char) -> *mut c_void;
    fn objc_msgSend();
    fn objc_release(obj: *mut c_void);
}

#[link(name = "CoreFoundation", kind = "framework")]
unsafe extern "C" {
    static kCFTypeDictionaryKeyCallBacks: c_void;
    static kCFTypeDictionaryValueCallBacks: c_void;
    fn CFRelease(cf: *const c_void);
    fn CFDictionaryGetValue(the_dict: *const c_void, key: *const c_void) -> *const c_void;
    fn CFDictionaryCreate(
        allocator: *const c_void,
        keys: *const *const c_void,
        values: *const *const c_void,
        num_values: isize,
        key_callbacks: *const c_void,
        value_callbacks: *const c_void,
    ) -> *const c_void;
    fn CFURLCreateWithFileSystemPath(
        allocator: *const c_void,
        file_path: *const c_void,
        path_style: isize,
        is_directory: bool,
    ) -> *const c_void;
}

#[link(name = "ColorSync", kind = "framework")]
unsafe extern "C" {
    static kColorSyncDisplayDeviceClass: *const c_void;
    static kColorSyncCustomProfiles: *const c_void;
    static kColorSyncDeviceDefaultProfileID: *const c_void;
    fn CGDisplayCreateUUIDFromDisplayID(display: CGDirectDisplayID) -> *const c_void;
    fn ColorSyncDeviceCopyDeviceInfo(
        device_class: *const c_void,
        dev_id: *const c_void,
    ) -> *const c_void;
    fn ColorSyncDeviceSetCustomProfiles(
        device_class: *const c_void,
        dev_id: *const c_void,
        profile_info: *const c_void,
    ) -> bool;
}

#[link(name = "CoreGraphics", kind = "framework")]
unsafe extern "C" {
    static kCGDisplayShowDuplicateLowResolutionModes: *const c_void;
    fn CGGetOnlineDisplayList(max: u32, displays: *mut CGDirectDisplayID, count: *mut u32) -> i32;
    fn CGDisplayIsOnline(display: CGDirectDisplayID) -> u32;
    fn CGDisplayIsActive(display: CGDirectDisplayID) -> u32;
    fn CGDisplayMirrorsDisplay(display: CGDirectDisplayID) -> CGDirectDisplayID;
    fn CGDisplayCopyAllDisplayModes(display: CGDirectDisplayID, options: *const c_void) -> *const c_void;
    fn CGDisplayModeGetWidth(mode: *const c_void) -> usize;
    fn CGDisplayModeGetHeight(mode: *const c_void) -> usize;
    fn CGDisplayModeIsUsableForDesktopGUI(mode: *const c_void) -> bool;
    fn CGBeginDisplayConfiguration(config: *mut *mut c_void) -> i32;
    fn CGConfigureDisplayWithDisplayMode(
        config: *mut c_void,
        display: CGDirectDisplayID,
        mode: *const c_void,
        options: *const c_void,
    ) -> i32;
    fn CGConfigureDisplayMirrorOfDisplay(
        config: *mut c_void,
        display: CGDirectDisplayID,
        master: CGDirectDisplayID,
    ) -> i32;
    fn CGCompleteDisplayConfiguration(config: *mut c_void, option: u32) -> i32;
    fn CGCancelDisplayConfiguration(config: *mut c_void) -> i32;
}

const K_CG_CONFIGURE_FOR_APP_ONLY: u32 = 0;
const K_CG_CONFIGURE_FOR_SESSION: u32 = 1;
const K_CG_NULL_DIRECT_DISPLAY: CGDirectDisplayID = 0;

unsafe extern "C" {
    fn dispatch_get_global_queue(identifier: isize, flags: usize) -> *mut c_void;
}

fn cls(name: &CStr) -> Result<*mut c_void> {
    let p = unsafe { objc_getClass(name.as_ptr()) };
    if p.is_null() {
        bail!("macOS CoreGraphics class {:?} unavailable", name);
    }
    Ok(p)
}

fn sel(name: &CStr) -> *mut c_void {
    unsafe { sel_registerName(name.as_ptr()) }
}

/// Owns a retained `CGVirtualDisplay*` Objective-C object. Dropping this handle
/// releases the object, immediately unplugging the virtual display from macOS.
struct CgVirtualDisplayHandle {
    obj: NonNull<c_void>,
    display_id: CGDirectDisplayID,
}

// SAFETY: `CGVirtualDisplay` is a reference-counted Objective-C object managed
// behind `VirtualDisplayManager`'s mutex and CoreGraphics' internal dispatch queue.
unsafe impl Send for CgVirtualDisplayHandle {}
unsafe impl Sync for CgVirtualDisplayHandle {}

impl Drop for CgVirtualDisplayHandle {
    fn drop(&mut self) {
        objc2::rc::autoreleasepool(|_| unsafe {
            objc_release(self.obj.as_ptr());
        });
    }
}

fn wait_display_removed(cg_id: CGDirectDisplayID, max_wait: Duration) {
    let deadline = Instant::now() + max_wait;
    while Instant::now() < deadline {
        if unsafe { CGDisplayIsOnline(cg_id) == 0 } && !macsys::active_displays().contains(&cg_id) {
            break;
        }
        thread::sleep(Duration::from_millis(20));
    }
}

fn is_external_virtual_display(d: CGDirectDisplayID) -> bool {
    if d == 0 || unsafe { macsys::CGDisplayIsBuiltin(d) != 0 } {
        return false;
    }
    let v = unsafe { macsys::CGDisplayVendorNumber(d) };
    let m = unsafe { macsys::CGDisplayModelNumber(d) };
    v == VENDOR_ID
        || (v == 0x4D45 && (m == 0x4F4E || m == 0x4F50))
        || v == 0x756e_6b6e
        || m == 0x7669_7274
}

/// Fixed physical dimensions (mm) per virtual display role so macOS WindowServer's
/// `GenerateInternalUUIDForDisplay` derives a single deterministic `CFUUID` across all
/// resolution switches instead of leaking a new 39-locale ColorSync device record & `.icc`
/// file into `/Library/Caches/ColorSync/com.apple.colorsync.devices` on every `(w, h)`.
const COMPANION_VDISP_SIZE_MM: CGSize = CGSize { width: 597.0, height: 336.0 };
const MAIN_MIRROR_VDISP_SIZE_MM: CGSize = CGSize { width: 341.0, height: 242.0 };
const SRGB_PROFILE_POSIX_PATH: &str = "/System/Library/ColorSync/Profiles/sRGB Profile.icc";

/// Idempotently binds a virtual display's per-user ColorSync custom profile to system sRGB.
/// Checks `ColorSyncDeviceCopyDeviceInfo` first to avoid redundant `DeviceProfilesNotification`
/// broadcasts when the deterministic UUID already points to sRGB.
fn ensure_display_srgb_profile(display_id: CGDirectDisplayID) {
    if display_id == 0 {
        return;
    }
    unsafe {
        let uuid = CGDisplayCreateUUIDFromDisplayID(display_id);
        if uuid.is_null() {
            return;
        }
        let key_one = macsys::cf_string("1");
        let already_bound = {
            let info = ColorSyncDeviceCopyDeviceInfo(kColorSyncDisplayDeviceClass, uuid);
            let mut bound = false;
            if !info.is_null() {
                let custom = CFDictionaryGetValue(info, kColorSyncCustomProfiles);
                if !custom.is_null() {
                    let has_default = !CFDictionaryGetValue(custom, kColorSyncDeviceDefaultProfileID).is_null();
                    let has_one = !key_one.is_null() && !CFDictionaryGetValue(custom, key_one).is_null();
                    bound = has_default || has_one;
                }
                CFRelease(info);
            }
            bound
        };

        if !already_bound {
            let cf_path = macsys::cf_string(SRGB_PROFILE_POSIX_PATH);
            if !cf_path.is_null() {
                // kCFURLPOSIXPathStyle == 0
                let url = CFURLCreateWithFileSystemPath(std::ptr::null(), cf_path, 0, false);
                CFRelease(cf_path);
                if !url.is_null() {
                    let keys = [kColorSyncDeviceDefaultProfileID];
                    let vals = [url];
                    let dict = CFDictionaryCreate(
                        std::ptr::null(),
                        keys.as_ptr(),
                        vals.as_ptr(),
                        1,
                        &raw const kCFTypeDictionaryKeyCallBacks,
                        &raw const kCFTypeDictionaryValueCallBacks,
                    );
                    if !dict.is_null() {
                        let _ = ColorSyncDeviceSetCustomProfiles(
                            kColorSyncDisplayDeviceClass,
                            uuid,
                            dict,
                        );
                        CFRelease(dict);
                    }
                    CFRelease(url);
                }
            }
        }

        if !key_one.is_null() {
            CFRelease(key_one);
        }
        CFRelease(uuid);
    }
}

fn spawn_cg_virtual_display(
    display_name: &str,
    serial_num: u32,
    width: u16,
    height: u16,
    hz: u16,
) -> Result<CgVirtualDisplayHandle> {
    if !crate::vdisplay_driver::driver_installed() {
        bail!(
            "{}",
            tr(
                "当前 macOS 版本不支持 CGVirtualDisplay 虚拟屏",
                "CGVirtualDisplay is unavailable on this macOS version"
            )
        );
    }

    objc2::rc::autoreleasepool(|_| unsafe {
        let msg_id: unsafe extern "C" fn(*mut c_void, *mut c_void) -> *mut c_void =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_id_id: unsafe extern "C" fn(*mut c_void, *mut c_void, *mut c_void) -> *mut c_void =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_void_id: unsafe extern "C" fn(*mut c_void, *mut c_void, *mut c_void) =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_void_u32: unsafe extern "C" fn(*mut c_void, *mut c_void, u32) =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_void_size: unsafe extern "C" fn(*mut c_void, *mut c_void, CGSize) =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_void_pt: unsafe extern "C" fn(*mut c_void, *mut c_void, CGPoint) =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_mode_init: unsafe extern "C" fn(*mut c_void, *mut c_void, u32, u32, f64) -> *mut c_void =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_u32: unsafe extern "C" fn(*mut c_void, *mut c_void) -> u32 =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_bool_id: unsafe extern "C" fn(*mut c_void, *mut c_void, *mut c_void) -> bool =
            std::mem::transmute(objc_msgSend as *const ());

        let msg_array: unsafe extern "C" fn(*mut c_void, *mut c_void, *const *const c_void, usize) -> *mut c_void =
            std::mem::transmute(objc_msgSend as *const ());

        let desc_cls = cls(c"CGVirtualDisplayDescriptor")?;
        let mode_cls = cls(c"CGVirtualDisplayMode")?;
        let settings_cls = cls(c"CGVirtualDisplaySettings")?;
        let vd_cls = cls(c"CGVirtualDisplay")?;
        let array_cls = cls(c"NSArray")?;

        let desc = msg_id(msg_id(desc_cls, sel(c"alloc")), sel(c"init"));
        if desc.is_null() {
            bail!("failed to allocate CGVirtualDisplayDescriptor");
        }

        let cf_name = macsys::cf_string(display_name);
        if !cf_name.is_null() {
            msg_void_id(desc, sel(c"setName:"), cf_name as *mut c_void);
            CFRelease(cf_name);
        }

        let max_w = (width as u32).max(3840);
        let max_h = (height as u32).max(2160);
        msg_void_u32(desc, sel(c"setMaxPixelsWide:"), max_w);
        msg_void_u32(desc, sel(c"setMaxPixelsHigh:"), max_h);

        // Keep physical millimeter dimensions constant per slot so WindowServer reuses the
        // same deterministic display UUID across resolution changes (prevents ColorSync bloat).
        msg_void_size(desc, sel(c"setSizeInMillimeters:"), COMPANION_VDISP_SIZE_MM);

        msg_void_u32(desc, sel(c"setVendorID:"), VENDOR_ID);
        msg_void_u32(desc, sel(c"setProductID:"), PRODUCT_ID);
        msg_void_u32(desc, sel(c"setSerialNum:"), serial_num);

        // Standard sRGB / D65 primaries.
        msg_void_pt(desc, sel(c"setRedPrimary:"), CGPoint { x: 0.6400, y: 0.3300 });
        msg_void_pt(desc, sel(c"setGreenPrimary:"), CGPoint { x: 0.3000, y: 0.6000 });
        msg_void_pt(desc, sel(c"setBluePrimary:"), CGPoint { x: 0.1500, y: 0.0600 });
        msg_void_pt(desc, sel(c"setWhitePoint:"), CGPoint { x: 0.3127, y: 0.3290 });

        let queue = dispatch_get_global_queue(0, 0);
        if !queue.is_null() {
            msg_void_id(desc, sel(c"setDispatchQueue:"), queue);
        }

        let vd = msg_id_id(msg_id(vd_cls, sel(c"alloc")), sel(c"initWithDescriptor:"), desc);
        objc_release(desc);
        let Some(obj) = NonNull::new(vd) else {
            bail!("CGVirtualDisplay initWithDescriptor returned nil");
        };

        // Guard early so any error below releases `vd`.
        let display_id = msg_u32(obj.as_ptr(), sel(c"displayID"));
        let handle = CgVirtualDisplayHandle { obj, display_id };
        if display_id == 0 {
            bail!("CGVirtualDisplay returned displayID 0");
        }

        // Offer both a 2x Retina HiDPI logical mode (w/2 x h/2 backed by w x h pixels)
        // when resolution >= 1920x1080 (or portrait 1080x1920) AND the native w x h mode.
        // Putting native last keeps exact pixel dimensions active by default while unlocking
        // HiDPI switching in macOS System Settings > Displays.
        let mut mode_objs: Vec<*const c_void> = Vec::with_capacity(2);
        let can_hidpi = width.max(height) >= 1920
            && width.min(height) >= 1080
            && width.is_multiple_of(2)
            && height.is_multiple_of(2);

        if can_hidpi {
            let m_hi = msg_mode_init(
                msg_id(mode_cls, sel(c"alloc")),
                sel(c"initWithWidth:height:refreshRate:"),
                (width / 2) as u32,
                (height / 2) as u32,
                hz as f64,
            );
            if !m_hi.is_null() {
                mode_objs.push(m_hi as *const c_void);
            }
        }

        let m_native = msg_mode_init(
            msg_id(mode_cls, sel(c"alloc")),
            sel(c"initWithWidth:height:refreshRate:"),
            width as u32,
            height as u32,
            hz as f64,
        );
        if m_native.is_null() {
            for &m in &mode_objs {
                objc_release(m as *mut c_void);
            }
            bail!("failed to allocate CGVirtualDisplayMode");
        }
        mode_objs.push(m_native as *const c_void);

        let ns_modes = msg_array(
            msg_id(array_cls, sel(c"alloc")),
            sel(c"initWithObjects:count:"),
            mode_objs.as_ptr(),
            mode_objs.len(),
        );
        for &m in &mode_objs {
            objc_release(m as *mut c_void);
        }
        if ns_modes.is_null() {
            bail!("failed to create modes NSArray");
        }

        let settings = msg_id(msg_id(settings_cls, sel(c"alloc")), sel(c"init"));
        if settings.is_null() {
            objc_release(ns_modes);
            bail!("failed to allocate CGVirtualDisplaySettings");
        }
        msg_void_u32(settings, sel(c"setHiDPI:"), if can_hidpi { 1 } else { 0 });
        msg_void_id(settings, sel(c"setModes:"), ns_modes);
        objc_release(ns_modes);

        let applied = msg_bool_id(handle.obj.as_ptr(), sel(c"applySettings:"), settings);
        objc_release(settings);
        if !applied {
            bail!("CGVirtualDisplay applySettings failed for {width}×{height}@{hz}Hz");
        }

        // Wait up to 1.5s for WindowServer to publish the display in CGGetActiveDisplayList.
        let deadline = Instant::now() + Duration::from_millis(1500);
        while Instant::now() < deadline {
            if macsys::active_displays().contains(&display_id) {
                break;
            }
            thread::sleep(Duration::from_millis(25));
        }
        // For >= 2364px panels (Xiaomi 18 Fold / 2x / 2K / 4K), default to crisp 2x Retina HiDPI;
        // keep 1920x1080 at 1x full-HD desktop logical size by default.
        if can_hidpi && width.max(height) >= 2364 {
            thread::sleep(Duration::from_millis(200));
            let _ = apply_native_mode_if_available(display_id, width as u32, height as u32, true, hz);
        }
        ensure_display_srgb_profile(display_id);

        Ok(handle)
    })
}

fn derive_uuid_string(domain: &[u8], owner: &[u8], index: u8) -> String {
    // Deterministic 128-bit FNV-1a / splitmix64 UUID v5-shaped identifier (no optional crate needed).
    fn mix(mut x: u64) -> u64 {
        x = (x ^ (x >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
        x = (x ^ (x >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
        x ^ (x >> 31)
    }
    let mut h1: u64 = 0xcbf2_9ce4_8422_2325;
    let mut h2: u64 = 0x8422_2325_cbf2_9ce4;
    for &b in domain.iter().chain(&[0]).chain(owner).chain(&[0, index]) {
        h1 ^= b as u64;
        h1 = h1.wrapping_mul(0x0100_0000_01b3);
        h2 = mix(h2 ^ (b as u64).wrapping_add(h1));
    }
    h1 = mix(h1);
    h2 = mix(h2);
    let mut bytes = [0u8; 16];
    bytes[..8].copy_from_slice(&h1.to_be_bytes());
    bytes[8..].copy_from_slice(&h2.to_be_bytes());
    bytes[6] = (bytes[6] & 0x0f) | 0x50;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    format!(
        "{:02x}{:02x}{:02x}{:02x}-{:02x}{:02x}-{:02x}{:02x}-{:02x}{:02x}-{:02x}{:02x}{:02x}{:02x}{:02x}{:02x}",
        bytes[0], bytes[1], bytes[2], bytes[3],
        bytes[4], bytes[5],
        bytes[6], bytes[7],
        bytes[8], bytes[9],
        bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
    )
}

fn derive_persistent_id(host_id: &str, slot: u8) -> String {
    derive_uuid_string(b"rc-mac-vdisplay-persistent-v1", host_id.as_bytes(), slot)
}

fn derive_remote_id(peer_id: &str, peer_slot: u8) -> String {
    derive_uuid_string(b"rc-mac-vdisplay-remote-v1", peer_id.as_bytes(), peer_slot)
}

struct ManagedDisplay {
    info: VirtualDisplayInfo,
    handle: CgVirtualDisplayHandle,
}

#[derive(Clone, Debug)]
pub struct MainDisplayConfig {
    pub pixel_width: u32,
    pub pixel_height: u32,
    pub hidpi: bool,
    pub hz: u16,
    pub auto_phone: bool,
}

impl Default for MainDisplayConfig {
    fn default() -> Self {
        Self {
            pixel_width: XIAOMI_FOLD_15X_WIDTH,
            pixel_height: XIAOMI_FOLD_15X_HEIGHT,
            hidpi: true,
            hz: DEFAULT_HZ,
            auto_phone: true,
        }
    }
}

pub fn clamp_main_spec(width: u32, height: u32, hidpi: bool, hz: u16) -> (u32, u32, bool, u16) {
    let mut w = width.clamp(640, 7680);
    let mut h = height.clamp(640, 7680);
    let hi = hidpi && w.max(h) >= 1280 && w.min(h) >= 720;
    w &= !1;
    h &= !1;
    let clean_hz = hz.clamp(60, 240);
    (w, h, hi, clean_hz)
}

impl MainDisplayConfig {
    pub fn path_for(vdisp_cfg_path: &Path) -> PathBuf {
        vdisp_cfg_path.with_file_name("main_display.txt")
    }

    pub fn load(path: &Path) -> Self {
        let mut cfg = Self::default();
        let Ok(text) = std::fs::read_to_string(path) else {
            return cfg;
        };
        for line in text.lines() {
            let line = line.trim();
            if line.is_empty() || line.starts_with('#') {
                continue;
            }
            let mut cols = line.split('\t');
            if cols.next() == Some("target")
                && let (Some(w), Some(h), Some(hi), Some(hz), Some(auto_p)) = (
                    cols.next().and_then(|s| s.parse::<u32>().ok()),
                    cols.next().and_then(|s| s.parse::<u32>().ok()),
                    cols.next().and_then(|s| s.parse::<u8>().ok()),
                    cols.next().and_then(|s| s.parse::<u16>().ok()),
                    cols.next().and_then(|s| s.parse::<u8>().ok()),
                )
            {
                let (cw, ch, chi, chz) = clamp_main_spec(w, h, hi != 0, hz);
                cfg.pixel_width = cw;
                cfg.pixel_height = ch;
                cfg.hidpi = chi;
                cfg.hz = chz;
                cfg.auto_phone = auto_p != 0;
            }
        }
        cfg
    }

    pub fn save(&self, path: &Path) -> Result<()> {
        let out = format!(
            "# remote-control macOS main display config v1\ntarget\t{}\t{}\t{}\t{}\t{}\n",
            self.pixel_width,
            self.pixel_height,
            self.hidpi as u8,
            self.hz,
            self.auto_phone as u8,
        );
        store::write_atomic(path, out.as_bytes())
    }
}

struct ActiveMirrorOverride {
    handle: CgVirtualDisplayHandle,
    born_at: Instant,
    mirrored_physical_ids: Vec<CGDirectDisplayID>,
    pixel_w: u32,
    pixel_h: u32,
    hidpi: bool,
    hz: u16,
}

#[derive(Clone, Copy, Debug)]
struct SavedNativeMode {
    display_id: CGDirectDisplayID,
    pixel_w: u32,
    pixel_h: u32,
    hidpi: bool,
    hz: u16,
}

#[derive(Default)]
struct MainDisplayState {
    mirror: Option<ActiveMirrorOverride>,
    native_saved: Option<SavedNativeMode>,
    native_max_cache: Option<(u32, u32)>,
    auto_active: bool,
    manual_active: bool,
    active_phone_sessions: HashSet<usize>,
    restore_gen: u64,
}

fn spawn_single_mode_cg_display(
    display_name: &str,
    product_id: u32,
    serial_num: u32,
    pixel_w: u32,
    pixel_h: u32,
    hidpi: bool,
    hz: u16,
) -> Result<CgVirtualDisplayHandle> {
    if !crate::vdisplay_driver::driver_installed() {
        bail!("CGVirtualDisplay unavailable");
    }
    let (w, h, hi, clean_hz) = clamp_main_spec(pixel_w, pixel_h, hidpi, hz);

    objc2::rc::autoreleasepool(|_| unsafe {
        let msg_id: unsafe extern "C" fn(*mut c_void, *mut c_void) -> *mut c_void =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_id_id: unsafe extern "C" fn(*mut c_void, *mut c_void, *mut c_void) -> *mut c_void =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_void_id: unsafe extern "C" fn(*mut c_void, *mut c_void, *mut c_void) =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_void_u32: unsafe extern "C" fn(*mut c_void, *mut c_void, u32) =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_void_size: unsafe extern "C" fn(*mut c_void, *mut c_void, CGSize) =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_void_pt: unsafe extern "C" fn(*mut c_void, *mut c_void, CGPoint) =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_mode_init: unsafe extern "C" fn(*mut c_void, *mut c_void, u32, u32, f64) -> *mut c_void =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_u32: unsafe extern "C" fn(*mut c_void, *mut c_void) -> u32 =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_bool_id: unsafe extern "C" fn(*mut c_void, *mut c_void, *mut c_void) -> bool =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_array: unsafe extern "C" fn(*mut c_void, *mut c_void, *const *const c_void, usize) -> *mut c_void =
            std::mem::transmute(objc_msgSend as *const ());

        let desc_cls = cls(c"CGVirtualDisplayDescriptor")?;
        let mode_cls = cls(c"CGVirtualDisplayMode")?;
        let settings_cls = cls(c"CGVirtualDisplaySettings")?;
        let vd_cls = cls(c"CGVirtualDisplay")?;
        let array_cls = cls(c"NSArray")?;

        let desc = msg_id(msg_id(desc_cls, sel(c"alloc")), sel(c"init"));
        if desc.is_null() {
            bail!("failed to allocate CGVirtualDisplayDescriptor");
        }
        let cf_name = macsys::cf_string(display_name);
        if !cf_name.is_null() {
            msg_void_id(desc, sel(c"setName:"), cf_name as *mut c_void);
            CFRelease(cf_name);
        }
        msg_void_u32(desc, sel(c"setMaxPixelsWide:"), w.max(h).max(5120));
        msg_void_u32(desc, sel(c"setMaxPixelsHigh:"), w.max(h).max(5120));
        msg_void_size(desc, sel(c"setSizeInMillimeters:"), MAIN_MIRROR_VDISP_SIZE_MM);
        msg_void_u32(desc, sel(c"setVendorID:"), VENDOR_ID);
        msg_void_u32(desc, sel(c"setProductID:"), product_id);
        msg_void_u32(desc, sel(c"setSerialNum:"), serial_num);
        msg_void_pt(desc, sel(c"setRedPrimary:"), CGPoint { x: 0.6400, y: 0.3300 });
        msg_void_pt(desc, sel(c"setGreenPrimary:"), CGPoint { x: 0.3000, y: 0.6000 });
        msg_void_pt(desc, sel(c"setBluePrimary:"), CGPoint { x: 0.1500, y: 0.0600 });
        msg_void_pt(desc, sel(c"setWhitePoint:"), CGPoint { x: 0.3127, y: 0.3290 });
        let queue = dispatch_get_global_queue(0, 0);
        if !queue.is_null() {
            msg_void_id(desc, sel(c"setDispatchQueue:"), queue);
        }

        let vd = msg_id_id(msg_id(vd_cls, sel(c"alloc")), sel(c"initWithDescriptor:"), desc);
        objc_release(desc);
        let Some(obj) = NonNull::new(vd) else {
            bail!("CGVirtualDisplay initWithDescriptor returned nil");
        };
        let display_id = msg_u32(obj.as_ptr(), sel(c"displayID"));
        let handle = CgVirtualDisplayHandle { obj, display_id };
        if display_id == 0 {
            bail!("CGVirtualDisplay returned displayID 0");
        }

        let mut mode_ptrs: Vec<*const c_void> = Vec::with_capacity(2);
        if hi {
            let mode_hi = msg_mode_init(
                msg_id(mode_cls, sel(c"alloc")),
                sel(c"initWithWidth:height:refreshRate:"),
                w / 2,
                h / 2,
                clean_hz as f64,
            );
            if mode_hi.is_null() {
                bail!("failed to allocate HiDPI CGVirtualDisplayMode");
            }
            mode_ptrs.push(mode_hi as *const c_void);
        }
        let mode_native = msg_mode_init(
            msg_id(mode_cls, sel(c"alloc")),
            sel(c"initWithWidth:height:refreshRate:"),
            w,
            h,
            clean_hz as f64,
        );
        if mode_native.is_null() {
            for &m in &mode_ptrs {
                objc_release(m as *mut c_void);
            }
            bail!("failed to allocate native CGVirtualDisplayMode");
        }
        mode_ptrs.push(mode_native as *const c_void);

        let ns_modes = msg_array(
            msg_id(array_cls, sel(c"alloc")),
            sel(c"initWithObjects:count:"),
            mode_ptrs.as_ptr(),
            mode_ptrs.len(),
        );
        for &m in &mode_ptrs {
            objc_release(m as *mut c_void);
        }
        if ns_modes.is_null() {
            bail!("failed to allocate modes NSArray");
        }

        let settings = msg_id(msg_id(settings_cls, sel(c"alloc")), sel(c"init"));
        if settings.is_null() {
            objc_release(ns_modes);
            bail!("failed to allocate CGVirtualDisplaySettings");
        }
        msg_void_u32(settings, sel(c"setHiDPI:"), if hi { 1 } else { 0 });
        msg_void_id(settings, sel(c"setModes:"), ns_modes);
        objc_release(ns_modes);

        let applied = msg_bool_id(handle.obj.as_ptr(), sel(c"applySettings:"), settings);
        objc_release(settings);
        if !applied {
            bail!("CGVirtualDisplay applySettings failed for {w}×{h}");
        }

        let deadline = Instant::now() + Duration::from_millis(2000);
        while Instant::now() < deadline {
            if CGDisplayIsOnline(display_id) != 0 && macsys::active_displays().contains(&display_id) {
                break;
            }
            thread::sleep(Duration::from_millis(25));
        }
        thread::sleep(Duration::from_millis(200));
        if hi {
            let _ = apply_native_mode_if_available(display_id, w, h, true, clean_hz);
        }
        ensure_display_srgb_profile(display_id);
        Ok(handle)
    })
}

fn reconfigure_single_mode_cg_display(
    vd_obj: *mut c_void,
    display_id: CGDirectDisplayID,
    pixel_w: u32,
    pixel_h: u32,
    hidpi: bool,
    hz: u16,
) -> bool {
    let (w, h, hi, clean_hz) = clamp_main_spec(pixel_w, pixel_h, hidpi, hz);
    objc2::rc::autoreleasepool(|_| unsafe {
        let msg_id: unsafe extern "C" fn(*mut c_void, *mut c_void) -> *mut c_void =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_void_id: unsafe extern "C" fn(*mut c_void, *mut c_void, *mut c_void) =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_void_u32: unsafe extern "C" fn(*mut c_void, *mut c_void, u32) =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_mode_init: unsafe extern "C" fn(*mut c_void, *mut c_void, u32, u32, f64) -> *mut c_void =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_bool_id: unsafe extern "C" fn(*mut c_void, *mut c_void, *mut c_void) -> bool =
            std::mem::transmute(objc_msgSend as *const ());
        let msg_array: unsafe extern "C" fn(*mut c_void, *mut c_void, *const *const c_void, usize) -> *mut c_void =
            std::mem::transmute(objc_msgSend as *const ());

        let Ok(mode_cls) = cls(c"CGVirtualDisplayMode") else { return false };
        let Ok(settings_cls) = cls(c"CGVirtualDisplaySettings") else { return false };
        let Ok(array_cls) = cls(c"NSArray") else { return false };

        let mut mode_ptrs: Vec<*const c_void> = Vec::with_capacity(2);
        if hi {
            let mode_hi = msg_mode_init(
                msg_id(mode_cls, sel(c"alloc")),
                sel(c"initWithWidth:height:refreshRate:"),
                w / 2,
                h / 2,
                clean_hz as f64,
            );
            if mode_hi.is_null() {
                return false;
            }
            mode_ptrs.push(mode_hi as *const c_void);
        }
        let mode_native = msg_mode_init(
            msg_id(mode_cls, sel(c"alloc")),
            sel(c"initWithWidth:height:refreshRate:"),
            w,
            h,
            clean_hz as f64,
        );
        if mode_native.is_null() {
            for &m in &mode_ptrs {
                objc_release(m as *mut c_void);
            }
            return false;
        }
        mode_ptrs.push(mode_native as *const c_void);

        let ns_modes = msg_array(
            msg_id(array_cls, sel(c"alloc")),
            sel(c"initWithObjects:count:"),
            mode_ptrs.as_ptr(),
            mode_ptrs.len(),
        );
        for &m in &mode_ptrs {
            objc_release(m as *mut c_void);
        }
        if ns_modes.is_null() {
            return false;
        }

        let settings = msg_id(msg_id(settings_cls, sel(c"alloc")), sel(c"init"));
        if settings.is_null() {
            objc_release(ns_modes);
            return false;
        }
        msg_void_u32(settings, sel(c"setHiDPI:"), if hi { 1 } else { 0 });
        msg_void_id(settings, sel(c"setModes:"), ns_modes);
        objc_release(ns_modes);

        let applied = msg_bool_id(vd_obj, sel(c"applySettings:"), settings);
        objc_release(settings);
        if !applied {
            return false;
        }

        for attempt in 0..10 {
            thread::sleep(Duration::from_millis(if attempt == 0 { 60 } else { 45 }));
            if hi {
                let _ = apply_native_mode_if_available(display_id, w, h, true, clean_hz);
            } else {
                let _ = apply_native_mode_if_available(display_id, w, h, false, clean_hz);
            }
            let (_, _, v_pw, v_ph, _, v_hi) = current_display_mode_info(display_id);
            if v_pw == w && v_ph == h && v_hi == hi {
                return true;
            }
        }
        false
    })
}

fn current_display_mode_info(d: CGDirectDisplayID) -> (u32, u32, u32, u32, u16, bool) {
    unsafe {
        let mode = macsys::CGDisplayCopyDisplayMode(d);
        if mode.is_null() {
            let b = macsys::display_bounds(d);
            let lw = b.width().max(1) as u32;
            let lh = b.height().max(1) as u32;
            let (pw, ph) = macsys::display_pixels(d);
            return (lw, lh, pw, ph, 60, pw > lw);
        }
        let lw = CGDisplayModeGetWidth(mode) as u32;
        let lh = CGDisplayModeGetHeight(mode) as u32;
        let pw = macsys::CGDisplayModeGetPixelWidth(mode) as u32;
        let ph = macsys::CGDisplayModeGetPixelHeight(mode) as u32;
        let hz_raw = macsys::CGDisplayModeGetRefreshRate(mode);
        let hz = if hz_raw >= 1.0 { (hz_raw.round() as u16).max(30) } else { 60 };
        macsys::CGDisplayModeRelease(mode);
        (lw.max(1), lh.max(1), pw.max(1), ph.max(1), hz, pw > lw)
    }
}

fn online_physical_displays(excluded: &[CGDirectDisplayID]) -> Vec<CGDirectDisplayID> {
    let mut ids = [0u32; 32];
    let mut cnt = 0u32;
    if unsafe { CGGetOnlineDisplayList(ids.len() as u32, ids.as_mut_ptr(), &mut cnt) } != 0 {
        return Vec::new();
    }
    let mut out = Vec::new();
    for &d in &ids[..cnt as usize] {
        if d == 0 || excluded.contains(&d) {
            continue;
        }
        if unsafe { macsys::CGDisplayIsBuiltin(d) } == 0 {
            let v = unsafe { macsys::CGDisplayVendorNumber(d) };
            let m = unsafe { macsys::CGDisplayModelNumber(d) };
            if v == 0 || v == 0xFFFF_FFFF || v == 0x756e_6b6e || m == 0x7669_7274 {
                continue;
            }
            if v == VENDOR_ID && (m == PRODUCT_ID || m == PRODUCT_ID_MAIN_MIRROR) {
                continue;
            }
            // Also ignore MeonBar virtual displays if running alongside.
            if v == 0x4D45 && (m == 0x4F4E || m == 0x4F50) {
                continue;
            }
        }
        out.push(d);
    }
    out
}

fn query_max_native_pixels(d: CGDirectDisplayID) -> (u32, u32) {
    unsafe {
        let keys = [kCGDisplayShowDuplicateLowResolutionModes];
        let vals = [macsys::kCFBooleanTrue];
        let opts = macsys::CFDictionaryCreate(
            std::ptr::null(),
            keys.as_ptr(),
            vals.as_ptr(),
            1,
            &macsys::kCFTypeDictionaryKeyCallBacks as *const c_void,
            &macsys::kCFTypeDictionaryValueCallBacks as *const c_void,
        );
        let arr = CGDisplayCopyAllDisplayModes(d, opts);
        if !opts.is_null() {
            CFRelease(opts);
        }
        if arr.is_null() {
            return macsys::display_pixels(d);
        }
        let n = crate::macmedia::CFArrayGetCount(arr);
        let mut best = (0u32, 0u32);
        for i in 0..n {
            let m = crate::macmedia::CFArrayGetValueAtIndex(arr, i);
            if m.is_null() || !CGDisplayModeIsUsableForDesktopGUI(m) {
                continue;
            }
            let lw = CGDisplayModeGetWidth(m) as u32;
            let lh = CGDisplayModeGetHeight(m) as u32;
            let pw = macsys::CGDisplayModeGetPixelWidth(m) as u32;
            let ph = macsys::CGDisplayModeGetPixelHeight(m) as u32;
            // Cap at 2x physical panel resolution (e.g. 5120x2880 for 2560x1440 HiDPI).
            if pw > lw && lw == 2560 && pw == 5120 && pw > best.0 {
                best = (pw, ph);
            } else if pw == lw && pw > best.0 && best.0 < 5120 {
                best = (pw, ph);
            }
            let _ = lh;
        }
        CFRelease(arr);
        if best.0 == 0 { macsys::display_pixels(d) } else { best }
    }
}

fn apply_native_mode_if_available(
    d: CGDirectDisplayID,
    pixel_w: u32,
    pixel_h: u32,
    hidpi: bool,
    preferred_hz: u16,
) -> Result<bool> {
    unsafe {
        let keys = [kCGDisplayShowDuplicateLowResolutionModes];
        let vals = [macsys::kCFBooleanTrue];
        let opts = macsys::CFDictionaryCreate(
            std::ptr::null(),
            keys.as_ptr(),
            vals.as_ptr(),
            1,
            &macsys::kCFTypeDictionaryKeyCallBacks as *const c_void,
            &macsys::kCFTypeDictionaryValueCallBacks as *const c_void,
        );
        let arr = CGDisplayCopyAllDisplayModes(d, opts);
        if !opts.is_null() {
            CFRelease(opts);
        }
        if arr.is_null() {
            return Ok(false);
        }
        let n = crate::macmedia::CFArrayGetCount(arr);
        let expected_lw = if hidpi { pixel_w / 2 } else { pixel_w };
        let expected_lh = if hidpi { pixel_h / 2 } else { pixel_h };
        let mut chosen: *const c_void = std::ptr::null();
        let mut best_hz_diff = u16::MAX;
        for i in 0..n {
            let m = crate::macmedia::CFArrayGetValueAtIndex(arr, i);
            if m.is_null() || !CGDisplayModeIsUsableForDesktopGUI(m) {
                continue;
            }
            let lw = CGDisplayModeGetWidth(m) as u32;
            let lh = CGDisplayModeGetHeight(m) as u32;
            let pw = macsys::CGDisplayModeGetPixelWidth(m) as u32;
            let ph = macsys::CGDisplayModeGetPixelHeight(m) as u32;
            let is_hi = pw > lw;
            if lw == expected_lw && lh == expected_lh && pw == pixel_w && ph == pixel_h && is_hi == hidpi {
                let raw_hz = macsys::CGDisplayModeGetRefreshRate(m);
                let hz = if raw_hz >= 1.0 { raw_hz.round() as u16 } else { 60 };
                let diff = hz.abs_diff(preferred_hz);
                if diff < best_hz_diff {
                    best_hz_diff = diff;
                    chosen = m;
                }
            }
        }
        if chosen.is_null() {
            CFRelease(arr);
            return Ok(false);
        }
        let mut last_rc = 0;
        let mut applied = false;
        for opt in [K_CG_CONFIGURE_FOR_APP_ONLY, K_CG_CONFIGURE_FOR_SESSION] {
            let mut cfg_ref: *mut c_void = std::ptr::null_mut();
            if CGBeginDisplayConfiguration(&mut cfg_ref) != 0 || cfg_ref.is_null() {
                last_rc = -1;
                continue;
            }
            if CGConfigureDisplayWithDisplayMode(cfg_ref, d, chosen, std::ptr::null()) != 0 {
                let _ = CGCancelDisplayConfiguration(cfg_ref);
                continue;
            }
            let rc = CGCompleteDisplayConfiguration(cfg_ref, opt);
            last_rc = rc;
            if rc == 0 {
                thread::sleep(Duration::from_millis(130));
                let (_, _, cur_pw, cur_ph, _, cur_hi) = current_display_mode_info(d);
                if cur_pw == pixel_w && cur_ph == pixel_h && cur_hi == hidpi {
                    applied = true;
                    break;
                }
                if opt == K_CG_CONFIGURE_FOR_SESSION {
                    thread::sleep(Duration::from_millis(120));
                    applied = true;
                    break;
                }
            }
        }
        CFRelease(arr);
        if !applied && last_rc != 0 {
            bail!("CGCompleteDisplayConfiguration failed ({last_rc})");
        }
        Ok(applied)
    }
}

struct Inner {
    host_id: String,
    config_path: PathBuf,
    op_lock: Mutex<()>,
    displays: Mutex<Vec<ManagedDisplay>>,
    main_disp: Mutex<MainDisplayState>,
    cached_main_cfg: Mutex<MainDisplayConfig>,
    active_mirror_id: AtomicU32,
    snap_auto_active: AtomicBool,
    snap_can_restore: AtomicBool,
    snap_native_max: AtomicU64,
    on_change: Mutex<Option<Arc<dyn Fn() + Send + Sync>>>,
    expiry_running: Mutex<bool>,
}

#[derive(Clone)]
pub struct VirtualDisplayManager {
    inner: Arc<Inner>,
}

static GLOBAL_MANAGER: OnceLock<Mutex<Option<Weak<Inner>>>> = OnceLock::new();

pub(crate) fn has_global_manager() -> bool {
    GLOBAL_MANAGER
        .get()
        .and_then(|lock| lock.lock().unwrap().as_ref().and_then(Weak::upgrade))
        .is_some()
}

pub(crate) fn global_active_mirror_id() -> Option<CGDirectDisplayID> {
    let inner = GLOBAL_MANAGER
        .get()?
        .lock()
        .unwrap()
        .as_ref()
        .and_then(Weak::upgrade)?;
    let id = inner.active_mirror_id.load(Ordering::Acquire);
    (id != 0).then_some(id)
}

pub(crate) fn global_active_list() -> Vec<VirtualDisplayInfo> {
    let Some(lock) = GLOBAL_MANAGER.get() else {
        return Vec::new();
    };
    let weak = lock.lock().unwrap().clone();
    let Some(inner) = weak.and_then(|w| w.upgrade()) else {
        return Vec::new();
    };
    let mut list: Vec<VirtualDisplayInfo> = inner
        .displays
        .lock()
        .unwrap()
        .iter()
        .map(|d| d.info.clone())
        .collect();
    list.sort_by_key(|d| d.slot);
    list
}

impl VirtualDisplayManager {
    pub fn new(
        host_id: String,
        config_path: PathBuf,
        on_change: Option<Arc<dyn Fn() + Send + Sync>>,
    ) -> Self {
        let initial_main_cfg = MainDisplayConfig::load(&MainDisplayConfig::path_for(&config_path));
        let inner = Arc::new(Inner {
            host_id,
            config_path,
            op_lock: Mutex::new(()),
            displays: Mutex::new(Vec::new()),
            main_disp: Mutex::new(MainDisplayState::default()),
            cached_main_cfg: Mutex::new(initial_main_cfg),
            active_mirror_id: AtomicU32::new(0),
            snap_auto_active: AtomicBool::new(false),
            snap_can_restore: AtomicBool::new(false),
            snap_native_max: AtomicU64::new(0),
            on_change: Mutex::new(on_change),
            expiry_running: Mutex::new(false),
        });
        let slot = GLOBAL_MANAGER.get_or_init(|| Mutex::new(None));
        *slot.lock().unwrap() = Some(Arc::downgrade(&inner));
        Self { inner }
    }

    pub(crate) fn active_mirror_display_id(&self) -> Option<CGDirectDisplayID> {
        let id = self.inner.active_mirror_id.load(Ordering::Acquire);
        (id != 0).then_some(id)
    }

    fn sync_main_snapshot(&self, st: &MainDisplayState) {
        let mid = st.mirror.as_ref().map_or(0, |m| m.handle.display_id);
        self.inner.active_mirror_id.store(mid, Ordering::Release);
        self.inner.snap_auto_active.store(st.auto_active, Ordering::Release);
        self.inner
            .snap_can_restore
            .store(st.mirror.is_some() || st.native_saved.is_some(), Ordering::Release);
        if let Some((mw, mh)) = st.native_max_cache {
            self.inner
                .snap_native_max
                .store(((mw as u64) << 32) | (mh as u64), Ordering::Release);
        }
    }

    pub fn set_on_change(&self, cb: Arc<dyn Fn() + Send + Sync>) {
        *self.inner.on_change.lock().unwrap() = Some(cb);
    }

    fn notify_change(&self) {
        let cb = self.inner.on_change.lock().unwrap().clone();
        if let Some(cb) = cb {
            cb();
        }
    }

    pub fn reconcile_displays(&self) -> Result<ReconcileReport> {
        Ok(ReconcileReport::default())
    }

    pub fn owned_temporary_snapshot_matched(
        &self,
        peer_id: &str,
        requested: &[crate::proto::VdisplaySpec],
    ) -> Vec<crate::proto::VdisplayMemoryEntry> {
        let displays = self.inner.displays.lock().unwrap();
        let mut out = Vec::new();
        for (idx, r) in requested.iter().enumerate() {
            if let Some(d) = displays.iter().find(|d| {
                d.info.kind == DisplayKind::Temporary
                    && matches!(&d.info.source, DisplaySource::Remote { peer_id: owner, .. } if owner == peer_id)
                    && r.width == d.info.width
                    && r.height == d.info.height
            }) {
                out.push(crate::proto::VdisplayMemoryEntry {
                    id: d.info.id.clone(),
                    spec: crate::proto::VdisplaySpec {
                        width: d.info.width,
                        height: d.info.height,
                        hz: d.info.hz,
                        dpi_percent: d.info.dpi_percent,
                    },
                    saved_index: u8::try_from(idx).ok(),
                });
            }
        }
        out
    }

    pub fn restore_remote_displays(
        &self,
        peer_id: &str,
        peer_name: &str,
        requested: &[crate::proto::VdisplaySpec],
        cancelled: impl Fn() -> bool,
    ) -> RestoreOutcome {
        self.on_peer_connected(peer_id);
        let mut outcome = RestoreOutcome::default();
        if requested.is_empty() {
            return outcome;
        }
        for (idx, spec) in requested.iter().enumerate() {
            if cancelled() {
                break;
            }
            let existing = {
                let displays = self.inner.displays.lock().unwrap();
                displays
                    .iter()
                    .find(|d| {
                        d.info.kind == DisplayKind::Temporary
                            && matches!(&d.info.source, DisplaySource::Remote { peer_id: owner, .. } if owner == peer_id)
                            && d.info.width == spec.width
                            && d.info.height == spec.height
                    })
                    .map(|d| d.info.clone())
            };
            let res = match existing {
                Some(info) => Ok(info),
                None => self.add_remote(
                    peer_id,
                    peer_name,
                    DisplayKind::Temporary,
                    spec.width,
                    spec.height,
                    spec.hz.max(DEFAULT_HZ),
                    spec.dpi_percent,
                ),
            };
            match res {
                Ok(info) => outcome.snapshot.push(crate::proto::VdisplayMemoryEntry {
                    id: info.id,
                    spec: crate::proto::VdisplaySpec {
                        width: info.width,
                        height: info.height,
                        hz: info.hz,
                        dpi_percent: info.dpi_percent,
                    },
                    saved_index: u8::try_from(idx).ok(),
                }),
                Err(e) => {
                    if outcome.error.is_none() {
                        outcome.error = Some(format!("{e:#}"));
                    }
                }
            }
        }
        outcome
    }

    pub fn restore_persistent(&self) {
        let _guard = self.inner.op_lock.lock().unwrap();
        let cfg = PersistentConfig::load(&self.inner.config_path);
        if cfg.displays.is_empty() {
            return;
        }
        let mut created_any = false;
        for saved in &cfg.displays {
            let already = self
                .inner
                .displays
                .lock()
                .unwrap()
                .iter()
                .any(|d| d.info.slot == saved.slot);
            if already {
                continue;
            }
            let title = format!("Remote Control 虚拟屏 {}", saved.slot);
            let serial = 0x5243_0000 | (saved.slot as u32);
            match spawn_cg_virtual_display(&title, serial, saved.width, saved.height, saved.hz) {
                Ok(handle) => {
                    let cg_id = handle.display_id;
                    let info = VirtualDisplayInfo {
                        slot: saved.slot,
                        id: derive_persistent_id(&self.inner.host_id, saved.slot),
                        device_name: cg_id.to_string(),
                        target_id: cg_id,
                        width: saved.width,
                        height: saved.height,
                        hz: saved.hz,
                        dpi_percent: saved.dpi_percent,
                        kind: DisplayKind::Persistent,
                        source: DisplaySource::Local,
                        peer_slot: 0,
                        expires_at: None,
                    };
                    log!(
                        "vdisplay: restored persistent virtual display slot={} cg_id={} {}x{}@{}Hz",
                        info.slot,
                        cg_id,
                        info.width,
                        info.height,
                        info.hz
                    );
                    self.inner
                        .displays
                        .lock()
                        .unwrap()
                        .push(ManagedDisplay { info, handle });
                    created_any = true;
                }
                Err(e) => {
                    log!(
                        "vdisplay: failed to restore persistent slot {}: {e:#}",
                        saved.slot
                    );
                }
            }
        }
        if created_any {
            self.notify_change();
        }
    }

    pub fn driver_state(&self, _fresh: bool) -> DriverState {
        if crate::vdisplay_driver::driver_installed() {
            DriverState::Installed
        } else {
            DriverState::Failed(
                tr(
                    "当前 macOS 版本不支持 CGVirtualDisplay",
                    "CGVirtualDisplay is unavailable on this macOS version",
                )
                .into(),
            )
        }
    }

    pub fn list(&self) -> Vec<VirtualDisplayInfo> {
        let mut out: Vec<VirtualDisplayInfo> = self
            .inner
            .displays
            .lock()
            .unwrap()
            .iter()
            .map(|d| d.info.clone())
            .collect();
        out.sort_by_key(|d| d.slot);
        out
    }

    pub fn last_local_spec(&self) -> (u16, u16, u16) {
        let c = PersistentConfig::load(&self.inner.config_path);
        (c.last_width, c.last_height, c.last_hz)
    }

    fn next_active_slot(&self, cfg: &PersistentConfig) -> Option<u8> {
        let displays = self.inner.displays.lock().unwrap();
        if displays.len() >= MAX_VIRTUAL_DISPLAYS {
            return None;
        }
        (1..=MAX_VIRTUAL_DISPLAYS as u8).find(|&s| {
            !displays.iter().any(|d| d.info.slot == s)
                && !cfg.displays.iter().any(|d| d.slot == s)
        }).or_else(|| {
            (1..=MAX_VIRTUAL_DISPLAYS as u8).find(|&s| !displays.iter().any(|d| d.info.slot == s))
        })
    }

    pub fn add_persistent(&self, width: u16, height: u16, hz: u16) -> Result<VirtualDisplayInfo> {
        let (w, h, hz) = validate_spec(width, height, hz)?;
        let _guard = self.inner.op_lock.lock().unwrap();
        let mut cfg = PersistentConfig::load(&self.inner.config_path);
        let Some(slot) = self.next_active_slot(&cfg) else {
            bail!(
                "{}",
                tr("最多同时创建 4 块虚拟屏", "Maximum of 4 virtual displays reached")
            );
        };
        let title = format!("Remote Control 虚拟屏 {slot}");
        let serial = 0x5243_0000 | (slot as u32);
        let handle = spawn_cg_virtual_display(&title, serial, w, h, hz)?;
        let cg_id = handle.display_id;
        let info = VirtualDisplayInfo {
            slot,
            id: derive_persistent_id(&self.inner.host_id, slot),
            device_name: cg_id.to_string(),
            target_id: cg_id,
            width: w,
            height: h,
            hz,
            dpi_percent: 0,
            kind: DisplayKind::Persistent,
            source: DisplaySource::Local,
            peer_slot: 0,
            expires_at: None,
        };

        cfg.last_width = w;
        cfg.last_height = h;
        cfg.last_hz = hz;
        cfg.displays.retain(|d| d.slot != slot);
        cfg.displays.push(SavedPersistentDisplay {
            slot,
            width: w,
            height: h,
            hz,
            dpi_percent: 0,
        });
        cfg.displays.sort_by_key(|d| d.slot);
        let _ = cfg.save(&self.inner.config_path);

        log!(
            "vdisplay: created persistent virtual display slot={} cg_id={} {}x{}@{}Hz",
            slot,
            cg_id,
            w,
            h,
            hz
        );
        self.inner
            .displays
            .lock()
            .unwrap()
            .push(ManagedDisplay { info: info.clone(), handle });
        self.notify_change();
        Ok(info)
    }

    #[allow(clippy::too_many_arguments)]
    pub fn add_remote(
        &self,
        peer_id: &str,
        peer_name: &str,
        kind: DisplayKind,
        width: u16,
        height: u16,
        hz: u16,
        dpi_percent: u16,
    ) -> Result<VirtualDisplayInfo> {
        let (w, h, hz) = validate_spec(width, height, hz)?;
        let _guard = self.inner.op_lock.lock().unwrap();

        if kind == DisplayKind::Auto {
            let mut displays = self.inner.displays.lock().unwrap();
            if let Some(existing) = displays.iter_mut().find(|d| {
                d.info.kind == DisplayKind::Auto
                    && matches!(&d.info.source, DisplaySource::Remote { peer_id: owner, .. } if owner == peer_id)
            }) {
                existing.info.expires_at = None;
                return Ok(existing.info.clone());
            }
        }

        let cfg = PersistentConfig::load(&self.inner.config_path);
        let Some(slot) = self.next_active_slot(&cfg) else {
            bail!(
                "{}",
                tr("最多同时创建 4 块虚拟屏", "Maximum of 4 virtual displays reached")
            );
        };
        let peer_slot = {
            let displays = self.inner.displays.lock().unwrap();
            (1..=MAX_VIRTUAL_DISPLAYS as u8)
                .find(|&ps| {
                    !displays.iter().any(|d| {
                        d.info.peer_slot == ps
                            && matches!(&d.info.source, DisplaySource::Remote { peer_id: owner, .. } if owner == peer_id)
                    })
                })
                .unwrap_or(slot)
        };

        let title = format!("Remote Control 虚拟屏 {slot}");
        let serial = 0x5243_0100 | (slot as u32);
        let handle = spawn_cg_virtual_display(&title, serial, w, h, hz)?;
        let cg_id = handle.display_id;
        let info = VirtualDisplayInfo {
            slot,
            id: derive_remote_id(peer_id, peer_slot),
            device_name: cg_id.to_string(),
            target_id: cg_id,
            width: w,
            height: h,
            hz,
            dpi_percent,
            kind,
            source: DisplaySource::Remote {
                peer_id: peer_id.to_string(),
                peer_name: peer_name.to_string(),
            },
            peer_slot,
            expires_at: None,
        };

        log!(
            "vdisplay: created remote ({}) virtual display slot={} cg_id={} {}x{}@{}Hz for {}",
            kind.as_str(),
            slot,
            cg_id,
            w,
            h,
            hz,
            peer_name
        );
        self.inner
            .displays
            .lock()
            .unwrap()
            .push(ManagedDisplay { info: info.clone(), handle });
        self.notify_change();
        Ok(info)
    }

    fn finish_removed_display(&self, removed: ManagedDisplay) -> VirtualDisplayInfo {
        let cg_id = removed.handle.display_id;
        let info = removed.info;
        drop(removed.handle);

        if info.kind == DisplayKind::Persistent {
            let mut cfg = PersistentConfig::load(&self.inner.config_path);
            let before = cfg.displays.len();
            cfg.displays.retain(|d| d.slot != info.slot);
            if cfg.displays.len() != before {
                let _ = cfg.save(&self.inner.config_path);
            }
        }

        let deadline = Instant::now() + Duration::from_millis(600);
        while Instant::now() < deadline {
            if !macsys::active_displays().contains(&cg_id) {
                break;
            }
            thread::sleep(Duration::from_millis(20));
        }
        log!("vdisplay: closed virtual display slot={} cg_id={}", info.slot, cg_id);
        self.notify_change();
        info
    }

    pub fn close_by_id_if_present(&self, id: &str) -> Result<Option<VirtualDisplayInfo>> {
        let _guard = self.inner.op_lock.lock().unwrap();
        let removed = {
            let mut displays = self.inner.displays.lock().unwrap();
            let pos = displays
                .iter()
                .position(|d| d.info.id.eq_ignore_ascii_case(id) || d.info.device_name == id);
            pos.map(|i| displays.remove(i))
        };
        Ok(removed.map(|d| self.finish_removed_display(d)))
    }

    pub fn close_by_slot(&self, slot: u8) -> Result<VirtualDisplayInfo> {
        let _guard = self.inner.op_lock.lock().unwrap();
        let removed = {
            let mut displays = self.inner.displays.lock().unwrap();
            let pos = displays.iter().position(|d| d.info.slot == slot);
            pos.map(|i| displays.remove(i))
        };
        let Some(removed) = removed else {
            bail!("未找到槽位为 {slot} 的虚拟屏");
        };
        Ok(self.finish_removed_display(removed))
    }

    pub fn on_peer_connected(&self, peer_id: &str) {
        let mut changed = false;
        {
            let mut displays = self.inner.displays.lock().unwrap();
            for d in displays.iter_mut() {
                if matches!(&d.info.source, DisplaySource::Remote { peer_id: owner, .. } if owner == peer_id)
                    && d.info.expires_at.is_some()
                {
                    d.info.expires_at = None;
                    changed = true;
                }
            }
        }
        if changed {
            self.notify_change();
        }
    }

    pub fn on_peer_disconnected(&self, peer_id: &str, protected: &[String]) {
        let mut armed = false;
        let deadline = Instant::now() + TEMP_GRACE_DURATION;
        {
            let mut displays = self.inner.displays.lock().unwrap();
            for d in displays.iter_mut() {
                if d.info.kind != DisplayKind::Persistent
                    && matches!(&d.info.source, DisplaySource::Remote { peer_id: owner, .. } if owner == peer_id)
                    && !protected.iter().any(|p| p == &d.info.id)
                {
                    d.info.expires_at = Some(deadline);
                    armed = true;
                }
            }
        }
        if armed {
            self.notify_change();
            self.ensure_expiry_watcher();
        }
    }

    fn ensure_expiry_watcher(&self) {
        let mut running = self.inner.expiry_running.lock().unwrap();
        if *running {
            return;
        }
        *running = true;
        let weak = Arc::downgrade(&self.inner);
        let _ = thread::Builder::new()
            .name("mac-vdisplay-expiry".into())
            .spawn(move || {
                loop {
                    thread::sleep(Duration::from_secs(1));
                    let Some(inner) = weak.upgrade() else {
                        return;
                    };
                    let now = Instant::now();
                    let (expired, still_pending) = {
                        let mut displays = inner.displays.lock().unwrap();
                        let mut exp = Vec::new();
                        let mut i = 0;
                        while i < displays.len() {
                            if displays[i].info.expires_at.is_some_and(|t| now >= t) {
                                exp.push(displays.remove(i));
                            } else {
                                i += 1;
                            }
                        }
                        let pending = displays.iter().any(|d| d.info.expires_at.is_some());
                        if !pending {
                            *inner.expiry_running.lock().unwrap() = false;
                        }
                        (exp, pending)
                    };
                    if !expired.is_empty() {
                        for e in expired {
                            log!(
                                "vdisplay: grace period expired, removing slot={} cg_id={}",
                                e.info.slot,
                                e.handle.display_id
                            );
                            drop(e);
                        }
                        if let Some(cb) = inner.on_change.lock().unwrap().clone() {
                            cb();
                        }
                    } else if still_pending {
                        // Refresh countdown seconds in lobby settings UI.
                        if let Some(cb) = inner.on_change.lock().unwrap().clone() {
                            cb();
                        }
                    }
                    if !still_pending {
                        return;
                    }
                }
            });
    }

    pub fn close_all(&self, clear_persistent_config: bool) {
        let _guard = self.inner.op_lock.lock().unwrap();
        let drained: Vec<ManagedDisplay> = self.inner.displays.lock().unwrap().drain(..).collect();
        let had_any = !drained.is_empty();
        drop(drained);
        if clear_persistent_config {
            let mut cfg = PersistentConfig::load(&self.inner.config_path);
            if !cfg.displays.is_empty() {
                cfg.displays.clear();
                let _ = cfg.save(&self.inner.config_path);
            }
        }
        if had_any {
            self.notify_change();
        }
    }

    pub fn install_driver(&self) -> Result<()> {
        crate::vdisplay_driver::install_driver()?;
        self.notify_change();
        Ok(())
    }

    pub fn uninstall_driver(&self) -> Result<()> {
        self.close_all(true);
        crate::vdisplay_driver::uninstall_driver()?;
        self.notify_change();
        Ok(())
    }

    pub fn shutdown(&self, keep_persistent: bool) {
        let _ = self.restore_main_original_now();
        self.close_all(!keep_persistent);
    }

    // ---- Main display resolution & automatic phone-connect switch ----

    fn main_cfg_path(&self) -> PathBuf {
        MainDisplayConfig::path_for(&self.inner.config_path)
    }

    fn extended_cg_ids(&self) -> Vec<CGDirectDisplayID> {
        self.inner
            .displays
            .lock()
            .unwrap()
            .iter()
            .map(|d| d.handle.display_id)
            .collect()
    }

    fn teardown_mirror_locked(&self, st: &mut MainDisplayState) {
        let Some(active) = st.mirror.take() else {
            return;
        };
        let vd_id = active.handle.display_id;
        unsafe {
            let targets: Vec<CGDirectDisplayID> = active
                .mirrored_physical_ids
                .iter()
                .copied()
                .filter(|&d| CGDisplayIsOnline(d) != 0 && CGDisplayMirrorsDisplay(d) == vd_id)
                .collect();
            if !targets.is_empty() {
                for opt in [K_CG_CONFIGURE_FOR_APP_ONLY, K_CG_CONFIGURE_FOR_SESSION] {
                    let mut cfg: *mut c_void = std::ptr::null_mut();
                    if CGBeginDisplayConfiguration(&mut cfg) == 0 && !cfg.is_null() {
                        let mut ok = true;
                        for &d in &targets {
                            if CGConfigureDisplayMirrorOfDisplay(cfg, d, K_CG_NULL_DIRECT_DISPLAY) != 0 {
                                ok = false;
                                break;
                            }
                        }
                        if ok && CGCompleteDisplayConfiguration(cfg, opt) == 0 {
                            thread::sleep(Duration::from_millis(350));
                            break;
                        } else if !ok {
                            let _ = CGCancelDisplayConfiguration(cfg);
                        }
                    }
                }
            }
        }
        let elapsed = active.born_at.elapsed();
        if elapsed < Duration::from_millis(2500) {
            thread::sleep(Duration::from_millis(2500) - elapsed);
        }
        self.inner.active_mirror_id.store(0, Ordering::Release);
        drop(active.handle);
        wait_display_removed(vd_id, Duration::from_millis(600));
        self.sync_main_snapshot(st);
    }

    fn apply_main_spec_locked(
        &self,
        pixel_w: u32,
        pixel_h: u32,
        hidpi: bool,
        hz: u16,
        for_auto: bool,
    ) -> Result<()> {
        let (pw, ph, hi, clean_hz) = clamp_main_spec(pixel_w, pixel_h, hidpi, hz);
        let ext_ids = self.extended_cg_ids();
        let mut st = self.inner.main_disp.lock().unwrap();

        let main_id = unsafe { macsys::CGMainDisplayID() };
        let (_, _, cur_pw, cur_ph, cur_hz, cur_hi) = current_display_mode_info(main_id);
        if cur_pw == pw && cur_ph == ph && cur_hi == hi {
            if for_auto {
                st.auto_active = true;
            } else {
                st.manual_active = true;
            }
            self.sync_main_snapshot(&st);
            return Ok(());
        }

        // Reuse existing mirror virtual display if dimensions already match, or reconfigure its
        // CGVirtualDisplaySettings in-place (~80ms, zero unmirror/remirror flash) when changing
        // between 1x split (2364x1672), 1x portrait fullscreen (1672x2364), and 1.5x landscape (3544x2508).
        if let Some(m) = st.mirror.as_mut()
            && unsafe { CGDisplayIsOnline(m.handle.display_id) != 0 }
        {
            if m.pixel_w == pw && m.pixel_h == ph && m.hidpi == hi {
                if for_auto {
                    st.auto_active = true;
                } else {
                    st.manual_active = true;
                }
                self.sync_main_snapshot(&st);
                return Ok(());
            }
            let vd_id = m.handle.display_id;
            if reconfigure_single_mode_cg_display(m.handle.obj.as_ptr(), vd_id, pw, ph, hi, clean_hz) {
                m.pixel_w = pw;
                m.pixel_h = ph;
                m.hidpi = hi;
                m.hz = clean_hz;
                if for_auto {
                    st.auto_active = true;
                } else {
                    st.manual_active = true;
                }
                self.sync_main_snapshot(&st);
                log!(
                    "main-display: reconfigured mirror vd {} in-place to {}x{} (HiDPI={}, {}Hz)",
                    vd_id,
                    pw,
                    ph,
                    hi,
                    clean_hz
                );
                return Ok(());
            }
        }

        let mut excluded = ext_ids;
        if let Some(m) = &st.mirror {
            excluded.push(m.handle.display_id);
        }
        let mut physicals = online_physical_displays(&excluded);
        if !physicals.is_empty()
            && physicals
                .iter()
                .all(|&d| unsafe { macsys::CGDisplayIsAsleep(d) != 0 || CGDisplayIsActive(d) == 0 })
        {
            crate::power::wake_screen();
            let wake_deadline = Instant::now() + Duration::from_millis(2500);
            while Instant::now() < wake_deadline {
                if physicals
                    .iter()
                    .any(|&d| unsafe { macsys::CGDisplayIsAsleep(d) == 0 && CGDisplayIsActive(d) != 0 })
                {
                    thread::sleep(Duration::from_millis(600));
                    break;
                }
                thread::sleep(Duration::from_millis(40));
            }
            physicals = online_physical_displays(&excluded);
        }
        let primary_phys = physicals.first().copied();

        if let Some(phys_id) = primary_phys
            && st.native_max_cache.is_none()
        {
            st.native_max_cache = Some(query_max_native_pixels(phys_id));
            self.sync_main_snapshot(&st);
        }

        // 1) If the physical display natively offers this exact pixel+HiDPI mode, use direct mode switch.
        if let Some(phys_id) = primary_phys {
            let (_, _, phys_pw, phys_ph, phys_hz, phys_hi) = current_display_mode_info(phys_id);
            let had_mirror = st.mirror.is_some();
            if had_mirror {
                self.teardown_mirror_locked(&mut st);
            }
            let (base_pw, base_ph, base_hz, base_hi) = if had_mirror {
                let (_, _, p_pw, p_ph, p_hz, p_hi) = current_display_mode_info(phys_id);
                (p_pw, p_ph, p_hz, p_hi)
            } else {
                (phys_pw, phys_ph, phys_hz, phys_hi)
            };
            if base_pw == pw && base_ph == ph && base_hi == hi {
                if st.native_saved.is_some_and(|s| s.pixel_w == pw && s.pixel_h == ph && s.hidpi == hi) {
                    st.native_saved = None;
                    st.auto_active = false;
                    st.manual_active = false;
                }
                self.sync_main_snapshot(&st);
                return Ok(());
            }
            if apply_native_mode_if_available(phys_id, pw, ph, hi, clean_hz).unwrap_or(false) {
                if st.native_saved.is_none() {
                    st.native_saved = Some(SavedNativeMode {
                        display_id: phys_id,
                        pixel_w: base_pw,
                        pixel_h: base_ph,
                        hidpi: base_hi,
                        hz: base_hz,
                    });
                }
                if for_auto {
                    st.auto_active = true;
                } else {
                    st.manual_active = true;
                }
                self.sync_main_snapshot(&st);
                log!(
                    "main-display: switched physical display {} natively to {}x{} (HiDPI={}, {}Hz)",
                    phys_id,
                    pw,
                    ph,
                    hi,
                    clean_hz
                );
                return Ok(());
            }
        }

        // 2) Arbitrary custom / mobile aspect ratio (e.g. Xiaomi 18 Fold 2364x1672 HiDPI):
        // create a dedicated single-mode CGVirtualDisplay and mirror active physical displays onto it.
        self.teardown_mirror_locked(&mut st);
        let mut active_phys: Vec<CGDirectDisplayID> = physicals
            .iter()
            .copied()
            .filter(|&d| unsafe { macsys::CGDisplayIsAsleep(d) == 0 && CGDisplayIsActive(d) != 0 })
            .collect();
        if active_phys.is_empty() {
            active_phys = physicals
                .into_iter()
                .filter(|&d| unsafe { CGDisplayIsOnline(d) != 0 })
                .collect();
        }
        if active_phys.is_empty() {
            bail!(
                "{}",
                tr("未检测到可切换或镜像的物理主屏", "No active physical display found to mirror")
            );
        }

        // Keep a single stable descriptor name so `<DisplayProductName>-<UUID>.icc` in
        // `/Library/ColorSync/Profiles/Displays/` never churns across 1x/1.25x/1.5x/1.75x/2x presets.
        let handle = spawn_single_mode_cg_display(
            "RC Main Display",
            PRODUCT_ID_MAIN_MIRROR,
            0x5243_4D31,
            pw,
            ph,
            hi,
            clean_hz,
        )?;
        let born_at = Instant::now();
        let vd_id = handle.display_id;
        self.inner.active_mirror_id.store(vd_id, Ordering::Release);

        let mut mirrored_ok = false;
        unsafe {
            'retry: for attempt in 0..3 {
                if attempt > 0 {
                    thread::sleep(Duration::from_millis(450));
                }
                for opt in [K_CG_CONFIGURE_FOR_APP_ONLY, K_CG_CONFIGURE_FOR_SESSION] {
                    let mut cfg: *mut c_void = std::ptr::null_mut();
                    if CGBeginDisplayConfiguration(&mut cfg) == 0 && !cfg.is_null() {
                        let mut cfg_ok = true;
                        for &d in &active_phys {
                            if CGConfigureDisplayMirrorOfDisplay(cfg, d, vd_id) != 0 {
                                cfg_ok = false;
                                break;
                            }
                        }
                        if cfg_ok && CGCompleteDisplayConfiguration(cfg, opt) == 0 {
                            thread::sleep(Duration::from_millis(350));
                            if active_phys.iter().all(|&d| CGDisplayMirrorsDisplay(d) == vd_id) {
                                mirrored_ok = true;
                                break 'retry;
                            }
                        } else if !cfg_ok {
                            let _ = CGCancelDisplayConfiguration(cfg);
                        }
                    }
                }
            }
        }

        if mirrored_ok {
            for attempt in 0..12 {
                let (_, _, v_pw, v_ph, _, v_hi) = current_display_mode_info(vd_id);
                if v_pw == pw && v_ph == ph && v_hi == hi {
                    break;
                }
                if attempt > 0 {
                    thread::sleep(Duration::from_millis(120));
                }
                let _ = apply_native_mode_if_available(vd_id, pw, ph, hi, clean_hz);
            }
            let (f_lw, f_lh, f_pw, f_ph, _, f_hi) = current_display_mode_info(vd_id);
            log!(
                "main-display: post-mirror active mode on vd {}: logical={}x{} pixel={}x{} HiDPI={}",
                vd_id,
                f_lw,
                f_lh,
                f_pw,
                f_ph,
                f_hi
            );
        }

        if !mirrored_ok {
            let elapsed = born_at.elapsed();
            if elapsed < Duration::from_millis(2500) {
                thread::sleep(Duration::from_millis(2500) - elapsed);
            }
            self.inner.active_mirror_id.store(0, Ordering::Release);
            drop(handle);
            wait_display_removed(vd_id, Duration::from_millis(600));
            self.sync_main_snapshot(&st);
            bail!(
                "{}",
                tr("主屏镜像自适应分辨率未生效", "Failed to mirror physical display onto target virtual mode")
            );
        }

        log!(
            "main-display: mirrored {:?} onto virtual display {} ({}x{}, HiDPI={}, {}Hz)",
            active_phys,
            vd_id,
            pw,
            ph,
            hi,
            clean_hz
        );
        st.mirror = Some(ActiveMirrorOverride {
            handle,
            born_at,
            mirrored_physical_ids: active_phys,
            pixel_w: pw,
            pixel_h: ph,
            hidpi: hi,
            hz: clean_hz,
        });
        if for_auto {
            st.auto_active = true;
        } else {
            st.manual_active = true;
        }
        self.sync_main_snapshot(&st);
        let _ = cur_hz;
        Ok(())
    }

    fn restore_main_locked(&self) -> Result<()> {
        let mut st = self.inner.main_disp.lock().unwrap();
        let had_mirror = st.mirror.is_some();
        self.teardown_mirror_locked(&mut st);
        if let Some(saved) = st.native_saved.take() {
            let _ = apply_native_mode_if_available(
                saved.display_id,
                saved.pixel_w,
                saved.pixel_h,
                saved.hidpi,
                saved.hz,
            );
            log!(
                "main-display: restored physical display {} to {}x{} (HiDPI={})",
                saved.display_id,
                saved.pixel_w,
                saved.pixel_h,
                saved.hidpi
            );
        } else if had_mirror {
            log!("main-display: unmirrored and restored physical main display");
        }
        st.auto_active = false;
        st.manual_active = false;
        self.sync_main_snapshot(&st);
        Ok(())
    }

    pub fn main_display_snapshot(&self) -> String {
        let cfg = self.inner.cached_main_cfg.lock().unwrap().clone();
        let main_id = unsafe { macsys::CGMainDisplayID() };
        let (cur_lw, cur_lh, cur_pw, cur_ph, cur_hz, cur_hi) = current_display_mode_info(main_id);
        let mut packed_max = self.inner.snap_native_max.load(Ordering::Acquire);
        if packed_max == 0
            && let Ok(mut st) = self.inner.main_disp.try_lock()
        {
            if st.native_max_cache.is_none()
                && let Ok(displays) = self.inner.displays.try_lock()
            {
                let mut excluded: Vec<CGDirectDisplayID> =
                    displays.iter().map(|d| d.handle.display_id).collect();
                drop(displays);
                if let Some(m) = &st.mirror {
                    excluded.push(m.handle.display_id);
                }
                if let Some(phys) = online_physical_displays(&excluded).first().copied() {
                    st.native_max_cache = Some(query_max_native_pixels(phys));
                    self.sync_main_snapshot(&st);
                }
            }
            if let Some((mw, mh)) = st.native_max_cache {
                packed_max = ((mw as u64) << 32) | (mh as u64);
            }
        }
        let (max_pw, max_ph) = if packed_max != 0 {
            ((packed_max >> 32) as u32, (packed_max & 0xFFFF_FFFF) as u32)
        } else {
            (cur_pw, cur_ph)
        };
        let auto_active = self.inner.snap_auto_active.load(Ordering::Acquire);
        let can_restore = self.inner.snap_can_restore.load(Ordering::Acquire);
        format!(
            "maindisp\t{cur_lw}\t{cur_lh}\t{cur_pw}\t{cur_ph}\t{cur_hz}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{max_pw}\t{max_ph}\n",
            cur_hi as u8,
            cfg.pixel_width,
            cfg.pixel_height,
            cfg.hidpi as u8,
            cfg.hz,
            cfg.auto_phone as u8,
            auto_active as u8,
            can_restore as u8,
        )
    }

    pub fn set_main_target(&self, pixel_w: u32, pixel_h: u32, hidpi: bool) -> Result<()> {
        let _op = self.inner.op_lock.lock().unwrap();
        let path = self.main_cfg_path();
        let mut cfg = MainDisplayConfig::load(&path);
        let (cw, ch, chi, chz) = clamp_main_spec(pixel_w, pixel_h, hidpi, cfg.hz);
        cfg.pixel_width = cw;
        cfg.pixel_height = ch;
        cfg.hidpi = chi;
        cfg.hz = chz;
        cfg.save(&path)?;
        *self.inner.cached_main_cfg.lock().unwrap() = cfg.clone();

        let should_live_apply = {
            let st = self.inner.main_disp.lock().unwrap();
            cfg.auto_phone && !st.active_phone_sessions.is_empty()
        };
        if should_live_apply {
            self.apply_main_spec_locked(cw, ch, chi, chz, true)?;
        }
        self.notify_change();
        Ok(())
    }

    pub fn set_main_auto_phone(&self, on: bool) -> Result<()> {
        let _op = self.inner.op_lock.lock().unwrap();
        let path = self.main_cfg_path();
        let mut cfg = MainDisplayConfig::load(&path);
        cfg.auto_phone = on;
        cfg.save(&path)?;
        *self.inner.cached_main_cfg.lock().unwrap() = cfg.clone();

        let (has_phone, was_auto_active) = {
            let st = self.inner.main_disp.lock().unwrap();
            (!st.active_phone_sessions.is_empty(), st.auto_active)
        };
        if on && has_phone {
            self.apply_main_spec_locked(cfg.pixel_width, cfg.pixel_height, cfg.hidpi, cfg.hz, true)?;
        } else if !on && was_auto_active {
            self.restore_main_locked()?;
        }
        self.notify_change();
        Ok(())
    }

    pub fn apply_main_target_now(&self) -> Result<()> {
        let _op = self.inner.op_lock.lock().unwrap();
        let cfg = MainDisplayConfig::load(&self.main_cfg_path());
        *self.inner.cached_main_cfg.lock().unwrap() = cfg.clone();
        self.apply_main_spec_locked(cfg.pixel_width, cfg.pixel_height, cfg.hidpi, cfg.hz, false)?;
        self.notify_change();
        Ok(())
    }

    pub fn restore_main_original_now(&self) -> Result<()> {
        let _op = self.inner.op_lock.lock().unwrap();
        self.restore_main_locked()?;
        self.notify_change();
        Ok(())
    }

    /// Temporarily switches the main display to a session-scoped aspect override (such as
    /// `"2508x3544"` when entering Portrait Fullscreen on a phone/foldable) without overwriting
    /// `MainDisplayConfig` on disk, or `"restore"` to return to the configured phone/native mode.
    pub fn apply_session_aspect_override(&self, spec: &str) -> Result<()> {
        let _op = self.inner.op_lock.lock().unwrap();
        let cfg = MainDisplayConfig::load(&self.main_cfg_path());
        *self.inner.cached_main_cfg.lock().unwrap() = cfg.clone();

        if spec.trim().eq_ignore_ascii_case("restore") {
            let (has_phone, was_auto, was_manual) = {
                let st = self.inner.main_disp.lock().unwrap();
                (!st.active_phone_sessions.is_empty(), st.auto_active, st.manual_active)
            };
            if cfg.auto_phone && has_phone {
                self.apply_main_spec_locked(cfg.pixel_width, cfg.pixel_height, cfg.hidpi, cfg.hz, true)?;
            } else if was_auto || was_manual {
                self.restore_main_locked()?;
            }
            self.notify_change();
            return Ok(());
        }

        let Some((w_str, h_str)) = spec.trim().split_once(['x', 'X']) else {
            bail!("invalid aspect override spec: {spec}");
        };
        let raw_w: u32 = w_str.trim().parse().map_err(|_| anyhow::anyhow!("invalid width in {spec}"))?;
        let raw_h: u32 = h_str.trim().parse().map_err(|_| anyhow::anyhow!("invalid height in {spec}"))?;
        log!(
            "main-display: applying session aspect override {}x{} (HiDPI={}, {}Hz)",
            raw_w,
            raw_h,
            cfg.hidpi,
            cfg.hz
        );
        self.apply_main_spec_locked(raw_w, raw_h, cfg.hidpi, cfg.hz, true)?;
        self.notify_change();
        Ok(())
    }

    pub fn on_phone_session_start(&self, session_id: usize, peer_name: &str) {
        let _op = self.inner.op_lock.lock().unwrap();
        let cfg = MainDisplayConfig::load(&self.main_cfg_path());
        *self.inner.cached_main_cfg.lock().unwrap() = cfg.clone();
        let own_mirror_id = {
            let mut st = self.inner.main_disp.lock().unwrap();
            st.active_phone_sessions.insert(session_id);
            st.restore_gen = st.restore_gen.wrapping_add(1);
            st.mirror.as_ref().map(|m| m.handle.display_id)
        };
        if cfg.auto_phone {
            let main_id = unsafe { macsys::CGMainDisplayID() };
            let meonbar_vd_active = macsys::active_displays().into_iter().any(|d| unsafe {
                macsys::CGDisplayIsBuiltin(d) == 0
                    && macsys::CGDisplayVendorNumber(d) == 0x4D45
                    && matches!(macsys::CGDisplayModelNumber(d), 0x4F4E | 0x4F50)
            });
            if meonbar_vd_active
                || (is_external_virtual_display(main_id) && own_mirror_id != Some(main_id))
            {
                log!(
                    "main-display: main display {} is already an active virtual display; skipping phone auto-mirror for {}",
                    main_id,
                    peer_name
                );
                return;
            }
            log!(
                "main-display: phone {} connected, applying target {}x{} (HiDPI={})",
                peer_name,
                cfg.pixel_width,
                cfg.pixel_height,
                cfg.hidpi
            );
            if let Err(e) = self.apply_main_spec_locked(
                cfg.pixel_width,
                cfg.pixel_height,
                cfg.hidpi,
                cfg.hz,
                true,
            ) {
                log!("main-display: auto-switch on phone connect failed: {e:#}");
            }
            self.notify_change();
        }
    }

    pub fn on_phone_session_end(&self, session_id: usize, transport_lost: bool) {
        let (should_schedule, gen_id) = {
            let mut st = self.inner.main_disp.lock().unwrap();
            st.active_phone_sessions.remove(&session_id);
            if !st.active_phone_sessions.is_empty() || !st.auto_active {
                return;
            }
            st.restore_gen = st.restore_gen.wrapping_add(1);
            (true, st.restore_gen)
        };
        if !should_schedule {
            return;
        }
        let delay = if transport_lost {
            Duration::from_secs(6)
        } else {
            Duration::ZERO
        };
        if delay.is_zero() {
            let _op = self.inner.op_lock.lock().unwrap();
            let still_empty = {
                let st = self.inner.main_disp.lock().unwrap();
                st.active_phone_sessions.is_empty() && st.auto_active && st.restore_gen == gen_id
            };
            if still_empty {
                let _ = self.restore_main_locked();
                self.notify_change();
            }
        } else {
            let mgr = self.clone();
            let _ = thread::Builder::new()
                .name("mac-maindisp-restore".into())
                .spawn(move || {
                    thread::sleep(delay);
                    let _op = mgr.inner.op_lock.lock().unwrap();
                    let still_empty = {
                        let st = mgr.inner.main_disp.lock().unwrap();
                        st.active_phone_sessions.is_empty() && st.auto_active && st.restore_gen == gen_id
                    };
                    if still_empty {
                        let _ = mgr.restore_main_locked();
                        mgr.notify_change();
                    }
                });
        }
    }
}
