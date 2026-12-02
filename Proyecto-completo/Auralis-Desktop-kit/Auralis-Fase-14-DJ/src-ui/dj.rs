//! Auralis DJ: opt-in spoken introductions and local music recommendations.
//! No cloud text generation, external API keys or background audio recording.
//! Suggestions come from the existing Discover feed; speech uses Windows TTS.

use std::sync::mpsc::{self, Receiver};

use crate::audio::{AudioCmd, AudioHandle};
use crate::model::Track;

use super::App;

/// Three completed, actually-heard tracks before a new DJ introduction.
const SONGS_BETWEEN_INTROS: u8 = 3;
const MIN_HEARD_SECONDS: f32 = 25.0;

pub struct Dj {
    pub enabled: bool,
    pub voice: bool,
    pub recommendation: Option<Track>,
    pub message: String,
    last_track_id: Option<String>,
    heard_this_track: bool,
    completed: u8,
    pending_intro: bool,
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
            last_track_id: None,
            heard_this_track: false,
            completed: 0,
            pending_intro: false,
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

    /// Called from the UI tick after local listening history has been updated.
    pub fn tick(&mut self, app: &mut App, ctx: &egui::Context) {
        // Return to music only if this DJ introduction paused this same song.
        let result = self.speech_done.as_ref().and_then(|rx| rx.try_recv().ok());
        if let Some(result) = result {
            self.speech_done = None;
            if self.resume_when_done
                && self.resume_track.as_deref() == app.playing_id()
                && !app.playing()
                && !app.jam.active()
            {
                app.audio.send(AudioCmd::Resume);
            }
            self.resume_track = None;
            self.resume_when_done = false;
            if let Err(err) = result {
                app.toast(format!("Auralis DJ: {err}. Se muestra la recomendación en texto."));
            }
        }

        let current = app.playing_id().map(str::to_owned);
        if current != self.last_track_id {
            if self.heard_this_track && current.is_some() {
                self.completed = self.completed.saturating_add(1);
            }
            self.last_track_id = current;
            self.heard_this_track = false;
            if self.enabled && self.completed >= SONGS_BETWEEN_INTROS {
                self.completed = 0;
                self.pending_intro = true;
            }
        }

        let position = app.audio.status.position().as_secs_f32();
        if app.playing() && position >= MIN_HEARD_SECONDS {
            self.heard_this_track = true;
        }

        if !self.enabled {
            self.pending_intro = false;
            self.completed = 0;
            return;
        }

        if self.pending_intro
            && app.playing()
            && position >= 1.0
            && position <= 20.0
            && !app.mixing()
            && !app.jam.active()
            && self.speech_done.is_none()
        {
            self.pending_intro = false;
            let Some(track) = app.playing_track().cloned() else { return };
            let recommended = recommend(app);
            let script = narration(&track, recommended.as_ref());
            self.recommendation = recommended;
            self.message = script.clone();
            app.toast("Auralis DJ · nueva recomendación disponible en Ajustes");
            if self.voice {
                self.speak(&app.audio, track.id.clone(), script, app.playing(), ctx.clone());
            }
        }
        if self.pending_intro && position > 20.0 {
            self.pending_intro = false; // Do not interrupt in the middle of a song.
        }
    }

    /// A user request to play/pause takes priority over the DJ's automatic resume.
    pub fn cancel_auto_resume(&mut self) {
        self.resume_when_done = false;
    }

    pub fn speak(&mut self, audio: &AudioHandle, track_id: String, script: String, playing: bool, ctx: egui::Context) {
        if self.speech_done.is_some() {
            return; // Never speak two DJ messages simultaneously.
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

/// Reuse actual Discover recommendations, never fabricate a song or artist.
pub fn recommend(app: &App) -> Option<Track> {
    let current = app.playing_id();
    let in_queue = |t: &Track| app.queue.tracks.iter().any(|q| q.id == t.id);
    let already_heard = |t: &Track| app.taste.entries.iter().any(|h| h.track.id == t.id);
    let good = |t: &&Track| Some(t.id.as_str()) != current && !in_queue(t) && !already_heard(t);
    app.explore.as_ref()
        .and_then(|e| e.for_you.iter().chain(e.fresh_tracks.iter()).find(good).cloned())
        .or_else(|| app.queue.upcoming().cloned())
}

/// No claim about genre, mood or history unless those facts actually came from the player.
pub fn narration(track: &Track, recommended: Option<&Track>) -> String {
    let artist = track.artist_line();
    let artist = if artist.trim().is_empty() { "tu selección" } else { artist.as_str() };
    match recommended {
        Some(next) => {
            let next_artist = next.artist_line();
            if next_artist.trim().is_empty() {
                format!("Soy Auralis DJ. Estás escuchando {} de {}. Te propongo seguir con {}. ¡Disfruta la música!", track.title, artist, next.title)
            } else {
                format!("Soy Auralis DJ. Estás escuchando {} de {}. Te recomiendo {} de {}. Puedes añadirla a tu cola desde Ajustes. ¡Seguimos!", track.title, artist, next.title, next_artist)
            }
        }
        None => format!("Soy Auralis DJ. Ahora suena {} de {}. En Descubrir encontrarás más canciones relacionadas con lo que escuchas. ¡Seguimos!", track.title, artist),
    }
}

#[cfg(windows)]
fn local_speech(text: &str) -> Result<(), String> {
    use std::io::Write;
    use std::os::windows::process::CommandExt;
    use std::process::{Command, Stdio};
    const CREATE_NO_WINDOW: u32 = 0x0800_0000;
    // The command is constant. Song titles go ONLY via stdin, never into PowerShell code.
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
  $text = [Console]::In.ReadToEnd()
  if ($text.Length -gt 0) { $s.Speak($text) }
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
        let details = details.lines().find(|x| !x.trim().is_empty()).unwrap_or("voz de Windows no disponible");
        Err(details.chars().take(110).collect())
    }
}

#[cfg(not(windows))]
fn local_speech(_: &str) -> Result<(), String> {
    Err("esta versión del DJ con voz requiere Windows".into())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::model::Link;

    fn song(id: &str, name: &str, artist: &str) -> Track {
        Track { id: id.into(), title: name.into(), artists: vec![Link { name: artist.into(), id: None }], album: None,
            duration: Some(220), thumbs: vec![], track_nr: None, plays: None, music_video: false }
    }

    #[test]
    fn voice_script_only_uses_real_song_metadata() {
        let first = song("1", "Primera", "Artista A");
        let next = song("2", "Segunda", "Artista B");
        let s = narration(&first, Some(&next));
        assert!(s.contains("Primera") && s.contains("Segunda"));
        assert!(s.contains("Artista A") && s.contains("Artista B"));
    }

    #[test]
    fn dj_starts_disabled_and_speech_opt_in() {
        let dj = Dj::default();
        assert!(!dj.enabled);
        assert!(dj.voice);
        assert_eq!(SONGS_BETWEEN_INTROS, 3);
    }
}
