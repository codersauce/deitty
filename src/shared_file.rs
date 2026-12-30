//! A file of our own, to find out whether the terminal sees the same files.

use std::{
    fs::{self, OpenOptions},
    hash::{BuildHasher, RandomState},
    io::{self, ErrorKind, Write},
    path::{self, PathBuf},
};

/// One pixel in 24-bit color. It is never drawn.
const PIXEL: [u8; 3] = [0; 3];

/// A new file in the folder for temporary files, with nothing in it but one black pixel.
/// It is removed when this is dropped.
///
/// The terminal is asked to check it as an image, with [`Probe::with_shared_file`]. If it can,
/// both see the same files there, and images can be sent as file names. The terminal learns
/// the path, also if it is on another machine.
///
/// [`Probe::with_shared_file`]: crate::Probe::with_shared_file
#[derive(Debug)]
pub struct SharedFile {
    path: PathBuf,
}

impl SharedFile {
    /// Creates the file. Its name is random, so that another machine can't have it, too.
    ///
    /// # Errors
    ///
    /// If the file can't be created there, or its path isn't Unicode.
    pub fn create() -> io::Result<Self> {
        let [first, second] = [(); 2].map(|()| RandomState::new().hash_one(0));
        let name = format!("deitty-{first:016x}{second:016x}");
        let path = path::absolute(std::env::temp_dir())?.join(name);
        if path.to_str().is_none() {
            return Err(ErrorKind::InvalidFilename.into());
        }
        let mut file = OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(&path)?;
        // From here on, the file is removed if something fails.
        let shared = Self { path };
        file.write_all(&PIXEL)?;
        Ok(shared)
    }

    /// Asks to check the file as an image, without drawing or keeping it.
    pub(crate) fn question(&self, id: &str) -> String {
        let path = base64(self.path.as_os_str().as_encoded_bytes());
        format!("\x1b_Gi={id},s=1,v=1,a=q,t=f,f=24;{path}\x1b\\")
    }
}

impl Drop for SharedFile {
    fn drop(&mut self) {
        // Nobody can do anything about a failure here.
        let _ = fs::remove_file(&self.path);
    }
}

fn base64(bytes: &[u8]) -> String {
    const LETTERS: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut text = String::new();
    for three in bytes.chunks(3) {
        let number = (0..3).fold(0, |number, at| {
            number << 8 | usize::from(three.get(at).copied().unwrap_or(0))
        });
        for at in 0..4 {
            text.push(if at > three.len() {
                '='
            } else {
                char::from(LETTERS[number >> (18 - 6 * at) & 63])
            });
        }
    }
    text
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn paths_are_written_in_base64() {
        // The examples of RFC 4648.
        for (bytes, expected) in [
            ("", ""),
            ("f", "Zg=="),
            ("fo", "Zm8="),
            ("foo", "Zm9v"),
            ("foob", "Zm9vYg=="),
            ("foobar", "Zm9vYmFy"),
            ("~?>", "fj8+"),
        ] {
            assert_eq!(base64(bytes.as_bytes()), expected);
        }
    }

    #[test]
    fn the_file_is_there_until_it_is_dropped() {
        let (one, other) = (SharedFile::create(), SharedFile::create());
        let (one, other) = (one.expect("a file"), other.expect("a file"));
        assert_ne!(one.path, other.path);
        assert!(one.path.is_absolute());
        assert_eq!(fs::read(&one.path).expect("its content"), PIXEL);
        let path = one.path.clone();
        drop(one);
        assert!(!path.exists());
        assert!(other.path.exists());
    }
}
