#import "YTMiniPlayer.h"
#import <QuartzCore/QuartzCore.h>
#import "YTHlsProxy.h"
#import "YTMetrics.h"
#import "YTNowPlaying.h"
#import "YTTheme.h"
#import "YTUtil.h"
static const CGFloat YTMiniWidth = 220;
static const CGFloat YTMiniHeight = 124;
static const CGFloat YTMiniMargin = 10;
static const CGFloat YTMiniButton = 32;
static const CGFloat YTMiniMinWidth = 160;
static const CGFloat YTMiniMaxWidth = 360;
@interface YTMiniRules : NSObject <UIGestureRecognizerDelegate>
@end
@implementation YTMiniRules
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture
       shouldReceiveTouch:(UITouch *)touch {
    UIView *hit = [touch view];
    while (hit != nil) {
        if ([hit isKindOfClass:[UIControl class]]) {
            return NO;
        }
        hit = [hit superview];
    }
    return YES;
}
@end
static YTMiniRules *YTMiniGuard = nil;
@protocol YTMiniOwnerClosing <NSObject>
- (void)miniPlayerWillClose;
@end
static UIView *YTMiniHost = nil;
static UIView *YTMiniVideo = nil;
static AVPlayer *YTMiniAVPlayer = nil;
static AVPlayerLayer *YTMiniLayer = nil;
static UIButton *YTMiniClose = nil;
static UIButton *YTMiniPlayPause = nil;
static UILabel *YTMiniTitle = nil;
static NSString *YTMiniVideoId = nil;
static NSString *YTMiniTitleText = nil;
static UIViewController *YTMiniOwner = nil;
static BOOL YTMiniDetached = NO;
static CGPoint YTMiniOrigin = {0, 0};
static CGFloat YTMiniUserWidth = 0;
static BOOL YTMiniMoved = NO;
@implementation YTMiniPlayer
+ (BOOL)isActive {
    return YTMiniHost != nil && YTMiniAVPlayer != nil;
}
+ (NSString *)videoId {
    return YTMiniVideoId;
}
+ (UIView *)hostView {
    UIWindow *window = [[UIApplication sharedApplication] keyWindow];
    return [[window rootViewController] view] ?: window;
}
+ (void)build {
    if (YTMiniHost != nil) {
        return;
    }
    YTMiniHost = [[UIView alloc] initWithFrame:CGRectZero];
    [YTMiniHost setBackgroundColor:[UIColor blackColor]];
    [[YTMiniHost layer] setCornerRadius:6];
    [YTMiniHost setClipsToBounds:YES];
    [[YTMiniHost layer] setShadowColor:[[UIColor blackColor] CGColor]];
    [[YTMiniHost layer] setShadowOpacity:0.4f];
    [[YTMiniHost layer] setShadowRadius:6];
    [[YTMiniHost layer] setShadowOffset:CGSizeMake(0, 2)];
    [YTMiniHost setClipsToBounds:NO];
    YTMiniVideo = [[UIView alloc] initWithFrame:CGRectZero];
    [YTMiniVideo setBackgroundColor:[UIColor blackColor]];
    [[YTMiniVideo layer] setCornerRadius:6];
    [YTMiniVideo setClipsToBounds:YES];
    [YTMiniHost addSubview:YTMiniVideo];
    YTMiniTitle = YTLabel(YTFontRegular(11), [UIColor whiteColor], 1);
    [YTMiniTitle setBackgroundColor:[UIColor colorWithWhite:0 alpha:0.55f]];
    [YTMiniHost addSubview:YTMiniTitle];
    YTMiniPlayPause = [self roundButton:@"pl_pause" action:@selector(togglePlay)];
    YTMiniClose = [self roundButton:nil action:@selector(close)];
    [YTMiniClose setTitle:@"✕" forState:UIControlStateNormal];
    [[YTMiniClose titleLabel] setFont:YTFontRegular(15)];
    [YTMiniClose setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [YTMiniHost addSubview:YTMiniPlayPause];
    [YTMiniHost addSubview:YTMiniClose];
    YTMiniGuard = [[YTMiniRules alloc] init];
    UITapGestureRecognizer *tap =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(restore)];
    [tap setDelegate:YTMiniGuard];
    [YTMiniHost addGestureRecognizer:tap];
    UIPanGestureRecognizer *drag =
        [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
    [drag setDelegate:YTMiniGuard];
    [YTMiniHost addGestureRecognizer:drag];
    UIPinchGestureRecognizer *pinch =
        [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(pinched:)];
    [pinch setDelegate:YTMiniGuard];
    [YTMiniHost addGestureRecognizer:pinch];
    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidEnterBackgroundNotification
                    object:nil
                     queue:nil
                usingBlock:^(NSNotification *note) {
        [YTMiniLayer setPlayer:nil];
        YTMiniDetached = YES;
    }];
    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidBecomeActiveNotification
                    object:nil
                     queue:nil
                usingBlock:^(NSNotification *note) {
        [self remakeLayer];
    }];
}
+ (void)remakeLayer {
    if (!YTMiniDetached || YTMiniAVPlayer == nil) {
        return;
    }
    YTMiniDetached = NO;
    [YTMiniLayer removeFromSuperlayer];
    YTMiniLayer = [AVPlayerLayer playerLayerWithPlayer:YTMiniAVPlayer];
    [YTMiniLayer setVideoGravity:AVLayerVideoGravityResizeAspect];
    [YTMiniLayer setFrame:[YTMiniVideo bounds]];
    [[YTMiniVideo layer] addSublayer:YTMiniLayer];
    NSLog(@"[YouTube/Мини] Вернулись из фона — поверхность пересоздана");
}
+ (UIButton *)roundButton:(NSString *)icon action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    [button setBackgroundColor:[UIColor colorWithWhite:0 alpha:120.0f / 255.0f]];
    [[button layer] setCornerRadius:YTMiniButton / 2];
    if (icon != nil) {
        [button setImage:YTDarkIcon(icon) forState:UIControlStateNormal];
    }
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}
+ (UIViewController *)owner {
    return YTMiniOwner;
}
+ (void)showWithPlayer:(AVPlayer *)player
                 layer:(AVPlayerLayer *)layer
               videoId:(NSString *)videoId
                 title:(NSString *)title
                 owner:(UIViewController *)owner {
    if (player == nil) {
        return;
    }
    [self build];
    YTMiniAVPlayer = player;
    YTMiniLayer = layer;
    YTMiniVideoId = [videoId copy];
    YTMiniTitleText = [title copy];
    YTMiniOwner = owner;
    [YTMiniTitle setText:title];
    if (layer != nil) {
        [[YTMiniVideo layer] addSublayer:layer];
    }
    UIView *host = [self hostView];
    [host addSubview:YTMiniHost];
    [host bringSubviewToFront:YTMiniHost];
    [self place];
    [self refreshPlayIcon];
    [self takeRemoteCommands];
    NSLog(@"[YouTube/Мини] Свёрнут ролик %@", videoId);
}
+ (void)takeRemoteCommands {
    [YTNowPlaying takeCommandsPlay:^{
        if (![self isPlaying]) {
            [self togglePlay];
        }
    } pause:^{
        if ([self isPlaying]) {
            [self togglePlay];
        }
    } skip:^(NSTimeInterval seconds) {
        [self skipBy:seconds];
    } seekTo:^(NSTimeInterval seconds) {
        [self seekTo:seconds];
    }];
}
+ (void)skipBy:(NSTimeInterval)seconds {
    if (YTMiniAVPlayer == nil) {
        return;
    }
    NSTimeInterval now = CMTimeGetSeconds([YTMiniAVPlayer currentTime]);
    if (isnan(now) || isinf(now)) {
        return;
    }
    [self seekTo:now + seconds];
}
+ (void)seekTo:(NSTimeInterval)seconds {
    if (YTMiniAVPlayer == nil) {
        return;
    }
    [YTMiniAVPlayer seekToTime:CMTimeMakeWithSeconds(MAX((NSTimeInterval)0, seconds), 600)
               toleranceBefore:CMTimeMakeWithSeconds(0.5, 600)
                toleranceAfter:CMTimeMakeWithSeconds(0.5, 600)];
    [YTNowPlaying refreshWithPlayer:YTMiniAVPlayer
                           duration:[[YTHlsProxy shared] duration]];
}
+ (CGFloat)currentWidth {
    if (YTMiniUserWidth > 0) {
        return YTMiniUserWidth;
    }
    return YTMiniWidth;
}
+ (void)place {
    UIView *host = [self hostView];
    CGRect box = [host bounds];
    CGFloat width = [self currentWidth];
    CGFloat height = floor(width * YTMiniHeight / YTMiniWidth);
    CGFloat left;
    CGFloat top;
    if (YTMiniMoved) {
        left = YTMiniOrigin.x;
        top = YTMiniOrigin.y;
    } else {
        left = box.size.width - width - YTMiniMargin;
        top = box.size.height - height - YTMiniMargin - YTTabBarHeight;
    }
    left = MIN(MAX(left, YTMiniMargin), MAX(YTMiniMargin, box.size.width - width - YTMiniMargin));
    top = MIN(MAX(top, YTMiniMargin), MAX(YTMiniMargin, box.size.height - height - YTMiniMargin));
    YTMiniOrigin = CGPointMake(left, top);
    [YTMiniHost setFrame:CGRectMake(left, top, width, height)];
    [YTMiniVideo setFrame:[YTMiniHost bounds]];
    if (YTMiniLayer != nil) {
        [YTMiniLayer setFrame:[YTMiniVideo bounds]];
    }
    [YTMiniPlayPause setFrame:CGRectMake(4, 4, YTMiniButton, YTMiniButton)];
    [YTMiniClose setFrame:CGRectMake(width - YTMiniButton - 4, 4,
                                     YTMiniButton, YTMiniButton)];
    [YTMiniTitle setFrame:CGRectMake(0, height - 20, width, 20)];
}
+ (void)dragged:(UIPanGestureRecognizer *)gesture {
    CGPoint move = [gesture translationInView:[self hostView]];
    YTMiniMoved = YES;
    YTMiniOrigin = CGPointMake(YTMiniOrigin.x + move.x, YTMiniOrigin.y + move.y);
    [gesture setTranslation:CGPointZero inView:[self hostView]];
    [self place];
}
+ (void)pinched:(UIPinchGestureRecognizer *)gesture {
    CGFloat width = [self currentWidth] * [gesture scale];
    YTMiniUserWidth = MIN(MAX(width, YTMiniMinWidth), YTMiniMaxWidth);
    [gesture setScale:1];
    if (YTMiniMoved) {
        CGRect frame = [YTMiniHost frame];
        CGFloat height = floor(YTMiniUserWidth * YTMiniHeight / YTMiniWidth);
        YTMiniOrigin = CGPointMake(CGRectGetMaxX(frame) - YTMiniUserWidth,
                                   CGRectGetMaxY(frame) - height);
    }
    [self place];
}
+ (void)refreshPlayIcon {
    BOOL playing = ([YTMiniAVPlayer rate] > 0);
    [YTMiniPlayPause setImage:YTDarkIcon(playing ? @"pl_pause" : @"pl_play")
                     forState:UIControlStateNormal];
}
+ (BOOL)isPlaying {
    return [YTMiniAVPlayer rate] > 0;
}
+ (void)togglePlay {
    if (YTMiniAVPlayer == nil) {
        return;
    }
    if ([YTMiniAVPlayer rate] > 0) {
        [YTMiniAVPlayer pause];
    } else {
        [YTMiniAVPlayer play];
    }
    [self refreshPlayIcon];
    [YTNowPlaying refreshWithPlayer:YTMiniAVPlayer
                           duration:[[YTHlsProxy shared] duration]];
}
+ (void)restore {
    NSString *videoId = YTMiniVideoId;
    if ([videoId length] == 0) {
        return;
    }
    if (YTMiniOwner != nil) {
        if ([YTNav contains:YTMiniOwner]) {
            [YTNav popTo:YTMiniOwner];
        } else {
            [YTNav push:YTMiniOwner];
        }
        return;
    }
    [YTNav openVideo:videoId title:YTMiniTitleText];
}
+ (AVPlayer *)adoptPlayer {
    AVPlayer *player = YTMiniAVPlayer;
    YTMiniAVPlayer = nil;
    YTMiniVideoId = nil;
    YTMiniOwner = nil;
    [YTMiniHost removeFromSuperview];
    return player;
}
+ (AVPlayerLayer *)adoptLayer {
    AVPlayerLayer *layer = YTMiniLayer;
    YTMiniLayer = nil;
    [layer removeFromSuperlayer];
    return layer;
}
+ (void)forgetPlacement {
    YTMiniMoved = NO;
    YTMiniUserWidth = 0;
}
+ (void)close {
    if ([YTMiniOwner respondsToSelector:@selector(miniPlayerWillClose)]) {
        [(id<YTMiniOwnerClosing>)YTMiniOwner miniPlayerWillClose];
    }
    [YTMiniAVPlayer pause];
    [YTMiniLayer removeFromSuperlayer];
    [YTMiniHost removeFromSuperview];
    YTMiniAVPlayer = nil;
    YTMiniLayer = nil;
    YTMiniVideoId = nil;
    YTMiniTitleText = nil;
    YTMiniOwner = nil;
    [self forgetPlacement];
    [[YTHlsProxy shared] close];
    [YTNowPlaying clear];
    [YTNowPlaying releaseCommands];
    NSLog(@"[YouTube/Мини] Закрыт");
}
@end
