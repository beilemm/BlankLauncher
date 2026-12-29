#import <dlfcn.h>
#import <mach-o/fat.h>
#import <mach-o/loader.h>
#import "BLHome.h"
#import "AccountListViewController.h"
#import "LauncherMenuViewController.h"
#import "LauncherPreferences.h"
#import "MinecraftResourceDownloadTask.h"
#import "PLProfiles.h"
#import "authenticator/BaseAuthenticator.h"
#import "ios_uikit_bridge.h"
#import "installer/FabricInstallViewController.h"
#import "installer/modpack/ModrinthAPI.h"
#import "LauncherPrefManageJREViewController.h"
#import "LauncherPrefGameDirViewController.h"
#import "UnzipKit.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "utils.h"

@interface BLHomeViewController () <UIDocumentPickerDelegate>
@property(nonatomic) NSString *importExtension;
@property(nonatomic) NSProgress *javaProgress;
@end

// Implemented upstream; used to install an imported runtime.
@interface LauncherPrefManageJREViewController (BLExtract)
+ (NSString *)extractTarXZ:(NSString *)inPath to:(NSString *)outPath progress:(NSProgress *)progress
    fileProgress:(NSProgress *)fileProgress fileCallback:(void(^)(NSString *name))fileCallback;
@end

void BLShowHome(UIWindow *window) {
    if (@available(iOS 16.0, *)) {} else return; // iOS 14-15 keeps the classic UI
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *root = window.rootViewController;
        UIViewController *detail = [root isKindOfClass:UISplitViewController.class]
            ? ((UISplitViewController *)root).viewControllers.lastObject : nil;
        if (![detail isKindOfClass:UINavigationController.class]) {
            NSLog(@"[BlankUI] cannot show home, unexpected root %@", root);
            return;
        }
        [(UINavigationController *)detail setViewControllers:@[[BLHomeViewController new]] animated:NO];
    });
}

// dyld only loads arm64 binaries built for iOS; macOS or Android natives are rejected here.
static BOOL BLIsIOSLibrary(NSData *data) {
    const uint8_t *bytes = data.bytes;
    size_t start = 0, length = data.length;
    if (length < sizeof(struct fat_header)) return NO;
    const struct fat_header *fat = (const void *)bytes;
    if (OSSwapBigToHostInt32(fat->magic) == FAT_MAGIC) {
        const struct fat_arch *arch = (const void *)(fat + 1);
        uint32_t count = OSSwapBigToHostInt32(fat->nfat_arch);
        BOOL found = NO;
        for (uint32_t i = 0; i < count && sizeof(*fat) + (i + 1) * sizeof(*arch) <= data.length; i++) {
            if (OSSwapBigToHostInt32(arch[i].cputype) != CPU_TYPE_ARM64) continue;
            start = OSSwapBigToHostInt32(arch[i].offset);
            found = YES;
            break;
        }
        if (!found || start >= data.length) return NO;
        length = data.length - start;
    }
    if (length < sizeof(struct mach_header_64)) return NO;
    const struct mach_header_64 *header = (const void *)(bytes + start);
    if (header->magic != MH_MAGIC_64 || header->cputype != CPU_TYPE_ARM64) return NO;
    size_t offset = sizeof(*header);
    for (uint32_t i = 0; i < header->ncmds && offset + sizeof(struct load_command) <= length; i++) {
        const struct load_command *command = (const void *)(bytes + start + offset);
        if (command->cmdsize < sizeof(*command) || offset + command->cmdsize > length) break;
        if (command->cmd == LC_VERSION_MIN_IPHONEOS) return YES;
        if (command->cmd == LC_BUILD_VERSION && command->cmdsize >= sizeof(struct build_version_command)) {
            return ((const struct build_version_command *)command)->platform == PLATFORM_IOS;
        }
        offset += command->cmdsize;
    }
    return NO;
}

@implementation BLHomeViewController

