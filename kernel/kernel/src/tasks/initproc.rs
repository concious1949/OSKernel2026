#![allow(dead_code)]
#![allow(unused_imports)]
use alloc::{
    string::{String, ToString},
    vec::Vec,
};
use executor::{current_task, release_task, task::TaskType, tid2task, yield_now, TASK_MAP};
use fs::{file::File, FileType};
use libc_types::fcntl::OpenFlags;
use log::debug;
use polyhal::instruction::shutdown;
use vfscore::INodeInterface;

use crate::tasks::add_user_task;

use super::UserTask;

async fn kill_all_tasks() {
    TASK_MAP.lock().values().into_iter().for_each(|task| {
        task.upgrade().inspect(|x| {
            if x.get_task_type() == TaskType::MonolithicTask {
                x.exit(100)
            }
        });
    });
}

async fn command(cmd: &str) -> Option<usize> {
    let mut args: Vec<&str> = cmd.split(" ").filter(|x| *x != "").collect();
    debug!("cmd: {}  args: {:?}", cmd, args);
    let filename = args.drain(..1).last().unwrap();
    match File::open(filename, OpenFlags::RDONLY) {
        Ok(_) => {
            info!("exec: {}", filename);
            let mut args_extend = vec![filename];
            args_extend.extend(args.into_iter());
            let task_id = add_user_task(&filename, args_extend, Vec::new()).await;
            let task = tid2task(task_id).unwrap();
            loop {
                if task.exit_code().is_some() {
                    let exit_code = task.exit_code();
                    release_task(task_id);
                    break exit_code;
                }
                yield_now().await;
            }
            // syscall(SYS_WAIT4, [0,0,0,0,0,0,0])
            //     .await
            //     .expect("can't wait a pid");
        }
        Err(_) => {
            println!("unknown command: {}", cmd);
            None
        }
    }
}

fn test_group(script: &str) -> Option<&str> {
    let group = script.strip_suffix("_testcode.sh")?;
    if group.is_empty() || group.starts_with("._") {
        return None;
    }
    Some(group)
}

fn script_contains_markers(script: &str) -> bool {
    const MAX_SCAN: usize = 4096;
    let Ok(file) = File::open(script, OpenFlags::RDONLY) else {
        return false;
    };
    let size = file.file_size().unwrap_or(0).min(MAX_SCAN);
    if size == 0 {
        return false;
    }

    let mut buffer = vec![0; size];
    match file.readat(0, &mut buffer) {
        Ok(read_size) => {
            let text = String::from_utf8_lossy(&buffer[..read_size]);
            text.contains("#### OS COMP TEST GROUP START")
                && text.contains("#### OS COMP TEST GROUP END")
        }
        Err(_) => false,
    }
}

fn scan_test_scripts() -> Vec<String> {
    let Ok(root) = File::open("/", OpenFlags::DIRECTORY) else {
        return Vec::new();
    };
    let Ok(entries) = root.read_dir() else {
        return Vec::new();
    };

    entries
        .into_iter()
        .filter(|entry| entry.file_type == FileType::File)
        .filter_map(|entry| {
            let name = entry.filename;
            test_group(&name)?;
            Some(name)
        })
        .collect()
}

async fn run_test_script(script: &str, group: &str) {
    if group == "basic" {
        println!("#### OS COMP TEST GROUP START basic ####");
        let exit_code = command("busybox sh basic/run-all.sh").await;
        if let Some(code) = exit_code {
            info!("test script basic/run-all.sh exited with {}", code);
        } else {
            println!("test script basic/run-all.sh could not be run");
        }
        println!("#### OS COMP TEST GROUP END basic ####");
        return;
    }

    let script_prints_markers = script_contains_markers(script);
    if !script_prints_markers {
        println!("#### OS COMP TEST GROUP START {} ####", group);
    }

    let cmd = String::from("busybox sh ") + script;
    let exit_code = command(&cmd).await;
    if let Some(code) = exit_code {
        info!("test script {} exited with {}", script, code);
    } else {
        println!("test script {} could not be run", script);
    }

    if !script_prints_markers {
        println!("#### OS COMP TEST GROUP END {} ####", group);
    }
}

pub async fn initproc() {
    println!("start kernel tasks");
    // command("./runtest.exe -w entry-dynamic.exe argv").await;
    // command("./entry-dynamic.exe argv").await;
    // command("busybox echo run time-test").await;
    // command("time-test").await;

    // command("busybox sh basic/run-all.sh").await;

    // command("busybox echo run netperf_testcode.sh").await;
    // command("busybox sh netperf_testcode.sh").await;

    // command("busybox echo run busybox_testcode.sh").await;
    // command("busybox sh busybox_testcode.sh").await;

    // command("busybox echo run libctest_testcode.sh").await;
    // command("busybox sh libctest_testcode.sh").await;
    // command("runtest.exe -w entry-static.exe utime").await;
    // command("busybox ln -s /busybox /bin/cat").await;
    // command("./bin/cat libctest_testcode.sh").await;
    // command("busybox ls -l /bin").await;
    // command("busybox ln -s /busybox /bin/ln").await;
    // command("busybox ln -s /busybox /bin/wget").await;
    // command("busybox ln -s /busybox /bin/xz").await;
    // command("busybox ls -l /bin").await;
    // command("busybox sh init.sh").await;
    // command("busybox ls -l /bin").await;

    let scripts = scan_test_scripts();
    if scripts.iter().any(|script| script == "basic_testcode.sh") {
        run_test_script("basic_testcode.sh", "basic").await;
    } else {
        println!("No basic_testcode.sh found on root filesystem");
    }

    shutdown();
}
