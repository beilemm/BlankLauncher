#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>
#import "M3E.h"

#pragma mark - Color roles (M3 baseline, light / dark)

static UIColor *M3EHex(uint32_t light, uint32_t dark) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        uint32_t v = t.userInterfaceStyle == UIUserInterfaceStyleDark ? dark : light;
        return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0 green:((v >> 8) & 0xFF) / 255.0
                                blue:(v & 0xFF) / 255.0 alpha:1];
    }];
}
static UIColor *M3ERole(int light, int dark) {
    static const uint32_t table[8][8] = {
        {0xA63A17, 0xFFB59E, 0xFFBBA8, 0x84260A, 0xFFF8F6, 0x1A110F, 0xFCEAE5, 0x271D1B},
        {0x8E4A5A, 0xFFB1C1, 0xFFD9DF, 0x723343, 0xFFF8F7, 0x191112, 0xFBEAEC, 0x261D1E},
        {0x39608F, 0xA3C9FE, 0xD3E4FF, 0x1F4876, 0xF8F9FF, 0x111318, 0xECEDF4, 0x1D2024},
        {0x00687A, 0x84D2E6, 0xABEDFF, 0x004E5C, 0xF5FAFC, 0x0F1416, 0xE9EFF1, 0x1B2022},
        {0x4C662B, 0xB1D18A, 0xCDEDA3, 0x354E16, 0xF9FAEF, 0x12140E, 0xEEEFE3, 0x1E201A},
        {0x5C5F62, 0xC5C6CA, 0xE1E2E6, 0x44474A, 0xFAF9FA, 0x121315, 0xEEEDEF, 0x1F2022},
        {0x2E6A4F, 0x96D5B4, 0xB1F1CF, 0x0F5138, 0xF5FBF4, 0x0F1511, 0xE9EFE9, 0x1B211D},
        {0x6750A4, 0xD0BCFF, 0xEADDFF, 0x4F378B, 0xFEF7FF, 0x141218, 0xF3EDF7, 0x211F26},
    };
    NSInteger i = MIN(MAX([NSUserDefaults.standardUserDefaults integerForKey:@"blank.theme"], 0), 7);
    return M3EHex(table[i][light], table[i][dark]);
}
#define M3E_PRIMARY             M3ERole(0, 1)
#define M3E_ON_PRIMARY          M3EHex(0xFFFFFF, 0x1D1B20)
#define M3E_SECONDARY_CONTAINER M3ERole(2, 3)
#define M3E_SURFACE             M3ERole(4, 5)
#define M3E_SURFACE_CONTAINER   M3ERole(6, 7)
#define M3E_ON_SURFACE          M3EHex(0x1D1B20, 0xE6E0E9)

