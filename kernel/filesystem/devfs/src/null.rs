use libc_types::{
    poll::PollEvent,
    types::{Stat, StatMode},
};
use vfscore::{INodeInterface, VfsResult};

pub struct Null;

impl INodeInterface for Null {
    fn readat(&self, _offset: usize, buffer: &mut [u8]) -> VfsResult<usize> {
        let _ = buffer;
        Ok(0)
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
        stat.rdev = 0x103;
        Ok(())
    }

    fn poll(&self, events: PollEvent) -> VfsResult<PollEvent> {
        let mut ready = PollEvent::NONE;
        ready |= events.clone() & (PollEvent::IN | PollEvent::RDNORM);
        ready |= events & (PollEvent::OUT | PollEvent::WRNORM);
        Ok(ready)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn null_device_has_linux_read_write_and_rdev_semantics() {
        let null = Null;
        let mut buffer = [0xaa; 8];

        assert_eq!(null.readat(0, &mut buffer), Ok(0));
        assert_eq!(buffer, [0xaa; 8]);
        assert_eq!(null.writeat(0, &[1, 2, 3, 4]), Ok(4));

        let mut stat = Stat::default();
        null.stat(&mut stat).unwrap();
        assert!(stat.mode.contains(StatMode::CHAR));
        assert_eq!(stat.rdev, 0x103);
    }

    #[test]
    fn null_poll_with_no_requested_events_is_empty() {
        assert_eq!(Null.poll(PollEvent::NONE), Ok(PollEvent::NONE));
    }

    #[test]
    fn null_poll_reports_only_requested_read_events() {
        let requested = PollEvent::IN | PollEvent::RDNORM;
        assert_eq!(Null.poll(requested.clone()), Ok(requested));
    }

    #[test]
    fn null_poll_reports_only_requested_write_events() {
        let requested = PollEvent::OUT | PollEvent::WRNORM;
        assert_eq!(Null.poll(requested.clone()), Ok(requested));
    }
}
