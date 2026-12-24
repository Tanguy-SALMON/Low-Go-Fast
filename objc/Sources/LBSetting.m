#import "LBSetting.h"

/// Takes the innermost remaining digit of a mixed-radix index: returns `values[index % count]`, divides
/// `index`.
static NSInteger LBTakeValue(NSInteger *index, const NSInteger *values, NSInteger count) {
    const NSInteger value = values[*index % count];
    *index /= count;
    return value;
}

LBSetting LBSettingAtIndex(NSInteger sid) {
    NSInteger rest = sid;
    LBSetting setting = {.sid = sid};
    // From the innermost loop of the specification to the outermost.
    setting.hold = LBTakeValue(&rest, (const NSInteger[]){60, 240}, 2);
    setting.targetTenths = LBTakeValue(&rest, (const NSInteger[]){20, 40}, 2);
    setting.stopTenths = LBTakeValue(&rest, (const NSInteger[]){15, 25}, 2);
    setting.rsiHigh = LBTakeValue(&rest, (const NSInteger[]){70, 80}, 2);
    setting.rsiPeriod = LBTakeValue(&rest, (const NSInteger[]){9, 14}, 2);
    setting.breakout = LBTakeValue(&rest, (const NSInteger[]){20, 40}, 2);
    setting.slopeMinCenti = LBTakeValue(&rest, (const NSInteger[]){10, 40}, 2);
    setting.slopeLength = LBTakeValue(&rest, (const NSInteger[]){20, 40}, 2);
    setting.slow = LBTakeValue(&rest, (const NSInteger[]){50, 100, 200}, 3);
    setting.fast = LBTakeValue(&rest, (const NSInteger[]){5, 10, 20}, 3);
    return setting;
}
