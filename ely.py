# Run after patch.py, from the Amethyst-iOS checkout: Ely.by sign-in + Material-style UI.
def sub(path, old, new):
    s = open(path, encoding='utf-8').read()
    assert old in s, f'{path}: upstream changed, not found: {old!r}'
    open(path, 'w', encoding='utf-8').write(s.replace(old, new, 1))

A = 'Natives/authenticator/'
NC = 'Natives/LauncherNavigationController.m'
AL = 'Natives/AccountListViewController.m'

sub(A+'BaseAuthenticator.h', '@interface LocalAuthenticator', '''@interface ElyAuthenticator : BaseAuthenticator
+ (BOOL)ownsGame;
@end

@interface LocalAuthenticator''')
sub(A+'BaseAuthenticator.m', 'if ([authData[@"expiresAt"] longValue] == 0) {', '''if ([authData[@"ely"] boolValue]) {
        return [[ElyAuthenticator alloc] initWithData:authData];
    } else if ([authData[@"expiresAt"] longValue] == 0) {''')

with open(A+'LocalAuthenticator.m', 'a', encoding='utf-8') as f:
    f.write(r'''
@implementation ElyAuthenticator

// True once a Microsoft account that owns Minecraft has signed in on this device.
+ (BOOL)ownsGame {
    NSString *dir = [NSString stringWithFormat:@"%s/accounts", getenv("AME_HOME")];
    for (NSString *file in [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:nil]) {
        if (![file hasSuffix:@".json"] || [file hasPrefix:@"Demo."]) continue;
        NSData *d = [NSData dataWithContentsOfFile:[dir stringByAppendingPathComponent:file]];
        NSDictionary *a = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        if (a[@"xuid"] && [MicrosoftAuthenticator tokenDataOfProfile:a[@"xuid"]]) return YES;
    }
    return NO;
}

- (void)post:(NSString *)path body:(NSDictionary *)body callback:(Callback)callback {
    NSURL *url = [NSURL URLWithString:[@"https://authserver.ely.by/auth/" stringByAppendingString:path]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *res, NSError *err) {
        NSDictionary *json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            NSDictionary *profile = json[@"selectedProfile"];
            if (!json[@"accessToken"] || !profile) {
                NSString *msg = json[@"errorMessage"] ?: err.localizedDescription ?: @"Ely.by sign-in failed";
                callback([NSError errorWithDomain:@"ElyBy" code:1 userInfo:@{
                    NSLocalizedDescriptionKey: msg,
                    @"com.alamofire.serialization.response.error.data": [msg dataUsingEncoding:NSUTF8StringEncoding]
                }], NO);
                return;
            }
            NSMutableString *uuid = [profile[@"id"] mutableCopy];
            if (uuid.length == 32)
                for (NSNumber *i in @[@20, @16, @12, @8]) [uuid insertString:@"-" atIndex:i.intValue];
            NSString *name = profile[@"name"];
            NSString *file = [NSString stringWithFormat:@"%s/accounts/%@.json", getenv("AME_HOME"), name];
            NSData *old = [NSData dataWithContentsOfFile:file];
            if (old && ![[NSJSONSerialization JSONObjectWithData:old options:0 error:nil][@"ely"] boolValue]) {
                showDialog(@"Error", @"A non-Ely.by account already uses this username. Remove it first, or use a different Ely.by nickname.");
                callback(nil, NO);
                return;
            }
            self.authData[@"ely"] = @YES;
            self.authData[@"username"] = name;
            self.authData[@"profileId"] = uuid;
            self.authData[@"accessToken"] = json[@"accessToken"];
            self.authData[@"clientToken"] = json[@"clientToken"];
            callback(nil, [self saveChanges]);
        });
    }] resume];
}

// input = @[login, password]
- (void)loginWithCallback:(Callback)callback {
    NSArray *input = (NSArray *)self.authData[@"input"];
    [self post:@"authenticate" body:@{@"username": input[0], @"password": input[1],
        @"clientToken": NSUUID.UUID.UUIDString} callback:callback];
}

- (void)refreshTokenWithCallback:(Callback)callback {
    [self post:@"refresh" body:@{@"accessToken": self.authData[@"accessToken"] ?: @"",
        @"clientToken": self.authData[@"clientToken"] ?: @""} callback:callback];
}

@end
''')
sub(A+'LocalAuthenticator.m', '#import "BaseAuthenticator.h"\n',
    '#import "BaseAuthenticator.h"\n#import "../ios_uikit_bridge.h"\n')

# Account picker: Ely.by replaces the local (offline) option.
sub(AL, '[self actionLoginLocal:sender];\n    }];\n    [picker addAction:actionLocal];',
    '[self actionLoginLocal:sender];\n    }];\n    [picker addAction:[UIAlertAction actionWithTitle:@"Ely.by" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { [self actionLoginEly:sender]; }]];')
sub(AL, '} else if (selected[@"xboxGamertag"] == nil) {', '''} else if ([selected[@"ely"] boolValue]) {
        cell.detailTextLabel.text = @"Ely.by";
    } else if (selected[@"xboxGamertag"] == nil) {''')
