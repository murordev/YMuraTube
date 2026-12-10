#import <Foundation/Foundation.h>
@interface YTPoToken : NSObject
+ (YTPoToken *)shared;
- (void)prepare;
- (BOOL)isReady;
- (NSString *)tokenFor:(NSString *)binding;
@end
