use alloc::{
    collections::VecDeque,
    sync::{Arc, Weak},
    task::Wake,
    vec::Vec,
};
use core::{
    hint::spin_loop,
    sync::atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering},
    task::{Context, Poll, Waker as CoreWaker},
};
use hashbrown::HashMap;
use log::info;
use polyhal::{hart_id, PageTable};
use sync::{LazyInit, Mutex};

use crate::task::{AsyncTask, AsyncTaskItem, PinedFuture, TaskType};

pub type TaskId = usize;

pub static TASK_MAP: LazyInit<Mutex<HashMap<usize, Weak<dyn AsyncTask>>>> = LazyInit::new();
/// FIFO task queue, Items will be pushed to the end of the queue after being called.
pub(crate) static TASK_QUEUE: Mutex<VecDeque<AsyncTaskItem>> = Mutex::new(VecDeque::new());

pub static DEFAULT_EXECUTOR: Executor = Executor::new();

/// Global generation for user page-table changes. Each hart checks the
/// generation at scheduler and timer boundaries so stale translations cannot
/// survive until hardware eviction.
pub static TLB_EPOCH: AtomicU64 = AtomicU64::new(0);
/// One seen-epoch slot per hart. Must cover every hart the platform can
/// launch (RV 8, LA 12 per the official self-check); a shared slot would let
/// one hart consume another's epoch and skip a required flush.
pub const TLB_EPOCH_SEEN_SLOTS: usize = 16;
pub static TLB_EPOCH_SEEN: [AtomicU64; TLB_EPOCH_SEEN_SLOTS] =
    [const { AtomicU64::new(0) }; TLB_EPOCH_SEEN_SLOTS];

#[inline]
pub fn tlb_epoch_bump() {
    TLB_EPOCH.fetch_add(1, Ordering::Relaxed);
    // The updating hart must not keep stale translations for the just
    // changed mapping: flush locally now (one instruction), other harts
    // flush at their next epoch check. Without this, an mmap reusing an
    // address whose old translation is still in this hart's TLB writes the
    // stale (possibly released) frame — the rustc SIGSEGV/SIGILL memory
    // corruption shape. Matches Linux's local unmap/mmap TLB invalidation.
    polyhal::pagetable::TLB::flush_all();
}

#[inline]
pub fn tlb_epoch_check() {
    let epoch = TLB_EPOCH.load(Ordering::Relaxed);
    let hart = hart_id();
    if hart < TLB_EPOCH_SEEN_SLOTS {
        let seen = &TLB_EPOCH_SEEN[hart];
        if seen.load(Ordering::Relaxed) != epoch {
            seen.store(epoch, Ordering::Relaxed);
            polyhal::pagetable::TLB::flush_all();
        }
    } else {
        // Hart beyond the seen-epoch table: never cache the epoch, so a
        // stale translation cannot survive. Slower, but safe.
        polyhal::pagetable::TLB::flush_all();
    }
}

static BOOT_PAGE: LazyInit<PageTable> = LazyInit::new();

pub struct Executor {
    cores: LazyInit<Vec<Mutex<Option<Arc<dyn AsyncTask>>>>>,
    waker: LazyInit<CoreWaker>,
    inited: AtomicBool,
    boot_hart: AtomicUsize,
}

impl Executor {
    pub const fn new() -> Self {
        Executor {
            cores: LazyInit::new(),
            waker: LazyInit::new(),
            inited: AtomicBool::new(false),
            boot_hart: AtomicUsize::new(usize::MAX),
        }
    }

    #[inline]
    pub fn is_inited(&self) -> bool {
        self.inited.load(Ordering::SeqCst)
    }

    pub fn init(&self, cores: usize) {
        let mut core_container = Vec::with_capacity(cores);
        (0..cores).for_each(|_| core_container.push(Mutex::new(None)));
        self.cores.init_by(core_container);
        self.waker.init_by(Arc::new(Waker { task_id: 0 }).into());

        // Init TaskMAP with new empty hash map
        TASK_MAP.init_by(Mutex::new(HashMap::new()));
        if !BOOT_PAGE.is_init() {
            BOOT_PAGE.init_by(PageTable::current());
        }
        self.boot_hart.store(hart_id(), Ordering::SeqCst);

        // Finish initializing
        self.inited.store(true, Ordering::SeqCst);
    }

