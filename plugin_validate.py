# Run after patch.py, from the Amethyst-iOS checkout: validates imported renderer
# dylibs with a real dlopen() test at import time, instead of discovering a bad
# plugin only when the player selects it in-game.
def sub(path, old, new):
    s = open(path, encoding='utf-8').read()
    assert old in s, f'{path}: upstream changed, not found: {old!r}'
    open(path, 'w', encoding='utf-8').write(s.replace(old, new, 1))

V = 'Natives/LauncherPreferencesViewController.m'

sub(V, '#import "utils.h"\n', '#import "utils.h"\n#import <dlfcn.h>\n')

sub(V, '''    NSUInteger n = 0;
    for (NSURL *url in urls) {
        NSString *name = url.lastPathComponent;
        if (![name.pathExtension.lowercaseString isEqualToString:importExt]) continue;
        if (dylib && ![name hasPrefix:@"librender_"]) name = [@"librender_" stringByAppendingString:name];
        NSString *dst = [dir stringByAppendingPathComponent:name];
        [fm removeItemAtPath:dst error:nil];
        if ([fm copyItemAtPath:url.path toPath:dst error:nil]) n++;
    }
    [(NSMutableArray *)self.rendererKeys setArray:getRendererKeys(NO)];
    [(NSMutableArray *)self.rendererList setArray:getRendererNames(NO)];
    showDialog(@"Import", [NSString stringWithFormat:@"%lu .%@ file(s) imported%@", (unsigned long)n, importExt,
        dylib ? @". Pick it under Renderer and turn on \\"Keep attached to StikDebug\\"." : @"."]);
}''', '''    NSUInteger n = 0;
    NSMutableArray<NSString *> *failures = [NSMutableArray array];
    for (NSURL *url in urls) {
        NSString *name = url.lastPathComponent;
        if (![name.pathExtension.lowercaseString isEqualToString:importExt]) continue;
        if (dylib && ![name hasPrefix:@"librender_"]) name = [@"librender_" stringByAppendingString:name];
        NSString *dst = [dir stringByAppendingPathComponent:name];
        [fm removeItemAtPath:dst error:nil];
        if (![fm copyItemAtPath:url.path toPath:dst error:nil]) continue;
        if (dylib) {
            // MoltenVK is a runtime dependency for many custom renderers; load it first so
            // a missing-symbol failure here reflects the renderer itself, not a missing dependency.
            dlopen("@rpath/libMoltenVK.dylib", RTLD_NOW | RTLD_GLOBAL);
            void *h = dlopen(dst.UTF8String, RTLD_NOW);
            if (!h) {
                NSString *err = @(dlerror() ?: "unknown dlopen error");
                [failures addObject:[NSString stringWithFormat:@"%@: %@", name, err]];
                [fm removeItemAtPath:dst error:nil];
                continue;
            }
            dlclose(h);
        }
        n++;
    }
    [(NSMutableArray *)self.rendererKeys setArray:getRendererKeys(NO)];
    [(NSMutableArray *)self.rendererList setArray:getRendererNames(NO)];
    NSString *failMsg = failures.count ? [NSString stringWithFormat:@"\\n\\nFailed (%lu): %@",
        (unsigned long)failures.count, [failures componentsJoinedByString:@"\\n"]] : @"";
    showDialog(@"Import", [NSString stringWithFormat:@"%lu .%@ file(s) imported%@%@", (unsigned long)n, importExt,
        dylib ? @". Pick it under Renderer and turn on \\"Keep attached to StikDebug\\"." : @".", failMsg]);
}''')
print('plugin import validation patched')
