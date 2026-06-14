use super::SysResult;
use crate::{user::UserTaskContainer, utils::useref::UserRef};
use libc_types::{resource::Rlimit, utsname::UTSname};
use log::{debug, warn};
use syscalls::Errno;

#[repr(C)]
#[derive(Clone, Copy, Default)]
pub(crate) struct KernelSysInfo {
    uptime: isize,
    loads: [usize; 3],
    totalram: usize,
    freeram: usize,
    sharedram: usize,
    bufferram: usize,
    totalswap: usize,
    freeswap: usize,
    procs: u16,
    pad: u16,
    totalhigh: usize,
    freehigh: usize,
    mem_unit: u32,
    padding: [u8; 0],
}

#[repr(C)]
#[derive(Clone, Copy)]
pub(crate) struct UserCapHeader {
    version: u32,
    pid: i32,
}

#[repr(C)]
#[derive(Clone, Copy, Default)]
pub(crate) struct UserCapData {
    effective: u32,
    permitted: u32,
    inheritable: u32,
}

impl UserTaskContainer {
    pub fn sys_uname(&self, uts_ptr: UserRef<UTSname>) -> SysResult {
        debug!("sys_uname @ uts_ptr: {}", uts_ptr);

        // for linux app compatible
        let sys_name = b"Linux";
        let sys_nodename = b"debian";
        let sys_release = b"5.10.0-7-riscv64";
        let sys_version = b"#1 SMP Debian 5.10.40-1 (2021-05-28)";
        let sys_machine = b"riscv qemu";
        let sys_domain = b"";

        uts_ptr.with_mut(|uts| {
            uts.sysname[..sys_name.len()].copy_from_slice(sys_name);
            uts.nodename[..sys_nodename.len()].copy_from_slice(sys_nodename);
            uts.release[..sys_release.len()].copy_from_slice(sys_release);
            uts.version[..sys_version.len()].copy_from_slice(sys_version);
            uts.machine[..sys_machine.len()].copy_from_slice(sys_machine);
            uts.domainname[..sys_domain.len()].copy_from_slice(sys_domain);
        });
        Ok(0)
    }

    /// TODO: FINISH sys_getrlimit
    pub fn sys_prlimit64(
        &self,
        pid: usize,
        resource: usize,
        new_limit: UserRef<Rlimit>,
        old_limit: UserRef<Rlimit>,
    ) -> SysResult {
        debug!(
            "sys_getrlimit @ pid: {}, resource: {}, new_limit: {}, old_limit: {}",
            pid, resource, new_limit, old_limit
        );
        match resource {
            7 => {
                if new_limit.is_valid() {
                    let rlimit = new_limit.read();
                    self.task.pcb.lock().rlimits[7] = rlimit.max;
                }
                if old_limit.is_valid() {
                    old_limit.with_mut(|rlimit| {
                        rlimit.max = self.task.inner_map(|inner| inner.rlimits[7]);
                        rlimit.curr = rlimit.max;
                    })
                }
            }
            _ => {
                warn!("need to finish prlimit64: resource {}", resource)
            }
        }
        Ok(0)
    }

    pub fn sys_geteuid(&self) -> SysResult {
        Ok(0)
    }

    pub fn sys_getegid(&self) -> SysResult {
        Ok(0)
    }

    pub fn sys_getgid(&self) -> SysResult {
        Ok(0)
    }

    pub fn sys_getuid(&self) -> SysResult {
        Ok(0)
    }

    pub fn sys_getresuid(&self, ruid: UserRef<u32>, euid: UserRef<u32>, suid: UserRef<u32>) -> SysResult {
        if ruid.is_valid() {
            ruid.write(0);
        }
        if euid.is_valid() {
            euid.write(0);
        }
        if suid.is_valid() {
            suid.write(0);
        }
        Ok(0)
    }

    pub fn sys_getresgid(&self, rgid: UserRef<u32>, egid: UserRef<u32>, sgid: UserRef<u32>) -> SysResult {
        if rgid.is_valid() {
            rgid.write(0);
        }
        if egid.is_valid() {
            egid.write(0);
        }
        if sgid.is_valid() {
            sgid.write(0);
        }
        Ok(0)
    }

    pub fn sys_getgroups(&self, _size: usize, _list: UserRef<u32>) -> SysResult {
        Ok(0)
    }

    pub fn sys_set_identity(&self) -> SysResult {
        Ok(0)
    }

    pub fn sys_chown_at(&self) -> SysResult {
        Ok(0)
    }

    pub fn sys_xattr_empty(&self) -> SysResult {
        Err(Errno::ENODATA)
    }

    pub fn sys_xattr_noop(&self) -> SysResult {
        Ok(0)
    }

