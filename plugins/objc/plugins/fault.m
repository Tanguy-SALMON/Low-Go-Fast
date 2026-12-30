#import "Plugin.h"
@implementation PluginClass
- (double)evaluate:(const double *)closes count:(int64_t)count { *(volatile double *)0 = closes[count - 1]; return 0; }
@end
