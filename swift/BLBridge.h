#import <UIKit/UIKit.h>

// The only contract between the SwiftUI layer and the Objective-C launcher core.
@protocol BLBackend <NSObject>
- (nullable NSString *)accountName;
- (BOOL)busy;
- (double)progressFraction;
- (nonnull NSString *)statusText;
- (void)playVersion:(nonnull NSString *)version NS_SWIFT_NAME(play(version:));
- (void)playProfile:(nonnull NSString *)name NS_SWIFT_NAME(play(profile:));
- (void)showAccountsFrom:(nonnull UIView *)view NS_SWIFT_NAME(showAccounts(_:));
- (nonnull NSArray<NSString *> *)profileNames NS_SWIFT_NAME(profileNames());

- (nullable id)preferenceForKey:(nonnull NSString *)key NS_SWIFT_NAME(preference(_:));
- (void)setPreference:(nonnull id)value forKey:(nonnull NSString *)key NS_SWIFT_NAME(setPreference(_:key:));
- (double)maximumMemory;

- (nonnull NSArray<NSString *> *)rendererKeys NS_SWIFT_NAME(rendererKeys());
- (nonnull NSArray<NSString *> *)rendererNames NS_SWIFT_NAME(rendererNames());
- (nonnull NSArray<NSString *> *)modNames NS_SWIFT_NAME(modNames());
- (void)deleteMod:(nonnull NSString *)name NS_SWIFT_NAME(deleteMod(_:));
- (void)importFilesWithExtension:(nonnull NSString *)extension NS_SWIFT_NAME(importFiles(_:));

/// 0 all settings, 1 profiles, 2 custom controls, 3 run a .jar, 4 install Fabric
- (nonnull NSString *)gameDirectory NS_SWIFT_NAME(gameDirectory());
- (void)openClassic:(NSInteger)screen NS_SWIFT_NAME(openClassic(_:));
@end
