#[cfg(target_arch = "loongarch64")]
use devices::VIRT_ADDR_START;

#[cfg(target_arch = "loongarch64")]
pub fn shutdown() -> ! {
    let ged_addr = (0x100e001c | VIRT_ADDR_START) as *mut u8;
    // C16: the shutdown marker must reach the serial console even though
    // the log crate's max level defaults to OFF (the local BuildStorm
    // validator requires "Shutting down..." AFTER the last group).
    println!("Shutting down...");
    unsafe {
        ged_addr.write_volatile(0x34);
    }
    loop {
        unsafe {
            core::arch::asm!("idle 1");
        }
    }
}

#[cfg(not(target_arch = "loongarch64"))]
pub fn shutdown() -> ! {
    println!("Shutting down...");
    polyhal::instruction::shutdown()
}
