use core::time::Duration;

use riscv::register::{sie, time};
use spin::Lazy;

static CLOCK_FREQ: Lazy<u64> = Lazy::new(|| {
    let fdt = crate::mem::get_fdt().expect("RISC-V timer requires a valid device tree");
    let cpus = fdt
        .find_nodes("/cpus")
        .next()
        .expect("RISC-V device tree is missing /cpus");
    let property = cpus
        .find_property("timebase-frequency")
        .expect("RISC-V device tree is missing /cpus/timebase-frequency");
    let freq = match property.raw_value().len() {
        4 => property.u32() as u64,
        8 => property.u64(),
        _ => panic!("RISC-V timebase-frequency must be a u32 or u64"),
    };
    assert!(freq != 0, "RISC-V timebase-frequency must be non-zero");
    assert!(
        freq <= u64::MAX / 1_000_000_000,
        "RISC-V timebase-frequency is too large for timer conversion"
    );
    freq
});

/// Get ticks from system clock
///
/// # Return
///
/// - [u64] clock ticks
#[inline]
pub fn get_ticks() -> u64 {
    time::read64()
}

/// Get frequency of the system clock
///
/// # Return
///
/// - [u64] n ticks per second
#[inline]
pub fn get_freq() -> u64 {
    *CLOCK_FREQ
}

/// Set the next timer
///
/// # parameters
///
/// - next [Duration] next time from system boot#[inline]
pub fn set_next_timer(next: Duration) {
    let freq = get_freq();
    sbi_rt::set_timer(
        next.as_secs() * freq + next.subsec_nanos() as u64 * freq / 1_000_000_000,
    );
}

// Initialize the Timer
pub fn init() {
    let freq = get_freq();
    unsafe {
        sie::set_stimer();
    }
    set_next_timer(Duration::ZERO);
    log::info!("initialize timer interrupt at {freq} Hz");
}