    pub fn spawn(&mut self, task: Arc<dyn AsyncTask>, future: PinedFuture) {
        TASK_QUEUE.lock().push_back(AsyncTaskItem { future, task })
    }

    pub fn run(&self) {
        info!("fetch atomic data: {}", self.inited.load(Ordering::SeqCst));
        info!(
            "fetch atomic data not: {}",
            self.inited.load(Ordering::SeqCst)
        );
        // Waiting for executor's initialisation finish.
        while !self.inited.load(Ordering::SeqCst) {
            spin_loop();
        }
        loop {
            self.run_ready_task();
            self.hlt_if_idle();
        }
    }

    fn run_ready_task(&self) {
        tlb_epoch_check();
        let task = TASK_QUEUE.lock().pop_front();
        if let Some(task_item) = task {
            if task_item.task.get_task_type() == TaskType::BlankKernel
                && hart_id() != self.boot_hart.load(Ordering::Relaxed)
            {
                TASK_QUEUE.lock().push_back(task_item);
                return;
            }
            let AsyncTaskItem { task, mut future } = task_item;
            if task.get_task_type() != TaskType::BlankKernel {
                if let Some(exit_code) = task.exit_code() {
                    // C245 root-cause fix: an exited task must COMPLETE its
                    // exit (clear_child_tid futex wake, parent SIGCHLD,
                    // frame cleanup) before being dropped. Previously the
                    // future was dropped here without task.exit(), so a
                    // leader stuck in a futex syscall was removed with its
                    // in-flight syscall never returning and its parent
                    // never notified — the BuildStorm dependency deadlock
                    // (packet 67 addenda 2-3). finish_process_exit is
                    // idempotent, so a later entry_point exit is a no-op.
                    task.exit(exit_code);
                    TASK_MAP.lock().remove(&task.get_task_id());
                    return;
                }
            }
            if !task.try_acquire_execution() {
                TASK_QUEUE.lock().push_back(AsyncTaskItem { future, task });
                return;
            }

            *self.cores[hart_id()].lock() = Some(task.clone());
            task.before_run();
            let mut context = Context::from_waker(&self.waker);

            let poll = future.as_mut().poll(&mut context);
            *self.cores[hart_id()].lock() = None;

            // A pending user task remains owned by the queue, so its page
            // table stays valid until the next task selects a mapping. Going
            // through BOOT_PAGE here forced two full TLB flushes for every
            // user-task timeslice. Finished user tasks must still restore the
            // boot page table before their last page-table reference drops.
            let task_exited = task.get_task_type() != TaskType::BlankKernel
                && (matches!(poll, Poll::Ready(())) || task.exit_code().is_some());
            let restore_boot_page = task_exited;
            if restore_boot_page {
                BOOT_PAGE.change();
            }
            task.release_execution();

            match poll {
                Poll::Ready(()) => {} // task done
                Poll::Pending => {
                    if task.get_task_type() != TaskType::BlankKernel {
                        if task_exited {
                            TASK_MAP.lock().remove(&task.get_task_id());
                        } else {
                            TASK_QUEUE.lock().push_back(AsyncTaskItem { future, task });
                        }
                    } else {
                        TASK_QUEUE.lock().push_back(AsyncTaskItem { future, task });
                    }
                }
            }
        }
    }

    /// Executes the `hlt` instruction if there are no ready tasks
    fn hlt_if_idle(&self) {
        polyhal::instruction::hlt();
    }
}

impl Default for Executor {
    fn default() -> Self {
        Self::new()
    }
}

#[allow(dead_code)]
pub struct Waker {
    task_id: TaskId,
}

impl Wake for Waker {
    fn wake(self: Arc<Self>) {
        self.wake_by_ref();
    }

    fn wake_by_ref(self: &Arc<Self>) {}
}

