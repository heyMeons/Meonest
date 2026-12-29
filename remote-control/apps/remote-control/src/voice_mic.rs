//! Stub voice microphone uplink on platforms without virtual loopback routing yet.

use std::sync::Arc;

use iroh::endpoint::RecvStream;

pub struct VoiceMicHost;

impl VoiceMicHost {
    pub fn new() -> Arc<Self> {
        Arc::new(Self)
    }
}

pub fn is_supported() -> bool {
    false
}

pub async fn handle_incoming_stream(mut recv: RecvStream, _host: Option<Arc<VoiceMicHost>>) {
    let _ = recv.stop(0u32.into());
}
