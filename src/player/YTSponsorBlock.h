#import <Foundation/Foundation.h>
@interface YTSponsorSegment : NSObject
@property (nonatomic, assign) NSTimeInterval start;
@property (nonatomic, assign) NSTimeInterval end;
@property (nonatomic, copy) NSString *category;
@end
@interface YTSponsorBlock : NSObject
+ (NSArray *)segmentsFor:(NSString *)videoId;
@end
