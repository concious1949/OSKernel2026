// use backtrace::backtrace;
use core::panic::PanicInfo;

use crate::shutdown::shutdown;

#[inline]
fn hart_id() -> usize {
    0
}

// 程序遇到错误
#[panic_handler]
fn panic_handler(info: &PanicInfo) -> ! {
    if let Some(location) = info.location() {
        println!(
            "\x1b[1;31m[Core {}] [{}:{}]\x1b[0m",
            hart_id(),
            location.file(),
            location.line(),
        );
    }
    println!(
        "\x1b[1;31m[Core {}] panic: '{}'\x1b[0m",
        hart_id(),
        info.message()
    );
    // No heap stats here: the heap lock is a plain spin lock and a panic
    // can fire on the hart that holds it inside alloc/dealloc — re-entering
    // deadlocks (run36zc).
    println!("!TEST FINISH!");

    shutdown();
}
