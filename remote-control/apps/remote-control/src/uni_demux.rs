//! Unidirectional QUIC stream demultiplexer for clipboard transfers and lossless audio.

use std::{
    sync::{Arc, Weak},
    time::Duration,
};

use bytes::Bytes;
use iroh::endpoint::Connection;
use tokio::{sync::mpsc, task::JoinSet};

use crate::{
    clipsync::ClipSync,
    log,
    proto::{STREAM_AUDIO, STREAM_CLIPBOARD, STREAM_VOICE_MIC},
    voice_mic::VoiceMicHost,
};

const HEADER_READ_TIMEOUT: Duration = Duration::from_secs(5);

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) enum StreamKind {
    Clipboard,
    Audio,
    VoiceMic,
    Unknown(u8),
}

pub(crate) fn classify_stream(tag: u8) -> StreamKind {
    match tag {
        STREAM_CLIPBOARD => StreamKind::Clipboard,
        STREAM_AUDIO => StreamKind::Audio,
        STREAM_VOICE_MIC => StreamKind::VoiceMic,
        other => StreamKind::Unknown(other),
    }
}

/// Accepts incoming unidirectional streams on `conn`, dispatching clipboard
/// transfers to `clip` (when alive), lossless audio frames to `audio_tx`,
/// and mobile push-to-talk voice streams to `voice_mic`.
///
/// Child stream tasks live in a [`JoinSet`] so aborting `accept_uni_loop` (on
/// session teardown or viewer route switch) cleanly aborts all child streams.
pub async fn accept_uni_loop(
    conn: Connection,
    clip: Option<Weak<ClipSync>>,
    audio_tx: Option<mpsc::UnboundedSender<Bytes>>,
    voice_mic: Option<Arc<VoiceMicHost>>,
) {
    let mut tasks = JoinSet::new();
    loop {
        let mut recv = tokio::select! {
            _ = conn.closed() => break,
            Some(_) = tasks.join_next(), if !tasks.is_empty() => continue,
            r = conn.accept_uni() => match r {
                Ok(r) => r,
                Err(_) => break,
            },
        };
        let (clip, conn, audio_tx, voice_mic) =
            (clip.clone(), conn.clone(), audio_tx.clone(), voice_mic.clone());
        tasks.spawn(async move {
            let mut kind = [0u8; 1];
            match tokio::time::timeout(HEADER_READ_TIMEOUT, recv.read_exact(&mut kind)).await {
                Ok(Ok(())) => {}
                Ok(Err(_)) => return,
                Err(_) => {
                    let _ = recv.stop(0u32.into());
                    return;
                }
            }
            match classify_stream(kind[0]) {
                StreamKind::Clipboard => {
                    crate::clipsync::handle_incoming_stream(recv, clip, conn).await;
                }
                StreamKind::Audio => {
                    if let Some(tx) = audio_tx {
                        crate::audio::wasapi::recv_lossless_stream(recv, tx).await;
                    } else {
                        let _ = recv.stop(0u32.into());
                    }
                }
                StreamKind::VoiceMic => {
                    crate::voice_mic::handle_incoming_stream(recv, voice_mic).await;
                }
                StreamKind::Unknown(other) => {
                    let _ = recv.stop(0u32.into());
                    log!("uni stream: unknown kind {other}");
                }
            }
        });
    }
    tasks.abort_all();
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn classifies_stream_kinds() {
        assert_eq!(classify_stream(STREAM_CLIPBOARD), StreamKind::Clipboard);
        assert_eq!(classify_stream(STREAM_AUDIO), StreamKind::Audio);
        assert_eq!(classify_stream(STREAM_VOICE_MIC), StreamKind::VoiceMic);
        assert_eq!(classify_stream(0xFF), StreamKind::Unknown(0xFF));
    }
}
