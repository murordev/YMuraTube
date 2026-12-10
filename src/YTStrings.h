#import <Foundation/Foundation.h>
NSString *YTLoc(NSString *russian);
NSString *YTLocF(NSString *russian, ...) NS_FORMAT_FUNCTION(1, 2);
NSString *YTCompactCount(long long value);
@interface YTStrings : NSObject
+ (NSArray *)languages;
+ (NSString *)current;
+ (void)reset;
+ (BOOL)isRightToLeft;
@end
