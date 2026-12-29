//! macOS: the displays the host can stream, and which one the viewer picked.
//! Same model as `monitors.rs` on Windows: the capture loop opens the wanted
//! display (`open`), the control stream changes the wish (`select`), and the
//! list is checked once a second for displays coming and going.
//!
//! A display's `id` is stable across reconnects (vendor, model and serial
//! number, as the system remembers arrangements by them); `name` is the
//! CoreGraphics display id of this boot. Sizes are in pixels; positions are
//! the display's place on the desktop in points times its own scale.

#![allow(dead_code)]

use std::{
    ffi::c_void,
    sync::Mutex,
    time::{Duration, Instant},
};

use anyhow::{Result, bail};

use crate::{
    log,
    macsys::{self, CGDirectDisplayID, Rect},
    proto::{MonitorDesc, Msg},
    vdisplay::VirtualDisplayManager,
};

const CHECK_EVERY: Duration = Duration::from_secs(1);

#[derive(Default)]
pub struct Selection(Mutex<State>);

/// The Windows API for detached (pop-out) and private displays. The Mac has
/// neither: its privacy screen covers the physical displays, so nothing is
/// pinned, and a detached session is never admitted (see `privacy.rs`).
impl Selection {
    pub fn detached(id: String) -> Self {
        Self(Mutex::new(State { wanted_id: Some(id), ..Default::default() }))
    }

    /// No native touch on the Mac.
    pub fn touch_output_ready(&self, _rect: Rect, _windowed: bool) -> bool {
        false
    }

    pub fn is_detached(&self) -> bool {
        false
    }

    pub fn requires_exact_output(&self) -> bool {
        false
    }

    /// Only a Windows host pins a private display; here it is a plain choice.
    pub fn protect(&self, id: String, trigger_switch: bool) {
        set_wanted_id(self, Some(id), trigger_switch);
    }

    pub fn protect_sibling(&self, _id: &str, _primary: &str, _owner: &str, _physical_at_start: bool) {}

    pub(crate) fn update_private_witness(&self, _owner: &str, _old: &str, _new_id: &str) {}

    pub fn needs_output_bound_capture(&self) -> bool {
        false
    }

    pub(crate) fn switch_private_primary(
        &self,
        _index: u8,
        _authorize: impl FnOnce(&str, &MonitorDesc, &std::sync::Arc<std::sync::atomic::AtomicBool>) -> Result<bool>,
    ) -> Result<bool> {
        Err(DisplayUnavailable.into())
    }

    /// The privacy screen goes; the display the viewer looks at stays.
    pub fn restore_privacy(&self, restore: impl FnOnce() -> Result<()>) -> Result<()> {
        restore()
    }

    pub fn active_id(&self) -> Option<String> {
        let s = self.0.lock().unwrap();
        s.wanted_id.clone().or_else(|| s.list.get(s.current).map(|m| m.id.clone()))
    }
}

/// A pinned display went away (Windows pop-outs); never happens on the Mac.
#[derive(Debug)]
pub struct DisplayUnavailable;

impl std::fmt::Display for DisplayUnavailable {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str("pinned display unavailable")
    }
}

impl std::error::Error for DisplayUnavailable {}

/// The display a private session streams. The Mac privacy screen answers an
/// empty id ("any"): the display looked at, or the main one.
pub(crate) fn private_index(list: &[MonitorDesc], id: &str) -> Result<usize, DisplayUnavailable> {
    if id.is_empty() {
        return choose(list, None).map(|(i, _)| i).ok_or(DisplayUnavailable);
    }
    list.iter().position(|m| m.id == id).ok_or(DisplayUnavailable)
}

/// On Windows a private roster is virtual displays only; the Mac covers its
/// real ones, so every roster may be shown.
pub(crate) fn roster_allowed(_private: bool, _list: &[MonitorDesc]) -> bool {
    true
}

pub(crate) fn publish_after_privacy(msg: &Msg, private: &mut bool) -> bool {
    if let Msg::PrivacyScreenState { on, .. } = msg {
        *private = *on;
    }
    true
}

pub(crate) fn confirm_private_source(_vd: Option<&VirtualDisplayManager>, _id: &str, _name: &str) -> Result<(), DisplayUnavailable> {
    Ok(())
}

/// The displays now, without changing the selection's state.
pub(crate) fn observe_now(sel: &Selection) -> Vec<MonitorDesc> {
    let vdisp = sel.0.lock().unwrap().vdisp.clone();
    enumerate(vdisp.as_ref()).into_iter().map(|(_, m)| m).collect()
}

