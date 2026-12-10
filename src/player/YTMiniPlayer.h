#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
@interface YTMiniPlayer : NSObject
+ (BOOL)isActive;
+ (NSString *)videoId;
+ (void)showWithPlayer:(AVPlayer *)player
                 layer:(AVPlayerLayer *)layer
               videoId:(NSString *)videoId
                 title:(NSString *)title
                 owner:(UIViewController *)owner;
+ (UIViewController *)owner;
+ (AVPlayer *)adoptPlayer;
+ (AVPlayerLayer *)adoptLayer;
+ (void)close;
+ (BOOL)isPlaying;
+ (void)togglePlay;
@end
