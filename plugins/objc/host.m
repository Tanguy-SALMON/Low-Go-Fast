// Plugin host in Objective-C: dlopen a loadable bundle, ask the runtime which of its classes adopts Plugin. Contract and modes: ../SPEC.md
#import "Plugin.h"
#import <dlfcn.h>
#import <objc/runtime.h>
#import <sys/stat.h>

#define COUNT 8
static double closes[COUNT] = {100, 102, 101, 105, 107, 106, 110, 109};

@implementation PluginClass // `first`, compiled in the host
- (double)evaluate:(const double *)c count:(int64_t)__unused count { return c[0]; }
@end

@interface Loaded : NSObject { @public void *lib; struct stat st; }
@property (nonatomic) id<Plugin> plugin;
@end
@implementation Loaded
- (NSString *)load:(NSString *)path { // nil, or why it failed
  if (!(lib = dlopen(path.fileSystemRepresentation, RTLD_NOW | RTLD_LOCAL))) return @(dlerror());
  __block Class found = Nil;
  objc_enumerateClasses(lib, NULL, @protocol(Plugin), Nil, ^(Class c, BOOL *stop) { found = c; *stop = YES; });
  if ([found instancesRespondToSelector:@selector(evaluate:count:)] && (self.plugin = [found new])) return nil;
  [self unload];
  return @"no class adopts the protocol Plugin";
}
- (void)unload { // the instance must die before its class
  @autoreleasepool { self.plugin = nil; }
  if (lib) dlclose(lib);
  lib = NULL;
}
@end

static NSArray<NSString *> *plugins(NSString *dir) { // names, sorted
  NSMutableArray *names = [NSMutableArray array];
  for (NSString *f in [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:nil])
    if (![f hasPrefix:@"."] && [f.pathExtension isEqual:@"bundle"]) [names addObject:f.stringByDeletingPathExtension];
  return [names sortedArrayUsingSelector:@selector(compare:)];
}
static NSString *file(NSString *dir, NSString *name) { return [NSString stringWithFormat:@"%@/%@.bundle", dir, name]; }

