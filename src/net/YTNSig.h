#import <Foundation/Foundation.h>
@interface YTNSig : NSObject
+ (YTNSig *)shared;
- (void)prepare;
- (BOOL)isReady;
- (NSString *)transform:(NSString *)n;
- (void)streamStarted;
- (void)streamOpening;
- (NSString *)fixUrl:(NSString *)url;
@end