- (instancetype)init {
    self = [super init];
    self.title = @"Play";
    return self;
}
- (NSString *)imageName { return @"MenuProfiles"; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    Class factory = Nil;
    if (@available(iOS 16.0, *)) {
        NSString *lib = [NSBundle.mainBundle.privateFrameworksPath stringByAppendingPathComponent:@"libBlankUI.dylib"];
        if (dlopen(lib.UTF8String, RTLD_NOW)) factory = NSClassFromString(@"BLUIFactory");
        else NSLog(@"[BlankUI] %s", dlerror());
    }
    if (!factory) {
        UILabel *label = [[UILabel alloc] initWithFrame:self.view.bounds];
        label.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        label.numberOfLines = 0;
        label.textAlignment = NSTextAlignmentCenter;
        label.text = @"The new home screen needs iOS 16 or later.\nUse Profiles in the sidebar instead.";
        [self.view addSubview:label];
        return;
    }
    UIViewController *host = [factory performSelector:NSSelectorFromString(@"controller:") withObject:self];
    [self addChildViewController:host];
    host.view.frame = self.view.bounds;
    host.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:host.view];
    [host didMoveToParentViewController:self];
}

// The Material shell is full screen: hide the classic sidebar, bar and toolbar while it is visible.
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:animated];
    [self.navigationController setToolbarHidden:YES animated:animated];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    self.splitViewController.presentsWithGesture = NO;
    self.splitViewController.preferredDisplayMode = UISplitViewControllerDisplayModeSecondaryOnly;
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    self.splitViewController.presentsWithGesture = YES;
    [self.navigationController setNavigationBarHidden:NO animated:animated];
}

#pragma mark BLBackend

- (NSString *)accountName { return BaseAuthenticator.current.authData[@"username"]; }
- (MinecraftResourceDownloadTask *)task { return [self.navigationController valueForKey:@"task"]; }
- (BOOL)busy { return [self task] != nil; }
- (double)progressFraction { return [self task].progress.fractionCompleted; }
- (NSString *)statusText {
    UILabel *label = [self.navigationController valueForKey:@"progressText"];
    return label.text ?: @"";
}

- (void)showAccountsFrom:(UIView *)view {
    AccountListViewController *vc = [AccountListViewController new];
    vc.whenDelete = ^(NSString *name) {
        if ([name isEqualToString:getPrefObject(@"internal.selected_account")]) {
            BaseAuthenticator.current = nil;
            setPrefObject(@"internal.selected_account", @"");
            [sidebarViewController updateAccountInfo];
        }
    };
    vc.whenItemSelected = ^{
        setPrefObject(@"internal.selected_account", BaseAuthenticator.current.authData[@"username"]);
        [sidebarViewController updateAccountInfo];
    };
    vc.modalPresentationStyle = UIModalPresentationPopover;
    vc.preferredContentSize = CGSizeMake(350, 250);
    vc.popoverPresentationController.sourceView = view;
    vc.popoverPresentationController.sourceRect = view.bounds;
    vc.popoverPresentationController.delegate = (id)vc;
    [self presentViewController:vc animated:YES completion:nil];
}

- (NSString *)profileForVersion:(NSString *)version {
    NSString *name = [@"Minecraft " stringByAppendingString:version];
    PLProfiles *profiles = PLProfiles.current;
    if (!profiles.profiles[name]) {
        profiles.profiles[name] = [@{@"name": name, @"lastVersionId": version} mutableCopy];
    }
    return name;
}
- (void)playVersion:(NSString *)version {
    [self playProfile:[self profileForVersion:version]];
}

