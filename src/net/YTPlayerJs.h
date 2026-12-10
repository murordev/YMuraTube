#import <Foundation/Foundation.h>
@interface YTPlayerJs : NSObject
+ (NSInteger)signatureTimestamp;
+ (NSString *)playerId;
+ (void)forgetPlayerId;
@end