/// Alloc a task id.
pub fn task_id_alloc() -> TaskId {
    static TASK_ID: Mutex<usize> = Mutex::new(0);
    let mut task_id = TASK_ID.lock();
    *task_id += 1;
    *task_id
}

/// Get task through task id.
pub fn tid2task(tid: usize) -> Option<Arc<dyn AsyncTask>> {
    TASK_MAP.lock().get(&tid).cloned().map(|x| x.upgrade())?
}

/// Release task
pub fn release_task(tid: usize) {
    // Remove task from TASK_MAP
    TASK_MAP.lock().remove(&tid);
}

pub fn purge_exited_user_tasks() -> usize {
    let mut purged = 0;
    TASK_QUEUE.lock().retain(|item| {
        if item.task.get_task_type() == TaskType::BlankKernel {
            return true;
        }
        if item.task.exit_code().is_some() {
            TASK_MAP.lock().remove(&item.task.get_task_id());
            purged += 1;
            false
        } else {
            true
        }
    });
    purged
}

pub fn diagnostic_snapshot() -> (bool, Vec<TaskId>, Vec<Option<TaskId>>) {
    let (queue_available, queue_ids) = if let Some(queue) = TASK_QUEUE.try_lock() {
        (
            true,
            queue.iter().map(|item| item.task.get_task_id()).collect(),
        )
    } else {
        (false, Vec::new())
    };

    let core_ids = DEFAULT_EXECUTOR
        .cores
        .try_get()
        .map(|cores| {
            cores
                .iter()
                .map(|core| {
                    core.try_lock()
                        .map(|task| task.as_ref().map(|task| task.get_task_id()))
                        .unwrap_or(Some(usize::MAX))
                })
                .collect()
        })
        .unwrap_or_default();

    (queue_available, queue_ids, core_ids)
}

/// Diagnostic-only, allocation-free classification of the current hart's
/// executor slot, so trap-path diagnostics can distinguish why
/// `current_task()` would fail WITHOUT calling it. Never changes
/// `current_task()` semantics; no locks beyond a slot `try_lock`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TaskSlotSnapshot {
    /// Executor cores not initialized yet (boot window).
    Uninitialized,
    /// `hart_id()` beyond the slot array (init/CPU-count/hart-mapping bug).
    OutOfRange,
    /// Slot mutex held by another context right now (try_lock failed).
    Busy,
    /// Slot is empty (`None`): no task runs on this hart.
    Empty,
    /// Slot holds a task (id shown).
    Task(usize),
}

pub fn current_task_slot_snapshot() -> TaskSlotSnapshot {
    let Some(cores) = DEFAULT_EXECUTOR.cores.try_get() else {
        return TaskSlotSnapshot::Uninitialized;
    };
    let hart = hart_id();
    let Some(slot) = cores.get(hart) else {
        return TaskSlotSnapshot::OutOfRange;
    };
    match slot.try_lock() {
        None => TaskSlotSnapshot::Busy,
        Some(guard) => match guard.as_ref() {
            None => TaskSlotSnapshot::Empty,
            Some(task) => TaskSlotSnapshot::Task(task.get_task_id()),
        },
    }
}

/// `track_caller` (execslotdiag feature only) makes an empty-slot unwrap
/// panic report the CALLER's location instead of this line — the C15
/// 2026-08-16 182906Z capture needs the panic's call path, which the
/// feature-off panic omits.  Feature-off codegen is unchanged.
#[cfg_attr(feature = "execslotdiag", track_caller)]
#[inline]
pub fn current_task() -> Arc<dyn AsyncTask> {
    // CURRENT_TASK.lock().as_ref().map(|x| x.clone()).unwrap()
    DEFAULT_EXECUTOR.cores[hart_id()]
        .lock()
        .as_ref()
        .map(|x| x.clone())
        .unwrap()
}

#[inline]
pub fn set_current_task(task: Arc<dyn AsyncTask>) {
    *DEFAULT_EXECUTOR.cores[hart_id()].lock() = Some(task);
}

pub fn boot_page_table() -> PageTable {
    *BOOT_PAGE
}
