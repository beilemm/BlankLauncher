# Run after m3e.py, from the Amethyst-iOS checkout: in-game FPS counter.
E = 'Natives/egl_bridge.m'
CODE = """#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

static void blankCountFrame(void) {
    static int frames;
    static CFTimeInterval start;
    static UILabel *label;
    frames++;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - start < 0.5) return;
    int fps = (int)(frames / (now - start) + 0.5);
    frames = 0;
    start = now;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *window = nil;
        for (UIWindow *w in UIApplication.sharedApplication.windows) if (w.isKeyWindow) window = w;
        if (!window) return;
        if (!label) {
            label = [UILabel new];
            label.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightSemibold];
            label.textColor = UIColor.whiteColor;
            label.backgroundColor = [UIColor colorWithWhite:0 alpha:0.5];
            label.textAlignment = NSTextAlignmentCenter;
            label.layer.cornerRadius = 11;
            label.clipsToBounds = YES;
        }
        if (label.superview != window) [window addSubview:label];
        [window bringSubviewToFront:label];
        label.frame = CGRectMake(window.bounds.size.width / 2 - 38, window.safeAreaInsets.top + 4, 76, 22);
        label.text = [NSString stringWithFormat:@"FPS: %d", fps];
    });
}

"""
s = open(E, encoding='utf-8').read()
sig = 'void pojavSwapBuffers() {\\n'
assert sig in s, 'pojavSwapBuffers not found'
s = s.replace(sig, CODE + sig + '    blankCountFrame();\\n', 1)
open(E, 'w', encoding='utf-8').write(s)
print('fps counter patched')
