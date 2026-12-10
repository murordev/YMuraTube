#import <Foundation/Foundation.h>
@interface YTSubtitleTrack : NSObject
@property (nonatomic, copy) NSString *language;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *url;
@property (nonatomic, assign) BOOL automatic;
- (NSString *)displayName;
@end
@interface YTSubtitleCue : NSObject
@property (nonatomic, assign) NSTimeInterval start;
@property (nonatomic, assign) NSTimeInterval end;
@property (nonatomic, copy) NSString *text;
@end
@interface YTSubtitles : NSObject
+ (NSArray *)tracksIn:(NSDictionary *)playerResponse;
+ (NSArray *)cuesFor:(YTSubtitleTrack *)track;
@end
