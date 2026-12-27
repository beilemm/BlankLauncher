# Run from the Amethyst-iOS checkout: rename the app and add custom renderers.
def sub(path, old, new):
    s = open(path, encoding='utf-8').read()
    assert old in s, f'{path}: upstream changed, not found: {old!r}'
    open(path, 'w', encoding='utf-8').write(s.replace(old, new, 1))

sub('Natives/Info.plist', '<key>CFBundleDisplayName</key>\n\t<string>Amethyst</string>',
    '<key>CFBundleDisplayName</key>\n\t<string>Blank Launcher</string>')

P = 'Natives/LauncherPreferences.m'
HELPER = '''static NSArray* customRenderers(void) {
    NSString *dir = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"Frameworks"];
    NSArray *all = [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:nil];
    return [all filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"self BEGINSWITH 'librender_'"]] ?: @[];
}

NSArray* getRendererKeys('''
sub(P, 'NSArray* getRendererKeys(', HELPER)
sub(P, '    ].mutableCopy;\n\n    if (containsDefault) {\n        [array insertObject:@"(default)" atIndex:0];\n    }\n    \n',
       '    ].mutableCopy;\n    [array addObjectsFromArray:customRenderers()];\n\n    if (containsDefault) {\n        [array insertObject:@"(default)" atIndex:0];\n    }\n    \n')
sub(P, 'localize(@"preference.title.renderer.debug.zink", nil)\n    ].mutableCopy;',
       'localize(@"preference.title.renderer.debug.zink", nil)\n    ].mutableCopy;\n    [array addObjectsFromArray:customRenderers()];')

sub('Natives/egl_bridge.m', '} else if ([renderer isEqualToString:@ RENDERER_NAME_MTL_ANGLE]) {',
    '} else if ([renderer isEqualToString:@ RENDERER_NAME_MTL_ANGLE] || [renderer hasPrefix:@"librender_"]) {')
print('patched')

# Blank renderer: no GL context, the game/mod gets the raw CAMetalLayer.
E = 'Natives/egl_bridge.m'
BLANK = 'static BOOL isBlank(void) { const char *r = getenv("RENDERER"); return r && !strcmp(r, "librender_blank.dylib"); }\n\n'
sub(E, 'int pojavInitOpenGL() {', BLANK + 'int pojavInitOpenGL() {')
sub(E, 'if (clientAPI == GLFW_NO_API) {', 'if (clientAPI == GLFW_NO_API || isBlank()) {\n        if (isBlank()) dlopen("@rpath/librender_blank.dylib", RTLD_GLOBAL);')
sub(E, 'void pojavSwapBuffers() {\n', 'void pojavSwapBuffers() {\n    if (isBlank()) return;\n')
import re
s = open(E).read()
s, n = re.subn(r'(void pojavMakeCurrent\([^)]*\) \{\n)', r'\1    if (isBlank()) return;\n', s)
assert n == 1
s = s.replace('if (!br_swap_interval) return;', 'if (isBlank() || !br_swap_interval) return;')
open(E, 'w').write(s)

# Theme: Material-style accent colour.
sub('Natives/SceneDelegate.m', '[self.window makeKeyAndVisible];',
    'self.window.tintColor = [UIColor colorWithRed:0.56 green:0.45 blue:0.93 alpha:1];\n    [self.window makeKeyAndVisible];')
print('blank renderer + theme patched')

# User renderers: drop librender_*.dylib into <app folder>/renderers with the Files app.
sub('Natives/LauncherPreferences.m', 'return [all filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"self BEGINSWITH \'librender_\'"]] ?: @[];',
    '''NSString *user = [NSString stringWithFormat:@"%s/renderers", (getenv("POJAV_HOME") ?: getenv("AME_HOME"))];
    [NSFileManager.defaultManager createDirectoryAtPath:user withIntermediateDirectories:YES attributes:nil error:nil];
    NSMutableOrderedSet *set = [NSMutableOrderedSet orderedSetWithArray:all ?: @[]];
    [set addObjectsFromArray:[NSFileManager.defaultManager contentsOfDirectoryAtPath:user error:nil] ?: @[]];
    return [set.array filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"self BEGINSWITH 'librender_' AND self ENDSWITH '.dylib'"]];''')
