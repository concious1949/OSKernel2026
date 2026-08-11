/// 用户态动态链接用户程序的偏移
pub const USER_DYN_ADDR: usize = 0x20000000;

/// 动态链接器 (ld.so) 加载地址 — 双 ELF 映射模式下与主程序分离
pub const USER_LDR_ADDR: usize = 0x40000000;

/// 用户态栈顶
pub const USER_STACK_TOP: usize = 0x8000_0000;

/// 用户栈初始大小
pub const USER_STACK_INIT_SIZE: usize = 0x20000;