#[derive(Default)]
struct State {
    wanted_id: Option<String>,
    list: Vec<MonitorDesc>,
    current: usize,
    switch: bool,
    checked: Option<Instant>,
    vdisp: Option<VirtualDisplayManager>,
}

pub const NO_DISPLAY: &str = "no display attached to the desktop";

/// Clamps odd refresh rates (59.94) to the usual ones.
pub(crate) fn normalize_refresh_hz(raw: u32) -> u16 {
    match raw {
        0 | 1 => 60,
        59 => 60,
        119 => 120,
        143 => 144,
        r => r.min(1000) as u16,
    }
}

fn stable_id(d: CGDirectDisplayID) -> String {
    unsafe {
        let (v, m, s) = (macsys::CGDisplayVendorNumber(d), macsys::CGDisplayModelNumber(d), macsys::CGDisplaySerialNumber(d));
        if macsys::CGDisplayIsBuiltin(d) != 0 {
            format!("mac-builtin-{v:x}-{m:x}")
        } else {
            format!("mac-{v:x}-{m:x}-{s:x}")
        }
    }
}

#[link(name = "ColorSync", kind = "framework")]
unsafe extern "C" {
    static kColorSyncDisplayDeviceClass: *const c_void;
    fn CGDisplayCreateUUIDFromDisplayID(display: CGDirectDisplayID) -> *const c_void;
    fn ColorSyncDeviceCopyDeviceInfo(device_class: *const c_void, dev_id: *const c_void) -> *const c_void;
}

#[link(name = "CoreGraphics", kind = "framework")]
unsafe extern "C" {
    fn CGGetOnlineDisplayList(max: u32, displays: *mut CGDirectDisplayID, count: *mut u32) -> i32;
    fn CGDisplayMirrorsDisplay(display: CGDirectDisplayID) -> CGDirectDisplayID;
}

#[link(name = "CoreFoundation", kind = "framework")]
unsafe extern "C" {
    fn CFGetTypeID(cf: *const c_void) -> usize;
    fn CFStringGetTypeID() -> usize;
    fn CFDictionaryGetTypeID() -> usize;
    fn CFDictionaryGetValue(the_dict: *const c_void, key: *const c_void) -> *const c_void;
    fn CFDictionaryGetCount(the_dict: *const c_void) -> isize;
    fn CFDictionaryGetKeysAndValues(
        the_dict: *const c_void,
        keys: *mut *const c_void,
        values: *mut *const c_void,
    );
    fn CFStringGetLength(the_string: *const c_void) -> isize;
    fn CFStringGetMaximumSizeForEncoding(length: isize, encoding: u32) -> isize;
    fn CFStringGetCString(the_string: *const c_void, buffer: *mut u8, buffer_size: isize, encoding: u32) -> bool;
}

unsafe fn cf_string_to_rust(cf: *const c_void) -> Option<String> {
    if cf.is_null() || unsafe { CFGetTypeID(cf) != CFStringGetTypeID() } {
        return None;
    }
    let len = unsafe { CFStringGetLength(cf) };
    if len <= 0 {
        return None;
    }
    let cap = (unsafe { CFStringGetMaximumSizeForEncoding(len, 0x0800_0100) } + 1).max(64) as usize;
    let mut buf = vec![0u8; cap];
    let ok = unsafe { CFStringGetCString(cf, buf.as_mut_ptr(), cap as isize, 0x0800_0100) };
    if !ok {
        return None;
    }
    let end = buf.iter().position(|&b| b == 0).unwrap_or(buf.len());
    let s = String::from_utf8_lossy(&buf[..end]).trim().to_string();
    (!s.is_empty()).then_some(s)
}

unsafe fn cf_desc_value_to_string(val: *const c_void) -> Option<String> {
    if val.is_null() {
        return None;
    }
    if let Some(s) = unsafe { cf_string_to_rust(val) } {
        return Some(s);
    }
    if unsafe { CFGetTypeID(val) == CFDictionaryGetTypeID() } {
        for loc in ["en_US", "zh_CN", "zh-Hans"] {
            let k = macsys::cf_string(loc);
            if !k.is_null() {
                let v = unsafe { CFDictionaryGetValue(val, k) };
                unsafe { macsys::CFRelease(k) };
                if let Some(s) = unsafe { cf_string_to_rust(v) } {
                    return Some(s);
                }
            }
        }
        let n = unsafe { CFDictionaryGetCount(val) };
        if n > 0 && n <= 64 {
            let mut vals = vec![std::ptr::null(); n as usize];
            unsafe { CFDictionaryGetKeysAndValues(val, std::ptr::null_mut(), vals.as_mut_ptr()) };
            for v in vals {
                if let Some(s) = unsafe { cf_string_to_rust(v) } {
                    return Some(s);
                }
            }
        }
    }
    None
}