// Isolation gives a profile its own folder, so mods, saves and configs are not shared.
// Custom game folders set by the player are left alone. Turning it off never deletes files.
- (void)applyIsolation:(NSString *)name {
    NSMutableDictionary *profile = (id)PLProfiles.current.profiles[name];
    if (!profile) return;
    BOOL on = [NSUserDefaults.standardUserDefaults boolForKey:@"blank.isolate"];
    NSString *dir = profile[@"gameDir"];
    if (on && (dir.length == 0 || [dir isEqualToString:@"."])) {
        NSString *safe = [name stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
        if ([safe hasPrefix:@"."]) safe = [@"_" stringByAppendingString:safe];
        profile[@"gameDir"] = [@"./isolated/" stringByAppendingString:safe];
        NSString *path = [NSString stringWithFormat:@"%s/instances/%@/isolated/%@", (getenv("POJAV_HOME") ?: getenv("AME_HOME")),
            getPrefObject(@"general.game_directory"), safe].stringByStandardizingPath;
        [NSFileManager.defaultManager createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:nil];
    } else if (!on && [dir hasPrefix:@"./isolated/"]) {
        [profile removeObjectForKey:@"gameDir"];
    }
}
- (void)selectProfile:(NSString *)name {
    PLProfiles *profiles = PLProfiles.current;
    if (!profiles.profiles[name]) return;
    [self applyIsolation:name];
    profiles.selectedProfileName = name;
    [profiles save];
}
- (void)selectVersion:(NSString *)version {
    [self selectProfile:[self profileForVersion:version]];
}
- (NSString *)selectedProfile { return PLProfiles.current.selectedProfileName ?: @""; }
- (NSString *)versionOfProfile:(NSString *)name {
    NSDictionary *profile = (id)PLProfiles.current.profiles[name];
    return profile[@"lastVersionId"] ?: @"";
}

// Ids look like "26.3", "26.4.1" or "fabric-loader-0.20.1-26.3-pre1".
- (BOOL)needsSDL3:(NSString *)version {
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:@"(?<![\\d.])(2[6-9])\\.(\\d+)" options:0 error:nil];
    NSTextCheckingResult *match = [regex firstMatchInString:version options:0 range:NSMakeRange(0, version.length)];
    if (!match) return NO;
    int major = [version substringWithRange:[match rangeAtIndex:1]].intValue;
    return major > 26 || [version substringWithRange:[match rangeAtIndex:2]].intValue >= 3;
}
- (void)playProfile:(NSString *)name {
    if ([self task]) return;
    if (!BaseAuthenticator.current) {
        [self showAccountsFrom:self.view];
        return;
    }
    PLProfiles *profiles = PLProfiles.current;
    if (!profiles.profiles[name]) return;
    NSString *sdl = [NSBundle.mainBundle.privateFrameworksPath stringByAppendingPathComponent:@"lwjgl34/libSDL3.dylib"];
    if ([self needsSDL3:[self versionOfProfile:name]] && ![NSFileManager.defaultManager fileExistsAtPath:sdl]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"SDL3 required"
            message:@"Minecraft 26.3 and newer need SDL3, which this build does not include. It will probably not start."
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Launch anyway" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [self launchProfile:name];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    [self launchProfile:name];
}
- (void)launchProfile:(NSString *)name {
    if ([self task]) return;
    PLProfiles *profiles = PLProfiles.current;
    // The Renderer screen is the single source of truth, so drop any per-profile override.
    [profiles.profiles[name] removeObjectForKey:@"renderer"];
    [self ensureRenderer];
    [self applyIsolation:name];
    profiles.selectedProfileName = name;
    [profiles save];
    UITextField *field = [self.navigationController valueForKey:@"versionTextField"];
    field.text = name;
    [self.navigationController performSelector:NSSelectorFromString(@"launchMinecraft:") withObject:nil];
}

// "auto" is not reliable for Minecraft 26, so start with MobileGlues.
- (void)ensureRenderer {
    NSString *current = getPrefObject(@"video.renderer");
    if (!current || [current isEqualToString:@"auto"]) setPrefObject(@"video.renderer", @ RENDERER_NAME_MOBILEGLUES);
}

- (NSArray<NSString *> *)profileNames {
    return [PLProfiles.current.profiles.allKeys sortedArrayUsingSelector:@selector(localizedStandardCompare:)] ?: @[];
}
- (id)preferenceForKey:(NSString *)key {
    if ([key isEqualToString:@"video.renderer"]) [self ensureRenderer];
    return getPrefObject(key);
}
- (void)setPreference:(id)value forKey:(NSString *)key { setPrefObject(key, value); }
- (double)maximumMemory { return (NSProcessInfo.processInfo.physicalMemory / 1048576) * 0.85; }
- (NSArray<NSString *> *)rendererKeys { return getRendererKeys(NO); }
- (NSArray<NSString *> *)rendererNames { return getRendererNames(NO); }

- (NSString *)modDirectory {
    return [NSString stringWithFormat:@"%s/instances/%@/%@/mods", (getenv("POJAV_HOME") ?: getenv("AME_HOME")),
        getPrefObject(@"general.game_directory"), [PLProfiles resolveKeyForCurrentProfile:@"gameDir"]].stringByStandardizingPath;
}
- (NSString *)gameDirectory { return [[self modDirectory] stringByDeletingLastPathComponent]; }
- (NSArray<NSString *> *)modNames {
    NSArray *all = [NSFileManager.defaultManager contentsOfDirectoryAtPath:[self modDirectory] error:nil] ?: @[];
    return [[all filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"self ENDSWITH '.jar'"]]
        sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
}
- (void)deleteMod:(NSString *)name {
    [NSFileManager.defaultManager removeItemAtPath:[[self modDirectory] stringByAppendingPathComponent:name.lastPathComponent] error:nil];
}

// Reuses the classic modpack installer: it listens for the InstallModpack notification.
- (NSString *)accountFile:(NSString *)name {
    return [NSString stringWithFormat:@"%s/accounts/%@.json", getenv("POJAV_HOME") ?: getenv("AME_HOME"), name];
}
- (NSArray<NSDictionary<NSString *, NSString *> *> *)accounts {
    NSString *dir = [self accountFile:@"x"].stringByDeletingLastPathComponent;
    NSMutableArray *list = [NSMutableArray new];
    for (NSString *file in [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:nil]) {
        if (![file.pathExtension isEqualToString:@"json"]) continue;
        NSData *data = [NSData dataWithContentsOfFile:[dir stringByAppendingPathComponent:file]];
        NSDictionary *a = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (!a) continue;
        NSString *name = file.stringByDeletingPathExtension;
        NSString *kind = [a[@"ely"] boolValue] ? @"Ely.by" : a[@"xboxGamertag"] ? @"Microsoft" : @"Offline";
        [list addObject:@{@"name": name, @"kind": kind,
            @"selected": [name isEqualToString:getPrefObject(@"internal.selected_account")] ? @"1" : @"0"}];
    }
    return list;
}
- (void)finishAccount:(BaseAuthenticator *)auth status:(id)status success:(BOOL)success {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (success && !status) {
            BaseAuthenticator.current = auth;
            setPrefObject(@"internal.selected_account", auth.authData[@"username"]);
            [sidebarViewController updateAccountInfo];
        } else if (!success && status) {
            showDialog(@"Account", [status isKindOfClass:NSError.class] ? [status localizedDescription] : [status description]);
        }
    });
}
- (void)useAccount:(NSString *)name {
    BaseAuthenticator *auth = [BaseAuthenticator loadSavedName:name];
    [auth refreshTokenWithCallback:^(id status, BOOL success) { [self finishAccount:auth status:status success:success]; }];
}
- (void)removeAccount:(NSString *)name {
    if ([name isEqualToString:getPrefObject(@"internal.selected_account")]) {
        BaseAuthenticator.current = nil;
        setPrefObject(@"internal.selected_account", @"");
    }
    [NSFileManager.defaultManager removeItemAtPath:[self accountFile:name] error:nil];
    [sidebarViewController updateAccountInfo];
}
- (void)addAccount:(NSString *)name password:(NSString *)password {
    BaseAuthenticator *auth;
    if (password.length) {
        auth = [[ElyAuthenticator alloc] initWithInput:@""];
        auth.authData[@"input"] = @[name, password];
    } else {
        auth = [[LocalAuthenticator alloc] initWithInput:name];
    }
    [auth loginWithCallback:^(id status, BOOL success) { [self finishAccount:auth status:status success:success]; }];
}

