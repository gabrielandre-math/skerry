//! The families of landscape: the words that give one away, in Portuguese and in English, and where Wikimedia Commons keeps it.

pub struct Family {
    pub id: &'static str,
    pub words: &'static [&'static str],
    pub query: &'static str,
    pub shelves: &'static [&'static str],
}

pub const FAMILIES: &[Family] = &[
    Family { id: "aurora", words: &["aurora", "boreal", "northern lights", "polar light"], query: "aurora borealis time-lapse", shelves: &["Videos of polar aurora", "Videos of aurora borealis viewed from space"] },
    Family { id: "nebula", words: &["nebula", "nebulosa", "galax", "space", "space", "cosmo", "starship", "universe", "universo"], query: "nebula", shelves: &["Videos of nebula", "Videos of galaxies"] },
    Family { id: "stars", words: &["milky", "via lactea", "estrela", "star", "night", "noite", "lua", "moon", "ethereal"], query: "milky way time-lapse", shelves: &["Videos of the Milky Way Galaxy", "Time-lapse videos of astronomy"] },
    Family { id: "sunrise", words: &["dawn", "sunrise", "amanhecer", "nascer do sol", "alvorada", "morning", "manha"], query: "sunrise time-lapse", shelves: &["Time-lapse videos of sunrises", "Videos of sunrises"] },
    Family { id: "sunset", words: &["dusk", "sunset", "por do sol", "poente", "entardecer", "crepusculo", "horizon", "horizonte"], query: "sunset time-lapse", shelves: &["Time-lapse videos of sunsets", "Videos of sunsets"] },
    Family { id: "fire", words: &["ember", "brasa", "fogo", "fogueira", "fire", "lava", "vulc", "volcan", "chama"], query: "campfire", shelves: &["Videos of bonfires", "Videos of fire"] },
    Family { id: "waterfall", words: &["cachoeira", "cascata", "waterfall", "queda d"], query: "waterfall", shelves: &["Videos of waterfalls"] },
    Family { id: "river", words: &["river", "stream", "riacho", "corrego", "rio "], query: "river stream forest", shelves: &["Videos of streams", "Videos of rivers"] },
    Family { id: "underwater", words: &["underwater", "submarin", "coral", "recife", "peixe"], query: "underwater reef", shelves: &["Underwater videos"] },
    Family { id: "sea", words: &["lagoon", "lagoa", "ocean", "oceano", "mar ", "sea", "wave", "onda", "praia", "beach", "costa", "coast"], query: "ocean waves", shelves: &["Videos of water waves", "Videos of oceans"] },
    Family { id: "lake", words: &["lago", "lake", "tahoe", "kanagawa"], query: "lake", shelves: &["Videos of lakes"] },
    Family { id: "flowers", words: &["sakura", "cerejeira", "flor", "flower", "cherry", "blossom", "petala", "rose"], query: "cherry blossom", shelves: &["Time-lapse videos of flowers"] },
    Family { id: "forest", words: &["forest", "floresta", "mata", "bosque", "tree", "arvore", "folha", "leaf", "jungle", "selva", "everforest", "miasma"], query: "forest trees", shelves: &["Videos of forests", "Videos of trees"] },
    Family { id: "snow", words: &["snow", "neve", "gelo", "ice", "glacia", "glacier", "inverno", "winter", "nord"], query: "snow winter landscape", shelves: &["Videos of snow", "Videos of glaciers"] },
    Family { id: "storm", words: &["storm", "tempestade", "raio", "lightning", "trovao", "thunder"], query: "thunderstorm lightning", shelves: &["Videos of lightning", "Videos of thunderstorms"] },
    Family { id: "rain", words: &["rain", "chuva", "graphite", "grafite"], query: "rain", shelves: &["Videos of rain", "Videos of fog"] },
    Family { id: "fog", words: &["fog", "mist", "neblina", "nevoa", "nevoeiro", "bruma", "solitude"], query: "fog mountains", shelves: &["Videos of fog"] },
    Family { id: "desert", words: &["desert", "deserto", "duna", "dune", "canyon"], query: "desert dunes", shelves: &["Videos of deserts"] },
    Family { id: "city", words: &["city", "cidade", "urban", "tokyo", "neon", "skyline", "retro", "bluechip", "hackerman", "lumon"], query: "city night time-lapse", shelves: &["Time-lapse videos of cities"] },
    Family { id: "mountains", words: &["mountain", "montanha", "cordilheira", "serra", "alpes", "alps", "peak", "pico", "vale", "valley"], query: "mountains clouds time-lapse", shelves: &["Videos of mountains", "Time-lapse videos of clouds"] },
    Family { id: "clouds", words: &["cloud", "nuve", "ceu", "sky", "nublado"], query: "clouds time-lapse", shelves: &["Time-lapse videos of clouds", "Videos of clouds"] },
];

/// Lower case and without accents, with a space at the end so that short words can ask for one.
pub fn plain(s: &str) -> String {
    let mut o: String = s
        .to_lowercase()
        .chars()
        .map(|c| match c {
            'á' | 'à' | 'â' | 'ã' | 'ä' => 'a',
            'é' | 'ê' | 'è' | 'ë' => 'e',
            'í' | 'î' | 'ï' => 'i',
            'ó' | 'ô' | 'õ' | 'ö' => 'o',
            'ú' | 'ü' | 'û' => 'u',
            'ç' => 'c',
            c if c.is_alphanumeric() => c,
            _ => ' ',
        })
        .collect();
    o.push(' ');
    o
}

/// The family that the words point to. The place in the list settles a draw, from the rarest to the most common.
pub fn of(words: &str) -> Option<&'static Family> {
    let t = format!(" {}", plain(words));
    let mut best: Option<(usize, &Family)> = None;
    for f in FAMILIES {
        let n = f.words.iter().filter(|w| t.contains(&format!(" {w}"))).count();
        if n > best.map_or(0, |b| b.0) {
            best = Some((n, f));
        }
    }
    best.map(|b| b.1)
}

/// The family of a scene. Its own name decides, except where the theme is about what fills the whole sky:
/// there a scene named after the valley under it is still of the sky.
pub fn scene(words: &str, theme: &str, comes_with_it: bool) -> Option<&'static Family> {
    let (own, whole) = (of(words), of(theme));
    let sky = whole.filter(|f| comes_with_it && ["aurora", "nebula"].contains(&f.id));
    sky.or(own).or(whole)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn words_find_their_family() {
        for (w, id) in [("Cordilheira", "mountains"), ("sakura", "flowers"), ("Pôr do sol na praia", "sunset"), ("2-dawn", "sunrise"), ("Rio de montanha com neve", "river"), ("nuvens", "clouds"), ("skerry-nebula", "nebula"), ("Marcos", "none"), ("céu", "clouds")] {
            assert_eq!(of(w).map_or("none", |f| f.id), id, "{w}");
        }
        for (w, theme, with, id) in [("Vale verde", "skerry-aurora", true, "aurora"), ("Vale verde", "skerry-aurora", false, "mountains"), ("Cachoeira", "skerry-forest", true, "waterfall"), ("Cordilheira", "skerry-tahoe", true, "mountains")] {
            assert_eq!(scene(w, theme, with).map_or("none", |f| f.id), id, "{w} {theme}");
        }
    }
}
