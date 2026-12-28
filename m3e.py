# Run after patch.py and ely.py, from the Amethyst-iOS checkout: Material 3 Expressive + English-only build.
import glob, os, shutil

KIT = os.path.dirname(os.path.abspath(__file__))

def sub(path, old, new):
    s = open(path, encoding='utf-8').read()
    assert old in s, f'{path}: upstream changed, not found: {old!r}'
    open(path, 'w', encoding='utf-8').write(s.replace(old, new, 1))

for f in ('m3e/M3E.h', 'm3e/M3E.m', 'm3e/BLHome.h', 'm3e/BLHome.m', 'swift/BLBridge.h'):
    shutil.copy(os.path.join(KIT, f), os.path.join('Natives', os.path.basename(f)))
sub('Natives/CMakeLists.txt', '  LauncherSplitViewController.m\n', '  LauncherSplitViewController.m\n  M3E.m\n  BLHome.m\n')

S = 'Natives/SceneDelegate.m'
sub(S, '#import "utils.h"\n', '#import "utils.h"\n#import "M3E.h"\n#import "BLHome.h"\n')
sub(S, '[self.window makeKeyAndVisible];', 'M3EApply(self.window);\n    [self.window makeKeyAndVisible];\n    BLShowHome(self.window);')

N = 'Natives/LauncherNavigationController.m'
sub(N, '#import "utils.h"\n', '#import "utils.h"\n#import "M3E.h"\n')
sub(N, '        [targetToolbar addSubview:self.buttonInstall];\n',
       '        [targetToolbar addSubview:self.buttonInstall];\n        M3EStyleButton(self.buttonInstall);\n')
sub(N, '    self.progressViewMain.hidden = YES;\n',
       '    self.progressViewMain.hidden = YES;\n    M3EStyleProgress(self.progressViewMain);\n')

# SwiftUI home screen as the first sidebar item.
L = 'Natives/LauncherMenuViewController.m'
sub(L, '#import "utils.h"\n', '#import "utils.h"\n#import "BLHome.h"\n')
sub(L, '        [LauncherMenuCustomItem vcClass:LauncherNewsViewController.class],\n',
       '        [LauncherMenuCustomItem vcClass:BLHomeViewController.class],\n        [LauncherMenuCustomItem vcClass:LauncherNewsViewController.class],\n')
sub(L, 'indexPathForRow:1 inSection:0];\n    [self.tableView selectRowAtIndexPath:indexPath animated:YES',
       'indexPathForRow:0 inSection:0];\n    [self.tableView selectRowAtIndexPath:indexPath animated:YES')
sub(L, 'self.lastSelectedIndex = 1;', 'self.lastSelectedIndex = 0;')
# The classic toolbar is hidden on the home screen, so do not depend on its view being in a window.
sub(N, 'UIKit_launchMinecraftSurfaceVC(self.view.window, metadata);',
       'UIKit_launchMinecraftSurfaceVC(self.view.window ?: UIWindow.mainWindow, metadata);')

# Imported renderers: LWJGL loads OpenGL before the window exists, so give Java the full path.
J = 'Natives/JavaLauncher.m'
sub(J, '        margv[++margc] = [NSString stringWithFormat:@"-Dorg.lwjgl.opengl.libname=%s", glLibName].UTF8String;\n',
    """        NSString *glPath = @(glLibName);
        NSString *userLib = [NSString stringWithFormat:@"%s/renderers/%s", getenv("POJAV_HOME"), glLibName];
        if ([NSFileManager.defaultManager fileExistsAtPath:userLib]) {
            glPath = userLib;
            if (!dlopen("@rpath/libMoltenVK.dylib", RTLD_NOW | RTLD_GLOBAL)) NSLog(@"[Renderer] MoltenVK: %s", dlerror());
            if (!dlopen(userLib.UTF8String, RTLD_GLOBAL)) NSLog(@"[Renderer] cannot load %@: %s", userLib, dlerror());
        }
        margv[++margc] = [NSString stringWithFormat:@"-Dorg.lwjgl.opengl.libname=%@", glPath].UTF8String;
""")

# This branch sets POJAV_HOME; AME_HOME (used by patch.py and ely.py) only exists on upstream main.
sources = glob.glob('Natives/**/*.m', recursive=True)
pojav = any('setenv("POJAV_HOME"' in open(f, encoding='utf-8', errors='replace').read() for f in sources)
print('home variable:', 'POJAV_HOME' if pojav else 'AME_HOME')
for f in sources if pojav else []:
    s = open(f, encoding='utf-8').read()
    if 'getenv("AME_HOME")' in s:
        open(f, 'w', encoding='utf-8').write(s.replace('getenv("AME_HOME")', 'getenv("POJAV_HOME")'))

# Turn off Liquid Glass so iOS 26 does not draw its own style over the Material one.
P = 'Natives/Info.plist'
if 'UIDesignRequiresCompatibility' not in open(P, encoding='utf-8').read():
    sub(P, '<key>CFBundleDisplayName</key>', '<key>UIDesignRequiresCompatibility</key>\n\t<true/>\n\t<key>CFBundleDisplayName</key>')

# English-only app.
for d in glob.glob('Natives/resources/*.lproj'):
    if os.path.basename(d) != 'en.lproj':
        shutil.rmtree(d)
print('material 3 expressive + english patched')
