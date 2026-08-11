include!("x86_64/shutdown.rs");

/// Riscv64 ebreak instruction.
pub fn ebreak() {
    unsafe {
        core::arch::asm!("int 3");
    }
}

#[inline]
pub fn hlt() {
    ::x86_64::instructions::hlt();
}
