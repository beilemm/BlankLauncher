// Dual-mapped JIT: one physical region, an RX view (execute) and an RW view (write).
// iOS keeps the low 4 GB unmapped (__PAGEZERO), so "low" means just above it.
#import <Foundation/Foundation.h>
#import <sys/mman.h>
#import <mach/mach.h>
#import <libkern/OSCacheControl.h>

// StikDebug universal.js protocol. Without that script attached, this stops or crashes the app.
__attribute__((naked, noinline)) static void *JIT26Prepare(void *addr, size_t len) {
    __asm__("mov x16, #1\n brk #0xf00d\n ret");
}

static NSString *DualJITTest(void) {
    size_t len = 4 * vm_page_size;
    void *rx = MAP_FAILED;
    for (uintptr_t hint = 0x120000000; hint < 0x200000000; hint += 0x10000000) {
        rx = mmap((void *)hint, len, PROT_READ | PROT_EXEC, MAP_PRIVATE | MAP_ANON, -1, 0);
        if (rx == MAP_FAILED) continue;
        if ((uintptr_t)rx < 0x200000000) break;
        munmap(rx, len);
        rx = MAP_FAILED;
    }
    if (rx == MAP_FAILED) return @"No low RX region available";
    if (@available(iOS 26.0, *)) {
        if (!JIT26Prepare(rx, len)) { munmap(rx, len); return @"Debugger refused the region"; }
    }
    vm_address_t rw = 0;
    vm_prot_t cur, max;
    kern_return_t kr = vm_remap(mach_task_self(), &rw, len, 0, VM_FLAGS_ANYWHERE, mach_task_self(),
                                (vm_address_t)rx, FALSE, &cur, &max, VM_INHERIT_NONE);
    if (kr == KERN_SUCCESS) kr = vm_protect(mach_task_self(), rw, len, FALSE, VM_PROT_READ | VM_PROT_WRITE);
    if (kr != KERN_SUCCESS) {
        if (rw) vm_deallocate(mach_task_self(), rw, len);
        munmap(rx, len);
        return [NSString stringWithFormat:@"RW alias failed: %d", kr];
    }
    uint32_t code[] = { 0x52800540, 0xD65F03C0 }; // mov w0, #42; ret
    memcpy((void *)rw, code, sizeof(code));
    sys_icache_invalidate(rx, sizeof(code));
    int result = ((int (*)(void))rx)();
    NSString *msg = [NSString stringWithFormat:@"RX %p RW %p result %d", rx, (void *)rw, result];
    vm_deallocate(mach_task_self(), rw, len);
    munmap(rx, len);
    return msg;
}