fn display_model_name(d: CGDirectDisplayID) -> String {
    unsafe {
        let uuid = CGDisplayCreateUUIDFromDisplayID(d);
        if !uuid.is_null() {
            let info = ColorSyncDeviceCopyDeviceInfo(kColorSyncDisplayDeviceClass, uuid);
            macsys::CFRelease(uuid);
            if !info.is_null() {
                let mut found = None;
                for key_name in ["DeviceDescription", "DeviceDescriptions"] {
                    let k = macsys::cf_string(key_name);
                    if !k.is_null() {
                        let v = CFDictionaryGetValue(info, k);
                        macsys::CFRelease(k);
                        if let Some(s) = cf_desc_value_to_string(v)
                            && s != "RC Main Display"
                        {
                            found = Some(s);
                            break;
                        }
                    }
                }
                macsys::CFRelease(info);
                if let Some(s) = found {
                    return s;
                }
            }
        }
        if macsys::CGDisplayIsBuiltin(d) != 0 {
            "Built-in Retina Display".into()
        } else {
            "Mac Display".into()
        }
    }
}

fn mirrored_physical_source(
    mirror_id: CGDirectDisplayID,
    managed: &[crate::vdisplay::VirtualDisplayInfo],
) -> Option<CGDirectDisplayID> {
    let mut ids = [0u32; 32];
    let mut count = 0u32;
    if unsafe { CGGetOnlineDisplayList(ids.len() as u32, ids.as_mut_ptr(), &mut count) } != 0 {
        return None;
    }
    let slice = &ids[..(count as usize).min(ids.len())];
    slice
        .iter()
        .copied()
        .find(|&cand| {
            cand != mirror_id
                && !is_virtual_display_id(cand, managed)
                && unsafe { CGDisplayMirrorsDisplay(cand) == mirror_id }
        })
        .or_else(|| {
            slice
                .iter()
                .copied()
                .find(|&cand| cand != mirror_id && !is_virtual_display_id(cand, managed))
        })
}

fn is_virtual_display_id(d: CGDirectDisplayID, managed: &[crate::vdisplay::VirtualDisplayInfo]) -> bool {
    if managed.iter().any(|m| m.target_id == d) {
        return true;
    }
    unsafe {
        if macsys::CGDisplayIsBuiltin(d) != 0 {
            return false;
        }
        let v = macsys::CGDisplayVendorNumber(d);
        let m = macsys::CGDisplayModelNumber(d);
        (v == crate::vdisplay::VENDOR_ID
            && (m == crate::vdisplay::PRODUCT_ID || m == crate::vdisplay::PRODUCT_ID_MAIN_MIRROR))
            || (v == 0x4D45 && (m == 0x4F4E || m == 0x4F50))
    }
}

fn describe(d: CGDirectDisplayID, managed: &[crate::vdisplay::VirtualDisplayInfo]) -> MonitorDesc {
    let b = macsys::display_bounds(d);
    let (pw, ph) = macsys::display_pixels(d);
    let scale = if b.width() > 0 { pw as f64 / b.width() as f64 } else { 1.0 };
    let vinfo = managed.iter().find(|v| v.target_id == d);
    let (vendor, model) = unsafe { (macsys::CGDisplayVendorNumber(d), macsys::CGDisplayModelNumber(d)) };
    let is_main_mirror = unsafe {
        macsys::CGDisplayIsBuiltin(d) == 0
            && vendor == crate::vdisplay::VENDOR_ID
            && model == crate::vdisplay::PRODUCT_ID_MAIN_MIRROR
    };
    let is_rc_companion = unsafe {
        macsys::CGDisplayIsBuiltin(d) == 0
            && vendor == crate::vdisplay::VENDOR_ID
            && model == crate::vdisplay::PRODUCT_ID
    };
    let (name, id, is_virtual, kind, slot) = if let Some(v) = vinfo {
        (format!("Virtual Display {}", v.slot.max(1)), v.id.clone(), true, v.kind.to_wire(), v.slot)
    } else if is_main_mirror {
        let phys = mirrored_physical_source(d, managed).unwrap_or(d);
        (display_model_name(phys), stable_id(phys), false, crate::proto::VDISP_KIND_NONE, 0)
    } else if is_rc_companion {
        let serial = unsafe { macsys::CGDisplaySerialNumber(d) };
        let s_idx = (serial & 0xff) as u8;
        (format!("Virtual Display {}", s_idx.max(1)), stable_id(d), true, crate::proto::VDISP_KIND_TEMP, s_idx)
    } else {
        (display_model_name(d), stable_id(d), false, crate::proto::VDISP_KIND_NONE, 0)
    };
    MonitorDesc {
        name,
        id,
        x: (b.left as f64 * scale).round() as i32,
        y: (b.top as f64 * scale).round() as i32,
        width: pw,
        height: ph,
        primary: unsafe { macsys::CGDisplayIsMain(d) } != 0,
        rotation: (unsafe { macsys::CGDisplayRotation(d) }.round() as i32).rem_euclid(360) as u16,
        hz: normalize_refresh_hz(macsys::display_hz(d)),
        is_virtual,
        kind,
        slot,
        // No remote scaling control on the Mac.
        dpi_percent: 0,
        dpi_min_percent: 0,
        dpi_max_percent: 0,
    }
}

