//! macOS: keep the Mac and its display awake while someone is connected
//! (IOKit power assertions), and wake a sleeping display. While the lobby
//! runs in the background, a Mac on mains power does not go to sleep: the
//! display still goes dark and the screen still locks as set in System
//! Settings, but the Mac stays reachable (Windows: the service's helper).

use std::{
    ffi::c_void,
    sync::{
        Mutex,
        atomic::{AtomicBool, Ordering},
    },
    time::{Duration, Instant},
};

use crate::log;

/// The lobby's "keep awake" setting (Windows: stay awake on mains power).
pub static STAY_AWAKE: AtomicBool = AtomicBool::new(true);

const WAKE_HOLD_DURATION: Duration = Duration::from_secs(15);

type IOPMAssertionID = u32;
type CFStringRef = *const c_void;

#[link(name = "IOKit", kind = "framework")]
unsafe extern "C" {
    fn IOPMAssertionCreateWithName(
        assertion_type: CFStringRef,
        level: u32,
        name: CFStringRef,
        id: *mut IOPMAssertionID,
    ) -> i32;
    fn IOPMAssertionRelease(id: IOPMAssertionID) -> i32;
    fn IOPMAssertionDeclareUserActivity(name: CFStringRef, user_type: u32, id: *mut IOPMAssertionID) -> i32;
    fn IOPSCopyPowerSourcesInfo() -> *const c_void;
    fn IOPSGetProvidingPowerSourceType(snapshot: *const c_void) -> CFStringRef;
}

#[link(name = "CoreFoundation", kind = "framework")]
unsafe extern "C" {
    fn CFRelease(cf: *const c_void);
    fn CFEqual(a: *const c_void, b: *const c_void) -> u8;
}

const K_IOPM_ASSERTION_LEVEL_ON: u32 = 255;

fn cfstr(s: &str) -> CFStringRef {
    crate::macsys::cf_string(s)
}

fn assert(kind: &str, why: &str) -> Option<IOPMAssertionID> {
    let (k, n) = (cfstr(kind), cfstr(why));
    let mut id = 0;
    let r = unsafe { IOPMAssertionCreateWithName(k, K_IOPM_ASSERTION_LEVEL_ON, n, &mut id) };
    unsafe {
        CFRelease(k);
        CFRelease(n);
    }
    (r == 0).then_some(id)
}

/// Whether the Mac runs on mains power (a Mac without a battery always does).
fn on_mains() -> bool {
    unsafe {
        let info = IOPSCopyPowerSourcesInfo();
        if info.is_null() {
            return true;
        }
        let kind = IOPSGetProvidingPowerSourceType(info);
        let ac = cfstr("AC Power");
        let on = kind.is_null() || CFEqual(kind, ac) != 0;
        CFRelease(ac);
        CFRelease(info);
        on
    }
}

/// Keeps the Mac from sleeping while it is plugged in and the setting is on,
/// for as long as this process runs (the assertion ends with it). Only system
/// sleep: the display sleeps and the screen locks as usual.
pub fn stay_awake_on_mains() {
    let r = std::thread::Builder::new().name("stay-awake".into()).spawn(|| {
        let mut was = None;
        let mut held: Option<IOPMAssertionID> = None;
        loop {
            let state = STAY_AWAKE.load(Ordering::SeqCst).then(on_mains);
            if was != state {
                if let Some(id) = held.take() {
                    unsafe { IOPMAssertionRelease(id) };
                }
                if state == Some(true) {
                    held = assert("PreventUserIdleSystemSleep", "remote-control: stay reachable on mains power");
                }
                match state {
                    Some(true) if held.is_some() => log!("on mains power: no sleep while remote-control runs"),
                    Some(true) => log!("on mains power: the Mac would not stay awake (IOPMAssertionCreateWithName failed)"),
                    Some(false) => log!("on battery: sleeps as usual"),
                    None => log!("stay awake disabled: sleeps as usual"),
                }
                was = state;
            }
            std::thread::sleep(Duration::from_secs(2));
        }
    });
    if let Err(e) = r {
        log!("stay-awake thread: {e}");
    }
}