static void watch(NSString *dir) {
  NSMutableDictionary<NSString *, Loaded *> *all = [NSMutableDictionary dictionary];
  NSString *last = nil;
  for (BOOL first = YES;; first = NO) @autoreleasepool {
    NSArray *names = plugins(dir);
    for (NSString *name in names) {
      struct stat st; if (stat(file(dir, name).fileSystemRepresentation, &st)) continue;
      Loaded *p = all[name] ?: (all[name] = [Loaded new]);
      if (p->st.st_ino == st.st_ino && p->st.st_size == st.st_size && !memcmp(&p->st.st_mtimespec, &st.st_mtimespec, sizeof st.st_mtimespec)) continue;
      [p unload]; p->st = st;
      NSString *why = [p load:file(dir, name)];
      if (why) printf("loadfail %s %s\n", name.UTF8String, why.UTF8String); else printf("load %s\n", name.UTF8String);
      fflush(stdout);
    }
    for (NSString *name in all.allKeys) if (![names containsObject:name]) {
      [all[name] unload]; [all removeObjectForKey:name];
      printf("unload %s\n", name.UTF8String);
    }
    NSMutableString *line = [@"tick" mutableCopy];
    for (NSString *name in [all.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
      Loaded *p = all[name]; if (!p.plugin) continue;
      @try { [line appendFormat:@" %@=%.10g", name, [p.plugin evaluate:closes count:COUNT]]; }
      @catch (id e) { printf("error %s %s\n", name.UTF8String, [e description].UTF8String); p.plugin = nil; }
    }
    if (![line isEqual:last]) { puts(line.UTF8String); last = line; }
    if (first) puts("ready");
    fflush(stdout); usleep(50000);
  }
}

static void mark(const char *label) { char b[64]; printf("mark %s\n", label); fflush(stdout); if (!fgets(b, sizeof b, stdin)) exit(1); }
static Loaded *loadOrExit(NSString *path) {
  Loaded *p = [Loaded new]; NSString *why = [p load:path];
  if (why) { printf("loadfail %s %s\n", path.UTF8String, why.UTF8String); exit(1); }
  return p;
}
static double once(NSString *path) {
  @autoreleasepool { Loaded *p = loadOrExit(path); double v = [p.plugin evaluate:closes count:COUNT]; [p unload]; return v; }
}
static double now(void) { return (double)clock_gettime_nsec_np(CLOCK_UPTIME_RAW); }
static double median(double *t, size_t n) {
  qsort_b(t, n, sizeof *t, ^(const void *a, const void *b) { double x = *(const double *)a, y = *(const double *)b; return (x > y) - (x < y); });
  return t[n / 2];
}

static double sink;
static double perCall(id<Plugin> p) { // the same message send for both: the class in the host, the class in the plugin
  double best = 1e18;
  for (int rep = 0; rep < 5; rep++) {
    int64_t n = 0; double t0 = now(), t;
    do { for (int i = 0; i < 1000000; i++) { closes[0] = i; sink += [p evaluate:closes count:COUNT]; } n += 1000000; t = now() - t0; } while (t < 1e8);
    best = MIN(best, t / n);
  }
  return best;
}

@interface Child : NSObject
@property NSTask *task; @property NSPipe *in, *out;
@end
@implementation Child
+ (instancetype)start:(NSString *)exe {
  Child *c = [self new]; c.task = [NSTask new]; c.in = [NSPipe pipe]; c.out = [NSPipe pipe];
  c.task.executableURL = [NSURL fileURLWithPath:exe]; c.task.standardInput = c.in; c.task.standardOutput = c.out;
  NSError *e; if (![c.task launchAndReturnError:&e]) { printf("%s\n", e.description.UTF8String); exit(1); }
  return c;
}
- (BOOL)ask:(double *)v {
  char line[256]; size_t n = 0; ssize_t got;
  for (int i = 0; i < COUNT; i++) n += (size_t)snprintf(line + n, sizeof line - n, "%.17g%c", closes[i], i < COUNT - 1 ? ' ' : '\n');
  if (write(self.in.fileHandleForWriting.fileDescriptor, line, n) < 0) return NO;
  for (n = 0; !n || line[n - 1] != '\n'; n += (size_t)got)
    if ((got = read(self.out.fileHandleForReading.fileDescriptor, line + n, sizeof line - 1 - n)) <= 0) return NO;
  line[n] = 0; *v = strtod(line, NULL); return YES;
}
@end

int main(int argc, char **argv) { @autoreleasepool {
  if (argc < 3) return 2;
  NSString *mode = @(argv[1]), *dir = @(argv[2]); double sum = 0;
  if ([mode isEqual:@"watch"]) watch(dir);
  NSMutableArray<NSString *> *fleet = [NSMutableArray array];
  for (NSString *name in plugins(dir)) [fleet addObject:file(dir, name)];
  if ([mode isEqual:@"cycles"]) {
    for (int i = 0; i < 10; i++) sum += once(fleet[0]);
    mark("warm"); for (NSString *f in fleet) sum += once(f);
    mark("c100"); for (int r = 0; r < 9; r++) for (NSString *f in fleet) sum += once(f);
    mark("c1000"); printf("sum %.6f\n", sum);
  }
  if ([mode isEqual:@"many"]) {
    NSMutableArray *kept = [NSMutableArray array]; mark("empty");
    for (NSString *f in fleet) { Loaded *p = loadOrExit(f); [kept addObject:p]; sum += [p.plugin evaluate:closes count:COUNT]; }
    mark("loaded"); printf("sum %.6f\n", sum);
  }
  if ([mode isEqual:@"bench"] && argc > 3) {
    double t[128]; size_t n = MIN(fleet.count, 128u);
    for (size_t i = 0; i < n; i++) @autoreleasepool {
      NSString *f = fleet[i]; double t0 = now();
      Loaded *p = loadOrExit(f); sum += [p.plugin evaluate:closes count:COUNT]; t[i] = now() - t0; [p unload];
    }
    printf("load_us %.3f\n", median(t, n) / 1000);
    Loaded *p = loadOrExit(@(argv[3]));
    printf("static_ns %.3f\n", perCall([PluginClass new])); printf("call_ns %.3f\n", perCall(p.plugin));
  }
  if ([mode isEqual:@"proc"] && argc > 3) {
    signal(SIGPIPE, SIG_IGN);
    Child *good = [Child start:dir]; double v = 0, t[2000]; if (![good ask:&v]) return 1;
    printf("value %.10g\n", v);
    for (int i = 0; i < 2000; i++) { double t0 = now(); [good ask:&v]; t[i] = now() - t0; }
    printf("proc_us %.3f\n", median(t, 2000) / 1000); fflush(stdout);
    Child *bad = [Child start:@(argv[3])]; double x;
    if (![bad ask:&x]) { [bad.task waitUntilExit]; printf("survived child ended by %s %d\n", bad.task.terminationReason == NSTaskTerminationReasonUncaughtSignal ? "signal" : "status", bad.task.terminationStatus); }
    if ([good ask:&v]) printf("value %.10g\n", v);
  }
  return 0;
} }