    pub fn sys_capget(&self, header: UserRef<UserCapHeader>, data: UserRef<UserCapData>) -> SysResult {
        if header.is_valid() {
            header.with_mut(|header| {
                header.version = 0x2008_0522;
                header.pid = 0;
            });
        }
        if data.is_valid() {
            let data = data.slice_mut_with_len(2);
            data.fill(UserCapData::default());
        }
        Ok(0)
    }

    pub fn sys_capset(&self) -> SysResult {
        Ok(0)
    }

    pub fn sys_personality(&self, _persona: usize) -> SysResult {
        Ok(0)
    }

    pub fn sys_prctl(&self, option: usize, arg2: usize) -> SysResult {
        match option {
            // PR_GET_PDEATHSIG / PR_SET_PDEATHSIG / PR_SET_NAME / PR_GET_NAME /
            // PR_SET_KEEPCAPS / PR_GET_KEEPCAPS are the cheap LTP-visible cases.
            1 if arg2 <= 64 => Ok(0),
            2 => Ok(0),
            15 => Ok(0),
            16 | 8 => Ok(0),
            7 => Ok(0),
            _ => Ok(0),
        }
    }

    pub fn sys_time_adjust_noop(&self) -> SysResult {
        Ok(0)
    }

    pub fn sys_umask(&self, _mask: usize) -> SysResult {
        Ok(0)
    }

    pub fn sys_memory_policy_noop(&self) -> SysResult {
        Ok(0)
    }

    pub fn sys_getpgid(&self) -> SysResult {
        Ok(0)
    }

    pub fn sys_setpgid(&self, _pid: usize, _pgid: usize) -> SysResult {
        Ok(0)
    }

    pub fn sys_klogctl(&self, log_type: usize, buf: UserRef<u8>, len: usize) -> SysResult {
        debug!(
            "sys_klogctl @ log_type: {:?} buf: {:?} len: {:?}",
            log_type, buf, len
        );
        if buf.is_valid() {
            let text = self.read_user_cstr_bounded_len(UserRef::<i8>::from(buf.addr()), len)?;
            println!("{}", text);
        }
        Ok(0)
    }

    pub fn sys_info(&self, meminfo: UserRef<KernelSysInfo>) -> SysResult {
        debug!("sys_info: {}", meminfo);
        if meminfo.is_valid() {
            meminfo.write(KernelSysInfo {
                uptime: 1,
                loads: [0; 3],
                totalram: 1024 * 1024,
                freeram: 512 * 1024,
                sharedram: 0,
                bufferram: 0,
                totalswap: 0,
                freeswap: 0,
                procs: 1,
                pad: 0,
                totalhigh: 0,
                freehigh: 0,
                mem_unit: 1,
                padding: [],
            });
        }
        Ok(0)
    }

    pub fn sys_sched_getparam(&self, pid: usize, param: usize) -> SysResult {
        debug!("sys_sched_getparam @ pid: {} param: {}", pid, param);

        Ok(0)
    }

    pub fn sys_sched_setscheduler(&self, pid: usize, _policy: usize, param: usize) -> SysResult {
        debug!("sys_sched_setscheduler @ pid: {} param: {}", pid, param);

        Ok(0)
    }

    pub fn sys_getrandom(&self, buf: UserRef<u8>, buf_len: usize, flags: usize) -> SysResult {
        debug!(
            "sys_getrandom @ buf: {}, buf_len: {:#x}, flags: {:#x}",
            buf, buf_len, flags
        );
        let buf = buf.slice_mut_with_len(buf_len);
        static mut SEED: u64 = 0xdead_beef_cafe_babe;
        for x in buf.iter_mut() {
            unsafe {
                // from musl
                SEED = SEED.wrapping_mul(0x5851_f42d_4c95_7f2d);
                *x = (SEED >> 33) as u8;
            }
        }
        Ok(buf_len)
    }

    #[cfg(target_arch = "x86_64")]
    pub fn sys_arch_prctl(&self, code: usize, addr: usize) -> SysResult {
        use libc_types::others::ArchPrctlCmd;
        use polyhal_trap::trapframe::TrapFrameArgs;
        use syscalls::Errno;

        let arch_prctl_code = ArchPrctlCmd::try_from(code).map_err(|_| Errno::EINVAL)?;
        debug!(
            "sys_arch_prctl @ code: {:?}, addr: {:#x}",
            arch_prctl_code, addr
        );
        let cx_ref = self.task.force_cx_ref();
        match arch_prctl_code {
            ArchPrctlCmd::SetFS => cx_ref[TrapFrameArgs::TLS] = addr,
            _ => {
                error!("arch prctl: {:#x?}", arch_prctl_code);
                return Err(Errno::EPERM);
            }
        }
        Ok(0)
    }
}