#[derive(Default)]
struct WakeHold {
    until: Option<Instant>,
    user_activity: Option<IOPMAssertionID>,
    display_sleep: Option<IOPMAssertionID>,
    system_sleep: Option<IOPMAssertionID>,
    worker_running: bool,
}

static WAKE_HOLD: Mutex<WakeHold> = Mutex::new(WakeHold {
    until: None,
    user_activity: None,
    display_sleep: None,
    system_sleep: None,
    worker_running: false,
});

/// Lights the display up (`DarkWake -> FullWake`) and holds display + system
/// wake assertions for 15 seconds so `ScreenCaptureKit`, external DisplayPort/HDMI
/// monitors, and `LockScreenUI` stay awake long enough for first-frame capture
/// and Keychain auto-unlock.
pub fn wake_screen() {
    let n = cfstr("remote-control: a viewer connected");
    let mut act_id = 0;
    let act_ok = unsafe {
        // kIOPMUserActiveLocal = 0
        let r = IOPMAssertionDeclareUserActivity(n, 0, &mut act_id);
        CFRelease(n);
        r == 0 && act_id != 0
    };

    let mut st = WAKE_HOLD.lock().unwrap();
    st.until = Some(Instant::now() + WAKE_HOLD_DURATION);
    if act_ok {
        if let Some(prev) = st.user_activity.replace(act_id) {
            unsafe { IOPMAssertionRelease(prev) };
        }
    }
    if st.display_sleep.is_none() {
        st.display_sleep = assert("PreventUserIdleDisplaySleep", "remote-control: waking display for viewer");
    }
    if st.system_sleep.is_none() {
        st.system_sleep = assert("PreventUserIdleSystemSleep", "remote-control: waking system for viewer");
    }
    if !st.worker_running {
        st.worker_running = true;
        let spawned = std::thread::Builder::new().name("wake-hold".into()).spawn(|| {
            loop {
                let wait = {
                    let mut st = WAKE_HOLD.lock().unwrap();
                    match st.until {
                        Some(deadline) => {
                            let now = Instant::now();
                            if now < deadline {
                                Some((deadline - now).min(Duration::from_secs(1)))
                            } else {
                                let a = st.user_activity.take();
                                let d = st.display_sleep.take();
                                let s = st.system_sleep.take();
                                st.until = None;
                                st.worker_running = false;
                                drop(st);
                                for id in [a, d, s].into_iter().flatten() {
                                    unsafe { IOPMAssertionRelease(id) };
                                }
                                None
                            }
                        }
                        None => {
                            let a = st.user_activity.take();
                            let d = st.display_sleep.take();
                            let s = st.system_sleep.take();
                            st.worker_running = false;
                            drop(st);
                            for id in [a, d, s].into_iter().flatten() {
                                unsafe { IOPMAssertionRelease(id) };
                            }
                            None
                        }
                    }
                };
                match wait {
                    Some(d) => std::thread::sleep(d),
                    None => break,
                }
            }
        });
        if let Err(e) = spawned {
            log!("wake-hold thread: {e}");
            let a = st.user_activity.take();
            let d = st.display_sleep.take();
            let s = st.system_sleep.take();
            st.until = None;
            st.worker_running = false;
            drop(st);
            for id in [a, d, s].into_iter().flatten() {
                unsafe { IOPMAssertionRelease(id) };
            }
        }
    }
}

/// Keeps the system and display awake while alive (a session is streaming),
/// regardless of the idle `STAY_AWAKE` mains-power preference.
pub struct DisplayAwakeGuard {
    ids: Vec<IOPMAssertionID>,
}

impl DisplayAwakeGuard {
    pub fn enter() -> Self {
        let mut ids = Vec::new();
        ids.extend(assert("PreventUserIdleDisplaySleep", "remote-control: someone is connected"));
        ids.extend(assert("PreventUserIdleSystemSleep", "remote-control: someone is connected"));
        DisplayAwakeGuard { ids }
    }
}

impl Drop for DisplayAwakeGuard {
    fn drop(&mut self) {
        for id in self.ids.drain(..) {
            unsafe { IOPMAssertionRelease(id) };
        }
    }
}
