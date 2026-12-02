//! Auralis DJ, opt-in local voice and real Discover recommendations.
//! Speaks automatically after three different listening sessions of at least
//! 25 seconds each, when the next track starts. No microphone or cloud TTS.

use std::sync::mpsc::{self, Receiver};

use crate::audio::{AudioCmd, AudioHandle};
use crate::backend::Req;
use crate::model::Track;
use super::App;

const BETWEEN_INTROS: u8 = 3;
const REQUIRED_LISTENING: f64 = 25.0;

pub struct Dj {
    pub enabled: bool,
    pub voice: bool,
    pub recommendation: Option<Track>,
    pub message: String,
    last_track: Option<String>,
    last_wall: Option<f64>,
    heard_secs: f64,
    counted_this_track: bool,
    qualified: u8,
    pending_intro: bool,
    intro_for: Option<String>,
    intro_at: f64,
    discover_requested: bool,
    speech_done: Option<Receiver<Result<(), String>>>,
    resume_track: Option<String>,
    resume_when_done: bool,
}

impl Default for Dj {
    fn default() -> Self {
        Self {
            enabled: false,
            voice: true,
            recommendation: None,
            message: String::new(),
            last_track: None,
            last_wall: None,
            heard_secs: 0.0,
            counted_this_track: false,
            qualified: 0,
            pending_intro: false,
            intro_for: None,
            intro_at: 0.0,
            discover_requested: false,
            speech_done: None,
            resume_track: None,
            resume_when_done: false,
        }
    }
}

impl Dj {
    pub fn load(get: &impl Fn(&str) -> Option<String>) -> Self {
        Self {
            enabled: get("auralis_dj_enabled").as_deref() == Some("1"),
            voice: get("auralis_dj_voice").as_deref() != Some("0"),
            ..Self::default()
        }
    }

    /// Status displayed in Settings, so there is no mystery about when the DJ speaks.
    pub fn progress(&self) -> String {
        if !self.enabled {
            return "DJ desactivado".into();
        }
        if self.pending_intro {
            return "3/3 escuchadas. El DJ hablara al comenzar la proxima cancion.".into();
        }
        let extra = if !self.counted_this_track && self.last_track.is_some() {
            format!(" | Cancion actual: {:.0} de 25 segundos reales", self.heard_secs.min(REQUIRED_LISTENING))
        } else {
            String::new()
        };
        format!("Progreso: {} de 3 canciones escuchadas{}", self.qualified, extra)
    }

    /// Called from the existing app tick, even when its window is in the system tray.
    pub fn tick(&mut self, app: &mut App, ctx: &egui::Context) {
        let now = ctx.input(|i| i.time);
        let elapsed = self.last_wall.map_or(0.0, |previous| (now - previous).clamp(0.0, 0.75));
        self.last_wall = Some(now);

        // Finish speaking before beginning another introduction. Resume only the
        // song we paused; explicit user play/pause cancels the automatic resume.
        let result = self.speech_done.as_ref().and_then(|rx| rx.try_recv().ok());
        if let Some(result) = result {
            self.speech_done = None;
            if self.resume_when_done && self.resume_track.as_deref() == app.playing_id()
                && !app.playing() && !app.jam.active()
            {
                app.audio.send(AudioCmd::Resume);
            }
            self.resume_track = None;
            self.resume_when_done = false;
            if let Err(err) = result {
                app.toast(format!("Auralis DJ: {err}. El mensaje sigue disponible en texto."));
            }
        }

        if !self.enabled {
            self.qualified = 0;
            self.pending_intro = false;
            self.intro_for = None;
            self.heard_secs = 0.0;
            self.counted_this_track = false;
            self.last_track = app.playing_id().map(str::to_owned);
            self.discover_requested = false;
            return;
        }

        // Discover already knows how to find relevant, genuine YouTube Music tracks.
        // Request it once from the same backend as the Discover page, even if that
        // page has never been opened this session.
        if app.explore.is_none() && !self.discover_requested {
            self.discover_requested = true;
            app.backend.request(Req::Explore {
                preferred_artists: app.taste.artist_ids(),
                seeds: app.taste.seeds(&app.liked),
                seen: app.taste.seen(),
            });
        }

        let current = app.playing_id().map(str::to_owned);
        if current != self.last_track {
            self.last_track = current.clone();
            self.heard_secs = 0.0;
            self.counted_this_track = false;
            // Only present the DJ on a NEW track, not midway through the third.
            if self.pending_intro && current.is_some() {
                self.intro_for = current.clone();
                self.intro_at = now;
            } else {
                self.intro_for = None;
            }
        }

        // Count real elapsed listening, not the seek-bar position. Skipping to 1:00
        // cannot fake 25 seconds of listening. Do not count DJ speech or buffering.
        if current.is_some() && app.playing() && !app.buffering
            && !app.jam.active() && self.speech_done.is_none()
            && !self.counted_this_track
        {
            self.heard_secs += elapsed;
            if self.heard_secs >= REQUIRED_LISTENING {
                self.counted_this_track = true;
                self.qualified = self.qualified.saturating_add(1);
                if self.qualified >= BETWEEN_INTROS {
                    self.pending_intro = true;
                }
            }
        }

        // Wait until the new song is actually playing rather than announcing while
        // the decoder is still loading. A short delay avoids sudden overlap.
        if self.pending_intro && self.intro_for.as_deref() == current.as_deref()
            && current.is_some() && app.playing() && !app.buffering
            && !app.mixing() && !app.jam.active() && self.speech_done.is_none()
            && now - self.intro_at >= 1.0
        {
            // Do not interrupt a track long after it started (e.g. computer wake).
            // Remain armed for the next new song rather than silently giving up.
            if app.audio.status.position().as_secs_f64() > 25.0 {
                self.intro_for = None;
                return;
            }
            self.pending_intro = false;
            self.intro_for = None;
            self.qualified = 0;
            let Some(track) = app.playing_track().cloned() else { return };
            let pick = recommend(app);
            let words = narration(&track, pick.as_ref());
            self.message = words.clone();
            self.recommendation = pick;
            app.toast("Auralis DJ: presentando cancion y recomendacion");
            if self.voice {
                self.speak(&app.audio, track.id.clone(), words, true, ctx.clone());
            }
        }
    }

