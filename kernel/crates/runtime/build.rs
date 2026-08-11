use std::{env, fs, path::PathBuf};

fn main() {
    let out_dir = PathBuf::from(env::var("OUT_DIR").expect("can't find manifest dir"));
    // Production default: 256 MiB. The C10c allocator fixes (O(1) dealloc,
    // used-bitmap, TrackerMap inline maps, segmented MemSet + chunk
    // fallback, MemArea 64 B) keep the C239 fragmentation storm and the
    // exit-group teardown inside this heap (run37zf low-water 52.06 MiB);
    // HEAP_SIZE overrides still exist for diagnostics.
    let heap_size = env::var("HEAP_SIZE").unwrap_or("0x1000_0000".into());
    fs::write(
        out_dir.join("consts.rs"),
        format!("pub const HEAP_SIZE: usize = {heap_size};"),
    )
    .expect("can't write data to temp file in the out_dir");

    println!("cargo:rerun-if-env-changed=HEAP_SIZE");
    println!("cargo:rerun-if-changed=build.rs");
}
