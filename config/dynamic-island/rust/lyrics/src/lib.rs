use std::path::PathBuf;

use clap::Parser;

/// API Base URL (currently lrclib)
pub const API: &str = "https://lrclib.net/api";
/// Name of the Agent
pub const AGENT: &str = "dynamic-island-shell (github.com/Gamecat-HD/Hyprland-Rice)";
/// Duration of a cache being valid before getting re-fetched
pub const NONE_TTL: u64 = 7u64 * 24u64 * 3600u64;
/// Regex-String for synced_lyrics timestamps
pub const STAMP: &str = r"\[(\d+):(\d+(?:\.\d+)?)\]";

/// Request Parameter for Lyrics from Cache / lcrlib
#[derive(Parser, Debug)]
pub struct Args {
    /// Interpreter / Music Producer
    #[arg(short, long, allow_hyphen_values = true)]
    pub artist: String,

    /// Songtitle
    #[arg(short, long, allow_hyphen_values = true)]
    pub title: String,

    ///album name
    #[arg(short = 'A', long, allow_hyphen_values = true)]
    pub album: Option<String>,

    /// Duration of the song in seconds
    #[arg(short, long, default_value_t = 0.0)]
    pub duration: f64,

    ///directory of cached lyrics
    ///Creates the directory if it doesnt exist
    #[arg(short, long, default_value = "/tmp/cache")]
    pub cache_dir: PathBuf,
}

pub mod cache {
    use serde::{Deserialize, Serialize};
    use std::{
        fs::{self, File},
        io::Read,
        path::Path,
        time::Duration,
    };

    use crate::NONE_TTL;

    #[derive(Serialize, Deserialize, Debug)]
    pub struct Line {
        pub t: i64,
        pub text: String,
    }

    #[derive(Serialize, Deserialize, Debug)]
    #[serde(untagged)]
    pub enum Cached {
        Found {
            source: String,
            synced: bool,
            lines: Vec<Line>,
        },
        None {
            none: bool,
        },
    }

    impl Cached {
        /// Cache A song in the specified directory
        /// Creates The Directory (Not Atomic) if it doesnt exist
        ///
        /// # Error
        ///
        /// anyhow::error will be called, if the File cant be written
        /// or if the Directory cant be created.
        ///
        /// All Processes arent atomic, so it will not check/remove orphan files
        pub fn cache_song(&self, key: &str, cache_dir: &Path) -> Result<(), anyhow::Error> {
            //process Payload and directory
            let payload = serde_json::to_string(self)?;
            let dir = cache_dir.join(format!("{key}.json"));
            let dir_tmp = cache_dir.join(format!("{key}.json.tmp"));
            // Create Directory (not Atomic) and Write File (also not Atomic)
            fs::create_dir_all(cache_dir)?;
            fs::write(&dir_tmp, payload)?;
            fs::rename(dir_tmp, dir)?;

            Ok(())
        }
    }

    pub fn find_cached(key: &str, cache_dir: &Path) -> Option<Cached> {
        let mut file = File::open(cache_dir.join(format!("{key}.json"))).ok()?;
        let mut text = String::new();
        file.read_to_string(&mut text).ok()?;
        let cached = serde_json::from_str(&text).ok()?;
        if let Cached::None { .. } = cached {
            let age = file.metadata().ok()?.modified().ok()?.elapsed().ok()?;
            if age >= Duration::from_secs(NONE_TTL) {
                return None;
            }
        }
        Some(cached)
    }
}

pub mod lookup {
    //! module for fetching songtexts from lrclib
    //!
    //! provides a struct based on the lrclib return json
    //!
    //! # dependencies
    //! crate::{API, Args} - for the API base URL and arguments passed in the cli call
    use std::time::Duration;

    use regex::Regex;
    use reqwest::blocking::Client;
    use serde::{Deserialize, Serialize};

    use crate::{
        AGENT, API, Args, STAMP,
        cache::{Cached, Line},
    };

    /// Struct based on the important fields of the lcrlib return json
    ///
    /// Fields are *None* when No Lyrics are available
    #[derive(Serialize, Deserialize, Debug)]
    #[serde(rename_all = "camelCase")]
    pub struct LrclibSong {
        id: u64,
        artist_name: String,
        track_name: String,
        album_name: Option<String>,
        instrumental: bool,
        duration: Option<f64>,
        /// Lyrics with timestamps for each line
        synced_lyrics: Option<String>,
        /// plain Lyrics as text
        plain_lyrics: Option<String>,
    }

    impl LrclibSong {
        pub fn has_lyrics(&self) -> bool {
            self.synced_lyrics.is_some() || self.plain_lyrics.is_some()
        }
    }

    /// Sucht die Lyrics eines Songs bei lrclib
    ///
    /// Gibt einene Ok(None) zurück, wenn kein Song gefunden wird (404)
    ///
    /// # Errors
    ///
    /// This function will return an error if the request fails (no network,
    /// timeout), lrclib answers with an error status other than 404, or the
    /// response is not valid JSON.
    pub fn lookup(args: &Args) -> reqwest::Result<Option<LrclibSong>> {
        let client = reqwest::blocking::Client::builder()
            .user_agent(AGENT)
            .timeout(Duration::from_secs(8))
            .build()?;

        if let Some(song) = get_exact(&client, args)? {
            return Ok(Some(song));
        };

        // fallback to query and try to find the song with the closest duration
        get_closest_match(&client, args)
    }

