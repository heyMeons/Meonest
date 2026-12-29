//! macOS: virtual microphone loopback routing (`MiRemoteV 2ch` / `SayAll` / `BlackHole`)
//! and System Input Method / Dictation voice trigger lifecycle (WeType 微信输入法,
//! Doubao, Typeless, SayAll, and macOS System Dictation).
//!
//! Push-to-talk Opus audio (`STREAM_VOICE_MIC`) from the remote controller is decoded and
//! rendered into the virtual loopback HAL device via a dedicated `HALOutput` AudioUnit
//! (never touching system speaker output). For System Input Methods and Dictation consumers
//! that follow CoreAudio's default input, `DefaultInputGuard` temporarily switches
//! `kAudioHardwarePropertyDefaultInputDevice` (`'dIn '`) to the virtual mic before arming
//! the voice shortcut and unconditionally restores the user's physical microphone on release,
//! timeout, or disconnect.

use std::{
    collections::{HashMap, VecDeque},
    ffi::c_void,
    path::PathBuf,
    sync::{Arc, Mutex},
    time::{Duration, Instant},
};

use anyhow::{Result, bail};
use iroh::endpoint::RecvStream;
use rc_audio::{Decoder, FRAME_SAMPLES, SAMPLE_RATE};

use crate::log;

const fn fcc(s: &[u8; 4]) -> u32 {
    u32::from_be_bytes(*s)
}

// ---- CoreAudio / AudioToolbox / CoreFoundation FFI

#[repr(C)]
struct PropAddr {
    selector: u32,
    scope: u32,
    element: u32,
}

#[repr(C)]
struct ComponentDesc {
    kind: u32,
    sub_kind: u32,
    manufacturer: u32,
    flags: u32,
    flags_mask: u32,
}

#[repr(C)]
#[derive(Default)]
struct StreamDesc {
    sample_rate: f64,
    format_id: u32,
    format_flags: u32,
    bytes_per_packet: u32,
    frames_per_packet: u32,
    bytes_per_frame: u32,
    channels_per_frame: u32,
    bits_per_channel: u32,
    reserved: u32,
}

#[repr(C)]
struct CaBuffer {
    channels: u32,
    size: u32,
    data: *mut c_void,
}

#[repr(C)]
struct CaBufferList {
    count: u32,
    buffers: [CaBuffer; 1],
}

type RenderCallback = unsafe extern "C" fn(
    refcon: *mut c_void,
    flags: *mut u32,
    ts: *const c_void,
    bus: u32,
    frames: u32,
    data: *mut CaBufferList,
) -> i32;

#[repr(C)]
struct RenderCallbackStruct {
    proc_: RenderCallback,
    refcon: *mut c_void,
}

#[link(name = "CoreAudio", kind = "framework")]
unsafe extern "C" {
    fn AudioObjectHasProperty(obj: u32, addr: *const PropAddr) -> u8;
    fn AudioObjectGetPropertyDataSize(
        obj: u32,
        addr: *const PropAddr,
        qual_size: u32,
        qual: *const c_void,
        out_size: *mut u32,
    ) -> i32;
    fn AudioObjectGetPropertyData(
        obj: u32,
        addr: *const PropAddr,
        qual_size: u32,
        qual: *const c_void,
        size: *mut u32,
        out: *mut c_void,
    ) -> i32;
    fn AudioObjectSetPropertyData(
        obj: u32,
        addr: *const PropAddr,
        qual_size: u32,
        qual: *const c_void,
        size: u32,
        data: *const c_void,
    ) -> i32;
}

#[link(name = "AudioToolbox", kind = "framework")]
unsafe extern "C" {
    fn AudioComponentFindNext(component: *mut c_void, desc: *const ComponentDesc) -> *mut c_void;
    fn AudioComponentInstanceNew(component: *mut c_void, out: *mut *mut c_void) -> i32;
    fn AudioComponentInstanceDispose(unit: *mut c_void) -> i32;
    fn AudioUnitSetProperty(unit: *mut c_void, id: u32, scope: u32, element: u32, data: *const c_void, size: u32) -> i32;
    fn AudioUnitInitialize(unit: *mut c_void) -> i32;
    fn AudioUnitUninitialize(unit: *mut c_void) -> i32;
    fn AudioOutputUnitStart(unit: *mut c_void) -> i32;
    fn AudioOutputUnitStop(unit: *mut c_void) -> i32;
}

type CFTypeRef = *const c_void;
type CFStringRef = *const c_void;

const K_CF_STRING_ENCODING_UTF8: u32 = 0x0800_0100;
const K_CF_NUMBER_SINT64_TYPE: i32 = 4;

#[link(name = "CoreFoundation", kind = "framework")]
unsafe extern "C" {
    fn CFStringCreateWithBytes(
        alloc: *const c_void,
        bytes: *const u8,
        len: isize,
        encoding: u32,
        external: bool,
    ) -> CFStringRef;
    fn CFStringGetLength(s: CFStringRef) -> isize;
    fn CFStringGetMaximumSizeForEncoding(len: isize, encoding: u32) -> isize;
    fn CFStringGetCString(s: CFStringRef, buf: *mut u8, size: isize, encoding: u32) -> bool;
    fn CFGetTypeID(cf: CFTypeRef) -> usize;
    fn CFStringGetTypeID() -> usize;
    fn CFBooleanGetTypeID() -> usize;
    fn CFBooleanGetValue(b: CFTypeRef) -> bool;
    fn CFNumberGetTypeID() -> usize;
    fn CFNumberGetValue(n: CFTypeRef, ty: i32, out: *mut c_void) -> bool;
    fn CFPreferencesAppSynchronize(app_id: CFStringRef) -> u8;
    fn CFPreferencesCopyAppValue(key: CFStringRef, app_id: CFStringRef) -> CFTypeRef;
    fn CFRelease(cf: CFTypeRef);
}

const SYSTEM_OBJECT: u32 = 1;
const SCOPE_GLOBAL: u32 = fcc(b"glob");
const SCOPE_INPUT: u32 = fcc(b"inpt");
const SCOPE_OUTPUT: u32 = fcc(b"outp");
const ELEMENT_MAIN: u32 = 0;

const PROP_DEVICES: u32 = fcc(b"dev#");
const PROP_DEFAULT_INPUT_DEVICE: u32 = fcc(b"dIn ");
const PROP_STREAM_CFG: u32 = fcc(b"slay");
const PROP_DEVICE_UID: u32 = fcc(b"uid ");
const PROP_OBJECT_NAME: u32 = fcc(b"lnam");
const PROP_NOMINAL_RATE: u32 = fcc(b"nsrt");
const PROP_TRANSPORT_TYPE: u32 = fcc(b"tran");

const TRANSPORT_BUILT_IN: u32 = fcc(b"bltn");
const TRANSPORT_BLUETOOTH: u32 = fcc(b"blue");
const TRANSPORT_BLUETOOTH_LE: u32 = fcc(b"blea");
const TRANSPORT_AIRPLAY: u32 = fcc(b"airp");
const TRANSPORT_HDMI: u32 = fcc(b"hdmi");
const TRANSPORT_DISPLAYPORT: u32 = fcc(b"dprt");

// macOS virtual key codes for voice dictation trigger modes.
const MAC_VK_FN: u16 = 0x3F;
const MAC_VK_SPACE: u16 = 0x31;
const MAC_VK_LEFT_CMD: u16 = 0x37;
const MAC_VK_RIGHT_CMD: u16 = 0x36;
const MAC_VK_LEFT_OPT: u16 = 0x3A;
const MAC_VK_RIGHT_OPT: u16 = 0x3D;

const SAYALL_APP_ID: &str = "com.hd838a.RemoteMic";
const WETYPE_BUNDLE_ID: &str = "com.tencent.inputmethod.wetype";