- (NSString *)skinName {
    if ([BaseAuthenticator.current isKindOfClass:MicrosoftAuthenticator.class]) return [self accountName] ?: @"MHF_Steve";
    if ([BaseAuthenticator.current.authData[@"ely"] boolValue]) return [@"ely:" stringByAppendingString:[self accountName] ?: @""];
    return @"MHF_Steve";
}
- (void)installModpack:(NSString *)projectID title:(NSString *)title url:(NSString *)url {
    if ([self task]) return;
    NSMutableDictionary *item = [@{@"apiSource": @1, @"isModpack": @YES, @"id": projectID, @"title": title} mutableCopy];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        ModrinthAPI *api = [ModrinthAPI new];
        [api loadDetailsOfMod:item];
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([item[@"versionUrls"] count] == 0) {
                showDialog(@"Modpack", api.lastError.localizedDescription ?: @"No downloadable file.");
                return;
            }
            NSUInteger index = [item[@"versionUrls"] indexOfObject:url];
            if (index == NSNotFound) {
                showDialog(@"Modpack", @"That version has no downloadable file.");
                return;
            }
            [api installModpackFromDetail:item atIndex:index];
        });
    });
}

- (NSString *)savesDirectory { return [[self gameDirectory] stringByAppendingPathComponent:@"saves"]; }
- (NSArray<NSString *> *)saveNames {
    NSArray *all = [NSFileManager.defaultManager contentsOfDirectoryAtPath:[self savesDirectory] error:nil] ?: @[];
    return [[all filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"NOT self BEGINSWITH '.'"]]
        sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
}
- (void)deleteSave:(NSString *)name {
    if (name.lastPathComponent.length == 0 || [name hasPrefix:@"."]) return;
    [NSFileManager.defaultManager removeItemAtPath:[[self savesDirectory] stringByAppendingPathComponent:name.lastPathComponent] error:nil];
}
- (BOOL)importWorld:(NSURL *)url {
    NSFileManager *fm = NSFileManager.defaultManager;
    UZKArchive *archive = [[UZKArchive alloc] initWithURL:url error:nil];
    NSArray<NSString *> *names = [archive listFilenames:nil];
    if (!names) return NO;
    for (NSString *entry in names) {
        if (entry.isAbsolutePath || [entry.pathComponents containsObject:@".."]) return NO;
    }
    NSString *temp = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    BOOL ok = NO;
    if ([archive extractFilesTo:temp overwrite:YES error:nil]) {
        // The world is the folder holding level.dat: the zip root or one level below.
        NSMutableArray *candidates = [NSMutableArray arrayWithObject:temp];
        for (NSString *child in [fm contentsOfDirectoryAtPath:temp error:nil]) {
            [candidates addObject:[temp stringByAppendingPathComponent:child]];
        }
        for (NSString *dir in candidates) {
            if (![fm fileExistsAtPath:[dir stringByAppendingPathComponent:@"level.dat"]]) continue;
            NSString *name = [dir isEqualToString:temp] ? url.lastPathComponent.stringByDeletingPathExtension : dir.lastPathComponent;
            NSString *target = [[self savesDirectory] stringByAppendingPathComponent:name];
            [fm createDirectoryAtPath:[self savesDirectory] withIntermediateDirectories:YES attributes:nil error:nil];
            // Never overwrite an existing world.
            ok = [fm moveItemAtPath:dir toPath:target error:nil];
            break;
        }
    }
    [fm removeItemAtPath:temp error:nil];
    return ok;
}
- (NSString *)logPath { return [NSString stringWithFormat:@"%s/latestlog.txt", getenv("POJAV_HOME") ?: getenv("AME_HOME")]; }
- (void)resetSettings { loadPreferences(YES); }

