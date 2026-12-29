# Run after ely.py and m3e.py: Zalith-style loading card, FPS and RAM overlay.
CODE = r"""
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <mach/mach.h>
#include <stdatomic.h>

static atomic_int blankFrames;
static UIView *blankCard;
static UIView *blankMenu;
extern id getPrefObject(NSString *key);
extern void setPrefObject(NSString *key, id value);

@interface BlankHUD : UIWindow
@end
@implementation BlankHUD
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {  // only the close button takes touches
    UIView *v = [super hitTest:p withEvent:e];
    return [v isKindOfClass:UIButton.class] || (blankMenu && [v isDescendantOfView:blankMenu]) ? v : nil;
}
@end

static UILabel *blankText(UIView *in, CGRect f, NSString *text, CGFloat size) {
    UILabel *l = [[UILabel alloc] initWithFrame:f];
    l.text = text;
    l.font = [UIFont systemFontOfSize:size];
    l.textColor = [UIColor colorWithWhite:0.9 alpha:1];
    l.adjustsFontSizeToFitWidth = YES;
    [in addSubview:l];
    return l;
}

// Wavy blob; every shape has the same point count so Core Animation can morph between them.
static id blankShape(int lobes, CGFloat depth) {
    UIBezierPath *p = [UIBezierPath bezierPath];
    for (int i = 0; i < 120; i++) {
        CGFloat a = i * M_PI / 60, r = 17 * (1 + depth * cos(lobes * a));
        CGPoint pt = CGPointMake(r * cos(a), r * sin(a));
        if (i) [p addLineToPoint:pt]; else [p moveToPoint:pt];
    }
    [p closePath];
    return (__bridge id)p.CGPath;
}

static void blankSlider(CGFloat y, NSString *title, NSString *key, float min, float max, NSString *unit) {
    CGFloat w = blankMenu.bounds.size.width - 32;
    float now = [getPrefObject(key) floatValue];
    UILabel *l = blankText(blankMenu, CGRectMake(16, y, w, 20),
        [NSString stringWithFormat:@"%@: %d%@", title, (int)now, unit], 13);
    UISlider *s = [[UISlider alloc] initWithFrame:CGRectMake(16, y + 22, w, 30)];
    s.minimumValue = min; s.maximumValue = max; s.value = now;
    [s addAction:[UIAction actionWithHandler:^(UIAction *a) {
        int v = (int)((UISlider *)a.sender).value;
        setPrefObject(key, @(v));
        if ([key isEqualToString:@"java.allocated_memory"]) setPrefObject(@"java.auto_ram", @NO);
        l.text = [NSString stringWithFormat:@"%@: %d%@", title, v, unit];
    }] forControlEvents:UIControlEventValueChanged];
    [blankMenu addSubview:s];
}

static void blankToggleMenu(UIView *root) {
    CGFloat W = root.bounds.size.width, H = root.bounds.size.height, w = 260;
    UIView *old = blankMenu;
    if (old) {
        blankMenu = nil;
        [UIView animateWithDuration:0.25 animations:^{ old.transform = CGAffineTransformMakeTranslation(w + 60, 0); }
            completion:^(BOOL f) { [old removeFromSuperview]; }];
        return;
    }
    blankMenu = [[UIView alloc] initWithFrame:CGRectMake(W - w - 50, 34, w, MIN(H - 44, 230))];
    blankMenu.backgroundColor = [UIColor colorWithRed:0.10 green:0.12 blue:0.13 alpha:0.97];
    blankMenu.layer.cornerRadius = 22;
    [root addSubview:blankMenu];
    blankText(blankMenu, CGRectMake(16, 10, w - 32, 22), @"Game Menu", 16);
    blankSlider(40, @"Resolution", @"video.resolution", 25, 150, @"%");
    blankSlider(98, @"RAM", @"java.allocated_memory", 512,
        NSProcessInfo.processInfo.physicalMemory / 1048576 * 0.85, @" MB");
    blankText(blankMenu, CGRectMake(16, 152, w - 32, 18), @"Changes apply on next launch", 11);
    UIButton *stop = [UIButton buttonWithType:UIButtonTypeSystem];
    stop.frame = CGRectMake(16, 178, w - 32, 40);
    stop.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    stop.layer.cornerRadius = 12;
    [stop setTitle:@"Force Close" forState:UIControlStateNormal];
    [stop addAction:[UIAction actionWithHandler:^(UIAction *a) {
        UIButton *b = (UIButton *)a.sender;
        if ([b.currentTitle hasPrefix:@"Tap"]) exit(0);
        [b setTitle:@"Tap again to close" forState:UIControlStateNormal];
    }] forControlEvents:UIControlEventTouchUpInside];
    [blankMenu addSubview:stop];
    blankMenu.transform = CGAffineTransformMakeTranslation(w + 60, 0);
    UIView *m = blankMenu;
    [UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0 options:0
        animations:^{ m.transform = CGAffineTransformIdentity; } completion:nil];
}

void blankShowLoading(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        static BlankHUD *win;
        if (win) return;
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
            if ([s isKindOfClass:UIWindowScene.class]) win = [[BlankHUD alloc] initWithWindowScene:(UIWindowScene *)s];
        win.windowLevel = UIWindowLevelAlert + 1;
        win.rootViewController = [UIViewController new];
        UIView *root = win.rootViewController.view;
        win.hidden = NO;
        CGFloat W = win.bounds.size.width, H = win.bounds.size.height, w = MIN(W - 40, 520);

        UILabel *hud = blankText(root, CGRectMake(W / 2 - 100, 6, 200, 22), @"\u2630  FPS: 0", 11);
        hud.textAlignment = NSTextAlignmentCenter;
        hud.backgroundColor = [UIColor colorWithWhite:0 alpha:0.5];
        hud.layer.cornerRadius = 11;
        hud.clipsToBounds = YES;
        UIButton *open = [UIButton buttonWithType:UIButtonTypeCustom];
        open.frame = hud.frame;
        [open addAction:[UIAction actionWithHandler:^(UIAction *a) { blankToggleMenu(root); }] forControlEvents:UIControlEventTouchUpInside];
        [root addSubview:open];

        blankCard = [[UIView alloc] initWithFrame:CGRectMake((W - w) / 2, (H - 108) / 2, w, 108)];
        blankCard.backgroundColor = [UIColor colorWithRed:0.14 green:0.17 blue:0.18 alpha:1];
        blankCard.layer.cornerRadius = 28;
        [root addSubview:blankCard];
        NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
        NSString *ver = [d stringForKey:@"blank.game.version"] ?: @"";
        NSArray *lines = @[@"The game is running. Waiting for the game screen to appear...",
            [@"Game Version: " stringByAppendingString:ver], [@"Game Info: " stringByAppendingString:ver],
            [@"Renderer: " stringByAppendingString:[d stringForKey:@"blank.game.renderer"] ?: @"Auto"]];
        for (int i = 0; i < 4; i++)
            blankText(blankCard, CGRectMake(68, 14 + i * 20 + (i ? 4 : 0), w - 112, 20), lines[i], i ? 12 : 14);

        UIButton *x = [UIButton buttonWithType:UIButtonTypeSystem];
        x.frame = CGRectMake(w - 44, 8, 36, 36);
        x.tintColor = UIColor.whiteColor;
        [x setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
        UIView *card = blankCard;
        [x addAction:[UIAction actionWithHandler:^(UIAction *a) { [card removeFromSuperview]; }] forControlEvents:UIControlEventTouchUpInside];
        [blankCard addSubview:x];

        CAShapeLayer *blob = [CAShapeLayer layer];
        blob.position = CGPointMake(36, 54);
        blob.fillColor = [UIColor colorWithRed:0.60 green:0.81 blue:0.85 alpha:1].CGColor;
        blob.path = (__bridge CGPathRef)blankShape(8, 0.08);
        [blankCard.layer addSublayer:blob];
        CAKeyframeAnimation *morph = [CAKeyframeAnimation animationWithKeyPath:@"path"];
        morph.values = @[blankShape(8, 0.08), blankShape(4, 0.18), blankShape(2, 0.22), blankShape(5, 0.07), blankShape(8, 0.08)];
        morph.duration = 3.2;
        CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
        spin.toValue = @(2 * M_PI);
        spin.duration = 3.2;
        for (CAAnimation *a in @[morph, spin]) { a.repeatCount = HUGE_VALF; [blob addAnimation:a forKey:nil]; }
        blankCard.alpha = 0;
        blankCard.transform = CGAffineTransformMakeScale(0.9, 0.9);
        [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0 options:0 animations:^{
            card.alpha = 1; card.transform = CGAffineTransformIdentity;
        } completion:nil];

        [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *t) {
            int fps = atomic_exchange(&blankFrames, 0) * 2;
            task_vm_info_data_t info; mach_msg_type_number_t n = TASK_VM_INFO_COUNT;
            task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &n);
            hud.text = [NSString stringWithFormat:@"\u2630  FPS: %d   %lluMB/%lluMB", fps,
                (unsigned long long)info.phys_footprint >> 20, NSProcessInfo.processInfo.physicalMemory >> 20];
            if (fps > 0 && card.superview)
                [UIView animateWithDuration:0.3 animations:^{ card.alpha = 0; } completion:^(BOOL f) { [card removeFromSuperview]; }];
        }];
    });
}

static IMP blankNext;
static id blankDrawable(CAMetalLayer *layer, SEL cmd) {
    if (![NSStringFromClass([layer.delegate class]) hasPrefix:@"SCN"]) atomic_fetch_add(&blankFrames, 1);
    return ((id (*)(id, SEL))blankNext)(layer, cmd);
}
__attribute__((constructor)) static void blankHookFPS(void) {
    Method m = class_getInstanceMethod(CAMetalLayer.class, @selector(nextDrawable));
    blankNext = method_setImplementation(m, (IMP)blankDrawable);
}
"""
def edit(path, old, new):
    s = open(path, encoding='utf-8').read()
    assert old in s, path
    open(path, 'w', encoding='utf-8').write(s.replace(old, new, 1))
with open('Natives/egl_bridge.m', 'a', encoding='utf-8') as f:
    f.write(CODE)
J = 'Natives/JavaLauncher.m'
edit(J, '#import "ios_uikit_bridge.h"\n', '#import "ios_uikit_bridge.h"\nextern void blankShowLoading(void);\n')
edit(J, '    // Workaround random stack guard allocation crashes\n', '    blankShowLoading();\n\n    // Workaround random stack guard allocation crashes\n')
print('overlay patched')