    /// Explicit user controls always win over the DJ's automatic resume.
    pub fn cancel_auto_resume(&mut self) {
        self.resume_when_done = false;
    }

    pub fn speak(&mut self, audio: &AudioHandle, track_id: String, script: String, playing: bool, ctx: egui::Context) {
        if self.speech_done.is_some() {
            return;
        }
        if playing {
            audio.send(AudioCmd::Pause);
        }
        self.resume_track = playing.then_some(track_id);
        self.resume_when_done = playing;
        let (tx, rx) = mpsc::channel();
        self.speech_done = Some(rx);
        std::thread::spawn(move || {
            let result = local_speech(&script);
            let _ = tx.send(result);
            ctx.request_repaint();
        });
    }
}

/// No fallback to the user's queue: an already queued song is not a discovery.
pub fn recommend(app: &App) -> Option<Track> {
    let current = app.playing_id();
    let is_new = |t: &&Track| {
        !t.id.is_empty() && Some(t.id.as_str()) != current
            && !app.queue.tracks.iter().any(|q| q.id == t.id)
            && !app.taste.entries.iter().any(|h| h.track.id == t.id)
    };
    app.explore.as_ref().and_then(|feed| {
        feed.for_you.iter().chain(feed.fresh_tracks.iter())
            .find(is_new).cloned()
    })
}

pub fn narration(track: &Track, recommended: Option<&Track>) -> String {
    let artist = track.artist_line();
    let artist = if artist.trim().is_empty() { "tu seleccion" } else { artist.as_str() };
    match recommended {
        Some(next) => {
            let artist2 = next.artist_line();
            if artist2.trim().is_empty() {
                format!("Soy Auralis DJ. Ahora suena {} de {}. Tengo una recomendacion para ti: {}. Puedes agregarla a tu cola desde Ajustes. Seguimos con la musica.", track.title, artist, next.title)
            } else {
                format!("Soy Auralis DJ. Ahora suena {} de {}. Si quieres descubrir algo diferente, prueba {} de {}. Puedes agregarla a tu cola desde Ajustes. Seguimos.", track.title, artist, next.title, artist2)
            }
        }
        None => format!("Soy Auralis DJ. Ahora comienza {} de {}. Todavia estoy buscando una recomendacion nueva entre tus gustos. Disfruta la musica.", track.title, artist),
    }
}

#[cfg(windows)]
fn local_speech(text: &str) -> Result<(), String> {
    use std::io::Write;
    use std::os::windows::process::CommandExt;
    use std::process::{Command, Stdio};
    const CREATE_NO_WINDOW: u32 = 0x0800_0000;
    // Song titles go via UTF-8 stdin, never interpolated into PowerShell code.
    const SCRIPT: &str = r#"
$ErrorActionPreference = 'Stop'
[Console]::InputEncoding = [System.Text.UTF8Encoding]::new($false)
Add-Type -AssemblyName System.Speech
$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
try {
  $spanish = @($s.GetInstalledVoices() | Where-Object { $_.Enabled -and $_.VoiceInfo.Culture.Name.StartsWith('es') })
  if ($spanish.Count -gt 0) { $s.SelectVoice($spanish[0].VoiceInfo.Name) }
  $s.Volume = 80
  $s.Rate = 0
  $message = [Console]::In.ReadToEnd()
  if ($message.Length -gt 0) { $s.Speak($message) }
} finally { $s.Dispose() }
"#;
    let mut child = Command::new("powershell.exe")
        .args(["-NoProfile", "-NonInteractive", "-Command", SCRIPT])
        .creation_flags(CREATE_NO_WINDOW)
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::piped())
        .spawn()
        .map_err(|e| format!("no se pudo iniciar la voz local: {e}"))?;
    if let Some(mut stdin) = child.stdin.take() {
        stdin.write_all(text.as_bytes()).map_err(|e| e.to_string())?;
    }
    let out = child.wait_with_output().map_err(|e| e.to_string())?;
    if out.status.success() {
        Ok(())
    } else {
        let details = String::from_utf8_lossy(&out.stderr);
        Err(details.lines().find(|s| !s.trim().is_empty())
            .unwrap_or("voz de Windows no disponible").chars().take(110).collect())
    }
}

#[cfg(not(windows))]
fn local_speech(_: &str) -> Result<(), String> {
    Err("Auralis DJ con voz requiere Windows".into())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::model::Link;

    fn song(id: &str, title: &str, artist: &str) -> Track {
        Track { id: id.into(), title: title.into(), artists: vec![Link { name: artist.into(), id: None }],
            album: None, duration: Some(215), thumbs: vec![], track_nr: None, plays: None, music_video: false }
    }

    #[test]
    fn narration_uses_only_known_songs() {
        let playing = song("a", "Cancion actual", "Artista 1");
        let other = song("b", "Nueva cancion", "Artista 2");
        let message = narration(&playing, Some(&other));
        assert!(message.contains("Cancion actual") && message.contains("Nueva cancion"));
    }

    #[test]
    fn dj_is_opt_in_and_progress_starts_at_zero() {
        let mut dj = Dj::default();
        assert!(!dj.enabled);
        dj.enabled = true;
        assert!(dj.progress().contains("0 de 3"));
    }
}
