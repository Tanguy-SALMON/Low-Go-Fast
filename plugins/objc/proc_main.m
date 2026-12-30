// stand-alone form of a plugin: one line of closes in, one value out
#import "Plugin.h"
int main(void) {
  PluginClass *plugin = [PluginClass new];
  char line[4096];
  while (fgets(line, sizeof line, stdin)) @autoreleasepool {
    double closes[256]; int64_t n = 0;
    for (char *p = line, *end; n < 256; p = end) { double v = strtod(p, &end); if (end == p) break; closes[n++] = v; }
    printf("%.17g\n", [plugin evaluate:closes count:n]); fflush(stdout);
  }
}
