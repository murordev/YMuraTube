#import <Foundation/Foundation.h>
@interface YTPlaybackStats : NSObject
+ (void)noteTransfer:(NSUInteger)bytes elapsed:(NSTimeInterval)seconds;
+ (void)noteTransfer:(NSUInteger)bytes
             elapsed:(NSTimeInterval)seconds
               paced:(BOOL)paced;
+ (unsigned long long)totalBytes;
+ (double)speedKbps;
@end
