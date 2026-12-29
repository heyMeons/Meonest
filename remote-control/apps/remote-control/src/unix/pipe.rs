//! One request and reply per Unix domain connection.

use std::{
    fs,
    io::{ErrorKind, Read, Write},
    os::unix::{
        fs::{FileTypeExt, MetadataExt, PermissionsExt},
        net::{UnixListener, UnixStream},
    },
    path::{Path, PathBuf},
    time::{Duration, Instant},
};

use anyhow::{Context, Result, anyhow, ensure};

#[cfg_attr(target_os = "linux", path = "../linux/pipe.rs")]
#[cfg_attr(target_os = "macos", path = "../mac/pipe.rs")]
mod platform;

#[cfg(target_os = "linux")]
pub(crate) use platform::runtime_dir;

#[derive(Clone, Copy, PartialEq, Eq)]
#[allow(dead_code)]
pub enum Access {
    Admins,
    SessionUser,
    Owner,
}

const MAX_REQ_BYTES: usize = 4 * 1024 * 1024;

fn socket_path(name: &str) -> Result<PathBuf> {
    let base = name.rsplit(['\\', '/']).next().unwrap_or_default();
    ensure!(!base.is_empty(), "missing IPC socket name");
    platform::socket_path(base)
}

fn bind(path: &Path) -> Result<UnixListener> {
    // Never unlink a regular file, a symlink, another user's socket, or a
    // live/busy listener. Only a refused connection indicates stale state.
    if let Ok(meta) = fs::symlink_metadata(path) {
        ensure!(meta.file_type().is_socket() && meta.uid() == unsafe { libc::geteuid() },
                "unexpected file at {}", path.display());
        if let Err(e) = UnixStream::connect(path)
            && e.kind() == ErrorKind::ConnectionRefused
        {
            let current = fs::symlink_metadata(path)?;
            ensure!((meta.dev(), meta.ino()) == (current.dev(), current.ino()), "IPC socket changed");
            fs::remove_file(path)?;
        }
    }
    let listener = UnixListener::bind(path).with_context(|| format!("bind {}", path.display()))?;
    fs::set_permissions(path, fs::Permissions::from_mode(0o600))?;
    Ok(listener)
}

/// A Unix node owns its bound socket across startup and handoff (`prepare-update`).
/// Uses a wakeup pipe + `poll()` so dropping `Listener` unlinks the `.sock` file and
/// wakes `accept` immediately on both macOS (where `shutdown()` on a listening
/// `AF_UNIX` socket returns `ENOTCONN`) and Linux without deadlocking `join()`.
#[cfg(any(target_os = "linux", target_os = "macos"))]
pub(crate) struct Listener {
    socket: UnixListener,
    path: PathBuf,
    identity: (u64, u64),
    wake_r: libc::c_int,
    wake_w: Option<libc::c_int>,
    worker: Option<std::thread::JoinHandle<()>>,
}

#[cfg(any(target_os = "linux", target_os = "macos"))]
fn make_wake_pipe() -> Result<(libc::c_int, libc::c_int)> {
    let mut fds = [0i32; 2];
    if unsafe { libc::pipe(fds.as_mut_ptr()) } != 0 {
        return Err(std::io::Error::last_os_error()).context("create IPC wake pipe");
    }
    for &fd in &fds {
        unsafe {
            let fl = libc::fcntl(fd, libc::F_GETFL);
            if fl >= 0 {
                let _ = libc::fcntl(fd, libc::F_SETFL, fl | libc::O_NONBLOCK);
            }
            let fdfl = libc::fcntl(fd, libc::F_GETFD);
            if fdfl >= 0 {
                let _ = libc::fcntl(fd, libc::F_SETFD, fdfl | libc::FD_CLOEXEC);
            }
        }
    }
    Ok((fds[0], fds[1]))
}

#[cfg(any(target_os = "linux", target_os = "macos"))]
impl Listener {
    pub(crate) fn bind(path: PathBuf) -> Result<Self> {
        let socket = bind(&path)?;
        let meta = fs::symlink_metadata(&path)?;
        ensure!(meta.file_type().is_socket() && meta.uid() == unsafe { libc::geteuid() }, "IPC socket changed");
        let (wake_r, wake_w) = make_wake_pipe()?;
        Ok(Self {
            socket,
            path,
            identity: (meta.dev(), meta.ino()),
            wake_r,
            wake_w: Some(wake_w),
            worker: None,
        })
    }

    pub(crate) fn serve(&mut self, handler: impl Fn(&str) -> String + Send + Sync + 'static) -> Result<()> {
        ensure!(self.worker.is_none(), "IPC listener already running");
        let socket = self.socket.try_clone()?;
        socket.set_nonblocking(true)?;
        let wake_r = self.wake_r;
        self.worker = Some(std::thread::Builder::new().name("node-pipe".into()).spawn(move || {
            serve_connections_woken(socket, wake_r, handler);
        }).context("start IPC listener")?);
        Ok(())
    }
}

#[cfg(any(target_os = "linux", target_os = "macos"))]
impl Drop for Listener {
    fn drop(&mut self) {
        if let Ok(meta) = fs::symlink_metadata(&self.path)
            && meta.file_type().is_socket()
            && (meta.dev(), meta.ino()) == self.identity
            && meta.uid() == unsafe { libc::geteuid() }
        {
            let _ = fs::remove_file(&self.path);
        }
        if let Some(wake_w) = self.wake_w.take() {
            unsafe {
                let b = [1u8];
                let _ = libc::write(wake_w, b.as_ptr().cast(), 1);
                let _ = libc::close(wake_w);
            }
        }
        if let Some(worker) = self.worker.take()
            && worker.thread().id() != std::thread::current().id()
        {
            let _ = worker.join();
        }
        if self.wake_r >= 0 {
            unsafe {
                let _ = libc::close(self.wake_r);
            }
            self.wake_r = -1;
        }
    }
}

