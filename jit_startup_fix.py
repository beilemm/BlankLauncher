# Experimental: port ghb997/amethyst-ios-jit-fix's startup-order fix (originally written
# against herbrine8403/Amethyst-iOS-MyRemastered 5.1.0) onto this AngelAuraMC checkout.
# Anchored on code + NSLog text (shared across forks), not the fork-specific Chinese
# comments, so a mismatch fails loudly here instead of silently building a no-op patch.
def sub(path, old, new):
    s = open(path, encoding='utf-8').read()
    assert old in s, f'{path}: anchor not found (this fork may differ) -- {old!r}'
    open(path, 'w', encoding='utf-8').write(s.replace(old, new, 1))

OLD_COND = 'DeviceHasJITFlags(JIT_FLAG_FORCE_MIRRORED | JIT_FLAG_HAS_TXM)'
NEW_COND = 'DeviceNeedsDebugJITMapping()'

# --- LauncherRightPanelViewController.m ---
F = 'Natives/LauncherRightPanelViewController.m'
sub(F, f'if (enabled && {OLD_COND} &&\n        !JIT26IsLikelyDebuggerKeepAttached()) {{\n        self.jitStatusLabel.text = localize(@"i18n_str_jit26_pending", nil);',
       f'if (enabled && {NEW_COND} &&\n        !JIT26IsLikelyDebuggerKeepAttached()) {{\n        self.jitStatusLabel.text = localize(@"i18n_str_jit26_pending", nil);')
sub(F, '- (void)invokeAfterJITEnabled:(void(^)(void))handler {\n    BOOL hasTrollStoreJIT',
       '- (void)invokeAfterJITEnabled:(void(^)(void))handler {\n    DeviceGetJITFlags(YES);\n    BOOL hasTrollStoreJIT')
sub(F, f'if ({OLD_COND} &&\n            !JIT26IsLikelyDebuggerKeepAttached() &&\n            !getPrefBool(@"debug.jit26_script_disable")) {{\n            NSLog(@"[JIT] [RightPanel] CS_DEBUGGED set but no live JIT26 debugger',
       f'if ({NEW_COND} &&\n            !JIT26IsLikelyDebuggerKeepAttached() &&\n            !getPrefBool(@"debug.jit26_script_disable")) {{\n            NSLog(@"[JIT] [RightPanel] CS_DEBUGGED set but no live JIT26 debugger')
sub(F, 'NSLog(@"[JIT] [RightPanel] JIT enabled with live JIT26 debugger, launching directly");',
       'NSLog(@"[JIT] [RightPanel] JIT flag set; continuing to JVM script verification (needsDebugMapping=%d)", DeviceNeedsDebugJITMapping());')
sub(F, f'if (ok) {{\n                // 后台态 dismiss 的 completion 可能悬空，completion:nil + 直接执行。\n                [alert dismissViewControllerAnimated:YES completion:nil];',
       f'if (ok) {{\n                DeviceGetJITFlags(YES);\n                [alert dismissViewControllerAnimated:YES completion:nil];')
sub(F, f'if ({OLD_COND} &&\n                    !JIT26IsLikelyDebuggerKeepAttached() &&\n                    !getPrefBool(@"debug.jit26_script_disable")) {{\n                    NSLog(@"[JIT] [RightPanel] wait satisfied',
       f'if ({NEW_COND} &&\n                    !JIT26IsLikelyDebuggerKeepAttached() &&\n                    !getPrefBool(@"debug.jit26_script_disable")) {{\n                    NSLog(@"[JIT] [RightPanel] wait satisfied')
print('RightPanel patched')

# --- LauncherNavigationController.m ---
F = 'Natives/LauncherNavigationController.m'
sub(F, '- (void)invokeAfterJITEnabled:(void(^)(void))handler {\n',
       '- (void)invokeAfterJITEnabled:(void(^)(void))handler {\n    DeviceGetJITFlags(YES);\n', )
