#import <UIKit/UIKit.h>
#import <unistd.h>
#import <dlfcn.h>
#import <jni.h>
#import "jit.h"
#import "Downloader.h"

extern int csops(pid_t pid, unsigned int ops, void *addr, size_t size);
#define CS_OPS_STATUS 0
#define CS_DEBUGGED 0x10000000

static BOOL JITFlagSet(void) {
    uint32_t flags = 0;
    return csops(getpid(), CS_OPS_STATUS, &flags, sizeof(flags)) == 0 && (flags & CS_DEBUGGED);
}

@interface Home : UIViewController
@property UITextView *logView;
@property NSString *version;
@property NSString *loader;
@property UIButton *versionButton;
@property UIButton *loaderButton;
@end

@implementation Home
- (void)log:(NSString *)s {
    self.logView.text = [self.logView.text stringByAppendingFormat:@"%@\n", s];
    NSLog(@"%@", s);
}
- (UIButton *)button:(NSString *)title action:(SEL)sel {
    UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration];
    c.title = title;
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    c.contentInsets = NSDirectionalEdgeInsetsMake(16, 24, 16, 24);
    UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:nil];
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (UIButton *)picker:(NSString *)title {
    UIButtonConfiguration *c = [UIButtonConfiguration tintedButtonConfiguration];
    c.title = title;
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:nil];
    b.showsMenuAsPrimaryAction = YES;
    return b;
}
- (void)setMenu:(UIButton *)b items:(NSArray *)items pick:(void (^)(NSString *))pick {
    NSMutableArray *actions = [NSMutableArray array];
    for (NSString *i in items)
        [actions addObject:[UIAction actionWithTitle:i image:nil identifier:nil handler:^(UIAction *a) {
            UIButtonConfiguration *c = b.configuration;
            c.title = i;
            b.configuration = c;
            pick(i);
        }]];
    b.menu = [UIMenu menuWithChildren:actions];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.version = @"1.21.11";
    self.loader = @"Vanilla";
    self.versionButton = [self picker:self.version];
    self.loaderButton = [self picker:self.loader];
    __weak Home *weak = self;
    [self setMenu:self.loaderButton items:@[@"Vanilla", @"Fabric", @"Quilt"] pick:^(NSString *x) { weak.loader = x; }];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray *all = Releases();
        dispatch_async(dispatch_get_main_queue(), ^{
            [weak setMenu:weak.versionButton items:all pick:^(NSString *x) { weak.version = x; }];
        });
    });
    UILabel *title = [UILabel new];
    title.text = @"Blank Launcher";
    title.font = [UIFont systemFontOfSize:34 weight:UIFontWeightBold];
    self.logView = [UITextView new];
    self.logView.editable = NO;
    self.logView.text = @"";
    self.logView.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];
    self.logView.backgroundColor = UIColor.secondarySystemBackgroundColor;
    self.logView.layer.cornerRadius = 28;
    self.logView.textContainerInset = UIEdgeInsetsMake(16, 12, 16, 12);
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:@[
        title, self.versionButton, self.loaderButton, self.logView,
        [self button:@"Check JIT" action:@selector(checkJIT)],
        [self button:@"Test Dual JIT" action:@selector(testDualJIT)],
        [self button:@"Download" action:@selector(download)],
        [self button:@"Play" action:@selector(play)]]];
    s.axis = UILayoutConstraintAxisVertical;
    s.spacing = 12;
    s.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:s];
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [s.topAnchor constraintEqualToAnchor:g.topAnchor constant:16],
        [s.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-16],
        [s.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:20],
        [s.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-20]]];
    [self log:[NSString stringWithFormat:@"iOS %@ ready", UIDevice.currentDevice.systemVersion]];
}
- (void)checkJIT {
    [self log:JITFlagSet() ? @"Debug flag set (on TXM devices, JIT also needs a JIT script)"
                           : @"JIT not enabled. Enable it with StikDebug."];
}
- (void)testDualJIT {
    if (!JITFlagSet()) { [self log:@"Enable JIT first."]; return; }
    [self log:DualJITTest()];
}
- (void)download {
    static BOOL busy = NO;
    if (busy) return;
    busy = YES;
    UIApplication.sharedApplication.idleTimerDisabled = YES;
    NSString *mc = self.version, *loader = self.loader;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES)[0];
        NSString *root = [docs stringByAppendingPathComponent:@"minecraft"];
        NSString *r = Download(mc, root, ^(NSString *m) { [self post:m]; });
        if ([r isEqualToString:@"Download complete"] && ![loader isEqualToString:@"Vanilla"]) {
            [self post:r];
            r = InstallLoader(loader, mc, root);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            busy = NO;
            UIApplication.sharedApplication.idleTimerDisabled = NO;
            [self log:r];
        });
    });
}
- (void)post:(NSString *)m { dispatch_async(dispatch_get_main_queue(), ^{ [self log:m]; }); }
- (void)play {
    static BOOL started = NO;
    if (started) return;
    if (!JITFlagSet()) { [self log:@"Enable JIT first."]; return; }
    started = YES;
    [self log:@"Starting JVM..."];
    NSThread *t = [[NSThread alloc] initWithTarget:self selector:@selector(bootJVM) object:nil];
    t.stackSize = 8 * 1024 * 1024;
    [t start];
}
- (void)bootJVM {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES)[0];
    NSString *logPath = [docs stringByAppendingPathComponent:@"jvm.log"];
    freopen(logPath.UTF8String, "w", stdout);
    dup2(fileno(stdout), STDERR_FILENO);
    setvbuf(stdout, NULL, _IONBF, 0);
    NSString *home = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"jre"];
    void *lib = dlopen([home stringByAppendingPathComponent:@"lib/server/libjvm.dylib"].UTF8String, RTLD_NOW | RTLD_GLOBAL);
    if (!lib) { [self post:[NSString stringWithFormat:@"dlopen failed: %s", dlerror()]]; return; }
    jint (*create)(JavaVM **, void **, void *) = dlsym(lib, "JNI_CreateJavaVM");
    if (!create) { [self post:@"JNI_CreateJavaVM not found"]; return; }
    NSMutableArray *args = [@[[@"-Djava.home=" stringByAppendingString:home],
        [@"-XX:ErrorFile=" stringByAppendingString:[docs stringByAppendingPathComponent:@"hs_err.log"]],
        @"-Xmx256M", @"-XX:+UseSerialGC", @"-Xrs",
        @"-XX:+UnlockExperimentalVMOptions", @"-XX:+DisablePrimordialThreadGuard"] mutableCopy];
    if (@available(iOS 26.0, *)) [args addObject:@"-XX:+MirrorMappedCodeCache"];
    JavaVMOption opts[16];
    for (NSUInteger i = 0; i < args.count; i++) opts[i].optionString = (char *)[args[i] UTF8String];
    JavaVMInitArgs vm = { JNI_VERSION_1_8, (jint)args.count, opts, JNI_TRUE };
    JavaVM *jvm; JNIEnv *env;
    jint rc = create(&jvm, (void **)&env, &vm);
    if (rc != JNI_OK) { [self post:[NSString stringWithFormat:@"JVM failed: %d", rc]]; return; }
    jclass sys = (*env)->FindClass(env, "java/lang/System");
    jmethodID get = (*env)->GetStaticMethodID(env, sys, "getProperty", "(Ljava/lang/String;)Ljava/lang/String;");
    jstring v = (*env)->CallStaticObjectMethod(env, sys, get, (*env)->NewStringUTF(env, "java.version"));
    const char *c = (*env)->GetStringUTFChars(env, v, NULL);
    [self post:[NSString stringWithFormat:@"Hello from Java %s", c]];
    (*env)->ReleaseStringUTFChars(env, v, c);
}
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (strong) UIWindow *window;
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)o {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = [Home new];
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, @"AppDelegate"); }
}