sub(AL, '- (void)actionLoginLocal:(UIView *)sender {', '''- (void)actionLoginEly:(UITableViewCell *)sender {
    UIAlertController *c = [UIAlertController alertControllerWithTitle:@"Sign in with Ely.by"
        message:@"If two-factor auth is on, type password:123456" preferredStyle:UIAlertControllerStyleAlert];
    [c addTextFieldWithConfigurationHandler:^(UITextField *f) {
        f.placeholder = @"Username or email";
        f.autocapitalizationType = UITextAutocapitalizationTypeNone;
        f.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [c addTextFieldWithConfigurationHandler:^(UITextField *f) {
        f.placeholder = @"Password";
        f.secureTextEntry = YES;
    }];
    [c addAction:[UIAlertAction actionWithTitle:@"Sign in" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [self addActivityIndicatorTo:sender];
        self.tableView.userInteractionEnabled = NO;
        ElyAuthenticator *auth = [[ElyAuthenticator alloc] initWithInput:@""];
        auth.authData[@"input"] = @[c.textFields[0].text, c.textFields[1].text];
        BaseAuthenticator.current = nil;
        [auth loginWithCallback:^(id status, BOOL success) {
            self.tableView.userInteractionEnabled = YES;
            [self removeActivityIndicatorFrom:sender];
            if (success) {
                BaseAuthenticator.current = auth;
                self.whenItemSelected();
                [self dismissViewControllerAnimated:YES completion:nil];
            } else if (status) {
                showDialog(@"Error", [status localizedDescription]);
            }
        }];
    }]];
    [c addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:c animated:YES completion:nil];
}

- (void)actionLoginLocal:(UIView *)sender {''')
# Remove the offline option from the sheet.
s = open(AL).read()
i = s.index('    UIAlertAction *actionLocal = ')
j = s.index('    [picker addAction:[UIAlertAction actionWithTitle:@"Ely.by"', i)
open(AL, 'w').write(s[:i] + s[j:])

# Play requires an Ely.by account plus one verified Microsoft owner.
sub(NC, '    [self setInteractionEnabled:NO forDownloading:YES];\n\n    NSString *versionId', '''    if (![BaseAuthenticator.current isKindOfClass:ElyAuthenticator.class] || !ElyAuthenticator.ownsGame) {
        showDialog(@"Sign in required", @"1. Sign in once with a Microsoft account that owns Minecraft.\\n2. Then add and select your Ely.by account.");
        return;
    }

    [self setInteractionEnabled:NO forDownloading:YES];

    NSString *versionId''')
sub(NC, 'if ([BaseAuthenticator.current isKindOfClass:MicrosoftAuthenticator.class]) {',
    'if ([BaseAuthenticator.current isKindOfClass:MicrosoftAuthenticator.class] || [BaseAuthenticator.current isKindOfClass:ElyAuthenticator.class]) {')
sub(NC, 'showDialog(localize(@"Error", nil), status);\n', 'showDialog(localize(@"Error", nil), status);\n                [self setInteractionEnabled:YES forDownloading:NO];\n')

# Load authlib-injector for Ely.by sessions (skins, Ely.by servers).
J = 'Natives/JavaLauncher.m'
sub(J, '#import "ios_uikit_bridge.h"\n', '#import "ios_uikit_bridge.h"\n#import "authenticator/BaseAuthenticator.h"\n')
sub(J, '    // Workaround random stack guard allocation crashes\n', '''    if ([BaseAuthenticator.current isKindOfClass:ElyAuthenticator.class]) {
        margv[++margc] = [NSString stringWithFormat:@"-javaagent:%@/authlib-injector.jar=ely.by", librariesPath].UTF8String;
    }

    // Workaround random stack guard allocation crashes
''')

# Material 3 style: purple palette, tonal surfaces, pill buttons.
sub(NC, 'colorWithRed:121/255.0 green:56/255.0 blue:162/255.0 alpha:1.0]', 'colorWithRed:103/255.0 green:80/255.0 blue:164/255.0 alpha:1.0]')
sub(NC, 'self.buttonInstall.layer.cornerRadius = 5;', 'self.buttonInstall.layer.cornerRadius = (self.toolbar.frame.size.height - 8) / 2;')
sub('Natives/SceneDelegate.m', '[self.window makeKeyAndVisible];', '''UIColor *surface = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        return t.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithRed:0.08 green:0.07 blue:0.09 alpha:1]
            : [UIColor colorWithRed:0.99 green:0.97 blue:1.00 alpha:1];
    }];
    UINavigationBarAppearance *bar = [UINavigationBarAppearance new];
    [bar configureWithOpaqueBackground];
    bar.backgroundColor = surface;
    bar.shadowColor = UIColor.clearColor;
    UINavigationBar.appearance.standardAppearance = bar;
    UINavigationBar.appearance.scrollEdgeAppearance = bar;
    UITableView.appearance.backgroundColor = surface;
    UISwitch.appearance.onTintColor = self.window.tintColor;
    [self.window makeKeyAndVisible];''')
print('ely.by + material patched')
