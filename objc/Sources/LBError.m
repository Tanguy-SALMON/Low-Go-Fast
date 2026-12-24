#import "LBError.h"

NSErrorDomain const LBErrorDomain = @"LBErrorDomain";

NSError *LBMakeError(LBErrorCode code, NSString *format, ...) {
    va_list arguments;
    va_start(arguments, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:arguments];
    va_end(arguments);
    return [NSError errorWithDomain:LBErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey : message}];
}