    /// This Function Calls a get request on the API base.
    ///
    /// # Errors
    ///
    /// **404 Not Found** will be returned as a NONE
    /// evry other error will be returned as an error throu reqwest::Result
    fn get_exact(client: &Client, args: &Args) -> reqwest::Result<Option<LrclibSong>> {
        //fetch data and filter out the NOT Found error
        let res = client
            .get(format!("{API}/get"))
            .query(&[("artist_name", &args.artist), ("track_name", &args.title)])
            .query(&[("album_name", &args.album.as_deref())])
            .query(&[(
                "duration",
                (args.duration > 0.0).then(|| args.duration.to_string()),
            )])
            .send()?;

        if res.status() == reqwest::StatusCode::NOT_FOUND {
            return Ok(None);
        }
        //song will only return if synced or plain lyrics are there
        let song = res.error_for_status()?.json()?;
        Ok(Some(song).filter(LrclibSong::has_lyrics))
    }

    /// This function calls the search request on the API base.
    /// it only querys the song by artist and title und returns the song with the
    /// closest runtime and synced_lyrics
    ///
    /// # Errors
    ///
    /// **Empty Array** - when no song has been found this function returns a `OK(NONE)`
    /// evry other error will be returned as an error throu the request::Result
    fn get_closest_match(client: &Client, args: &Args) -> reqwest::Result<Option<LrclibSong>> {
        let res = client
            .get(format!("{API}/search"))
            .query(&[("artist_name", &args.artist), ("track_name", &args.title)])
            .send()?;

        let song: Vec<LrclibSong> = res.error_for_status()?.json()?;

        let off = |song: &LrclibSong| {
            if args.duration > 0.0 {
                (song.duration.unwrap_or(0.0) - args.duration).abs()
            } else {
                0.0
            }
        };

        Ok(song
            .into_iter()
            .filter(LrclibSong::has_lyrics)
            .min_by(|a, b| {
                let (off_a, off_b) = (off(a), off(b));
                (off_a > 4.0, a.synced_lyrics.is_none())
                    .cmp(&(off_b > 4.0, b.synced_lyrics.is_none()))
                    .then(off_a.total_cmp(&off_b))
            }))
    }

    pub fn parse_lrc(text: &str) -> Vec<Line> {
        let regex = Regex::new(STAMP).unwrap();
        let mut lines: Vec<Line> = Vec::new();
        for raw in text.lines() {
            let stamps: Vec<_> = regex.captures_iter(raw).collect();
            if stamps.is_empty() {
                continue;
            }
            let line = regex.replace_all(raw, "").trim().to_string();

            for caps in stamps {
                let min: i64 = caps[1].parse().unwrap();
                let sec: f64 = caps[2].parse().unwrap();
                lines.push(Line {
                    t: ((min as f64 * 60.0 + sec) * 1000.0).round() as i64,
                    text: line.clone(),
                })
            }
        }
        lines.sort_by_key(|l| l.t);
        lines
    }

    impl From<LrclibSong> for Cached {
        fn from(hit: LrclibSong) -> Self {
            let source = "lrclib".to_string();

            //instrumental?
            if hit.instrumental {
                return Cached::None { none: true };
            }

            //synced Lyrics?
            if let Some(synced) = &hit.synced_lyrics {
                let lines = parse_lrc(synced);
                if !lines.is_empty() {
                    return Cached::Found {
                        source,
                        synced: true,
                        lines,
                    };
                }
            }

            //unsynced Lyrics
            if let Some(plain) = &hit.plain_lyrics {
                // t = -1: Zeile ohne Zeitstempel
                let lines = plain
                    .lines()
                    .map(|l| Line {
                        t: -1,
                        text: l.trim().to_string(),
                    })
                    .collect();
                return Cached::Found {
                    source,
                    synced: false,
                    lines,
                };
            }

            //rest / no lyrics
            Cached::None { none: true }
        }
    }

    impl From<Option<LrclibSong>> for Cached {
        fn from(lyrics: Option<LrclibSong>) -> Self {
            match lyrics {
                Some(hit) => hit.into(),
                None => Cached::None { none: true },
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use crate::lookup::LrclibSong;

    // lrclib liefert bei manchen Eintraegen "duration": null. Einer davon darf
    // nicht die ganze Trefferliste unlesbar machen.
    #[test]
    fn search_result_with_null_duration() {
        let json = r#"[
            {"id": 1, "trackName": "a", "artistName": "b", "albumName": ".",
             "duration": null, "instrumental": true, "plainLyrics": null, "syncedLyrics": null},
            {"id": 2, "trackName": "a", "artistName": "b", "albumName": "c",
             "duration": 200.5, "instrumental": false, "plainLyrics": "x", "syncedLyrics": null}
        ]"#;
        let songs: Vec<LrclibSong> = serde_json::from_str(json).unwrap();
        assert_eq!(songs.iter().filter(|s| s.has_lyrics()).count(), 1);
    }
}
