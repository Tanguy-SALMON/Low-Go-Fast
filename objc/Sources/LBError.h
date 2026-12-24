/// Error domain, codes and constructor shared by every fallible method.

@import Foundation;

NS_ASSUME_NONNULL_BEGIN

extern NSErrorDomain const LBErrorDomain;

typedef NS_ERROR_ENUM(LBErrorDomain, LBErrorCode){
    /// The data directory holds no candle file.
    LBErrorNoCandleFiles = 1,
    /// A candle line breaks the format of SPEC.md section 3.
    LBErrorMalformedCandle = 2,
};

/// Builds an error of `LBErrorDomain` whose localized description is the formatted message.
NSError *LBMakeError(LBErrorCode code, NSString *format, ...) NS_FORMAT_FUNCTION(2, 3);

NS_ASSUME_NONNULL_END