#[cfg(any(target_os = "linux", target_os = "macos"))]
pub(crate) fn listen(name: &str) -> Result<Listener> {
    Listener::bind(socket_path(name)?)
}


/// The desktop entry point already starts its own thread.
#[cfg(target_os = "macos")]
pub fn serve(name: &str, _access: Access, handler: impl Fn(&str) -> String + Send + Sync + 'static) -> Result<()> {
    serve_connections(bind(&socket_path(name)?)?, handler);
    Ok(())
}

#[cfg(any(target_os = "linux", target_os = "macos"))]
fn serve_connections_woken(
    listener: UnixListener,
    wake_r: libc::c_int,
    handler: impl Fn(&str) -> String + Send + Sync + 'static,
) {
    use std::os::fd::AsRawFd;
    let handler = std::sync::Arc::new(handler);
    let listen_fd = listener.as_raw_fd();
    loop {
        let mut pfds = [
            libc::pollfd { fd: listen_fd, events: libc::POLLIN, revents: 0 },
            libc::pollfd { fd: wake_r, events: libc::POLLIN, revents: 0 },
        ];
        let rc = unsafe { libc::poll(pfds.as_mut_ptr(), 2, -1) };
        if rc < 0 {
            if std::io::Error::last_os_error().kind() == ErrorKind::Interrupted {
                continue;
            }
            break;
        }
        if pfds[1].revents != 0 {
            break;
        }
        if pfds[0].revents == 0 {
            continue;
        }
        loop {
            match listener.accept() {
                Ok((s, _)) => {
                    let _ = s.set_nonblocking(false);
                    spawn_pipe_client(s, handler.clone());
                }
                Err(e) if e.kind() == ErrorKind::WouldBlock => break,
                Err(e) if e.kind() == ErrorKind::InvalidInput => return,
                Err(_) => break,
            }
        }
    }
}

fn spawn_pipe_client(mut s: UnixStream, handler: std::sync::Arc<dyn Fn(&str) -> String + Send + Sync>) {
    #[cfg(target_os = "linux")]
    if platform::verify_peer(&s).is_err() {
        return;
    }
    let _ = std::thread::Builder::new().name("pipe-client".into()).spawn(move || {
        let _ = s.set_read_timeout(Some(Duration::from_secs(30)));
        let mut req = Vec::new();
        let mut buf = [0u8; 64 * 1024];
        // The client half-closes after its request.
        loop {
            match s.read(&mut buf) {
                Ok(0) => break,
                Ok(n) => {
                    req.extend_from_slice(&buf[..n]);
                    if req.len() > MAX_REQ_BYTES {
                        return;
                    }
                }
                Err(_) => return,
            }
        }
        if req.is_empty() {
            return;
        }
        let resp = handler(String::from_utf8_lossy(&req).trim());
        let _ = s.write_all(resp.as_bytes());
        let _ = s.flush();
    });
}

#[cfg(target_os = "macos")]
fn serve_connections(listener: UnixListener, handler: impl Fn(&str) -> String + Send + Sync + 'static) {
    let handler: std::sync::Arc<dyn Fn(&str) -> String + Send + Sync> = std::sync::Arc::new(handler);
    for conn in listener.incoming() {
        if let Ok(s) = conn {
            spawn_pipe_client(s, handler.clone());
        }
    }
}

/// Sends one request and returns the reply. Waits up to `wait` for the server.
pub fn call(name: &str, msg: &str, wait: Duration) -> Result<String> {
    let path = socket_path(name)?;
    let until = Instant::now() + wait;
    let mut s = loop {
        match UnixStream::connect(&path) {
            Ok(s) => break s,
            Err(e)
                if matches!(e.kind(), std::io::ErrorKind::WouldBlock | std::io::ErrorKind::Interrupted)
                    && Instant::now() < until =>
            {
                std::thread::sleep(Duration::from_millis(10));
            }
            Err(e) => return Err(anyhow!("{name}: {e}")),
        }
    };
    #[cfg(target_os = "linux")]
    platform::verify_peer(&s)?;
    s.write_all(msg.as_bytes())?;
    s.shutdown(std::net::Shutdown::Write)?;
    let mut out = Vec::new();
    s.read_to_end(&mut out)?;
    if out.is_empty() {
        return Err(anyhow!("{name}: empty reply (connection closed)"));
    }
    Ok(String::from_utf8_lossy(&out).into_owned())
}
#[cfg(all(test, any(target_os = "linux", target_os = "macos")))]
#[test]
fn closing_listener_from_client_still_delivers_reply() -> Result<()> {
    use std::sync::{Arc, Mutex};
    let dir = std::env::temp_dir().join(format!("rc-ipc-callback-{}", std::process::id()));
    fs::create_dir(&dir)?;
    let path = dir.join("callback.sock");
    let owner = Arc::new(Mutex::new(Some(Listener::bind(path.clone())?)));
    let weak = Arc::downgrade(&owner);
    owner.lock().unwrap().as_mut().unwrap().serve(move |_| {
        weak.upgrade().unwrap().lock().unwrap().take();
        "ok\n".into()
    })?;
    let mut client = UnixStream::connect(&path)?;
    client.set_read_timeout(Some(Duration::from_secs(2)))?;
    client.write_all(b"close")?;
    client.shutdown(std::net::Shutdown::Write)?;
    let mut reply = String::new();
    client.read_to_string(&mut reply)?;
    assert_eq!(reply, "ok\n");
    assert!(!path.exists());
    fs::remove_dir(dir)?;
    Ok(())
}
