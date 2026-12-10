#import <UIKit/UIKit.h>
@class AVPlayer;
@class YTSabr;
@interface YTStatsSnapshot : NSObject
@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, strong) NSDictionary *playerJson;
@property (nonatomic, strong) YTSabr *sabr;
@property (nonatomic, copy) NSString *videoId;
@property (nonatomic, strong) NSArray *heights;
@property (nonatomic, assign) CGSize viewport;
@property (nonatomic, assign) float rate;
@end
@interface YTStatsPanel : UIControl
@property (nonatomic, copy) YTStatsSnapshot *(^source)(void);
@property (nonatomic, copy) void (^onClose)(void);
- (CGFloat)preferredHeight;
- (void)start;
- (void)stop;
@end
