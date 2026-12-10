#import <UIKit/UIKit.h>
@class YTVideoItem;
void YTAsync(dispatch_block_t work);
void YTMain(dispatch_block_t work);
@interface YTGeneration : NSObject
@property (nonatomic, readonly) NSInteger current;
- (NSInteger)next;
- (BOOL)isCurrent:(NSInteger)generation;
@end
@interface YTTappableView : UIView
@property (nonatomic, copy) dispatch_block_t onTap;
@property (nonatomic, copy) dispatch_block_t onHold;
@property (nonatomic, assign) BOOL highlights;
@end
@interface YTRefreshHeader : UIView
+ (YTRefreshHeader *)attachedTo:(UIScrollView *)scrollView action:(dispatch_block_t)action;
- (void)followScroll;
- (void)releaseScroll;
- (void)finish;
@property (nonatomic, readonly) BOOL isRefreshing;
@end
void YTUseFullScreenLayout(UIViewController *controller);
CGFloat YTStatusBarHeight(void);
@interface YTNav : NSObject
+ (UINavigationController *)controller;
+ (void)setController:(UINavigationController *)controller;
+ (void)push:(UIViewController *)screen;
+ (void)pop;
+ (BOOL)contains:(UIViewController *)screen;
+ (void)popTo:(UIViewController *)screen;
+ (void)openVideo:(NSString *)videoId title:(NSString *)title;
+ (void)openVideo:(NSString *)videoId
            title:(NSString *)title
         playlist:(NSString *)playlistId;
+ (void)openVideo:(NSString *)videoId
            title:(NSString *)title
         playlist:(NSString *)playlistId
         resumeAt:(NSTimeInterval)resumeAt;
+ (void)openShort:(YTVideoItem *)item;
+ (void)openChannel:(NSString *)channelId title:(NSString *)title;
+ (void)openPlaylist:(NSString *)playlistId title:(NSString *)title;
+ (void)selectTab:(NSInteger)index;
@end
@interface YTNavigationController : UINavigationController
@end
@interface YTLoadingRing : UIView
- (void)start;
- (void)stop;
@end
@interface YTStatusView : UIView
- (void)showBusy;
- (void)showMessage:(NSString *)message;
- (void)showOffline:(NSString *)title
              hint:(NSString *)hint
       actionTitle:(NSString *)actionTitle
            action:(dispatch_block_t)action;
- (void)hide;
@end
@interface YTPager : NSObject
@property (nonatomic, copy) NSString *token;
@property (nonatomic, readonly) BOOL hasMore;
- (void)reset;
- (BOOL)claimOn:(UIScrollView *)scrollView;
- (BOOL)claimIfShort:(UIScrollView *)scrollView;
- (BOOL)claimSidewaysOn:(UIScrollView *)scrollView;
- (void)finish;
@end
extern NSString *const YTReleaseHeavyNotification;
BOOL YTTightMemory(void);
void YTSetTightMemory(void);
double YTResidentMegabytes(void);
@interface YTShare : NSObject
+ (void)presentSheet:(id)sheet from:(UIView *)anchor in:(UIViewController *)host;
@end
