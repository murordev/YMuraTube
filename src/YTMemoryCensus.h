#import <Foundation/Foundation.h>
extern NSString *const YTMemoryCensusNotification;
extern NSString *const YTMemoryCensusNotesKey;
void YTMemoryCensusStart(void);
void YTMemoryCensusNow(NSString *reason);
@interface YTCacheTally : NSObject <NSCacheDelegate>
- (void)noteObject:(id)object cost:(NSUInteger)cost;
- (NSString *)summary;
@end
