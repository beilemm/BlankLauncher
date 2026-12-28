# Run from the Amethyst-iOS checkout. iOS 27 runs TXM on every supported device except
# iPad8,11 / iPad8,12, but the file probe used to detect it is not reliable there.
import glob, re

rx = re.compile(r'^([A-Za-z_][\w \t\*]*?)\bDeviceGetJITFlags[ \t]*\(([^)]*)\)\s*\{', re.M)
hits = [(f, m) for f in glob.glob('Natives/**/*.[mc]', recursive=True)
        for m in rx.finditer(open(f, encoding='utf-8', errors='replace').read())]
assert len(hits) == 1, f'expected one DeviceGetJITFlags definition, found {[h[0] for h in hits]}'
path, m = hits[0]
ret, params = m.group(1).strip(), m.group(2).strip()
name = params.split()[-1].lstrip('*') if params not in ('', 'void') else ''
s = open(path, encoding='utf-8').read()
wrapper = f'''#import <sys/utsname.h>
{ret} DeviceGetJITFlagsUpstream({params});
{ret} DeviceGetJITFlags({params}) {{
    {ret} flags = DeviceGetJITFlagsUpstream({name});
    if (@available(iOS 27.0, *)) {{
        struct utsname u;
        uname(&u);
        if (strcmp(u.machine, "iPad8,11") && strcmp(u.machine, "iPad8,12")) {{
            flags = ({ret})(flags | JIT_FLAG_HAS_TXM);
        }}
    }}
    static BOOL logged;
    if (!logged) {{ logged = YES; NSLog(@"[JIT] effective flags: 0x%x", (unsigned)flags); }}
    return flags;
}}

{ret} DeviceGetJITFlagsUpstream({params}) {{'''
open(path, 'w', encoding='utf-8').write(s[:m.start()] + wrapper + s[m.end():])
print(f'TXM fix applied to {path}')
