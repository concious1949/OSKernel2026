use core::sync::atomic::{AtomicU64, Ordering};

use libc_types::{
    poll::PollEvent,
    types::{Stat, StatMode},
};
use vfscore::{INodeInterface, VfsResult};

pub struct Urandom;

static URANDOM_STATE: AtomicU64 = AtomicU64::new(0x8d12_4a35_b6c7_e9f1);

#[inline]
fn random_byte(state: u64) -> u8 {
    let mut value = state;
    value = (value ^ (value >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
    value = (value ^ (value >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
    ((value ^ (value >> 31)) >> 56) as u8
}

impl INodeInterface for Urandom {
    fn readat(&self, _offset: usize, buffer: &mut [u8]) -> VfsResult<usize> {
        let len = buffer.len();
        let mut state = URANDOM_STATE.fetch_add(len as u64, Ordering::Relaxed);
        for byte in buffer.iter_mut() {
            state = state.wrapping_add(1);
            *byte = random_byte(state);
        }
        Ok(len)
    }

    fn writeat(&self, _offset: usize, buffer: &[u8]) -> VfsResult<usize> {
        Ok(buffer.len())
    }

    fn stat(&self, stat: &mut Stat) -> VfsResult<()> {
        stat.dev = 0;
        stat.ino = 1; // TODO: convert path to number(ino)
        stat.mode = StatMode::CHAR; // TODO: add access mode
        stat.nlink = 1;
        stat.uid = 1000;
        stat.gid = 1000;
        stat.size = 0;
        stat.blksize = 512;
        stat.blocks = 0;
        stat.rdev = 0; // TODO: add device id
        Ok(())
    }

    fn poll(&self, events: PollEvent) -> VfsResult<PollEvent> {
        let mut res = PollEvent::NONE;
        if events.contains(PollEvent::IN) {
            res |= PollEvent::IN;
        }
        Ok(res)
    }
}