static UIFont *M3EFont(CGFloat size, UIFontWeight weight) {
    UIFont *base = [UIFont systemFontOfSize:size weight:weight];
    UIFontDescriptor *d = [base.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    return d ? [UIFont fontWithDescriptor:d size:size] : base;
}

#pragma mark - Segmented list card

@interface M3ECard : UIView
@property(nonatomic) CGFloat topRadius, bottomRadius;
@property(nonatomic) UIColor *fill;
@end

@implementation M3ECard
- (instancetype)initWithFill:(UIColor *)fill {
    self = [super initWithFrame:CGRectZero];
    self.fill = fill;
    self.opaque = NO;
    self.contentMode = UIViewContentModeRedraw;
    return self;
}
- (void)drawRect:(CGRect)rect {
    CGRect r = CGRectInset(self.bounds, 0, 1.5);
    CGFloat t = MIN(self.topRadius, r.size.height / 2), b = MIN(self.bottomRadius, r.size.height / 2);
    UIBezierPath *p = [UIBezierPath bezierPath];
    [p addArcWithCenter:CGPointMake(CGRectGetMinX(r) + t, CGRectGetMinY(r) + t) radius:t startAngle:M_PI endAngle:1.5 * M_PI clockwise:YES];
    [p addArcWithCenter:CGPointMake(CGRectGetMaxX(r) - t, CGRectGetMinY(r) + t) radius:t startAngle:1.5 * M_PI endAngle:2 * M_PI clockwise:YES];
    [p addArcWithCenter:CGPointMake(CGRectGetMaxX(r) - b, CGRectGetMaxY(r) - b) radius:b startAngle:0 endAngle:0.5 * M_PI clockwise:YES];
    [p addArcWithCenter:CGPointMake(CGRectGetMinX(r) + b, CGRectGetMaxY(r) - b) radius:b startAngle:0.5 * M_PI endAngle:M_PI clockwise:YES];
    [p closePath];
    [self.fill setFill];
    [p fill];
}
@end

@interface UITableViewCell (M3E)
@end

@implementation UITableViewCell (M3E)
- (void)m3e_layoutSubviews {
    [self m3e_layoutSubviews]; // original implementation after the exchange

    UIView *v = self.superview;
    while (v && ![v isKindOfClass:UITableView.class]) v = v.superview;
    UITableView *table = (UITableView *)v;
    NSString *tableClass = NSStringFromClass(table.class), *cellClass = NSStringFromClass(self.class);
    // Leave system-owned lists (pickers, alerts, share sheets) alone.
    if (!table || [tableClass hasPrefix:@"_"] || [tableClass hasPrefix:@"UIPicker"] ||
        [cellClass hasPrefix:@"_"] ||
        ([cellClass hasPrefix:@"UI"] && self.class != UITableViewCell.class)) return;
    NSIndexPath *path = [table indexPathForRowAtPoint:self.center];
    if (!path) return;

    BOOL grouped = table.style != UITableViewStylePlain;
    if (![self.backgroundView isKindOfClass:M3ECard.class]) {
        self.backgroundColor = UIColor.clearColor;
        self.backgroundView = [[M3ECard alloc] initWithFill:grouped ? M3E_SURFACE_CONTAINER : UIColor.clearColor];
        self.selectedBackgroundView = [[M3ECard alloc] initWithFill:M3E_SECONDARY_CONTAINER];
    }
    // Large corners at the ends of a group, small ones between items. Sidebar items are pills.
    BOOL first = path.row == 0;
    BOOL last = path.row == [table numberOfRowsInSection:path.section] - 1;
    for (M3ECard *card in @[self.backgroundView, self.selectedBackgroundView]) {
        if (![card isKindOfClass:M3ECard.class]) continue;
        card.topRadius = !grouped ? 100 : (first ? 24 : 6);
        card.bottomRadius = !grouped ? 100 : (last ? 24 : 6);
        [card setNeedsDisplay];
    }
}
@end

#pragma mark - Expressive button: pill that morphs to a squircle on press, with a spring

@interface M3EPress : NSObject
@end

@implementation M3EPress
+ (instancetype)shared {
    static M3EPress *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [M3EPress new]; });
    return s;
}
- (void)animate:(UIButton *)b radius:(CGFloat)radius scale:(CGFloat)scale {
    [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.8
        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
        animations:^{
            b.layer.cornerRadius = radius;
            b.transform = CGAffineTransformMakeScale(scale, scale);
        } completion:nil];
}
- (void)down:(UIButton *)b { [self animate:b radius:12 scale:0.95]; }
- (void)up:(UIButton *)b { [self animate:b radius:b.bounds.size.height / 2 scale:1]; }
@end

