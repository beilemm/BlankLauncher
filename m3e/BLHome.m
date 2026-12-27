#import <dlfcn.h>
#import "BLHome.h"
#import "AccountListViewController.h"
#import "LauncherMenuViewController.h"
#import "LauncherPreferences.h"
#import "MinecraftResourceDownloadTask.h"
#import "PLProfiles.h"
#import "authenticator/BaseAuthenticator.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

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

// The Material screen has its own Play button, so hide the classic toolbar while it is visible.
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setToolbarHidden:YES animated:animated];
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.navigationController setToolbarHidden:NO animated:animated];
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
    if ([self task]) return;
    if (!BaseAuthenticator.current) {
        [self showAccountsFrom:self.view];
        return;
    }
    // Reuse the core launch path (account checks, downloads, JIT) through a per-version profile.
    NSString *name = [@"Minecraft " stringByAppendingString:version];
    PLProfiles *profiles = PLProfiles.current;
    if (!profiles.profiles[name]) {
        profiles.profiles[name] = [@{@"name": name, @"lastVersionId": version,
            @"renderer": @ RENDERER_NAME_MOBILEGLUES} mutableCopy];
    }
    profiles.selectedProfileName = name;
    [profiles save];
    UITextField *field = [self.navigationController valueForKey:@"versionTextField"];
    field.text = name;
    [self.navigationController performSelector:NSSelectorFromString(@"launchMinecraft:") withObject:nil];
}
@end
