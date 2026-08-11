use core::cmp;

use alloc::{collections::VecDeque, sync::Arc};
use libc_types::poll::PollEvent;
use sync::Mutex;
use syscalls::Errno;
use vfscore::{INodeInterface, VfsResult};

const SOCKET_PAIR_QUEUE_HIGH_WATER: usize = 0x50000;

struct SocketPairQueue {
    bytes: VecDeque<u8>,
    writer_closed: bool,
    reader_closed: bool,
}

impl SocketPairQueue {
    fn new() -> Self {
        Self {
            bytes: VecDeque::new(),
            writer_closed: false,
            reader_closed: false,
        }
    }
}

/// One endpoint of an AF_UNIX socket pair.
///
/// Each endpoint owns one read queue and writes into its peer's queue. The
/// queues retain close state so a successful exec can wake the parent with EOF.
pub struct SocketPair {
    incoming: Arc<Mutex<SocketPairQueue>>,
    outgoing: Arc<Mutex<SocketPairQueue>>,
}

impl Drop for SocketPair {
    fn drop(&mut self) {
        self.incoming.lock().reader_closed = true;
        self.outgoing.lock().writer_closed = true;
    }
}

impl INodeInterface for SocketPair {
    fn writeat(&self, _offset: usize, buffer: &[u8]) -> VfsResult<usize> {
        let mut queue = self.outgoing.lock();
        if queue.reader_closed {
            return Err(Errno::EPIPE);
        }
        if queue.bytes.len() > SOCKET_PAIR_QUEUE_HIGH_WATER {
            return Err(Errno::EWOULDBLOCK);
        }
        queue.bytes.extend(buffer.iter());
        Ok(buffer.len())
    }

    fn readat(&self, _offset: usize, buffer: &mut [u8]) -> VfsResult<usize> {
        if buffer.is_empty() {
            return Ok(0);
        }
        let mut queue = self.incoming.lock();
        let rlen = cmp::min(queue.bytes.len(), buffer.len());
        for (index, byte) in queue.bytes.drain(..rlen).enumerate() {
            buffer[index] = byte;
        }
        if rlen != 0 {
            return Ok(rlen);
        }
        if queue.writer_closed {
            Ok(0)
        } else {
            Err(Errno::EWOULDBLOCK)
        }
    }

    fn poll(&self, events: PollEvent) -> VfsResult<PollEvent> {
        let mut res = PollEvent::NONE;
        if events.contains(PollEvent::IN) {
            let incoming = self.incoming.lock();
            if !incoming.bytes.is_empty() || incoming.writer_closed {
                res |= PollEvent::IN;
            }
        }
        if events.contains(PollEvent::OUT) {
            let outgoing = self.outgoing.lock();
            if !outgoing.reader_closed && outgoing.bytes.len() <= SOCKET_PAIR_QUEUE_HIGH_WATER {
                res |= PollEvent::OUT;
            }
        }
        Ok(res)
    }
}

pub fn create_socket_pair() -> (Arc<SocketPair>, Arc<SocketPair>) {
    let left_to_right = Arc::new(Mutex::new(SocketPairQueue::new()));
    let right_to_left = Arc::new(Mutex::new(SocketPairQueue::new()));
    let left = Arc::new(SocketPair {
        incoming: right_to_left.clone(),
        outgoing: left_to_right.clone(),
    });
    let right = Arc::new(SocketPair {
        incoming: left_to_right,
        outgoing: right_to_left,
    });
    (left, right)
}
