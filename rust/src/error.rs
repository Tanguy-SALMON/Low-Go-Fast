//! The error type shared by loading and writing.

use std::fmt;
use std::io;
use std::path::{Path, PathBuf};

/// Why a run stopped.
#[derive(Debug)]
pub enum Error {
    /// Reading or writing `path` failed.
    Io {
        /// File or folder concerned.
        path: PathBuf,
        /// Cause reported by the operating system.
        source: io::Error,
    },
    /// A candle line breaks the format of SPEC section 3.
    Candle {
        /// Candle file concerned.
        path: PathBuf,
        /// 1-based line number.
        line: usize,
        /// Rule that was broken.
        reason: &'static str,
    },
    /// The data folder as a whole cannot be used.
    Data {
        /// Folder or file concerned.
        path: PathBuf,
        /// What is wrong with it.
        reason: &'static str,
    },
}

impl Error {
    /// Attaches `path` to an I/O error; made for `map_err`.
    pub fn io(path: &Path) -> impl FnOnce(io::Error) -> Self {
        move |source| Self::Io {
            path: path.to_path_buf(),
            source,
        }
    }
}

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Io { path, source } => write!(f, "{}: {source}", path.display()),
            Self::Candle { path, line, reason } => {
                write!(f, "{}:{line}: {reason}", path.display())
            }
            Self::Data { path, reason } => write!(f, "{}: {reason}", path.display()),
        }
    }
}

impl std::error::Error for Error {
    fn source(&self) -> Option<&(dyn std::error::Error + 'static)> {
        match self {
            Self::Io { source, .. } => Some(source),
            Self::Candle { .. } | Self::Data { .. } => None,
        }
    }
}
