//! Auralis: Windows single-instance guard.
//! Prevent multiple players from acquiring the same user/profile session at startup.
//!
//! The existing deeplink named pipe remains responsible for restoring the old window.

use std::hash::{Hash, Hasher};
use windows::Win32::Foundation::{CloseHandle, ERROR_ALREADY_EXISTS, GetLastError, HANDLE};
use windows::Win32::System::Threading::CreateMutexW;
use windows::core::HSTRING;

pub struct Guard(HANDLE);

impl Drop for Guard {
    fn drop(&mut self) {
        unsafe {
            let _ = CloseHandle(self.0);
        }
    }
}

/// Returns `Ok(None)` if an instance of this user/profile already owns the guard.
pub fn try_acquire() -> windows::core::Result<Option<Guard>> {
    // Keep alternate YTM_DATA_DIR development/test profiles independent.
    let mut hasher = std::collections::hash_map::DefaultHasher::new();
    std::env::var_os("USERNAME").hash(&mut hasher);
    std::env::var_os("YTM_DATA_DIR").hash(&mut hasher);
    let name_string = format!(r"Local\Auralis-single-instance-{:016x}", hasher.finish());
    let name = HSTRING::from(name_string.as_str());

    // A kernel mutex exists before the graphical window or the deeplink pipe starts.
    // Unlike a marker file, the OS releases it automatically after a process crash.
    let handle = unsafe { CreateMutexW(None, false, &name)? };
    let already_running = unsafe { GetLastError() } == ERROR_ALREADY_EXISTS;
    if already_running {
        unsafe {
            let _ = CloseHandle(handle);
        }
        Ok(None)
    } else {
        Ok(Some(Guard(handle)))
    }
}
