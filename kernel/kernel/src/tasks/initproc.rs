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

use fs::pathbuf::PathBuf;

use crate::tasks::add_user_task_with_cwd;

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

#[derive(Clone)]
struct TestScript {
    path: String,
    group: String,
    work_dir: PathBuf,
}

async fn command_in_dir(work_dir: PathBuf, cmd: &str) -> Option<usize> {
    let mut args: Vec<&str> = cmd.split(" ").filter(|x| *x != "").collect();
    debug!("cmd: {}  args: {:?}", cmd, args);
    let filename = args.drain(..1).last().unwrap();
    let file_path = work_dir.join(filename);
    match File::open(file_path, OpenFlags::RDONLY) {
        Ok(_) => {
            info!("exec: {}", filename);
            let mut args_extend = vec![filename];
            args_extend.extend(args.into_iter());
            let task_id =
                add_user_task_with_cwd(work_dir, &filename, args_extend, Vec::new()).await;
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

async fn script_command(script: &TestScript) -> Option<usize> {
    let work_dir = script.work_dir.clone();
    let script_path = script.path.as_str();
    let cmd = String::from("busybox sh ") + script_path;
    match command_in_dir(work_dir.clone(), &cmd).await {
        Some(code) => Some(code),
        None => {
            let fallback = String::from("/busybox sh ") + script_path;
            command_in_dir(work_dir, &fallback).await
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

fn scan_test_scripts_in(dir_path: &str) -> Vec<TestScript> {
    let Ok(dir) = File::open(dir_path, OpenFlags::DIRECTORY) else {
        return Vec::new();
    };
    let Ok(entries) = dir.read_dir() else {
        return Vec::new();
    };
    let work_dir = PathBuf::from(dir_path);

    entries
        .into_iter()
        .filter(|entry| entry.file_type == FileType::File)
        .filter_map(|entry| {
            let name = entry.filename;
            let group = test_group(&name)?.to_string();
            let path = work_dir.join(&name).path();
            Some(TestScript {
                path,
                group,
                work_dir: work_dir.clone(),
            })
        })
        .collect()
}

fn scan_test_scripts() -> Vec<TestScript> {
    let mut scripts = scan_test_scripts_in("/");
    let Ok(root) = File::open("/", OpenFlags::DIRECTORY) else {
        return scripts;
    };
    let Ok(entries) = root.read_dir() else {
        return scripts;
    };

    for entry in entries {
        if entry.file_type != FileType::Directory || entry.filename.starts_with("._") {
            continue;
        }
        let dir_path = PathBuf::empty().join(&entry.filename).path();
        scripts.extend(scan_test_scripts_in(&dir_path));
    }

    scripts
}

async fn run_test_script(script: &TestScript) {
    let script_prints_markers = script_contains_markers(&script.path);
    if !script_prints_markers {
        println!("#### OS COMP TEST GROUP START {} ####", script.group);
    }

    let exit_code = script_command(script).await;
    if let Some(code) = exit_code {
        info!("test script {} exited with {}", script.path, code);
    } else {
        println!("test script {} could not be run", script.path);
    }

    if !script_prints_markers {
        println!("#### OS COMP TEST GROUP END {} ####", script.group);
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

    let mut scripts = scan_test_scripts();
    if scripts.iter().any(|script| script.group == "basic") {
        scripts.retain(|script| script.group == "basic");
        scripts.sort_by(|left, right| left.path.cmp(&right.path));
        for script in scripts.iter() {
            run_test_script(script).await;
        }
    } else {
        println!("No basic_testcode.sh found on root filesystem");
    }

    shutdown();
}