void M3EStyleButton(UIButton *b) {
    b.backgroundColor = M3E_PRIMARY;
    b.tintColor = M3E_ON_PRIMARY;
    [b setTitleColor:M3E_ON_PRIMARY forState:UIControlStateNormal];
    b.titleLabel.font = M3EFont(17, UIFontWeightBold);
    b.layer.cornerRadius = b.bounds.size.height / 2;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    [b addTarget:M3EPress.shared action:@selector(down:) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [b addTarget:M3EPress.shared action:@selector(up:) forControlEvents:UIControlEventTouchUpInside |
        UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
}

#pragma mark - Wavy progress indicator

@interface M3EWave : UIView
@property(nonatomic, weak) UIProgressView *source;
@property(nonatomic) CADisplayLink *link;
@property(nonatomic) CGFloat phase;
@end

@implementation M3EWave
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self.link invalidate];
    self.link = nil;
    if (self.window) {
        self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
        self.link.preferredFramesPerSecond = 30;
        [self.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
}
- (void)tick {
    if (self.source.hidden) return;
    self.phase += 0.2;
    [self setNeedsDisplay];
}
- (void)drawRect:(CGRect)rect {
    CGFloat w = self.bounds.size.width, mid = self.bounds.size.height / 2;
    CGFloat end = MAX(2, (w - 4) * MIN(MAX(self.source.progress, 0), 1));
    CGFloat amp = UIAccessibilityIsReduceMotionEnabled() ? 0 : 2.5;
    UIBezierPath *wave = [UIBezierPath bezierPath];
    for (CGFloat x = 2; x <= end; x += 2) {
        CGPoint p = CGPointMake(x, mid + amp * sin(x / 40 * 2 * M_PI - self.phase));
        x == 2 ? [wave moveToPoint:p] : [wave addLineToPoint:p];
    }
    wave.lineWidth = 4;
    wave.lineCapStyle = kCGLineCapRound;
    [M3E_PRIMARY setStroke];
    [wave stroke];
    if (end + 8 < w - 2) {
        UIBezierPath *track = [UIBezierPath bezierPath];
        [track moveToPoint:CGPointMake(end + 8, mid)];
        [track addLineToPoint:CGPointMake(w - 2, mid)];
        track.lineWidth = 4;
        track.lineCapStyle = kCGLineCapRound;
        [M3E_SECONDARY_CONTAINER setStroke];
        [track stroke];
    }
}
@end

void M3EStyleProgress(UIProgressView *progress) {
    progress.progressTintColor = UIColor.clearColor;
    progress.trackTintColor = UIColor.clearColor;
    progress.clipsToBounds = NO;
    M3EWave *wave = [[M3EWave alloc] initWithFrame:CGRectMake(0, -4, progress.bounds.size.width, 12)];
    wave.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    wave.opaque = NO;
    wave.userInteractionEnabled = NO;
    wave.source = progress;
    [progress addSubview:wave];
}

#pragma mark - Global theme

void M3EApply(UIWindow *window) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        method_exchangeImplementations(
            class_getInstanceMethod(UITableViewCell.class, @selector(layoutSubviews)),
            class_getInstanceMethod(UITableViewCell.class, @selector(m3e_layoutSubviews)));
    });
    window.tintColor = M3E_PRIMARY;
    window.overrideUserInterfaceStyle = [NSUserDefaults.standardUserDefaults integerForKey:@"blank.dark"];

    UINavigationBarAppearance *bar = [UINavigationBarAppearance new];
    [bar configureWithOpaqueBackground];
    bar.backgroundColor = M3E_SURFACE;
    bar.shadowColor = UIColor.clearColor;
    bar.titleTextAttributes = @{NSFontAttributeName: M3EFont(20, UIFontWeightBold), NSForegroundColorAttributeName: M3E_ON_SURFACE};
    bar.largeTitleTextAttributes = @{NSFontAttributeName: M3EFont(36, UIFontWeightHeavy), NSForegroundColorAttributeName: M3E_ON_SURFACE};
    UINavigationBar.appearance.standardAppearance = bar;
    UINavigationBar.appearance.scrollEdgeAppearance = bar;
    UINavigationBar.appearance.compactAppearance = bar;

    UIToolbarAppearance *tools = [UIToolbarAppearance new];
    [tools configureWithOpaqueBackground];
    tools.backgroundColor = M3E_SURFACE_CONTAINER;
    tools.shadowColor = UIColor.clearColor;
    UIToolbar.appearance.standardAppearance = tools;
    if (@available(iOS 15.0, *)) UIToolbar.appearance.scrollEdgeAppearance = tools;

    UITableView.appearance.backgroundColor = M3E_SURFACE;
    UITableView.appearance.separatorStyle = UITableViewCellSeparatorStyleNone;
    UISwitch.appearance.onTintColor = M3E_PRIMARY;
    UISlider.appearance.minimumTrackTintColor = M3E_PRIMARY;
    UISlider.appearance.maximumTrackTintColor = M3E_SECONDARY_CONTAINER;
    UISegmentedControl.appearance.selectedSegmentTintColor = M3E_SECONDARY_CONTAINER;
}