/// The active displays, left to right (then top to bottom), as on Windows.
fn enumerate(vdisp: Option<&VirtualDisplayManager>) -> Vec<(CGDirectDisplayID, MonitorDesc)> {
    let managed = vdisp
        .map(VirtualDisplayManager::list)
        .unwrap_or_else(crate::vdisplay::global_active_list);
    let live_mirror = vdisp
        .and_then(VirtualDisplayManager::active_mirror_display_id)
        .or_else(crate::vdisplay::global_active_mirror_id);
    let has_mgr = vdisp.is_some() || crate::vdisplay::has_global_manager();
    let all: Vec<CGDirectDisplayID> = macsys::active_displays()
        .into_iter()
        .filter(|&d| {
            // Filter out any torn-down main-mirror CGVirtualDisplay ID still lingering in CGS.
            let is_main_mirror = unsafe {
                macsys::CGDisplayIsBuiltin(d) == 0
                    && macsys::CGDisplayVendorNumber(d) == crate::vdisplay::VENDOR_ID
                    && macsys::CGDisplayModelNumber(d) == crate::vdisplay::PRODUCT_ID_MAIN_MIRROR
            };
            !is_main_mirror || !has_mgr || live_mirror == Some(d)
        })
        .collect();
    let any_awake_physical = all
        .iter()
        .copied()
        .any(|d| !is_virtual_display_id(d, &managed) && unsafe { macsys::CGDisplayIsAsleep(d) } == 0);
    // When all physical displays are asleep on a multi-monitor Mac, retain the
    // primary/first physical display (`active_displays()` places `CGMainDisplayID`
    // first) so capture/wake never sees a false `NO_DISPLAY` or stale virtual panel.
    let fallback_physical = (!any_awake_physical)
        .then(|| all.iter().copied().find(|&d| !is_virtual_display_id(d, &managed)))
        .flatten();
    let mut v: Vec<(CGDirectDisplayID, MonitorDesc)> = all
        .iter()
        .copied()
        .filter(|&d| {
            (unsafe { macsys::CGDisplayIsAsleep(d) == 0 })
                || Some(d) == fallback_physical
                || live_mirror == Some(d)
                || managed.iter().any(|m| m.target_id == d)
        })
        .map(|d| (d, describe(d, &managed)))
        .collect();
    v.sort_by_key(|(_, m)| (m.x, m.y));
    v
}

fn choose(list: &[MonitorDesc], wanted_id: Option<&str>) -> Option<(usize, bool)> {
    if let Some(w) = wanted_id
        && let Some(i) = list.iter().position(|m| m.id == w || m.name == w)
    {
        return Some((i, false));
    }
    let i = list.iter().position(|m| m.primary).unwrap_or(0);
    (!list.is_empty()).then_some((i, wanted_id.is_some()))
}

pub fn set_vdisplay_manager(sel: &Selection, mgr: Option<VirtualDisplayManager>) {
    sel.0.lock().unwrap().vdisp = mgr;
}

pub fn set_wanted_id(sel: &Selection, id: Option<String>, trigger_switch: bool) {
    let mut s = sel.0.lock().unwrap();
    s.wanted_id = id;
    if trigger_switch {
        s.switch = true;
    }
}

