// SPDX-License-Identifier: MPL-2.0

/// Shorter terms are usually words still being typed.
const SHORTEST: usize = 4;

/// Collapses the first doubled letter: `kothha` becomes `kotha`. This is the
/// most common single typo, and one extra lookup rescues it.
pub fn correction(term: &str) -> Option<String> {
    let chars: Vec<char> = term.chars().collect();
    if chars.len() < SHORTEST {
        return None;
    }
    let at = chars.windows(2).position(|w| w[0] == w[1])? + 1;
    Some(chars.iter().enumerate().filter(|(i, _)| *i != at).map(|(_, c)| c).collect())
}

/// Number of single-character edits between two words.
pub fn distance(a: &str, b: &str) -> usize {
    let b: Vec<char> = b.chars().collect();
    let mut row: Vec<usize> = (0..=b.len()).collect();
    for (i, x) in a.chars().enumerate() {
        let mut diagonal = row[0];
        row[0] = i + 1;
        for (j, y) in b.iter().enumerate() {
            let above = row[j + 1];
            row[j + 1] = (diagonal + (x != *y) as usize).min(above + 1).min(row[j] + 1);
            diagonal = above;
        }
    }
    row[b.len()]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn collapses_the_first_doubled_letter_only() {
        assert_eq!(correction("kothha").as_deref(), Some("kotha"));
        assert_eq!(correction("attobboddho").as_deref(), Some("atobboddho"));
        assert_eq!(correction("kotha"), None);
        assert_eq!(correction("baa"), None);
    }

    #[test]
    fn counts_edits() {
        assert_eq!(distance("", ""), 0);
        assert_eq!(distance("কথা", ""), 3);
        assert_eq!(distance("কথা", "কোথা"), 1);
        assert_eq!(distance("kitten", "sitting"), 3);
    }
}
