#import "Plugin.h"
@implementation PluginClass
- (double)evaluate:(const double *)closes count:(int64_t)count { return [@[ @(closes[0]) ][(NSUInteger)count] doubleValue]; } // NSRangeException
@end
