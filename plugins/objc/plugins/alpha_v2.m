#import "Plugin.h"
@implementation PluginClass
- (double)evaluate:(const double *)closes count:(int64_t)count { return closes[count - 1] - closes[0]; }
@end
