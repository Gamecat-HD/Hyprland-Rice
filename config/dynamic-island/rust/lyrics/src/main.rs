use clap::Parser;
use dynamic_island_lyrics::{
    Args,
    cache::{Cached, find_cached},
    lookup::lookup,
};

fn main() {
    let args = Args::parse();
    let key = sha1_smol::Sha1::from(format!(
        "{}\x1f{}\x1f{}",
        args.artist.to_lowercase(),
        args.title.to_lowercase(),
        args.duration.round() as i64,
    ))
    .digest()
    .to_string();

    if let Some(payload) = find_cached(&key, &args.cache_dir) {
        print!("{}", serde_json::to_string(&payload).unwrap());
        return;
    };

    let hit = match lookup(&args) {
        Ok(hit) => hit,
        Err(e) => {
            // Fehler beim Abfragen (Netzwerk / OS)
            println!(
                "{}",
                serde_json::json!({"none": true, "error": e.to_string()})
            );
            return;
        }
    };

    let hit = Cached::from(hit);
    println!("{}", serde_json::to_string(&hit).unwrap());
    // Erst ausgeben: ein voller oder gesperrter Cache soll den Text nicht kosten
    if let Err(e) = hit.cache_song(&key, &args.cache_dir) {
        eprintln!("dynamic-island-lyrics: Cache nicht geschrieben: {e}");
    }
}