sub(F, f'if ({OLD_COND} &&\n            !JIT26IsLikelyDebuggerKeepAttached() &&\n            !getPrefBool(@"debug.jit26_script_disable")) {{\n            NSLog(@"[JIT] [NavCtrl] CS_DEBUGGED set but no live JIT26 debugger',
       f'if ({NEW_COND} &&\n            !JIT26IsLikelyDebuggerKeepAttached() &&\n            !getPrefBool(@"debug.jit26_script_disable")) {{\n            NSLog(@"[JIT] [NavCtrl] CS_DEBUGGED set but no live JIT26 debugger')
sub(F, 'NSLog(@"[JIT] [NavCtrl] JIT enabled with live JIT26 debugger, launching directly");',
       'NSLog(@"[JIT] [NavCtrl] JIT flag set; continuing to JVM script verification (needsDebugMapping=%d)", DeviceNeedsDebugJITMapping());')
sub(F, f'if (ok) {{\n                [alert dismissViewControllerAnimated:YES completion:nil];\n                if ({OLD_COND} &&\n                    !JIT26IsLikelyDebuggerKeepAttached() &&\n                    !getPrefBool(@"debug.jit26_script_disable")) {{\n                    NSLog(@"[JIT] [NavCtrl] wait satisfied',
       f'if (ok) {{\n                DeviceGetJITFlags(YES);\n                [alert dismissViewControllerAnimated:YES completion:nil];\n                if ({NEW_COND} &&\n                    !JIT26IsLikelyDebuggerKeepAttached() &&\n                    !getPrefBool(@"debug.jit26_script_disable")) {{\n                    NSLog(@"[JIT] [NavCtrl] wait satisfied')
print('NavigationController patched')

# --- DownloadViewController.m ---
F = 'Natives/DownloadViewController.m'
sub(F, '- (void)invokeAfterJITEnabled:(void(^)(void))handler {\n    BOOL hasTrollStoreJIT',
       '- (void)invokeAfterJITEnabled:(void(^)(void))handler {\n    DeviceGetJITFlags(YES);\n    BOOL hasTrollStoreJIT')
sub(F, f'if ({OLD_COND} &&\n            !JIT26IsLikelyDebuggerKeepAttached() &&\n            !getPrefBool(@"debug.jit26_script_disable")) {{\n            NSLog(@"[JIT] [DownloadVC] CS_DEBUGGED set but no live JIT26 debugger',
       f'if ({NEW_COND} &&\n            !JIT26IsLikelyDebuggerKeepAttached() &&\n            !getPrefBool(@"debug.jit26_script_disable")) {{\n            NSLog(@"[JIT] [DownloadVC] CS_DEBUGGED set but no live JIT26 debugger')
sub(F, 'NSLog(@"[JIT] [DownloadVC] JIT enabled with live JIT26 debugger, launching directly");',
       'NSLog(@"[JIT] [DownloadVC] JIT flag set; continuing to JVM script verification (needsDebugMapping=%d)", DeviceNeedsDebugJITMapping());')
sub(F, f'if ({OLD_COND} &&\n                    !JIT26IsLikelyDebuggerKeepAttached() &&\n                    !getPrefBool(@"debug.jit26_script_disable")) {{\n                    NSLog(@"[JIT] [DownloadVC] wait satisfied',
       f'DeviceGetJITFlags(YES);\n                if ({NEW_COND} &&\n                    !JIT26IsLikelyDebuggerKeepAttached() &&\n                    !getPrefBool(@"debug.jit26_script_disable")) {{\n                    NSLog(@"[JIT] [DownloadVC] wait satisfied')
print('DownloadViewController patched')

# --- JavaLauncher.m ---
F = 'Natives/JavaLauncher.m'
sub(F, f'if ({OLD_COND} &&\n        !JIT26IsLikelyDebuggerKeepAttached() &&\n        !getPrefBool(@"debug.jit26_script_disable")) {{\n        NSLog(@"[JIT] [Headless] Task139',
       f'if (requiresDebugJITMapping &&\n        !JIT26IsLikelyDebuggerKeepAttached() &&\n        !getPrefBool(@"debug.jit26_script_disable")) {{\n        NSLog(@"[JIT] [Headless] Task139')
print('JavaLauncher patched')