- (void)importFilesWithExtension:(NSString *)extension {
    self.importExtension = extension;
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[UTTypeData] asCopy:YES];
    picker.delegate = self;
    picker.allowsMultipleSelection = YES;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)picker didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    if ([self.importExtension isEqualToString:@"xz"]) {
        if (urls.firstObject) [self installJava:urls.firstObject];
        return;
    }
    if ([self.importExtension isEqualToString:@"zip"]) {
        NSUInteger worlds = 0;
        for (NSURL *url in urls) if ([self importWorld:url]) worlds++;
        showDialog(@"Import", [NSString stringWithFormat:@"%lu of %lu world(s) imported.", (unsigned long)worlds, (unsigned long)urls.count]);
        return;
    }
    if ([self.importExtension isEqualToString:@"dylib"]) {
        [self importRenderers:urls];
        return;
    }
    NSString *dir = [self modDirectory];
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSUInteger count = 0;
    for (NSURL *url in urls) {
        NSString *name = url.lastPathComponent;
        if (![name.pathExtension.lowercaseString isEqualToString:self.importExtension]) continue;
        NSString *target = [dir stringByAppendingPathComponent:name];
        [fm removeItemAtPath:target error:nil];
        if ([fm copyItemAtURL:url toURL:[NSURL fileURLWithPath:target] error:nil]) count++;
    }
    showDialog(@"Import", [NSString stringWithFormat:@"%lu .%@ file(s) imported.", (unsigned long)count, self.importExtension]);
}

#pragma mark Renderers

