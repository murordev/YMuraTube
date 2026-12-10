#import <UIKit/UIKit.h>
#import "YTUtil.h"
@class YTVideoItem;
@interface YTStubSectionView : UIView
- (id)initWithFrame:(CGRect)frame title:(NSString *)title;
- (void)activate;
- (void)applyTheme;
@end
@interface YTShortsView : UIView
- (void)activate;
- (void)deactivate;
- (void)applyTheme;
- (void)startWithItem:(YTVideoItem *)item;
@end
@interface YTShortsScreen : UIViewController
- (id)initWithItem:(YTVideoItem *)item;
@end
@interface YTSubscriptionsView : UIView
- (void)activate;
- (void)applyTheme;
@end
@interface YTMeView : UIView
- (void)activate;
- (void)applyTheme;
@end
@interface YTSearchViewController : UIViewController
- (id)initWithQuery:(NSString *)query;
@end
@interface YTLoginView : UIView
- (void)activate;
- (void)deactivate;
@end
@interface YTAboutViewController : UIViewController
@end
@interface YTSettingsViewController : UIViewController
@end
@interface YTNotificationsViewController : UIViewController
@end
@class YTDownloadItem;
@interface YTDownloadTile : YTTappableView
- (void)bind:(YTDownloadItem *)item;
- (void)applyTheme;
+ (CGFloat)cardWidth;
+ (CGFloat)cardHeight;
@end
@interface YTDownloadsViewController : UIViewController
@end
@interface YTHistoryViewController : UIViewController
@end
@interface YTChannelViewController : UIViewController
- (id)initWithChannelId:(NSString *)channelId title:(NSString *)title;
@end
@interface YTPlaylistViewController : UIViewController
- (id)initWithPlaylistId:(NSString *)playlistId title:(NSString *)title;
@end
@interface YTChallengeViewController : UIViewController
- (id)initWithVideoId:(NSString *)videoId done:(dispatch_block_t)done;
- (id)initForLoginWithDone:(dispatch_block_t)done;
@end
@interface YTTextField : UITextField
@property (nonatomic, strong) UIColor *placeholderColor;
@end
@interface YTCommentsSheet : UIView
@property (nonatomic, readonly) BOOL isOpen;
- (void)openWithToken:(NSString *)token;
- (void)openWithToken:(NSString *)token page:(NSDictionary *)page;
- (void)openWithToken:(NSString *)token
                 page:(NSDictionary *)page
                video:(NSString *)videoId;
- (void)openWithLiveChat:(NSString *)token
                   items:(NSArray *)seen
                   video:(NSString *)videoId
                 viewers:(NSString *)viewers
                 filters:(NSArray *)filters;
- (void)close;
@end
