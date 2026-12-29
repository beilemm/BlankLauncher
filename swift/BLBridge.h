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
/// Selecting also applies (or removes) the isolated game folder.
- (void)selectProfile:(nonnull NSString *)name NS_SWIFT_NAME(select(profile:));
- (void)selectVersion:(nonnull NSString *)version NS_SWIFT_NAME(select(version:));
- (nonnull NSString *)selectedProfile;
- (nonnull NSString *)versionOfProfile:(nonnull NSString *)name NS_SWIFT_NAME(version(ofProfile:));

- (nullable id)preferenceForKey:(nonnull NSString *)key NS_SWIFT_NAME(preference(_:));
- (void)setPreference:(nonnull id)value forKey:(nonnull NSString *)key NS_SWIFT_NAME(setPreference(_:key:));
- (double)maximumMemory;

- (nonnull NSArray<NSString *> *)rendererKeys NS_SWIFT_NAME(rendererKeys());
- (nonnull NSArray<NSString *> *)rendererNames NS_SWIFT_NAME(rendererNames());
- (nonnull NSArray<NSString *> *)modNames NS_SWIFT_NAME(modNames());
- (void)deleteMod:(nonnull NSString *)name NS_SWIFT_NAME(deleteMod(_:));
- (void)importFilesWithExtension:(nonnull NSString *)extension NS_SWIFT_NAME(importFiles(_:));

/// Keys: name, version, major, internal ("1"/"0"), selected ("1"/"0").
- (nonnull NSArray<NSDictionary<NSString *, NSString *> *> *)javaRuntimes NS_SWIFT_NAME(javaRuntimes());
- (void)selectJava:(nonnull NSString *)name major:(nonnull NSString *)major NS_SWIFT_NAME(selectJava(_:major:));
- (void)deleteJava:(nonnull NSString *)name NS_SWIFT_NAME(deleteJava(_:));
/// Empty when no runtime is being installed.
- (nonnull NSString *)javaStatus NS_SWIFT_NAME(javaStatus());

/// 1 profiles, 2 custom controls, 3 run a .jar, 4 install Fabric, 5 gamepad mapping, 6 game folders
- (nonnull NSString *)gameDirectory NS_SWIFT_NAME(gameDirectory());
- (void)openClassic:(NSInteger)screen NS_SWIFT_NAME(openClassic(_:));
- (void)installModpack:(nonnull NSString *)projectID title:(nonnull NSString *)title url:(nonnull NSString *)url NS_SWIFT_NAME(installModpack(id:title:url:));
/// Name to fetch the skin for; local accounts always get Steve.
- (nonnull NSString *)skinName;
- (nonnull NSArray<NSString *> *)saveNames NS_SWIFT_NAME(saveNames());
- (void)deleteSave:(nonnull NSString *)name NS_SWIFT_NAME(deleteSave(_:));
- (nonnull NSString *)logPath NS_SWIFT_NAME(logPath());
- (void)resetSettings;
/// Keys: name, kind, selected ("1"/"0").
- (nonnull NSArray<NSDictionary<NSString *, NSString *> *> *)accounts NS_SWIFT_NAME(accounts());
- (void)useAccount:(nonnull NSString *)name NS_SWIFT_NAME(useAccount(_:));
- (void)removeAccount:(nonnull NSString *)name NS_SWIFT_NAME(removeAccount(_:));
/// An empty password creates an offline account, otherwise signs in to Ely.by.
- (void)addAccount:(nonnull NSString *)name password:(nonnull NSString *)password NS_SWIFT_NAME(addAccount(_:password:));
@end
