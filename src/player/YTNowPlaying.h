#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
@interface YTNowPlaying : NSObject
+ (void)showTitle:(NSString *)title
          channel:(NSString *)channel
          artwork:(NSString *)artworkUrl
           player:(AVPlayer *)player
         duration:(NSTimeInterval)duration;
+ (void)refreshWithPlayer:(AVPlayer *)player duration:(NSTimeInterval)duration;
+ (void)clear;
+ (void)takeCommandsPlay:(void (^)(void))play
                   pause:(void (^)(void))pause
                    skip:(void (^)(NSTimeInterval seconds))skip
                  seekTo:(void (^)(NSTimeInterval seconds))seekTo;
+ (void)takeCommandsPlay:(void (^)(void))play
                   pause:(void (^)(void))pause
                    next:(void (^)(void))next
                    prev:(void (^)(void))prev
                  seekTo:(void (^)(NSTimeInterval seconds))seekTo;
+ (void)releaseCommands;
@end
