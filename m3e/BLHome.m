#import <dlfcn.h>
#import "BLHome.h"
#import "AccountListViewController.h"
#import "LauncherMenuViewController.h"
#import "LauncherPreferences.h"
#import "MinecraftResourceDownloadTask.h"
#import "PLProfiles.h"
#import "authenticator/BaseAuthenticator.h"
#import "ios_uikit_bridge.h"
#import "installer/FabricInstallViewController.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "utils.h"

@interface BLHomeViewController () <UIDocumentPickerDelegate>
@property(nonatomic) NSString *importExtension;
@end

// Zalith-style settings: category rail on the left, the classic preferences on the right.
@interface BLSettingsViewController : UIViewController
@property(nonatomic, copy) void (^open)(NSInteger screen);
@end

@implementation BLSettingsViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    UIStackView *rail = [UIStackView new];
    rail.axis = UILayoutConstraintAxisVertical;
    rail.spacing = 6;
    rail.translatesAutoresizingMaskIntoConstraints = NO;
    NSArray *items = @[@[@"Home", @"house", @-1], @[@"Settings", @"gearshape.fill", @0],
                       @[@"Controls", @"gamecontroller", @2], @[@"Mods", @"arrow.down.circle", @3]];
    for (NSArray *item in items) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:[@"  " stringByAppendingString:item[0]] forState:UIControlStateNormal];
        [b setImage:[UIImage systemImageNamed:item[1]] forState:UIControlStateNormal];
        b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        b.tag = [item[2] integerValue];
        if (b.tag == 0) b.backgroundColor = UIColor.secondarySystemBackgroundColor;
        b.layer.cornerRadius = 12;
        [b addTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
        [b.heightAnchor constraintEqualToConstant:44].active = YES;
        [rail addArrangedSubview:b];
    }
    UINavigationController *content = [[UINavigationController alloc]
        initWithRootViewController:[NSClassFromString(@"LauncherPreferencesViewController") new]];
    [self addChildViewController:content];
    content.view.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:rail];
    [self.view addSubview:content.view];
    [content didMoveToParentViewController:self];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [rail.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:8],
        [rail.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [rail.widthAnchor constraintEqualToConstant:130],
        [content.view.leadingAnchor constraintEqualToAnchor:rail.trailingAnchor constant:8],
        [content.view.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [content.view.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [content.view.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]]];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:animated];
    [self.navigationController setToolbarHidden:YES animated:animated];
}
- (void)tap:(UIButton *)sender {
    NSInteger screen = sender.tag;
    if (screen == 0) return;
    void (^open)(NSInteger) = self.open;
    UINavigationController *nav = self.navigationController;
    [nav popViewControllerAnimated:NO];
    [nav setNavigationBarHidden:NO animated:NO];
    if (screen > 0 && open) open(screen);
}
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

- (void)playVersion:(NSString *)version {
    NSString *name = [@"Minecraft " stringByAppendingString:version];
    PLProfiles *profiles = PLProfiles.current;
    if (!profiles.profiles[name]) {
        profiles.profiles[name] = [@{@"name": name, @"lastVersionId": version} mutableCopy];
    }
    [self playProfile:name];
}

- (void)playProfile:(NSString *)name {
    if ([self task]) return;
    if (!BaseAuthenticator.current) {
        [self showAccountsFrom:self.view];
        return;
    }
    PLProfiles *profiles = PLProfiles.current;
    if (!profiles.profiles[name]) return;
    // The Renderer screen is the single source of truth, so drop any per-profile override.
    [profiles.profiles[name] removeObjectForKey:@"renderer"];
    [self ensureRenderer];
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

- (void)importFilesWithExtension:(NSString *)extension {
    self.importExtension = extension;
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[UTTypeData] asCopy:YES];
    picker.delegate = self;
    picker.allowsMultipleSelection = YES;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)picker didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    BOOL dylib = [self.importExtension isEqualToString:@"dylib"];
    NSString *dir = dylib ? [NSString stringWithFormat:@"%s/renderers", (getenv("POJAV_HOME") ?: getenv("AME_HOME"))] : [self modDirectory];
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSUInteger count = 0;
    for (NSURL *url in urls) {
        NSString *name = url.lastPathComponent;
        if (![name.pathExtension.lowercaseString isEqualToString:self.importExtension]) continue;
        if (dylib && ![name hasPrefix:@"librender_"]) name = [@"librender_" stringByAppendingString:name];
        NSString *target = [dir stringByAppendingPathComponent:name];
        [fm removeItemAtPath:target error:nil];
        if ([fm copyItemAtURL:url toURL:[NSURL fileURLWithPath:target] error:nil]) count++;
    }
    showDialog(@"Import", [NSString stringWithFormat:@"%lu .%@ file(s) imported.", (unsigned long)count, self.importExtension]);
}

- (void)openClassic:(NSInteger)screen {
    UINavigationController *nav = self.navigationController;
    if (screen == 0) {
        BLSettingsViewController *settings = [BLSettingsViewController new];
        __weak BLHomeViewController *weakSelf = self;
        settings.open = ^(NSInteger next) { [weakSelf openClassic:next]; };
        [nav pushViewController:settings animated:YES];
    } else if (screen == 1) {
        [nav pushViewController:[NSClassFromString(@"LauncherProfilesViewController") new] animated:YES];
    } else if (screen == 2) {
        [nav performSelector:NSSelectorFromString(@"enterCustomControls")];
    } else if (screen == 3) {
        [nav performSelector:NSSelectorFromString(@"enterModInstaller")];
    } else if (screen == 4) {
        // This screen closes itself by dismissing its own navigation controller.
        UINavigationController *sheet = [[UINavigationController alloc] initWithRootViewController:[FabricInstallViewController new]];
        sheet.modalPresentationStyle = UIModalPresentationFormSheet;
        [self presentViewController:sheet animated:YES completion:nil];
    }
}
@end