- (NSString *)rendererDirectory {
    return [NSString stringWithFormat:@"%s/renderers", getenv("POJAV_HOME") ?: getenv("AME_HOME")];
}
// Each file keeps its own name, so libraries that reference each other still resolve.
// A librender_ link to it is what shows up in the renderer list.
- (void)importRenderers:(NSArray<NSURL *> *)urls {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *dir = [self rendererDirectory];
    [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSUInteger count = 0;
    NSMutableArray<NSString *> *skipped = [NSMutableArray new];
    for (NSURL *url in urls) {
        NSString *name = url.lastPathComponent;
        NSData *data = [name.pathExtension.lowercaseString isEqualToString:@"dylib"] ? [NSData dataWithContentsOfURL:url] : nil;
        if (!data || !BLIsIOSLibrary(data)) {
            [skipped addObject:name];
            continue;
        }
        NSString *target = [dir stringByAppendingPathComponent:name];
        [fm removeItemAtPath:target error:nil];
        if (![data writeToFile:target atomically:YES]) continue;
        if (![name hasPrefix:@"librender_"]) {
            NSString *link = [dir stringByAppendingPathComponent:[@"librender_" stringByAppendingString:name]];
            [fm removeItemAtPath:link error:nil];
            [fm createSymbolicLinkAtPath:link withDestinationPath:name error:nil];
        }
        count++;
    }
    NSString *message = [NSString stringWithFormat:@"%lu renderer(s) imported. Pick one in the list.", (unsigned long)count];
    if (skipped.count) {
        message = [message stringByAppendingFormat:@"\n\nSkipped, not an iOS arm64 .dylib:\n%@", [skipped componentsJoinedByString:@"\n"]];
    }
    showDialog(@"Renderer", message);
}

- (void)openClassic:(NSInteger)screen {
    UINavigationController *nav = self.navigationController;
    if (screen == 1) {
        [nav pushViewController:[NSClassFromString(@"LauncherProfilesViewController") new] animated:YES];
    } else if (screen == 2) {
        [nav performSelector:NSSelectorFromString(@"enterCustomControls")];
    } else if (screen == 3) {
        [nav performSelector:NSSelectorFromString(@"enterModInstaller")];
    } else if (screen == 6) {
        [nav pushViewController:[LauncherPrefGameDirViewController new] animated:YES];
    } else if (screen == 4 || screen == 5) {
        // Both screens close themselves by dismissing their own navigation controller.
        UIViewController *vc = screen == 4 ? [FabricInstallViewController new]
            : [NSClassFromString(@"LauncherPrefContCfgViewController") new];
        UINavigationController *sheet = [[UINavigationController alloc] initWithRootViewController:vc];
        sheet.modalPresentationStyle = UIModalPresentationFormSheet;
        sheet.modalInPresentation = screen == 5;
        [self presentViewController:sheet animated:YES completion:nil];
    }
}

#pragma mark Java runtimes

- (NSString *)externalJavaDirectory {
    return [NSString stringWithFormat:@"%s/java_runtimes", getenv("POJAV_HOME") ?: getenv("AME_HOME")];
}
// Reads a value such as JAVA_VERSION="21.0.1" from the runtime's release file.
- (NSString *)releaseValue:(NSString *)key at:(NSString *)runtime {
    NSString *content = [NSString stringWithContentsOfFile:[runtime stringByAppendingPathComponent:@"release"]
        encoding:NSUTF8StringEncoding error:nil];
    for (NSString *line in [content componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSArray<NSString *> *parts = [line componentsSeparatedByString:@"\""];
        if (parts.count > 2 && [parts[0] isEqualToString:[key stringByAppendingString:@"="]]) return parts[1];
    }
    return nil;
}
- (NSString *)majorOf:(NSString *)version {
    if ([version hasPrefix:@"1.8"]) return @"8";
    return [NSString stringWithFormat:@"%d", version.intValue];
}
- (NSArray<NSDictionary<NSString *, NSString *> *> *)javaRuntimes {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSDictionary *pref = getPrefObject(@"java.java_homes");
    NSMutableArray *list = [NSMutableArray new];
    NSString *internalDir = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"java_runtimes"];
    for (NSString *dir in @[internalDir, [self externalJavaDirectory]]) {
        BOOL internal = [dir isEqualToString:internalDir];
        for (NSString *name in [fm contentsOfDirectoryAtPath:dir error:nil]) {
            NSString *path = [dir stringByAppendingPathComponent:name];
            if ([fm fileExistsAtPath:[path stringByAppendingPathComponent:@".installing"]]) continue;
            NSString *version = [self releaseValue:@"JAVA_VERSION" at:path];
            if (!version) continue;
            NSString *major = [self majorOf:version];
            BOOL selected = [pref[major] isEqualToString:internal ? @"internal" : name];
            [list addObject:@{@"name": name, @"version": version, @"major": major,
                @"internal": internal ? @"1" : @"0", @"selected": selected ? @"1" : @"0"}];
        }
    }
    return list;
}
// Also makes it the default for new (or old) Minecraft, so the choice takes effect at launch.
- (void)selectJava:(NSString *)name major:(NSString *)major {
    NSMutableDictionary *pref = [getPrefObject(@"java.java_homes") mutableCopy];
    NSMutableDictionary *defaults = [pref[@"0"] mutableCopy];
    pref[major] = name;
    defaults[major.intValue >= 17 ? @"1_17_newer" : @"1_16_5_older"] = major;
    pref[@"0"] = defaults;
    setPrefObject(@"java.java_homes", pref);
}
- (void)deleteJava:(NSString *)name {
    if (self.javaProgress || name.length == 0 || [name hasPrefix:@"."] || [name containsString:@"/"]) return;
    [NSFileManager.defaultManager removeItemAtPath:[[self externalJavaDirectory] stringByAppendingPathComponent:name] error:nil];
    NSMutableDictionary *pref = [getPrefObject(@"java.java_homes") mutableCopy];
    for (NSString *major in pref.allKeys) {
        if (![major isEqualToString:@"0"] && [pref[major] isEqual:name]) [pref removeObjectForKey:major];
    }
    // Fall back to a bundled runtime of the same version, if there is one.
    for (NSDictionary *runtime in [self javaRuntimes]) {
        if ([runtime[@"internal"] isEqualToString:@"1"] && !pref[runtime[@"major"]]) pref[runtime[@"major"]] = @"internal";
    }
    setPrefObject(@"java.java_homes", pref);
}
- (NSString *)javaStatus {
    if (!self.javaProgress) return @"";
    return [NSString stringWithFormat:@"Installing Java: %d%%", (int)(self.javaProgress.fractionCompleted * 100)];
}
- (void)installJava:(NSURL *)url {
    NSString *file = url.lastPathComponent;
    if (self.javaProgress || ![file.lowercaseString hasSuffix:@".tar.xz"] || file.length <= 7) {
        showDialog(@"Java", self.javaProgress ? @"A runtime is already being installed."
            : @"Pick a .tar.xz Java runtime built for iOS.");
        return;
    }
    NSString *name = [file substringToIndex:file.length - 7];
    NSString *target = [[self externalJavaDirectory] stringByAppendingPathComponent:name];
    if ([name hasPrefix:@"."] || [name isEqualToString:@"internal"]) {
        showDialog(@"Java", @"Rename the file and try again.");
        return;
    }
    if ([NSFileManager.defaultManager fileExistsAtPath:target]) {
        showDialog(@"Java", @"That runtime is already installed. Delete it first.");
        return;
    }
    unsigned long long size = [NSFileManager.defaultManager attributesOfItemAtPath:url.path error:nil].fileSize;
    NSProgress *progress = [NSProgress progressWithTotalUnitCount:size];
    self.javaProgress = progress;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        [NSFileManager.defaultManager createDirectoryAtPath:target withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *error = [LauncherPrefManageJREViewController extractTarXZ:url.path to:target progress:progress
            fileProgress:[NSProgress progressWithTotalUnitCount:0] fileCallback:^(NSString *entry) {}];
        dispatch_async(dispatch_get_main_queue(), ^{
            NSString *problem = error;
            NSString *version = [self releaseValue:@"JAVA_VERSION" at:target];
            if (!problem && (!version || ![[self releaseValue:@"OS_ARCH" at:target] isEqualToString:@"aarch64"]
                    || ![[self releaseValue:@"OS_NAME" at:target] isEqualToString:@"Darwin"])) {
                problem = @"This is not an iOS (aarch64, Darwin) Java runtime.";
            }
            self.javaProgress = nil;
            if (problem) {
                [NSFileManager.defaultManager removeItemAtPath:target error:nil];
                showDialog(@"Java", problem);
            } else {
                [self selectJava:name major:[self majorOf:version]];
                showDialog(@"Java", [NSString stringWithFormat:@"Java %@ installed and selected.", version]);
            }
        });
    });
}
@end
