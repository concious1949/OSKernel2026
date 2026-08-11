use polyhal::{debug_console::DebugConsole, PageTable};
use crate::VIRT_ADDR_START;

use crate::MAIN_UART;

/// Translate virtual address into physical address in the current virtual address space
///
/// C244 diagnostic fix candidate: the LoongArch direct-map window
/// (phys | 0x9000_0000_0000_0000) is identity and must NOT be walked
/// through the 39-bit user page table.  The low 39 bits of a direct-map
/// address equal the physical address's low 39 bits, which can alias a
/// user VA that the current task maps; translating it returns an
/// unrelated frame and virtio then DMA-writes that wrong frame (the
/// observed code-page overwrite).
#[inline]
pub fn virt_to_phys(vaddr: usize) -> Option<usize> {
    if vaddr & VIRT_ADDR_START != 0 {
        return Some(vaddr & !VIRT_ADDR_START);
    }
    PageTable::current()
        .translate(vaddr.into())
        .map(|x| x.0.raw())
}

/// Flush the current hart's TLB before a DMA/copy boundary that must observe
/// the latest page-table mapping.
#[inline]
pub fn tlb_flush_all() {
    polyhal::pagetable::TLB::flush_all();
}

/// FNV-1a 32-bit content hash (diagnostic use: bounded buffer hashing).
#[inline]
pub fn fnv1a32(data: &[u8]) -> u32 {
    let mut h: u32 = 0x811c_9dc5;
    for &b in data {
        h ^= b as u32;
        h = h.wrapping_mul(0x0100_0193);
    }
    h
}

pub fn puts(buffer: &[u8]) {
    // Use the main uart as much as possible.
    let main_uart_inited = MAIN_UART.is_init();
    for i in buffer {
        match main_uart_inited {
            true => MAIN_UART.put(*i),
            false => DebugConsole::putchar(*i),
        }
    }
}

/// Get a character from the uart.
///
/// If the uart device was initialized, then use it.
pub fn get_char() -> Option<u8> {
    match MAIN_UART.try_get() {
        Some(uart) => uart.get(),
        None => DebugConsole::getchar(),
    }
}