pub fn probe(sel: &Selection) -> Vec<MonitorDesc> {
    let vdisp = sel.0.lock().unwrap().vdisp.clone();
    let list: Vec<MonitorDesc> = enumerate(vdisp.as_ref()).into_iter().map(|(_, m)| m).collect();
    let mut s = sel.0.lock().unwrap();
    s.list = list.clone();
    s.checked = Some(Instant::now());
    list
}

pub fn refresh_after_change(sel: &Selection) -> Msg {
    let vdisp = sel.0.lock().unwrap().vdisp.clone();
    let list: Vec<MonitorDesc> = enumerate(vdisp.as_ref()).into_iter().map(|(_, m)| m).collect();
    let mut s = sel.0.lock().unwrap();
    let prev_id = s.list.get(s.current).map(|m| m.id.clone());
    let list_changed = s.list != list;
    s.list = list.clone();
    s.checked = Some(Instant::now());
    if let Some((idx, gone)) = choose(&s.list, s.wanted_id.as_deref()) {
        if gone {
            s.wanted_id = None;
        }
        if list_changed || prev_id.as_deref() != Some(s.list[idx].id.as_str()) {
            s.switch = true;
        }
        s.current = idx;
    } else {
        s.wanted_id = None;
        s.current = 0;
        s.switch = true;
    }
    Msg::Monitors { list, current: s.current as u8 }
}

/// The display to stream now: its CoreGraphics id, its place on the desktop
/// in points (for input), and the list as it is now (the viewer is sent it).
pub fn open(sel: &Selection) -> Result<(CGDirectDisplayID, Rect, Msg)> {
    let vdisp = sel.0.lock().unwrap().vdisp.clone();
    let found = enumerate(vdisp.as_ref());
    let mut s = sel.0.lock().unwrap();
    s.list = found.iter().map(|(_, m)| m.clone()).collect();
    s.checked = Some(Instant::now());
    s.switch = false;
    let Some((idx, gone)) = choose(&s.list, s.wanted_id.as_deref()) else {
        bail!("{NO_DISPLAY}");
    };
    if gone {
        log!("the display the viewer picked is gone: streaming the main display");
        s.wanted_id = None;
    }
    s.current = idx;
    let d = found[idx].0;
    let msg = Msg::Monitors { list: s.list.clone(), current: idx as u8 };
    Ok((d, macsys::display_bounds(d), msg))
}

pub fn message(sel: &Selection) -> Msg {
    let s = sel.0.lock().unwrap();
    Msg::Monitors { list: s.list.clone(), current: s.current as u8 }
}

pub fn snapshot(sel: &Selection) -> Vec<MonitorDesc> {
    sel.0.lock().unwrap().list.clone()
}

/// The streamed display's refresh rate in Hz.
pub fn refresh_hz(sel: &Selection) -> u32 {
    let s = sel.0.lock().unwrap();
    s.list.get(s.current).map_or(60, |m| m.hz.max(30) as u32)
}

pub fn select(sel: &Selection, index: u8) -> Result<bool> {
    let mut s = sel.0.lock().unwrap();
    let i = index as usize;
    if i >= s.list.len() {
        bail!("the viewer asked for display {}, but there are {}", i + 1, s.list.len());
    }
    let target = s.list[i].clone();
    let already = s.list.get(s.current).is_some_and(|m| m.id == target.id && m.name == target.name);
    s.wanted_id = Some(target.id);
    if already {
        return Ok(false);
    }
    s.switch = true;
    Ok(true)
}

pub fn switch_pending(sel: &Selection) -> bool {
    sel.0.lock().unwrap().switch
}

/// True when the capture should reopen: another display was picked, or the
/// displays changed (plugged, unplugged, resolution or arrangement).
pub fn should_reopen(sel: &Selection) -> bool {
    {
        let mut s = sel.0.lock().unwrap();
        if s.switch {
            return true;
        }
        if s.checked.is_some_and(|t| t.elapsed() < CHECK_EVERY) {
            return false;
        }
        s.checked = Some(Instant::now());
    }
    let vdisp = sel.0.lock().unwrap().vdisp.clone();
    let found: Vec<MonitorDesc> = enumerate(vdisp.as_ref()).into_iter().map(|(_, m)| m).collect();
    let s = sel.0.lock().unwrap();
    let changed = found != s.list;
    if changed {
        log!("displays changed ({} now)", found.len());
    }
    changed
}

pub fn cycle(current: usize, count: usize, step: i32) -> usize {
    if count == 0 {
        return 0;
    }
    (current as i64 + step as i64).rem_euclid(count as i64) as usize
}
