//! Auralis DJ: optional voice commentary and a personalized automatic radio.
//! In a DJ session the app chooses actual Discover tracks, plays them and
//! introduces music in short voice segments. No microphone or cloud TTS.

use std::collections::HashSet;
use std::sync::mpsc::{self, Receiver};

use crate::audio::{AudioCmd, AudioHandle};
use crate::backend::Req;
use crate::model::Track;
use super::App;

// Only track transitions are counted: no seconds-based listening threshold.
// Speak on the first track of a DJ session, then every 7-10 new tracks.
const MIN_INTRO_INTERVAL: u8 = 7;
const MAX_INTRO_INTERVAL: u8 = 10;

fn intro_interval(track_id: &str) -> u8 {
    let seed = track_id.bytes().fold(0u32, |acc, b| acc.wrapping_mul(31).wrapping_add(u32::from(b)));
    MIN_INTRO_INTERVAL + (seed % u32::from(MAX_INTRO_INTERVAL - MIN_INTRO_INTERVAL + 1)) as u8
}

pub struct Dj {
    pub enabled: bool,
    pub voice: bool,
    /// Opt-in personal radio: the DJ chooses and plays the tracks instead of
    /// merely recommending songs for the user to add manually.
    pub session_mode: bool,
    session_start_pending: bool,
    session_tracks: HashSet<String>,
    session_play_count: u32,
    refill_requested: bool,
    last_refill_at: f64,
    pub recommendation: Option<Track>,
    pub message: String,
    last_track: Option<String>,
    /// Internal track transitions only; no timer or 25-second gate.
    songs_since_intro: u8,
    next_intro_after: u8,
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
            enabled: true,
            voice: true,
            session_mode: false,
            session_start_pending: false,
            session_tracks: HashSet::new(),
            session_play_count: 0,
            refill_requested: false,
            last_refill_at: -1000.0,
            recommendation: None,
            message: String::new(),
            last_track: None,
            songs_since_intro: 0,
            next_intro_after: 8,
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
            enabled: get("auralis_dj_enabled").as_deref() != Some("0"),
            voice: get("auralis_dj_voice").as_deref() != Some("0"),
            ..Self::default()
        }
    }

    /// Start a real DJ session. The player switches to a curated queue once
    /// Discover responds with genuine catalog tracks. No fabricated songs.
    pub fn begin_session(&mut self) {
        self.enabled = true;
        self.session_mode = true;
        self.session_start_pending = true;
        self.session_tracks.clear();
        self.session_play_count = 0;
        self.refill_requested = false;
        self.last_refill_at = -1000.0;
        self.songs_since_intro = 0;
        self.next_intro_after = 8;
        self.pending_intro = true;
        self.intro_for = None;
        self.message = "Buscando canciones para tu sesion DJ...".into();
        self.recommendation = None;
    }

    /// End DJ curation without stopping the song currently playing.
    pub fn end_session(&mut self) {
        self.session_mode = false;
        self.session_start_pending = false;
        self.session_tracks.clear();
        self.session_play_count = 0;
        self.refill_requested = false;
        self.pending_intro = false;
        self.intro_for = None;
        self.recommendation = None;
    }

    /// Legacy Settings API: no counters or progress are shown.
    pub fn progress(&self) -> String {
        if !self.enabled { "DJ desactivado".into() }
        else if self.session_start_pending { "Preparando emisora Auralis DJ".into() }
        else if self.session_mode { "Modo DJ activo".into() }
        else { "Auralis DJ activo".into() }
    }

    /// Called from the existing app tick, even when its window is in the system tray.
    pub fn tick(&mut self, app: &mut App, ctx: &egui::Context) {
        let now = ctx.input(|i| i.time);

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
            self.end_session();
            self.songs_since_intro = 0;
            self.pending_intro = false;
            self.intro_for = None;
            self.last_track = app.playing_id().map(str::to_owned);
            self.discover_requested = false;
            return;
        }

        // Discover already knows how to find relevant, genuine YouTube Music tracks.
        // Request it once from the same backend as the Discover page, even if that
        // page has never been opened this session.
        if app.explore.is_none() && !self.discover_requested {
            self.request_discover(app);
        }

        // A DJ session begins with a real queue, drawn from Discover rather than
        // the old manual playlist. Wait for the backend if its feed is still loading.
        if self.session_mode && self.session_start_pending && app.explore.is_some() && self.speech_done.is_none() {
            let mut excluded = HashSet::new();
            if let Some(id) = app.current_id() { excluded.insert(id.to_owned()); }
            let tracks = session_candidates(app, &excluded, 15);
            if tracks.is_empty() {
                self.end_session();
                self.message = "Aun no hay canciones disponibles para una sesion DJ. Escucha algunos temas e intenta de nuevo.".into();
                app.toast("Auralis DJ: aun no hay canciones disponibles");
            } else {
                self.session_tracks = tracks.iter().map(|t| t.id.clone()).collect();
                self.session_start_pending = false;
                self.session_play_count = 0;
                self.last_track = None;
                self.pending_intro = true;
                self.songs_since_intro = 0;
                self.next_intro_after = 8;
                self.message = "Sesion DJ iniciada: canciones elegidas automaticamente.".into();
                app.play_list(tracks, 0);
                app.toast("Auralis DJ: reproduciendo tu seleccion");
            }
        }

        // Refill the curated queue before its last two tracks. A fresh Discover
        // result is requested at most once per minute; backend radio still handles
        // the normal autoplay path if no new catalog tracks are returned.
        if self.session_mode && !self.session_start_pending {
            if self.refill_requested && app.explore.is_some() {
                let mut excluded = self.session_tracks.clone();
                excluded.extend(app.queue.tracks.iter().map(|t| t.id.clone()));
                let tracks = session_candidates(app, &excluded, 12);
                if !tracks.is_empty() {
                    self.session_tracks.extend(tracks.iter().map(|t| t.id.clone()));
                    let seed = app.current_id().unwrap_or_default().to_owned();
                    app.queue.add_radio(&seed, tracks);
                    app.prefetch_next();
                }
                self.refill_requested = false;
            }
            if !self.refill_requested && now - self.last_refill_at >= 60.0
                && app.queue.index.is_some_and(|i| app.queue.tracks.len().saturating_sub(i + 1) <= 2)
            {
                self.last_refill_at = now;
                self.refill_requested = true;
                self.discover_requested = false;
                app.explore = None;
                // The existing backend supplies real, artist-related tracks.
                self.request_discover(app);
            }
        }

        // Count a track once when it actually starts playing. Do NOT require
        // 25 seconds or show progress. A manual skip counts as a track change.
        // Video/song pairing may have different IDs, so DJ sessions use queue IDs.
        let current = if self.session_mode {
            app.current_id().map(str::to_owned)
        } else {
            app.playing_id().map(str::to_owned)
        };
        if current != self.last_track && current.is_some() && app.playing() && !app.buffering {
            let previous = self.last_track.replace(current.clone().unwrap());
            if self.session_mode && !self.session_start_pending {
                if app.current_id().is_some_and(|id| self.session_tracks.contains(id)) {
                    self.session_play_count = self.session_play_count.saturating_add(1);
                    if self.session_play_count == 1 {
                        self.pending_intro = true;
                    } else {
                        self.songs_since_intro = self.songs_since_intro.saturating_add(1);
                    }
                } else {
                    // Do not override a manually chosen song outside this radio.
                    self.end_session();
                }
            } else if previous.is_some() {
                self.songs_since_intro = self.songs_since_intro.saturating_add(1);
            }
            if self.songs_since_intro >= self.next_intro_after {
                self.pending_intro = true;
            }
            if self.pending_intro {
                self.intro_for = current.clone();
                self.intro_at = now;
            } else {
                self.intro_for = None;
            }
        }
        if current.is_none() {
            self.last_track = None;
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
            self.songs_since_intro = 0;
            self.next_intro_after = intro_interval(current.as_deref().unwrap_or_default());
            let Some(track) = app.playing_track().cloned() else { return };
            let (pick, words) = if self.session_mode {
                (None, session_narration(&track, app.queue.upcoming(), self.session_play_count))
            } else {
                let pick = recommend(app);
                let words = narration(&track, pick.as_ref());
                (pick, words)
            };
            self.message = words.clone();
            self.recommendation = pick;
            app.toast(if self.session_mode { "Auralis DJ: presentando tu sesion" }
                else { "Auralis DJ: presentando cancion y recomendacion" });
            if self.voice {
                self.speak(&app.audio, track.id.clone(), words, true, ctx.clone());
            }
        }
    }

    fn request_discover(&mut self, app: &App) {
        self.discover_requested = true;
        app.backend.request(Req::Explore {
            preferred_artists: app.taste.artist_ids(),
            seeds: app.taste.seeds(&app.liked),
            seen: app.taste.seen(),
        });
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

/// Builds an actual playlist from the catalog returned by Auralis Discover.
/// Priority: personalized songs, then new discoveries and occasional hits.
/// Repeats and items already in the DJ session are excluded.
fn session_candidates(app: &App, excluded: &HashSet<String>, limit: usize) -> Vec<Track> {
    fn push(selected: &mut Vec<Track>, seen: &mut HashSet<String>, track: &Track, limit: usize) {
        if selected.len() < limit && !track.id.is_empty() && seen.insert(track.id.clone()) {
            selected.push(track.clone());
        }
    }
    let mut seen = excluded.clone();
    let mut selected = Vec::new();
    if let Some(feed) = &app.explore {
        let streams: [&[Track]; 3] = [&feed.for_you, &feed.fresh_tracks, &feed.top];
        let length = streams.iter().map(|s| s.len()).max().unwrap_or(0);
        for i in 0..length {
            for (source, songs) in streams.iter().enumerate() {
                if source == 2 && i % 2 != 0 { continue; }
                if let Some(t) = songs.get(i) { push(&mut selected, &mut seen, t, limit); }
            }
            if selected.len() >= limit { break; }
        }
    }
    // When Discover has little data, fall back to songs actually heard, not
    // invented suggestions. This also makes a new account usable sooner.
    for h in &app.taste.entries {
        if selected.len() >= limit { break; }
        push(&mut selected, &mut seen, &h.track, limit);
    }
    selected
}

/// Comment on the songs the DJ actually queued, never ask to add them manually.
pub fn session_narration(track: &Track, following: Option<&Track>, number: u32) -> String {
    let artist = track.artist_line();
    let artist = if artist.trim().is_empty() { "un artista de tu seleccion" } else { artist.as_str() };
    if number <= 1 {
        return format!("Hola, soy Auralis DJ. Ya prepare una seleccion para ti. Comenzamos con {} de {}. Vamos con la musica.", track.title, artist);
    }
    match following {
        Some(next) => format!("Seguimos con otra tanda de musica. Ahora voy a poner {} de {}. Despues viene {}. Disfruta esta seleccion.", track.title, artist, next.title),
        None => format!("Seguimos con tu sesion de Auralis DJ. Ahora va {} de {}. Vamos a escucharla.", track.title, artist),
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
    let exe = std::env::current_exe().map_err(|e| e.to_string())?;
    let dir = exe.parent().ok_or("No se encontro la carpeta de Auralis")?.join("voice");
    let engine = dir.join("piper.exe");
    let model = dir.join("es_AR-daniela-high.onnx");
    let config = dir.join("es_AR-daniela-high.onnx.json");
    if !engine.is_file() || !model.is_file() || !config.is_file() {
        return Err("Falta el paquete de voz de Auralis DJ. Reinstala con la Fase 16".into());
    }
    let wav = std::env::temp_dir().join(format!(
        "auralis-dj-{}-{}.wav",
        std::process::id(),
        std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH)
            .map_err(|e| e.to_string())?.as_nanos()
    ));
    let result = (|| -> Result<(), String> {
        // Dynamic titles are written to stdin; never inserted into a shell command.
        let mut child = Command::new(&engine)
            .args(["--model", model.to_str().ok_or("Ruta de modelo invalida")?,
                   "--output_file", wav.to_str().ok_or("Ruta temporal invalida")?])
            .current_dir(&dir)
            .creation_flags(CREATE_NO_WINDOW)
            .stdin(Stdio::piped())
            .stdout(Stdio::null())
            .stderr(Stdio::piped())
            .spawn().map_err(|e| format!("No se pudo iniciar la voz Piper: {e}"))?;
        if let Some(mut stdin) = child.stdin.take() {
            stdin.write_all(text.as_bytes()).map_err(|e| e.to_string())?;
        }
        let out = child.wait_with_output().map_err(|e| e.to_string())?;
        if !out.status.success() || !wav.is_file() {
            let details = String::from_utf8_lossy(&out.stderr);
            return Err(format!("Piper no genero audio: {}", details.chars().take(160).collect::<String>()));
        }
        // SoundPlayer plays the generated WAV only; Windows does NOT synthesize speech.
        // Environment variable avoids shell interpolation of file paths and titles.
        let play = Command::new("powershell.exe")
            .args(["-NoProfile", "-NonInteractive", "-Command",
                "$ErrorActionPreference='Stop';  $p=[System.Media.SoundPlayer]::new($env:AURALIS_DJ_WAV); $p.PlaySync(); $p.Dispose()"])
            .env("AURALIS_DJ_WAV", &wav)
            .creation_flags(CREATE_NO_WINDOW)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::piped())
            .output().map_err(|e| format!("No se pudo reproducir la voz: {e}"))?;
        if !play.status.success() {
            return Err(format!("No se pudo oir la voz: {}", String::from_utf8_lossy(&play.stderr)
                .chars().take(140).collect::<String>()));
        }
        Ok(())
    })();
    let _ = std::fs::remove_file(wav);
    result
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
    fn dj_session_starts_in_preparing_state() {
        let mut dj = Dj::default();
        dj.begin_session();
        assert!(dj.enabled && dj.session_mode && dj.session_start_pending);
        assert!(dj.progress().contains("Preparando"));
        dj.end_session();
        assert!(!dj.session_mode && !dj.session_start_pending);
    }

    #[test]
    fn session_comments_on_the_track_it_will_play() {
        let a = song("a", "Tema A", "Artista A");
        let b = song("b", "Tema B", "Artista B");
        let words = session_narration(&a, Some(&b), 4);
        assert!(words.contains("Tema A") && words.contains("Tema B"));
        assert!(!words.contains("agregar"));
    }

    #[test]
    fn voice_is_on_by_default_and_intervals_are_7_to_10() {
        let dj = Dj::default();
        assert!(dj.enabled && dj.voice);
        assert!(dj.progress().contains("activo"));
        for id in ["uno", "dos", "tres", "cuatro", "cinco"] {
            assert!((7..=10).contains(&intro_interval(id)));
        }
    }
}