/// Default settling pause after pressing a generic voice hotkey while pre-roll buffers speech.
const DEFAULT_TRIGGER_WAKE_SETTLE: Duration = Duration::from_millis(130);
/// WeType (`WeChat Input Method` v3.x) schedules `InputVoiceShortcutTiming.confirmationDelay = 150ms`
/// before confirming a push-to-talk hold and opening its CoreAudio capture stream (~80-95ms startup).
/// Buffering pre-roll across 245ms guarantees zero first-syllable clipping.
const WETYPE_HOLD_WAKE_SETTLE: Duration = Duration::from_millis(245);
/// Leading silence prepended before flushed pre-roll frames so the consumer's VAD sees a clean noise floor edge.
const LEADING_SILENCE_MS: usize = 40;
/// Trailing silence appended on release (~220 ms) so the IME/Dictation VAD commits the final syllable cleanly.
const TAIL_SILENCE_MS: usize = 220;
/// Watchdog timeout per packet read on an active voice stream.
const PACKET_WATCHDOG: Duration = Duration::from_millis(3500);
/// Default far-field microphone gain applied with a smooth `tanh` soft-limiter.
const DEFAULT_VOICE_GAIN: f32 = 2.4;

#[derive(Clone, Debug)]
pub struct VirtualMicDevice {
    pub id: u32,
    pub uid: String,
    pub name: String,
    pub rate: u32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum TriggerMode {
    /// Hold key/chord down at voice start, release after queued audio drains (WeType PTT, Doubao, SayAll).
    Hold,
    /// Double-tap then hold on the second press, release after audio drains (custom double-tap PTT).
    DoubleTapHold,
    /// Tap key/chord once at voice start, tap again after queued audio drains (WeType Fn+Space toggle, Typeless, macOS Dictation).
    TapToggle,
    /// Double-tap key at voice start to launch Dictation, single-tap at end to commit.
    DoubleTapToggle,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct TriggerConfig {
    keys: [u16; 4],
    key_len: usize,
    mode: TriggerMode,
    wake_settle: Duration,
    consumer: &'static str,
}

impl TriggerConfig {
    fn single(mac_key: u16, mode: TriggerMode, wake_settle: Duration, consumer: &'static str) -> Self {
        Self {
            keys: [mac_key, 0, 0, 0],
            key_len: 1,
            mode,
            wake_settle,
            consumer,
        }
    }

    fn from_slice(slice: &[u16], mode: TriggerMode, wake_settle: Duration, consumer: &'static str) -> Self {
        if slice.is_empty() {
            return Self::single(MAC_VK_FN, mode, wake_settle, consumer);
        }
        let mut keys = [0u16; 4];
        let len = slice.len().min(4);
        keys[..len].copy_from_slice(&slice[..len]);
        Self {
            keys,
            key_len: len,
            mode,
            wake_settle,
            consumer,
        }
    }

    fn active_keys(&self) -> &[u16] {
        &self.keys[..self.key_len.min(self.keys.len())]
    }
}

fn cf_str_from_rust(s: &str) -> CFStringRef {
    unsafe { CFStringCreateWithBytes(std::ptr::null(), s.as_ptr(), s.len() as isize, K_CF_STRING_ENCODING_UTF8, false) }
}

unsafe fn cf_string_to_rust(cf: CFStringRef) -> Option<String> {
    if cf.is_null() {
        return None;
    }
    unsafe {
        if CFGetTypeID(cf) != CFStringGetTypeID() {
            return None;
        }
        let len = CFStringGetLength(cf);
        let cap = CFStringGetMaximumSizeForEncoding(len, K_CF_STRING_ENCODING_UTF8) + 1;
        if cap <= 0 || cap > 65_536 {
            return None;
        }
        let mut buf = vec![0u8; cap as usize];
        if !CFStringGetCString(cf, buf.as_mut_ptr(), cap, K_CF_STRING_ENCODING_UTF8) {
            return None;
        }
        let nul = buf.iter().position(|&b| b == 0).unwrap_or(buf.len());
        String::from_utf8(buf[..nul].to_vec()).ok()
    }
}

fn read_cf_pref_string(app_id: &str, key: &str) -> Option<String> {
    let app_cf = cf_str_from_rust(app_id);
    let key_cf = cf_str_from_rust(key);
    if app_cf.is_null() || key_cf.is_null() {
        unsafe {
            if !app_cf.is_null() {
                CFRelease(app_cf);
            }
            if !key_cf.is_null() {
                CFRelease(key_cf);
            }
        }
        return None;
    }
    unsafe {
        let _ = CFPreferencesAppSynchronize(app_cf);
        let val = CFPreferencesCopyAppValue(key_cf, app_cf);
        CFRelease(key_cf);
        CFRelease(app_cf);
        if val.is_null() {
            return None;
        }
        let out = cf_string_to_rust(val);
        CFRelease(val);
        out
    }
}

fn read_cf_pref_bool(app_id: &str, key: &str) -> Option<bool> {
    read_cf_pref_i64(app_id, key).map(|n| n != 0)
}

fn read_cf_pref_i64(app_id: &str, key: &str) -> Option<i64> {
    let app_cf = cf_str_from_rust(app_id);
    let key_cf = cf_str_from_rust(key);
    if app_cf.is_null() || key_cf.is_null() {
        unsafe {
            if !app_cf.is_null() {
                CFRelease(app_cf);
            }
            if !key_cf.is_null() {
                CFRelease(key_cf);
            }
        }
        return None;
    }
    unsafe {
        let val = CFPreferencesCopyAppValue(key_cf, app_cf);
        CFRelease(key_cf);
        CFRelease(app_cf);
        if val.is_null() {
            return None;
        }
        let tid = CFGetTypeID(val);
        let out = if tid == CFNumberGetTypeID() {
            let mut n: i64 = 0;
            CFNumberGetValue(val, K_CF_NUMBER_SINT64_TYPE, &mut n as *mut i64 as *mut c_void).then_some(n)
        } else if tid == CFBooleanGetTypeID() {
            Some(i64::from(CFBooleanGetValue(val)))
        } else {
            None
        };
        CFRelease(val);
        out
    }
}

// ---- Pure-Rust MMKV reader for WeType (`~/Library/Application Support/WeType/mmkv/wetype.settings`)

#[derive(Clone, Debug, Default, PartialEq, Eq)]
struct WeTypeVoiceSettings {
    preferred_device_uid: Option<String>,
    ptt_enabled: bool,
    ptt_keys: Vec<u16>,
    ptt_tap_count: u64,
    toggle_enabled: bool,
    toggle_keys: Vec<u16>,
}

fn read_mmkv_varint(buf: &[u8], mut pos: usize, end: usize) -> Option<(u64, usize)> {
    let mut result = 0u64;
    let mut shift = 0u32;
    while pos < end {
        let b = buf[pos];
        pos += 1;
        result |= u64::from(b & 0x7F) << shift;
        if (b & 0x80) == 0 {
            return Some((result, pos));
        }
        shift += 7;
        if shift >= 64 {
            return None;
        }
    }
    None
}

fn parse_mmkv_map(bytes: &[u8]) -> HashMap<String, Vec<u8>> {
    let mut map = HashMap::new();
    if bytes.len() <= 4 {
        return map;
    }
    let used_len = u32::from_le_bytes([bytes[0], bytes[1], bytes[2], bytes[3]]) as usize;
    if used_len == 0 {
        return map;
    }
    let end = 4usize.saturating_add(used_len).min(bytes.len());
    // MMKV prefixes the payload with a single varint for the serialized dictionary byte size.
    let Some((_, mut pos)) = read_mmkv_varint(bytes, 4, end) else {
        return map;
    };
    while pos < end {
        let Some((klen_u64, kstart)) = read_mmkv_varint(bytes, pos, end) else {
            break;
        };
        let klen = klen_u64 as usize;
        if klen == 0 || kstart.saturating_add(klen) > end {
            break;
        }
        let Ok(key) = std::str::from_utf8(&bytes[kstart..kstart + klen]) else {
            break;
        };
        let key_owned = key.to_owned();
        pos = kstart + klen;

        let Some((vlen_u64, vstart)) = read_mmkv_varint(bytes, pos, end) else {
            break;
        };
        let vlen = vlen_u64 as usize;
        if vstart.saturating_add(vlen) > end {
            break;
        }
        if vlen == 0 {
            // MMKV 0-byte value is a deletion tombstone.
            map.remove(&key_owned);
        } else {
            map.insert(key_owned, bytes[vstart..vstart + vlen].to_vec());
        }
        pos = vstart + vlen;
    }
    map
}

fn mmkv_get_u64(map: &HashMap<String, Vec<u8>>, key: &str) -> Option<u64> {
    let raw = map.get(key)?;
    read_mmkv_varint(raw, 0, raw.len()).map(|(v, _)| v)
}

fn mmkv_get_bool(map: &HashMap<String, Vec<u8>>, key: &str) -> Option<bool> {
    mmkv_get_u64(map, key).map(|v| v != 0)
}

fn mmkv_get_string(map: &HashMap<String, Vec<u8>>, key: &str) -> Option<String> {
    let raw = map.get(key)?;
    let (slen_u64, start) = read_mmkv_varint(raw, 0, raw.len())?;
    let slen = slen_u64 as usize;
    if start.saturating_add(slen) > raw.len() {
        return None;
    }
    std::str::from_utf8(&raw[start..start + slen]).ok().map(str::to_owned)
}

fn parse_keycode_array(raw: &str) -> Vec<u16> {
    raw.trim()
        .trim_matches(|c| c == '[' || c == ']')
        .split(',')
        .filter_map(|part| part.trim().parse::<u16>().ok())
        .filter(|&code| code <= 0xFF)
        .take(4)
        .collect()
}

fn parse_wetype_voice_settings_bytes(bytes: &[u8]) -> WeTypeVoiceSettings {
    let map = parse_mmkv_map(bytes);
    let preferred_device_uid = mmkv_get_string(&map, "voice.input.preferredDeviceUID.v2")
        .map(|s| s.trim().to_owned())
        .filter(|s| !s.is_empty());
    let ptt_enabled = mmkv_get_bool(&map, "voicePTTHotKey").unwrap_or(true);
    let ptt_keys = mmkv_get_string(&map, "voicePTTShortcut_keyCodes")
        .map(|s| parse_keycode_array(&s))
        .filter(|v| !v.is_empty())
        .unwrap_or_else(|| vec![MAC_VK_FN]);
    let ptt_tap_count = mmkv_get_u64(&map, "voicePTTShortcut_tapCount").unwrap_or(1).clamp(1, 2);
    let toggle_enabled = mmkv_get_bool(&map, "voiceToggleHotKey").unwrap_or(true);
    let toggle_keys = mmkv_get_string(&map, "voiceToggleShortcut_keyCodes")
        .map(|s| parse_keycode_array(&s))
        .filter(|v| !v.is_empty())
        .unwrap_or_else(|| vec![MAC_VK_FN, MAC_VK_SPACE]);

    WeTypeVoiceSettings {
        preferred_device_uid,
        ptt_enabled,
        ptt_keys,
        ptt_tap_count,
        toggle_enabled,
        toggle_keys,
    }
}

fn read_wetype_voice_settings() -> Option<WeTypeVoiceSettings> {
    let home = std::env::var_os("HOME").map(PathBuf::from)?;
    let path = home.join("Library/Application Support/WeType/mmkv/wetype.settings");
    let bytes = std::fs::read(path).ok()?;
    if bytes.len() > 512 * 1024 {
        return None;
    }
    Some(parse_wetype_voice_settings_bytes(&bytes))
}

// ---- CoreAudio helpers & DefaultInputGuard

fn get_ca_scalar<T: Copy>(obj: u32, selector: u32, scope: u32) -> Option<T> {
    let addr = PropAddr { selector, scope, element: ELEMENT_MAIN };
    let mut v: T = unsafe { std::mem::zeroed() };
    let mut size = std::mem::size_of::<T>() as u32;
    unsafe {
        if AudioObjectHasProperty(obj, &addr) == 0 {
            return None;
        }
        (AudioObjectGetPropertyData(obj, &addr, 0, std::ptr::null(), &mut size, &mut v as *mut T as *mut c_void) == 0).then_some(v)
    }
}

fn get_ca_string(obj: u32, selector: u32) -> Option<String> {
    let cf: CFStringRef = get_ca_scalar(obj, selector, SCOPE_GLOBAL)?;
    if cf.is_null() {
        return None;
    }
    unsafe {
        let s = cf_string_to_rust(cf);
        CFRelease(cf);
        s
    }
}

fn channel_count(dev: u32, scope: u32) -> u32 {
    let addr = PropAddr { selector: PROP_STREAM_CFG, scope, element: ELEMENT_MAIN };
    let mut byte_size = 0u32;
    unsafe {
        if AudioObjectHasProperty(dev, &addr) == 0 {
            return 0;
        }
        if AudioObjectGetPropertyDataSize(dev, &addr, 0, std::ptr::null(), &mut byte_size) != 0 || byte_size < 8 {
            return 0;
        }
        let words = (byte_size as usize).div_ceil(8);
        let mut aligned = vec![0u64; words];
        if AudioObjectGetPropertyData(dev, &addr, 0, std::ptr::null(), &mut byte_size, aligned.as_mut_ptr() as *mut c_void) != 0 {
            return 0;
        }
        let base = aligned.as_ptr() as *const u8;
        let count = *(base as *const u32) as usize;
        let first_off = std::mem::offset_of!(CaBufferList, buffers);
        let stride = std::mem::size_of::<CaBuffer>();
        let mut total = 0u32;
        for i in 0..count {
            let off = first_off + i * stride;
            if off + stride > aligned.len() * 8 {
                break;
            }
            let buf = &*(base.add(off) as *const CaBuffer);
            total = total.saturating_add(buf.channels);
        }
        total
    }
}

fn output_channel_count(dev: u32) -> u32 {
    channel_count(dev, SCOPE_OUTPUT)
}

fn input_channel_count(dev: u32) -> u32 {
    channel_count(dev, SCOPE_INPUT)
}

fn default_input_device_id() -> Option<u32> {
    get_ca_scalar::<u32>(SYSTEM_OBJECT, PROP_DEFAULT_INPUT_DEVICE, SCOPE_GLOBAL).filter(|&id| id != 0)
}

fn set_default_input_device_id(id: u32) -> Result<(), i32> {
    let addr = PropAddr {
        selector: PROP_DEFAULT_INPUT_DEVICE,
        scope: SCOPE_GLOBAL,
        element: ELEMENT_MAIN,
    };
    unsafe {
        if AudioObjectHasProperty(SYSTEM_OBJECT, &addr) == 0 {
            return Err(-1);
        }
        let st = AudioObjectSetPropertyData(
            SYSTEM_OBJECT,
            &addr,
            0,
            std::ptr::null(),
            std::mem::size_of::<u32>() as u32,
            &id as *const u32 as *const c_void,
        );
        if st == 0 { Ok(()) } else { Err(st) }
    }
}

/// Temporarily binds macOS CoreAudio's `kAudioHardwarePropertyDefaultInputDevice` (`'dIn '`)
/// to the virtual loopback microphone for the duration of a remote push-to-talk utterance,
/// restoring the user's original physical microphone unconditionally on release or `Drop`.
struct DefaultInputGuard {
    saved_id: Option<u32>,
    saved_name: String,
    target_id: u32,
}

impl DefaultInputGuard {
    async fn acquire(dev: &VirtualMicDevice) -> Self {
        let skip_env = std::env::var("RC_SKIP_DEFAULT_INPUT_SWITCH")
            .ok()
            .is_some_and(|v| v.trim() == "1" || v.trim().eq_ignore_ascii_case("true"));
        if skip_env || input_channel_count(dev.id) == 0 {
            return Self {
                saved_id: None,
                saved_name: String::new(),
                target_id: dev.id,
            };
        }

        let Some(prev_id) = default_input_device_id() else {
            return Self {
                saved_id: None,
                saved_name: String::new(),
                target_id: dev.id,
            };
        };
        if prev_id == dev.id {
            log!("voice mic: default input already '{}' (id={})", dev.name, dev.id);
            return Self {
                saved_id: None,
                saved_name: String::new(),
                target_id: dev.id,
            };
        }

        let prev_name = get_ca_string(prev_id, PROP_OBJECT_NAME).unwrap_or_else(|| format!("id={prev_id}"));
        match set_default_input_device_id(dev.id) {
            Ok(()) => {
                log!(
                    "voice mic: switched default input '{}' (id={}) -> '{}' (id={})",
                    prev_name,
                    prev_id,
                    dev.name,
                    dev.id
                );
                // Allow CoreAudio HAL listeners in the active Input Method / Dictation engine to observe the new default input before pressing the trigger shortcut.
                tokio::time::sleep(Duration::from_millis(65)).await;
                Self {
                    saved_id: Some(prev_id),
                    saved_name: prev_name,
                    target_id: dev.id,
                }
            }
            Err(st) => {
                log!(
                    "voice mic: failed to switch default input to '{}' (id={}): OSStatus={st}",
                    dev.name,
                    dev.id
                );
                Self {
                    saved_id: None,
                    saved_name: String::new(),
                    target_id: dev.id,
                }
            }
        }
    }

    fn restore_now(&mut self) {
        let Some(prev_id) = self.saved_id.take() else {
            return;
        };
        if default_input_device_id().is_some_and(|cur| cur != self.target_id) {
            log!(
                "voice mic: default input changed externally during utterance; keeping external selection instead of restoring '{}'",
                self.saved_name
            );
            return;
        }
        match set_default_input_device_id(prev_id) {
            Ok(()) => {
                log!(
                    "voice mic: restored default input -> '{}' (id={})",
                    self.saved_name,
                    prev_id
                );
            }
            Err(st) => {
                log!(
                    "voice mic: restore default input '{}' (id={}) returned OSStatus={st}",
                    self.saved_name,
                    prev_id
                );
            }
        }
    }
}

impl Drop for DefaultInputGuard {
    fn drop(&mut self) {
        self.restore_now();
    }
}

fn is_physical_speaker_transport(transport: u32) -> bool {
    matches!(
        transport,
        TRANSPORT_BUILT_IN
            | TRANSPORT_BLUETOOTH
            | TRANSPORT_BLUETOOTH_LE
            | TRANSPORT_AIRPLAY
            | TRANSPORT_HDMI
            | TRANSPORT_DISPLAYPORT
    )
}

fn loopback_priority(uid: &str, name: &str) -> Option<u8> {
    let u = uid.to_ascii_lowercase();
    let n = name.to_ascii_lowercase();
    if u.contains("sayall") || n.contains("sayall") || u.contains("miremotev") || n.contains("miremotev") {
        Some(1)
    } else if u.contains("blackhole") || n.contains("blackhole") {
        Some(2)
    } else if u.contains("vb-cable") || u.contains("vbcable") || n.contains("vb-cable") || u.contains("loopback") || n.contains("loopback") {
        Some(3)
    } else {
        None
    }
}

#[derive(Clone, Copy, Debug, Default)]
struct RunningVoiceConsumers {
    wetype: bool,
    doubao: bool,
    typeless: bool,
    sayall_ai: bool,
}

fn sayall_bundle_has_embedded_ai(bundle_url: &objc2_foundation::NSURL) -> bool {
    let Some(bundle) = objc2_foundation::NSBundle::bundleWithURL(bundle_url) else {
        return false;
    };
    let key = objc2_foundation::NSString::from_str("SayAllAIIncluded");
    let Some(val) = bundle.objectForInfoDictionaryKey(&key) else {
        return false;
    };
    let cf = objc2::rc::Retained::as_ptr(&val) as CFTypeRef;
    unsafe {
        let tid = CFGetTypeID(cf);
        if tid == CFBooleanGetTypeID() {
            CFBooleanGetValue(cf)
        } else if tid == CFNumberGetTypeID() {
            let mut n: i64 = 0;
            CFNumberGetValue(cf, K_CF_NUMBER_SINT64_TYPE, &mut n as *mut i64 as *mut c_void) && n != 0
        } else {
            false
        }
    }
}

fn probe_running_voice_consumers() -> RunningVoiceConsumers {
    objc2::rc::autoreleasepool(|_| {
        let mut out = RunningVoiceConsumers::default();
        let apps = objc2_app_kit::NSWorkspace::sharedWorkspace().runningApplications();
        for app in apps.iter() {
            if app.isTerminated() {
                continue;
            }
            let bundle_url = app.bundleURL();
            let path = bundle_url
                .as_ref()
                .and_then(|u| u.path())
                .map(|p| p.to_string())
                .unwrap_or_default();
            let path_low = path.to_ascii_lowercase();
            // Exclude Finder/QuickLook `.appex` plugins (e.g. `Doubao.app/Contents/PlugIns/finder-ext.appex`).
            if path_low.contains(".appex") || path_low.contains("/plugins/") {
                continue;
            }
            let bid = app
                .bundleIdentifier()
                .map(|s| s.to_string().to_ascii_lowercase())
                .unwrap_or_default();
            if bid == WETYPE_BUNDLE_ID || path_low.ends_with("/wetype.app") {
                out.wetype = true;
            } else if bid == "com.bot.pc.doubao" || path_low.ends_with("/doubao.app") {
                out.doubao = true;
            } else if bid.contains("typeless") || path_low.ends_with("/typeless.app") {
                out.typeless = true;
            } else if (bid == "com.hd838a.remotemic" || path_low.ends_with("/sayall.app"))
                && bundle_url.as_deref().is_some_and(sayall_bundle_has_embedded_ai)
            {
                out.sayall_ai = true;
            }
        }
        out
    })
}

/// Discovers the active virtual microphone loopback output device on this Mac.
/// Honors `RC_VIRTUAL_MIC_UID`, active WeType's `voice.input.preferredDeviceUID.v2`,
/// or SayAll's `selectedAudioDeviceUID` when valid, otherwise falls back to
/// `SayAll` / `MiRemoteV 2ch` -> `BlackHole` -> `VB-Cable` / `Loopback`.
pub fn find_virtual_mic() -> Option<VirtualMicDevice> {
    let addr = PropAddr { selector: PROP_DEVICES, scope: SCOPE_GLOBAL, element: ELEMENT_MAIN };
    let mut size = 0u32;
    let dev_ids: Vec<u32> = unsafe {
        if AudioObjectHasProperty(SYSTEM_OBJECT, &addr) == 0 {
            return None;
        }
        if AudioObjectGetPropertyDataSize(SYSTEM_OBJECT, &addr, 0, std::ptr::null(), &mut size) != 0 || size < 4 {
            return None;
        }
        let count = size as usize / 4;
        let mut ids = vec![0u32; count];
        if AudioObjectGetPropertyData(SYSTEM_OBJECT, &addr, 0, std::ptr::null(), &mut size, ids.as_mut_ptr() as *mut c_void) != 0 {
            return None;
        }
        ids.truncate(size as usize / 4);
        ids
    };

    let preferred_uid = std::env::var("RC_VIRTUAL_MIC_UID")
        .ok()
        .filter(|s| !s.trim().is_empty())
        .or_else(|| {
            read_wetype_voice_settings().and_then(|w| w.preferred_device_uid)
        })
        .or_else(|| read_cf_pref_string(SAYALL_APP_ID, "selectedAudioDeviceUID"));

    let mut candidates: Vec<(u8, VirtualMicDevice)> = Vec::new();
    for id in dev_ids {
        if id == 0 || output_channel_count(id) == 0 {
            continue;
        }
        let transport = get_ca_scalar::<u32>(id, PROP_TRANSPORT_TYPE, SCOPE_GLOBAL).unwrap_or(0);
        if is_physical_speaker_transport(transport) {
            continue;
        }
        let Some(uid) = get_ca_string(id, PROP_DEVICE_UID) else {
            continue;
        };
        let name = get_ca_string(id, PROP_OBJECT_NAME).unwrap_or_else(|| uid.clone());
        let rate = get_ca_scalar::<f64>(id, PROP_NOMINAL_RATE, SCOPE_GLOBAL)
            .map(|r| r.round() as u32)
            .filter(|&r| (8_000..=192_000).contains(&r))
            .unwrap_or(SAMPLE_RATE);

        if preferred_uid.as_deref() == Some(uid.as_str()) {
            return Some(VirtualMicDevice { id, uid, name, rate });
        }
        if let Some(prio) = loopback_priority(&uid, &name) {
            candidates.push((prio, VirtualMicDevice { id, uid, name, rate }));
        }
    }
    candidates.sort_by_key(|(prio, _)| *prio);
    candidates.into_iter().next().map(|(_, dev)| dev)
}

/// True whenever a virtual microphone loopback device (`MiRemoteV 2ch`, `SayAll`, `BlackHole`,
/// `VB-Cable`, or `Loopback`) is installed on this Mac (unless `RC_FORCE_VOICE_MIC=0`),
/// advertising `INFO_VOICE_MIC_SUPPORTED` so mobile controllers stream Opus audio to the Mac
/// and invoke the user's macOS System Input Method / Dictation.
pub fn is_supported() -> bool {
    if let Ok(v) = std::env::var("RC_FORCE_VOICE_MIC") {
        let t = v.trim();
        if t == "0" || t.eq_ignore_ascii_case("false") {
            return false;
        }
    }
    find_virtual_mic().is_some()
}

fn parse_trigger_config(mode_str: Option<&str>, fn_tap_enabled: bool, consumer: &'static str) -> TriggerConfig {
    let mac_key = match mode_str.map(str::trim) {
        Some("right_option") => MAC_VK_RIGHT_OPT,
        Some("left_option") => MAC_VK_LEFT_OPT,
        Some("right_command") => MAC_VK_RIGHT_CMD,
        Some("left_command") => MAC_VK_LEFT_CMD,
        _ => MAC_VK_FN,
    };
    let mode = if mac_key == MAC_VK_FN && fn_tap_enabled {
        TriggerMode::TapToggle
    } else {
        TriggerMode::Hold
    };
    TriggerConfig::single(mac_key, mode, DEFAULT_TRIGGER_WAKE_SETTLE, consumer)
}

fn wetype_trigger_from_settings(wt: &WeTypeVoiceSettings) -> TriggerConfig {
    if wt.ptt_enabled && !wt.ptt_keys.is_empty() {
        let mode = if wt.ptt_tap_count >= 2 {
            TriggerMode::DoubleTapHold
        } else {
            TriggerMode::Hold
        };
        return TriggerConfig::from_slice(&wt.ptt_keys, mode, WETYPE_HOLD_WAKE_SETTLE, "WeType(微信输入法-按住说话)");
    }
    if wt.toggle_enabled && !wt.toggle_keys.is_empty() {
        return TriggerConfig::from_slice(
            &wt.toggle_keys,
            TriggerMode::TapToggle,
            Duration::from_millis(180),
            "WeType(微信输入法-语音开关)",
        );
    }
    TriggerConfig::single(MAC_VK_FN, TriggerMode::Hold, WETYPE_HOLD_WAKE_SETTLE, "WeType(微信输入法)")
}

fn read_trigger_config() -> TriggerConfig {
    // 1. Explicit environment override (`RC_VOICE_KEY_MODE` / `RC_VOICE_FN_TAP`).
    let env_mode = std::env::var("RC_VOICE_KEY_MODE").ok().filter(|s| !s.trim().is_empty());
    let env_tap = std::env::var("RC_VOICE_FN_TAP")
        .ok()
        .map(|v| v == "1" || v.eq_ignore_ascii_case("true"));
    if env_mode.is_some() || env_tap.is_some() {
        return parse_trigger_config(env_mode.as_deref(), env_tap.unwrap_or(false), "env-override");
    }

    let running = probe_running_voice_consumers();

    // 2. WeType (微信输入法) — reads live `wetype.settings` MMKV shortcuts & 245ms hold settle.
    if running.wetype {
        let wt = read_wetype_voice_settings().unwrap_or(WeTypeVoiceSettings {
            preferred_device_uid: None,
            ptt_enabled: true,
            ptt_keys: vec![MAC_VK_FN],
            ptt_tap_count: 1,
            toggle_enabled: true,
            toggle_keys: vec![MAC_VK_FN, MAC_VK_SPACE],
        });
        return wetype_trigger_from_settings(&wt);
    }

    // 3. Dedicated voice dictation apps (SayAll AI, Typeless, Doubao).
    if running.sayall_ai {
        let mode_str = read_cf_pref_string(SAYALL_APP_ID, "voiceKeyMode");
        let fn_tap = read_cf_pref_bool(SAYALL_APP_ID, "voiceFnTapModeEnabled").unwrap_or(false);
        return parse_trigger_config(mode_str.as_deref(), fn_tap, "SayAll");
    }
    if running.typeless {
        return TriggerConfig::single(MAC_VK_FN, TriggerMode::TapToggle, DEFAULT_TRIGGER_WAKE_SETTLE, "Typeless");
    }
    if running.doubao {
        let mode_str = read_cf_pref_string(SAYALL_APP_ID, "voiceKeyMode");
        let fn_tap = read_cf_pref_bool(SAYALL_APP_ID, "voiceFnTapModeEnabled").unwrap_or(false);
        return parse_trigger_config(mode_str.as_deref(), fn_tap, "Doubao");
    }

    // 4. WeType installed & configured in `wetype.settings` even if process lookup raced.
    if let Some(wt) = read_wetype_voice_settings()
        && std::path::Path::new("/Library/Input Methods/WeType.app").exists()
    {
        return wetype_trigger_from_settings(&wt);
    }

    // 5. macOS System Dictation fallback (`Dictation Enabled == 1`).
    let dictation_enabled = read_cf_pref_bool("com.apple.assistant.support", "Dictation Enabled").unwrap_or(false);
    if dictation_enabled {
        let fn_usage = read_cf_pref_i64("com.apple.HIToolbox", "AppleFnUsageType").unwrap_or(0);
        if fn_usage == 3 {
            return TriggerConfig::single(
                MAC_VK_FN,
                TriggerMode::TapToggle,
                Duration::from_millis(180),
                "macOS-Dictation(Fn)",
            );
        }
        return TriggerConfig::single(
            MAC_VK_FN,
            TriggerMode::DoubleTapToggle,
            Duration::from_millis(200),
            "macOS-Dictation(DoubleFn)",
        );
    }

    // 6. Generic SayAll / System IME fallback.
    let mode_str = read_cf_pref_string(SAYALL_APP_ID, "voiceKeyMode");
    let fn_tap = read_cf_pref_bool(SAYALL_APP_ID, "voiceFnTapModeEnabled").unwrap_or(false);
    parse_trigger_config(mode_str.as_deref(), fn_tap, "SystemIME-Default")
}

fn voice_gain() -> f32 {
    std::env::var("RC_VOICE_GAIN")
        .ok()
        .and_then(|s| s.parse::<f32>().ok())
        .filter(|g| g.is_finite() && *g > 0.1)
        .map(|g| g.clamp(0.25, 10.0))
        .unwrap_or(DEFAULT_VOICE_GAIN)
}

#[inline]
fn amplify_and_soft_limit(sample: f32, gain: f32) -> f32 {
    (sample * gain).tanh()
}

// ---- Dedicated HALOutput unit targeting the virtual loopback device

struct Ring {
    q: Mutex<VecDeque<f32>>,
}

unsafe extern "C" fn render_hal(
    refcon: *mut c_void,
    _flags: *mut u32,
    _ts: *const c_void,
    _bus: u32,
    frames: u32,
    data: *mut CaBufferList,
) -> i32 {
    let ring = unsafe { &*(refcon as *const Ring) };
    let list = unsafe { &mut *data };
    if list.count == 0 {
        return 0;
    }
    let b = &mut list.buffers[0];
    let n = (frames as usize * 2).min(b.size as usize / 4);
    let out = unsafe { std::slice::from_raw_parts_mut(b.data as *mut f32, n) };
    let mut q = ring.q.lock().unwrap_or_else(|e| e.into_inner());
    for s in out.iter_mut() {
        *s = q.pop_front().unwrap_or(0.0);
    }
    0
}

struct HalVoiceOutput {
    unit: *mut c_void,
    ring: *const Ring,
    rate: u32,
    running: bool,
}

unsafe impl Send for HalVoiceOutput {}

impl HalVoiceOutput {
    const CHANNELS: usize = 2;

    fn open(dev: &VirtualMicDevice) -> Result<Self> {
        let desc = ComponentDesc {
            kind: fcc(b"auou"),
            sub_kind: fcc(b"ahal"),
            manufacturer: fcc(b"appl"),
            flags: 0,
            flags_mask: 0,
        };
        unsafe {
            let comp = AudioComponentFindNext(std::ptr::null_mut(), &desc);
            if comp.is_null() {
                bail!("no HALOutput audio component");
            }
            let mut unit = std::ptr::null_mut();
            let st = AudioComponentInstanceNew(comp, &mut unit);
            if st != 0 || unit.is_null() {
                bail!("AudioComponentInstanceNew(ahal): {st}");
            }
            let ring = Arc::into_raw(Arc::new(Ring {
                q: Mutex::new(VecDeque::with_capacity(dev.rate as usize * Self::CHANNELS * 2)),
            }));
            let mut out = Self { unit, ring, rate: dev.rate, running: false };

            // Enable output on bus 0 (scope Output = 2), disable input on bus 1 (scope Input = 1).
            let enable_out: u32 = 1;
            let disable_in: u32 = 0;
            let _ = AudioUnitSetProperty(unit, 2003, 2, 0, &enable_out as *const _ as *const c_void, 4);
            let _ = AudioUnitSetProperty(unit, 2003, 1, 1, &disable_in as *const _ as *const c_void, 4);

            // Bind exclusively to the virtual loopback device without altering system default speaker output.
            let st = AudioUnitSetProperty(unit, 2000, 0, 0, &dev.id as *const _ as *const c_void, 4);
            if st != 0 {
                bail!("kAudioOutputUnitProperty_CurrentDevice({}): {st}", dev.uid);
            }

            let fmt = StreamDesc {
                sample_rate: dev.rate as f64,
                format_id: fcc(b"lpcm"),
                format_flags: 1 | 8, // 32-bit float, interleaved packed
                bytes_per_packet: (4 * Self::CHANNELS) as u32,
                frames_per_packet: 1,
                bytes_per_frame: (4 * Self::CHANNELS) as u32,
                channels_per_frame: Self::CHANNELS as u32,
                bits_per_channel: 32,
                reserved: 0,
            };
            let st = AudioUnitSetProperty(
                unit,
                8,
                1,
                0,
                &fmt as *const _ as *const c_void,
                std::mem::size_of::<StreamDesc>() as u32,
            );
            if st != 0 {
                bail!("HALOutput stream format {} Hz: {st}", dev.rate);
            }

            let cb = RenderCallbackStruct {
                proc_: render_hal,
                refcon: ring as *mut c_void,
            };
            let st = AudioUnitSetProperty(
                unit,
                23,
                1,
                0,
                &cb as *const _ as *const c_void,
                std::mem::size_of::<RenderCallbackStruct>() as u32,
            );
            if st != 0 {
                bail!("HALOutput render callback: {st}");
            }

            let st = AudioUnitInitialize(unit);
            if st != 0 {
                bail!("HALOutput initialize: {st}");
            }
            let st = AudioOutputUnitStart(unit);
            if st != 0 {
                bail!("HALOutput start: {st}");
            }
            out.running = true;
            Ok(out)
        }
    }

    fn push_mono_as_stereo(&self, mono: &[f32]) {
        let ring = unsafe { &*self.ring };
        let mut q = ring.q.lock().unwrap_or_else(|e| e.into_inner());
        // Cap queued audio to ~6 seconds to accommodate wake-settle pre-roll + jitter bursts without dropping speech.
        let max_floats = self.rate as usize * Self::CHANNELS * 6;
        if q.len() + mono.len() * 2 > max_floats {
            let drop_n = (q.len() + mono.len() * 2) - max_floats;
            let drop_even = (drop_n / 2) * 2;
            for _ in 0..drop_even.min(q.len()) {
                q.pop_front();
            }
        }
        for &s in mono {
            q.push_back(s);
            q.push_back(s);
        }
    }

    fn push_silence_ms(&self, ms: usize) {
        let frames = (self.rate as usize * ms) / 1000;
        let ring = unsafe { &*self.ring };
        let mut q = ring.q.lock().unwrap_or_else(|e| e.into_inner());
        q.extend(std::iter::repeat_n(0.0f32, frames * Self::CHANNELS));
    }

    fn pending_frames(&self) -> usize {
        let ring = unsafe { &*self.ring };
        ring.q.lock().unwrap_or_else(|e| e.into_inner()).len() / Self::CHANNELS
    }
}

impl Drop for HalVoiceOutput {
    fn drop(&mut self) {
        unsafe {
            if self.running {
                let _ = AudioOutputUnitStop(self.unit);
            }
            let _ = AudioUnitUninitialize(self.unit);
            let _ = AudioComponentInstanceDispose(self.unit);
            drop(Arc::from_raw(self.ring));
        }
    }
}

type KeyFn = Arc<dyn Fn(u16, bool) + Send + Sync>;

/// RAII guard guaranteeing the voice trigger hotkey or chord is released (or toggled off)
/// even if the QUIC stream times out, resets, or the session disconnects mid-utterance.
struct TriggerKeyGuard {
    send_key: KeyFn,
    cfg: TriggerConfig,
    armed: bool,
}

impl TriggerKeyGuard {
    fn new(send_key: KeyFn, cfg: TriggerConfig) -> Self {
        Self { send_key, cfg, armed: false }
    }

    async fn press_chord_async(&self) {
        let keys = self.cfg.active_keys();
        for (idx, &k) in keys.iter().enumerate() {
            if idx > 0 {
                tokio::time::sleep(Duration::from_millis(12)).await;
            }
            (self.send_key)(k, true);
        }
    }

    async fn release_chord_async(&self) {
        let keys = self.cfg.active_keys();
        for (idx, &k) in keys.iter().rev().enumerate() {
            if idx > 0 {
                tokio::time::sleep(Duration::from_millis(12)).await;
            }
            (self.send_key)(k, false);
        }
    }

    fn release_chord_sync(send_key: &KeyFn, keys: &[u16]) {
        for &k in keys.iter().rev() {
            (send_key)(k, false);
        }
    }

    fn tap_chord_sync(send_key: &KeyFn, keys: &[u16]) {
        for (idx, &k) in keys.iter().enumerate() {
            if idx > 0 {
                std::thread::sleep(Duration::from_millis(10));
            }
            (send_key)(k, true);
        }
        std::thread::sleep(Duration::from_millis(25));
        Self::release_chord_sync(send_key, keys);
    }

    async fn tap_chord_async(&self) {
        self.press_chord_async().await;
        tokio::time::sleep(Duration::from_millis(25)).await;
        self.release_chord_async().await;
    }

    async fn arm(&mut self) {
        if self.armed {
            return;
        }
        self.armed = true;
        match self.cfg.mode {
            TriggerMode::Hold => {
                self.press_chord_async().await;
            }
            TriggerMode::DoubleTapHold => {
                self.tap_chord_async().await;
                tokio::time::sleep(Duration::from_millis(45)).await;
                self.press_chord_async().await;
            }
            TriggerMode::TapToggle => {
                self.tap_chord_async().await;
            }
            TriggerMode::DoubleTapToggle => {
                self.tap_chord_async().await;
                tokio::time::sleep(Duration::from_millis(55)).await;
                self.tap_chord_async().await;
            }
        }
    }

    async fn disarm_gracefully(&mut self) {
        if !self.armed {
            return;
        }
        self.armed = false;
        match self.cfg.mode {
            TriggerMode::Hold | TriggerMode::DoubleTapHold => {
                self.release_chord_async().await;
            }
            TriggerMode::TapToggle | TriggerMode::DoubleTapToggle => {
                self.tap_chord_async().await;
            }
        }
    }
}

impl Drop for TriggerKeyGuard {
    fn drop(&mut self) {
        if self.armed {
            self.armed = false;
            let keys_vec = self.cfg.active_keys().to_vec();
            match self.cfg.mode {
                TriggerMode::Hold | TriggerMode::DoubleTapHold => {
                    Self::release_chord_sync(&self.send_key, &keys_vec);
                }
                TriggerMode::TapToggle | TriggerMode::DoubleTapToggle => {
                    let send_key = self.send_key.clone();
                    let keys_bg = keys_vec.clone();
                    let pulse = move || {
                        Self::tap_chord_sync(&send_key, &keys_bg);
                    };
                    if std::thread::Builder::new().name("voice-key-up".into()).spawn(pulse).is_err() {
                        Self::tap_chord_sync(&self.send_key, &keys_vec);
                    }
                }
            }
        }
    }
}

fn resample_48k_to(src_48k: &[f32], dst_rate: u32, dst: &mut Vec<f32>) {
    dst.clear();
    if dst_rate == SAMPLE_RATE || src_48k.is_empty() {
        dst.extend_from_slice(src_48k);
        return;
    }
    let out_len = ((src_48k.len() as u64 * dst_rate as u64) / SAMPLE_RATE as u64).max(1) as usize;
    dst.reserve(out_len);
    let last = (src_48k.len() - 1) as f64;
    for i in 0..out_len {
        let pos = (i as f64 * last) / out_len.saturating_sub(1).max(1) as f64;
        let idx = (pos as usize).min(src_48k.len() - 1);
        let next = (idx + 1).min(src_48k.len() - 1);
        let frac = (pos - idx as f64) as f32;
        dst.push(src_48k[idx] + (src_48k[next] - src_48k[idx]) * frac);
    }
}

/// Per-session coordinator for incoming mobile push-to-talk `STREAM_VOICE_MIC` streams.
pub struct VoiceMicHost {
    key_sender: Mutex<Option<KeyFn>>,
    serial: tokio::sync::Mutex<()>,
}

impl VoiceMicHost {
    pub fn new() -> Arc<Self> {
        Arc::new(Self {
            key_sender: Mutex::new(None),
            serial: tokio::sync::Mutex::new(()),
        })
    }

    pub fn set_key_sender(&self, f: impl Fn(u16, bool) + Send + Sync + 'static) {
        *self.key_sender.lock().unwrap() = Some(Arc::new(f));
    }

    pub fn clear_key_sender(&self) {
        *self.key_sender.lock().unwrap() = None;
    }
}

enum PacketRead {
    Frame(usize),
    CleanEnd,
    Aborted,
}

async fn read_next_opus_packet(recv: &mut RecvStream, buf: &mut [u8]) -> PacketRead {
    let mut hdr = [0u8; 2];
    match tokio::time::timeout(PACKET_WATCHDOG, recv.read_exact(&mut hdr)).await {
        Ok(Ok(())) => {}
        Ok(Err(_)) => return PacketRead::CleanEnd,
        Err(_) => {
            log!("voice mic: packet watchdog timeout");
            return PacketRead::Aborted;
        }
    }
    let len = u16::from_be_bytes(hdr) as usize;
    if len == 0 {
        return PacketRead::CleanEnd;
    }
    if len > buf.len() {
        log!("voice mic: oversized frame ({len} B)");
        return PacketRead::Aborted;
    }
    match tokio::time::timeout(PACKET_WATCHDOG, recv.read_exact(&mut buf[..len])).await {
        Ok(Ok(())) => PacketRead::Frame(len),
        _ => PacketRead::Aborted,
    }
}

pub async fn handle_incoming_stream(mut recv: RecvStream, host: Option<Arc<VoiceMicHost>>) {
    let Some(host) = host else {
        let _ = recv.stop(0u32.into());
        return;
    };
    let mut flags = [0u8; 1];
    if tokio::time::timeout(PACKET_WATCHDOG, recv.read_exact(&mut flags)).await.is_err() {
        return;
    }

    let _guard = host.serial.lock().await;
    let Some(send_key) = host.key_sender.lock().unwrap().clone() else {
        let _ = recv.stop(0u32.into());
        return;
    };
    let Some(dev) = find_virtual_mic() else {
        log!("voice mic: no virtual loopback audio device found (install SayAll / MiRemoteV 2ch or BlackHole 2ch)");
        let _ = recv.stop(0u32.into());
        return;
    };
    let mut dec = match Decoder::new(1) {
        Ok(d) => d,
        Err(e) => {
            log!("voice mic: opus decoder init failed: {e:#}");
            return;
        }
    };
    let hal = match HalVoiceOutput::open(&dev) {
        Ok(h) => h,
        Err(e) => {
            log!("voice mic: open HAL device '{}' ({}) failed: {e:#}", dev.name, dev.uid);
            return;
        }
    };

    let trigger_cfg = read_trigger_config();
    let gain = voice_gain();
    log!(
        "voice mic: session start -> '{}' ({} Hz, consumer={}, keys={:?}, mode={:?}, settle={}ms, gain={:.1}x)",
        dev.name,
        dev.rate,
        trigger_cfg.consumer,
        trigger_cfg.active_keys(),
        trigger_cfg.mode,
        trigger_cfg.wake_settle.as_millis(),
        gain
    );

    // Declare `default_input_guard` BEFORE `key_guard` so Rust's reverse drop order guarantees
    // the trigger hotkey is always released BEFORE CoreAudio's default input is restored.
    let mut default_input_guard = DefaultInputGuard::acquire(&dev).await;
    let mut key_guard = TriggerKeyGuard::new(send_key, trigger_cfg);

    let mut pkt_buf = [0u8; 1500];
    let mut pcm_48k = [0.0f32; FRAME_SAMPLES];
    let mut resampled = Vec::with_capacity(FRAME_SAMPLES * 2);
    let mut preroll: Vec<f32> = Vec::with_capacity((dev.rate as usize) / 2);
    let mut triggered = false;
    let mut trigger_ready_at: Option<Instant> = None;
    let mut total_packets = 0usize;

    let clean_finish = loop {
        match read_next_opus_packet(&mut recv, &mut pkt_buf).await {
            PacketRead::Frame(len) => {
                let Ok(n) = dec.decode(1, &pkt_buf[..len], &mut pcm_48k) else {
                    continue;
                };
                for s in &mut pcm_48k[..n] {
                    *s = amplify_and_soft_limit(*s, gain);
                }
                resample_48k_to(&pcm_48k[..n], dev.rate, &mut resampled);
                total_packets += 1;

                if !triggered {
                    // Arm the System IME / Dictation hotkey immediately on the first frame while
                    // buffering all incoming audio across `wake_settle` (e.g. WeType's 150ms hold
                    // confirmation + audio-tap open), so zero opening syllables are clipped.
                    key_guard.arm().await;
                    triggered = true;
                    trigger_ready_at = Some(Instant::now() + trigger_cfg.wake_settle);
                    let lead_silence = (dev.rate as usize * LEADING_SILENCE_MS) / 1000;
                    preroll.extend(std::iter::repeat_n(0.0f32, lead_silence));
                    preroll.extend_from_slice(&resampled);
                } else if let Some(ready_at) = trigger_ready_at {
                    preroll.extend_from_slice(&resampled);
                    if Instant::now() >= ready_at {
                        trigger_ready_at = None;
                        hal.push_mono_as_stereo(&preroll);
                        preroll.clear();
                    }
                } else {
                    hal.push_mono_as_stereo(&resampled);
                }
            }
            PacketRead::CleanEnd => break true,
            PacketRead::Aborted => break false,
        }
    };

    // Always drain already-received speech (even if the stream hit `PACKET_WATCHDOG`
    // on a transient network stall) before releasing the System IME / Dictation hotkey.
    if total_packets > 0 {
        if !triggered {
            key_guard.arm().await;
            tokio::time::sleep(trigger_cfg.wake_settle).await;
        } else if let Some(ready_at) = trigger_ready_at.take() {
            let rem = ready_at.saturating_duration_since(Instant::now());
            if !rem.is_zero() {
                tokio::time::sleep(rem).await;
            }
        }
        if !preroll.is_empty() {
            hal.push_mono_as_stereo(&preroll);
            preroll.clear();
        }
        hal.push_silence_ms(TAIL_SILENCE_MS);
        let est_drain_ms = ((hal.pending_frames() as u64 * 1000) / dev.rate.max(1) as u64) + 650;
        let drain_deadline = Instant::now() + Duration::from_millis(est_drain_ms.clamp(900, 6500));
        while hal.pending_frames() > 0 && Instant::now() < drain_deadline {
            tokio::time::sleep(Duration::from_millis(15)).await;
        }
        // Final hardware loopback IOProc cycle margin before releasing the voice hotkey.
        tokio::time::sleep(Duration::from_millis(60)).await;
        key_guard.disarm_gracefully().await;
        // Brief post-release settle so the IME closes its CoreAudio input stream before restoring DefaultInputDevice.
        tokio::time::sleep(Duration::from_millis(70)).await;
    } else {
        drop(key_guard);
    }
    default_input_guard.restore_now();
    log!(
        "voice mic: session end (consumer={}, packets={total_packets}, clean={clean_finish})",
        trigger_cfg.consumer
    );
}

#[cfg(test)]
mod tests {
    use super::*;

    fn push_varint(out: &mut Vec<u8>, mut v: u64) {
        loop {
            let mut b = (v & 0x7F) as u8;
            v >>= 7;
            if v != 0 {
                b |= 0x80;
            }
            out.push(b);
            if v == 0 {
                break;
            }
        }
    }

    fn encode_mmkv_fixture(entries: &[(&str, Option<&[u8]>)]) -> Vec<u8> {
        let mut body = Vec::new();
        for (k, v) in entries {
            push_varint(&mut body, k.len() as u64);
            body.extend_from_slice(k.as_bytes());
            match v {
                Some(raw) => {
                    push_varint(&mut body, raw.len() as u64);
                    body.extend_from_slice(raw);
                }
                None => {
                    push_varint(&mut body, 0);
                }
            }
        }
        let mut payload = Vec::new();
        push_varint(&mut payload, body.len() as u64);
        payload.extend_from_slice(&body);

        let mut file = Vec::with_capacity(4 + payload.len());
        file.extend_from_slice(&(payload.len() as u32).to_le_bytes());
        file.extend_from_slice(&payload);
        file
    }

    fn mmkv_str_val(s: &str) -> Vec<u8> {
        let mut v = Vec::new();
        push_varint(&mut v, s.len() as u64);
        v.extend_from_slice(s.as_bytes());
        v
    }

    #[test]
    fn wetype_mmkv_parser_decodes_shortcuts_preferred_mic_and_tombstones() {
        let uid_old = mmkv_str_val("BuiltInMicrophoneDevice");
        let uid_new = mmkv_str_val("MiRemoteV2ch_UID");
        let ptt_codes = mmkv_str_val("[63]");
        let toggle_codes = mmkv_str_val("[63,49]");
        let bytes = encode_mmkv_fixture(&[
            ("voice.input.preferredDeviceUID.v2", Some(&uid_old)),
            ("voice.input.preferredDeviceUID.v2", None), // tombstone delete
            ("voice.input.preferredDeviceUID.v2", Some(&uid_new)),
            ("voicePTTHotKey", Some(&[1u8])),
            ("voicePTTShortcut_keyCodes", Some(&ptt_codes)),
            ("voicePTTShortcut_tapCount", Some(&[1u8])),
            ("voiceToggleHotKey", Some(&[1u8])),
            ("voiceToggleShortcut_keyCodes", Some(&toggle_codes)),
        ]);

        let parsed = parse_wetype_voice_settings_bytes(&bytes);
        assert_eq!(parsed.preferred_device_uid.as_deref(), Some("MiRemoteV2ch_UID"));
        assert!(parsed.ptt_enabled);
        assert_eq!(parsed.ptt_keys, vec![MAC_VK_FN]);
        assert_eq!(parsed.ptt_tap_count, 1);
        assert!(parsed.toggle_enabled);
        assert_eq!(parsed.toggle_keys, vec![MAC_VK_FN, MAC_VK_SPACE]);

        let cfg = wetype_trigger_from_settings(&parsed);
        assert_eq!(cfg.active_keys(), &[MAC_VK_FN]);
        assert_eq!(cfg.mode, TriggerMode::Hold);
        assert_eq!(cfg.wake_settle, WETYPE_HOLD_WAKE_SETTLE);
    }

    #[test]
    fn wetype_toggle_fallback_parses_chord_when_ptt_disabled() {
        let toggle_codes = mmkv_str_val("[63, 49]");
        let bytes = encode_mmkv_fixture(&[
            ("voicePTTHotKey", Some(&[0u8])),
            ("voiceToggleHotKey", Some(&[1u8])),
            ("voiceToggleShortcut_keyCodes", Some(&toggle_codes)),
        ]);
        let parsed = parse_wetype_voice_settings_bytes(&bytes);
        assert!(!parsed.ptt_enabled);
        let cfg = wetype_trigger_from_settings(&parsed);
        assert_eq!(cfg.active_keys(), &[MAC_VK_FN, MAC_VK_SPACE]);
        assert_eq!(cfg.mode, TriggerMode::TapToggle);
    }

    #[test]
    fn trigger_config_maps_sayall_modes_accurately() {
        let c0 = parse_trigger_config(None, false, "test");
        assert_eq!(c0.active_keys(), &[MAC_VK_FN]);
        assert_eq!(c0.mode, TriggerMode::Hold);

        let c1 = parse_trigger_config(Some("fn"), true, "test");
        assert_eq!(c1.active_keys(), &[MAC_VK_FN]);
        assert_eq!(c1.mode, TriggerMode::TapToggle);

        let c2 = parse_trigger_config(Some("right_option"), true, "test");
        assert_eq!(c2.active_keys(), &[MAC_VK_RIGHT_OPT]);
        assert_eq!(c2.mode, TriggerMode::Hold);

        let c3 = parse_trigger_config(Some("right_command"), false, "test");
        assert_eq!(c3.active_keys(), &[MAC_VK_RIGHT_CMD]);
        assert_eq!(c3.mode, TriggerMode::Hold);
    }

    #[test]
    fn soft_limiter_boosts_quiet_speech_without_clipping() {
        let quiet = amplify_and_soft_limit(0.15, 2.4);
        assert!(quiet > 0.33 && quiet < 0.37);
        let loud = amplify_and_soft_limit(0.95, 2.4);
        assert!(loud > 0.97 && loud <= 1.0);
    }

    #[test]
    fn loopback_priority_prefers_sayall_miremote_then_blackhole() {
        assert_eq!(loopback_priority("MiRemoteV2ch_UID", "MiRemoteV 2ch"), Some(1));
        assert_eq!(loopback_priority("SayAll_UID", "SayAll"), Some(1));
        assert_eq!(loopback_priority("BlackHole2ch_UID", "BlackHole 2ch"), Some(2));
        assert_eq!(loopback_priority("BuiltInSpeakerDevice", "MacBook Pro Speakers"), None);
    }

    #[test]
    fn coreaudio_virtual_mic_probe_runs_without_error() {
        if let Some(dev) = find_virtual_mic() {
            println!("detected virtual mic: id={} uid={} name={} rate={}Hz", dev.id, dev.uid, dev.name, dev.rate);
            assert!(dev.id != 0);
            assert!(dev.rate >= 8_000);
            assert!(is_supported());
            let hal = HalVoiceOutput::open(&dev).expect("HALOutput open on virtual mic");
            hal.push_silence_ms(40);
            assert!(hal.pending_frames() > 0);
            let deadline = Instant::now() + Duration::from_millis(400);
            while hal.pending_frames() > 0 && Instant::now() < deadline {
                std::thread::sleep(Duration::from_millis(10));
            }
            assert_eq!(hal.pending_frames(), 0, "HALOutput did not drain virtual mic buffer");
        }
    }
}
