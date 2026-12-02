//! Auralis Video Experience: official YouTube embed in an isolated webview process.
//! This process never reads the main app's Google cookies or handles audio streams.
//!
//! Video is opt-in and non-autoplay. The parent pauses its own audio before launch.

use std::process::{Child, Command, Stdio};
use std::sync::Mutex;

use tao::event::{Event, WindowEvent};
use tao::event_loop::{ControlFlow, EventLoopBuilder};
use tao::platform::run_return::EventLoopExtRunReturn;
use tao::window::WindowBuilder;
use wry::WebViewBuilder;

use crate::login::BuildIn;

pub const FLAG: &str = "--auralis-video";
static VIDEO: Mutex<Option<Child>> = Mutex::new(None);

pub fn valid_id(id: &str) -> bool {
    id.len() == 11 && id.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
}

/// Spawn at most one video window. No app data, credentials or auth are passed.
pub fn launch(id: &str) -> Result<(), String> {
    if !valid_id(id) {
        return Err("Este elemento no tiene un identificador de video válido".into());
    }
    let mut guard = VIDEO.lock().map_err(|_| "El video está ocupado")?;
    if let Some(child) = guard.as_mut() {
        if child.try_wait().map_err(|e| e.to_string())?.is_none() {
            return Err("Ya hay una ventana de video abierta. Ciérrala antes de abrir otra".into());
        }
    }
    *guard = None;
    let exe = std::env::current_exe().map_err(|e| e.to_string())?;
    let child = Command::new(exe)
        .arg(FLAG).arg(id)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn().map_err(|e| e.to_string())?;
    *guard = Some(child);
    Ok(())
}

/// Close the separate video when its tab closes or when Auralis exits.
pub fn stop() {
    if let Ok(mut guard) = VIDEO.lock() {
        if let Some(mut child) = guard.take() {
            if matches!(child.try_wait(), Ok(None)) {
                let _ = child.kill();
            }
            let _ = child.wait();
        }
    }
}

/// The subprocess bypasses the main app's single-instance mutex and audio engine.
pub fn child_main(id: &str) {
    if !valid_id(id) { return; }
    let _ = run(id);
}

fn run(id: &str) -> anyhow::Result<()> {
    let mut event_loop = EventLoopBuilder::<()>::with_user_event().build();
    let window = WindowBuilder::new()
        .with_title("Auralis — Video")
        .with_inner_size(tao::dpi::LogicalSize::new(980.0, 610.0))
        .with_min_inner_size(tao::dpi::LogicalSize::new(480.0, 310.0))
        .build(&event_loop)?;
    // The official YouTube iframe remains visible, unmodified, and controlled by the user.
    // Explicit autoplay=0 avoids surprising overlapping audio on first load.
    let url = format!("https://www.youtube.com/embed/{id}?autoplay=0&playsinline=1");
    let _webview = WebViewBuilder::new().with_url(&url).build_in(&window)?;
    event_loop.run_return(|event, _, flow| {
        *flow = ControlFlow::Wait;
        if let Event::WindowEvent { event: WindowEvent::CloseRequested, .. } = event {
            *flow = ControlFlow::Exit;
        }
    });
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::valid_id;
    #[test]
    fn only_youtube_video_ids() {
        assert!(valid_id("M7lc1UVf-VE"));
        assert!(!valid_id("https://x.y/"));
        assert!(!valid_id("bad?param=1"));
        assert!(!valid_id(""));
    }
}
