// Official Mojang metadata, SHA-1 verified. Call on a background queue.
#import <Foundation/Foundation.h>
#import <CommonCrypto/CommonDigest.h>

static BOOL SHAOK(NSData *d, NSString *sha) {
    unsigned char h[CC_SHA1_DIGEST_LENGTH];
    CC_SHA1(d.bytes, (CC_LONG)d.length, h);
    NSMutableString *s = [NSMutableString string];
    for (int i = 0; i < CC_SHA1_DIGEST_LENGTH; i++) [s appendFormat:@"%02x", h[i]];
    return [s isEqualToString:sha];
}
static NSData *Fetch(NSString *url, NSString *path, NSString *sha) {
    NSData *d = [NSData dataWithContentsOfFile:path];
    if (d && SHAOK(d, sha)) return d;
    for (int i = 0; i < 3; i++) {
        d = [NSData dataWithContentsOfURL:[NSURL URLWithString:url]];
        if (d && SHAOK(d, sha)) {
            [NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent
                withIntermediateDirectories:YES attributes:nil error:nil];
            return [d writeToFile:path atomically:YES] ? d : nil;
        }
    }
    return nil;
}
static id JSON(NSData *d) { return d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil; }
static BOOL Allowed(NSDictionary *lib) {
    if (!lib[@"rules"]) return YES;
    BOOL ok = NO;
    for (NSDictionary *r in lib[@"rules"]) {
        NSString *os = r[@"os"][@"name"];
        if (!os || [os isEqualToString:@"osx"]) ok = [r[@"action"] isEqualToString:@"allow"];
    }
    return ok;
}
static NSString *Download(NSString *version, NSString *root, void (^log)(NSString *)) {
    NSDictionary *list = JSON([NSData dataWithContentsOfURL:
        [NSURL URLWithString:@"https://piston-meta.mojang.com/mc/game/version_manifest_v2.json"]]);
    NSDictionary *entry = nil;
    for (NSDictionary *v in list[@"versions"]) if ([v[@"id"] isEqualToString:version]) entry = v;
    if (!entry) return @"Version not found (check network)";
    NSString *dir = [root stringByAppendingFormat:@"/versions/%@/%@", version, version];
    NSDictionary *info = JSON(Fetch(entry[@"url"], [dir stringByAppendingString:@".json"], entry[@"sha1"]));
    if (!info) return @"Version JSON failed";
    log(@"Client jar...");
    NSDictionary *c = info[@"downloads"][@"client"];
    if (!Fetch(c[@"url"], [dir stringByAppendingString:@".jar"], c[@"sha1"])) return @"Client failed";
    log(@"Libraries...");
    for (NSDictionary *lib in info[@"libraries"]) {
        NSDictionary *a = lib[@"downloads"][@"artifact"];
        if (!a || !Allowed(lib) || [lib[@"name"] containsString:@":natives-"]) continue;
        @autoreleasepool {
            if (!Fetch(a[@"url"], [root stringByAppendingFormat:@"/libraries/%@", a[@"path"]], a[@"sha1"]))
                return [@"Library failed: " stringByAppendingString:lib[@"name"]];
        }
    }
    NSDictionary *ai = info[@"assetIndex"];
    NSDictionary *index = JSON(Fetch(ai[@"url"], [root stringByAppendingFormat:@"/assets/indexes/%@.json", ai[@"id"]], ai[@"sha1"]));
    if (!index) return @"Asset index failed";
    NSArray *objects = [index[@"objects"] allValues];
    NSUInteger n = 0;
    for (NSDictionary *o in objects) {
        @autoreleasepool {
            NSString *h = o[@"hash"], *rel = [NSString stringWithFormat:@"%@/%@", [h substringToIndex:2], h];
            if (!Fetch([@"https://resources.download.minecraft.net/" stringByAppendingString:rel],
                       [root stringByAppendingFormat:@"/assets/objects/%@", rel], h)) return @"Asset failed, tap again to resume";
            if (++n % 250 == 0) log([NSString stringWithFormat:@"Assets %lu/%lu", (unsigned long)n, (unsigned long)objects.count]);
        }
    }
    return @"Download complete";
}

static NSData *Get(NSString *url) { return [NSData dataWithContentsOfURL:[NSURL URLWithString:url]]; }
static NSArray *Releases(void) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *v in [JSON(Get(@"https://piston-meta.mojang.com/mc/game/version_manifest_v2.json")) objectForKey:@"versions"])
        if ([v[@"type"] isEqualToString:@"release"]) [out addObject:v[@"id"]];
    return out;
}
// Fabric and Quilt: resolve the newest stable loader, save its profile, fetch its libraries.
static NSString *InstallLoader(NSString *loader, NSString *mc, NSString *root) {
    NSString *base = [loader isEqualToString:@"Fabric"] ? @"https://meta.fabricmc.net/v2/versions/loader"
                                                        : @"https://meta.quiltmc.org/v3/versions/loader";
    NSArray *list = JSON(Get([base stringByAppendingFormat:@"/%@", mc]));
    if (![list isKindOfClass:NSArray.class] || !list.count) return @"Loader not available for this version";
    NSString *ver = list[0][@"loader"][@"version"];
    for (NSDictionary *e in list)
        if (![e[@"loader"][@"version"] containsString:@"-"]) { ver = e[@"loader"][@"version"]; break; }
    NSData *raw = Get([base stringByAppendingFormat:@"/%@/%@/profile/json", mc, ver]);
    NSDictionary *profile = JSON(raw);
    if (![profile isKindOfClass:NSDictionary.class]) return @"Loader profile failed";
    for (NSDictionary *lib in profile[@"libraries"]) {
        NSArray *p = [lib[@"name"] componentsSeparatedByString:@":"];
        if (p.count < 3) continue;
        NSString *file = [NSString stringWithFormat:@"%@-%@%@.jar", p[1], p[2], p.count > 3 ? [@"-" stringByAppendingString:p[3]] : @""];
        NSString *rel = [NSString stringWithFormat:@"%@/%@/%@/%@",
            [p[0] stringByReplacingOccurrencesOfString:@"." withString:@"/"], p[1], p[2], file];
        NSString *url = [lib[@"url"] stringByAppendingString:rel];
        NSString *sha = lib[@"sha1"];
        if (!sha) sha = [[[NSString alloc] initWithData:Get([url stringByAppendingString:@".sha1"]) ?: NSData.data encoding:NSUTF8StringEncoding]
                         stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!Fetch(url, [root stringByAppendingFormat:@"/libraries/%@", rel], sha))
            return [@"Loader library failed: " stringByAppendingString:lib[@"name"]];
    }
    NSString *dir = [root stringByAppendingFormat:@"/versions/%@", profile[@"id"]];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    if (![raw writeToFile:[dir stringByAppendingFormat:@"/%@.json", profile[@"id"]] atomically:YES]) return @"Save failed";
    return [NSString stringWithFormat:@"%@ %@ installed", loader, ver];
}