sub(E, '''    JNI_LWJGL_changeRenderer(renderer.UTF8String);
    // Preload renderer library
    dlopen([NSString stringWithFormat:@"@rpath/%@", renderer].UTF8String, RTLD_GLOBAL);''',
'''    NSString *user = [NSString stringWithFormat:@"%s/renderers/%@", (getenv("POJAV_HOME") ?: getenv("AME_HOME")), renderer];
    BOOL isUser = [NSFileManager.defaultManager fileExistsAtPath:user];
    NSString *lib = isUser ? user : [NSString stringWithFormat:@"@rpath/%@", renderer];
    JNI_LWJGL_changeRenderer(isUser ? user.UTF8String : renderer.UTF8String);
    // Preload renderer library
    // MobileGL-type renderers expect Vulkan symbols to be loaded already.
    if (isUser && !dlopen("@rpath/libMoltenVK.dylib", RTLD_NOW | RTLD_GLOBAL)) NSLog(@"[Renderer] MoltenVK: %s", dlerror());
    if (!dlopen(lib.UTF8String, RTLD_GLOBAL)) NSLog(@"[Renderer] dlopen failed: %s", dlerror());''')
print('user renderers patched')

# In-app import buttons for renderer dylibs and mods.
V = 'Natives/LauncherPreferencesViewController.m'
sub(V, '#import "utils.h"\n', '#import "utils.h"\n#import "PLProfiles.h"\n')
items = ''.join(f'''            @{{@"key": @"{k}",
              @"icon": @"{i}",
              @"type": self.typeButton,
              @"enableCondition": whenNotInGame,
              @"action": ^void(){{ [self pickImport:@"{e}"]; }}
            }},
''' for k, i, e in (('import_dylib', 'square.and.arrow.down', 'dylib'), ('import_mod', 'puzzlepiece', 'jar')))
sub(V, '            @{@"key": @"resolution",', items + '            @{@"key": @"resolution",')
METHODS = r'''static NSString *importExt;

- (void)pickImport:(NSString *)ext {
    importExt = ext;
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc]
        initWithDocumentTypes:@[@"public.data"] inMode:UIDocumentPickerModeImport];
    p.delegate = (id)self;
    p.allowsMultipleSelection = YES;
    [self presentViewController:p animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)picker didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    BOOL dylib = [importExt isEqualToString:@"dylib"];
    NSString *dir = dylib ? [NSString stringWithFormat:@"%s/renderers", (getenv("POJAV_HOME") ?: getenv("AME_HOME"))]
        : [NSString stringWithFormat:@"%s/instances/%@/%@/mods", (getenv("POJAV_HOME") ?: getenv("AME_HOME")),
            getPrefObject(@"general.game_directory"), [PLProfiles resolveKeyForCurrentProfile:@"gameDir"]].stringByStandardizingPath;
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSUInteger n = 0;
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
        dylib ? @". Pick it under Renderer and turn on \"Keep attached to StikDebug\"." : @"."]);
}

@end'''
s = open(V).read()
i = s.rindex('@end')
open(V, 'w').write(s[:i] + METHODS + s[i+4:])
import glob
for f in glob.glob('Natives/resources/en.lproj/Localizable.strings') + glob.glob('Natives/resources/vi.lproj/Localizable.strings'):
    vi = 'vi.lproj' in f
    with open(f, 'a', encoding='utf-8') as out:
        out.write('\n"preference.title.import_dylib" = "%s";\n' % 'Import renderer (.dylib)')
        out.write('"preference.title.import_mod" = "%s";\n' % 'Import mods (.jar)')
print('import buttons patched')
