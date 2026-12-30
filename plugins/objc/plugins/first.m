#import "Plugin.h"
@implementation PluginClass
- (double)evaluate:(const double *)closes count:(int64_t)__unused count { return closes[0]; }
@end
