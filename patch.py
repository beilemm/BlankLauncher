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
