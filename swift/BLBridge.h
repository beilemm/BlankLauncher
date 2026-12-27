#import <UIKit/UIKit.h>

// The only contract between the SwiftUI layer and the Objective-C launcher core.
@protocol BLBackend <NSObject>
- (nullable NSString *)accountName;
- (BOOL)busy;
- (double)progressFraction;
- (nonnull NSString *)statusText;
- (void)playVersion:(nonnull NSString *)version NS_SWIFT_NAME(play(_:));
- (void)showAccountsFrom:(nonnull UIView *)view NS_SWIFT_NAME(showAccounts(_:));
- (void)openClassic:(NSInteger)screen NS_SWIFT_NAME(openClassic(_:));
- (nonnull NSArray<NSString *> *)profileNames;
- (void)playProfile:(nonnull NSString *)name NS_SWIFT_NAME(playProfile(_:));
@end
