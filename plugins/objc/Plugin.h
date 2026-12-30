// The contract: one class that adopts this protocol. All that a plugin's author needs.
#import <Foundation/Foundation.h>
@protocol Plugin <NSObject>
- (double)evaluate:(const double *)closes count:(int64_t)count;
@end
// Class names are global to the process: make.sh turns PluginClass into Plugin_<file name>, the macro trick of Apple's "Preventing Name Conflicts".
@interface PluginClass : NSObject <Plugin>
@end
