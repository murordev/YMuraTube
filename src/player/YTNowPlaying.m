#import "YTNowPlaying.h"
#import <MediaPlayer/MediaPlayer.h>
#import "YTImageLoader.h"
static NSString *YTCardTitle = nil;
static NSString *YTCardChannel = nil;
static NSString *YTCardArtworkUrl = nil;
static UIImage *YTCardArtwork = nil;
@implementation YTNowPlaying
+ (NSTimeInterval)sane:(NSTimeInterval)duration {
    if (isnan(duration) || isinf(duration)) {
        return 0;
    }
    return (duration > 0 && duration < 24 * 60 * 60) ? duration : 0;
}
+ (void)showTitle:(NSString *)title
          channel:(NSString *)channel
          artwork:(NSString *)artworkUrl
           player:(AVPlayer *)player
         duration:(NSTimeInterval)duration {
    YTCardTitle = [title copy];
    YTCardChannel = [channel copy];
    if (![YTCardArtworkUrl isEqualToString:artworkUrl]) {
        YTCardArtworkUrl = [artworkUrl copy];
        YTCardArtwork = nil;
        [self loadArtwork:artworkUrl];
    }
    [self refreshWithPlayer:player duration:duration];
}
+ (void)refreshWithPlayer:(AVPlayer *)player duration:(NSTimeInterval)duration {
    if (player == nil) {
        [self clear];
        return;
    }
    NSMutableDictionary *card = [NSMutableDictionary dictionary];
    [card setObject:([YTCardTitle length] > 0 ? YTCardTitle : @"YouTube")
             forKey:MPMediaItemPropertyTitle];
    if ([YTCardChannel length] > 0) {
        [card setObject:YTCardChannel forKey:MPMediaItemPropertyArtist];
    }
    NSTimeInterval length = [self sane:duration];
    if (length > 0) {
        [card setObject:[NSNumber numberWithDouble:length]
                 forKey:MPMediaItemPropertyPlaybackDuration];
    }
    NSTimeInterval elapsed = [self sane:CMTimeGetSeconds([player currentTime])];
    [card setObject:[NSNumber numberWithDouble:elapsed]
             forKey:MPNowPlayingInfoPropertyElapsedPlaybackTime];
    [card setObject:[NSNumber numberWithFloat:[player rate]]
             forKey:MPNowPlayingInfoPropertyPlaybackRate];
    if (YTCardArtwork != nil) {
        [card setObject:[[MPMediaItemArtwork alloc] initWithImage:YTCardArtwork]
                 forKey:MPMediaItemPropertyArtwork];
    }
    [[MPNowPlayingInfoCenter defaultCenter] setNowPlayingInfo:card];
}
+ (void)clear {
    [[MPNowPlayingInfoCenter defaultCenter] setNowPlayingInfo:nil];
    YTCardTitle = nil;
    YTCardChannel = nil;
    YTCardArtworkUrl = nil;
    YTCardArtwork = nil;
}
#pragma mark Кнопки на замке
static void (^YTCommandPlay)(void) = nil;
static void (^YTCommandPause)(void) = nil;
static void (^YTCommandSkip)(NSTimeInterval) = nil;
static void (^YTCommandSeek)(NSTimeInterval) = nil;
static void (^YTCommandNext)(void) = nil;
static void (^YTCommandPrev)(void) = nil;
static BOOL YTCommandsWired = NO;
static const NSTimeInterval YTCommandStep = 10.0;
+ (void)takeCommandsPlay:(void (^)(void))play
                   pause:(void (^)(void))pause
                    skip:(void (^)(NSTimeInterval seconds))skip
                  seekTo:(void (^)(NSTimeInterval seconds))seekTo {
    YTCommandPlay = [play copy];
    YTCommandPause = [pause copy];
    YTCommandSkip = [skip copy];
    YTCommandNext = nil;
    YTCommandPrev = nil;
    YTCommandSeek = [seekTo copy];
    [self wireCommands];
}
+ (void)takeCommandsPlay:(void (^)(void))play
                   pause:(void (^)(void))pause
                    next:(void (^)(void))next
                    prev:(void (^)(void))prev
                  seekTo:(void (^)(NSTimeInterval seconds))seekTo {
    YTCommandPlay = [play copy];
    YTCommandPause = [pause copy];
    YTCommandSkip = nil;
    YTCommandNext = [next copy];
    YTCommandPrev = [prev copy];
    YTCommandSeek = [seekTo copy];
    [self wireCommands];
}
+ (void)releaseCommands {
    YTCommandPlay = nil;
    YTCommandPause = nil;
    YTCommandSkip = nil;
    YTCommandNext = nil;
    YTCommandPrev = nil;
    YTCommandSeek = nil;
    [self enableCommands:NO];
}
+ (void)wireCommands {
    Class centerClass = NSClassFromString(@"MPRemoteCommandCenter");
    if (centerClass == nil) {
        return;
    }
    [self enableCommands:YES];
    if (YTCommandsWired) {
        return;
    }
    YTCommandsWired = YES;
    MPRemoteCommandCenter *center = [centerClass sharedCommandCenter];
    [[center playCommand] addTargetWithHandler:^MPRemoteCommandHandlerStatus(id event) {
        if (YTCommandPlay == nil) {
            return MPRemoteCommandHandlerStatusNoSuchContent;
        }
        YTCommandPlay();
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    [[center pauseCommand] addTargetWithHandler:^MPRemoteCommandHandlerStatus(id event) {
        if (YTCommandPause == nil) {
            return MPRemoteCommandHandlerStatusNoSuchContent;
        }
        YTCommandPause();
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    [[center togglePlayPauseCommand] addTargetWithHandler:^MPRemoteCommandHandlerStatus(id event) {
        if (YTCommandPlay == nil || YTCommandPause == nil) {
            return MPRemoteCommandHandlerStatusNoSuchContent;
        }
        if ([[MPNowPlayingInfoCenter defaultCenter] nowPlayingInfo] != nil &&
            [[[[MPNowPlayingInfoCenter defaultCenter] nowPlayingInfo]
                objectForKey:MPNowPlayingInfoPropertyPlaybackRate] floatValue] > 0) {
            YTCommandPause();
        } else {
            YTCommandPlay();
        }
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    [[center skipForwardCommand] setPreferredIntervals:
        [NSArray arrayWithObject:[NSNumber numberWithDouble:YTCommandStep]]];
    [[center skipBackwardCommand] setPreferredIntervals:
        [NSArray arrayWithObject:[NSNumber numberWithDouble:YTCommandStep]]];
    [[center skipForwardCommand] addTargetWithHandler:^MPRemoteCommandHandlerStatus(id event) {
        if (YTCommandSkip == nil) {
            return MPRemoteCommandHandlerStatusNoSuchContent;
        }
        YTCommandSkip([self intervalOf:event]);
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    [[center skipBackwardCommand] addTargetWithHandler:^MPRemoteCommandHandlerStatus(id event) {
        if (YTCommandSkip == nil) {
            return MPRemoteCommandHandlerStatusNoSuchContent;
        }
        YTCommandSkip(-[self intervalOf:event]);
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    [[center nextTrackCommand] addTargetWithHandler:^MPRemoteCommandHandlerStatus(id event) {
        if (YTCommandNext == nil) {
            return MPRemoteCommandHandlerStatusNoSuchContent;
        }
        YTCommandNext();
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    [[center previousTrackCommand] addTargetWithHandler:^MPRemoteCommandHandlerStatus(id event) {
        if (YTCommandPrev == nil) {
            return MPRemoteCommandHandlerStatusNoSuchContent;
        }
        YTCommandPrev();
        return MPRemoteCommandHandlerStatusSuccess;
    }];
    if ([center respondsToSelector:@selector(changePlaybackPositionCommand)]) {
        [[center changePlaybackPositionCommand]
            addTargetWithHandler:^MPRemoteCommandHandlerStatus(id event) {
            if (YTCommandSeek == nil ||
                ![event respondsToSelector:@selector(positionTime)]) {
                return MPRemoteCommandHandlerStatusNoSuchContent;
            }
            YTCommandSeek([(MPChangePlaybackPositionCommandEvent *)event positionTime]);
            return MPRemoteCommandHandlerStatusSuccess;
        }];
    }
}
+ (NSTimeInterval)intervalOf:(id)event {
    if (![event respondsToSelector:@selector(interval)]) {
        return YTCommandStep;
    }
    NSTimeInterval interval = [(MPSkipIntervalCommandEvent *)event interval];
    return (interval > 0) ? interval : YTCommandStep;
}
+ (void)enableCommands:(BOOL)enabled {
    Class centerClass = NSClassFromString(@"MPRemoteCommandCenter");
    if (centerClass == nil) {
        return;
    }
    MPRemoteCommandCenter *center = [centerClass sharedCommandCenter];
    [[center playCommand] setEnabled:enabled];
    [[center pauseCommand] setEnabled:enabled];
    [[center togglePlayPauseCommand] setEnabled:enabled];
    [[center skipForwardCommand] setEnabled:(enabled && YTCommandSkip != nil)];
    [[center skipBackwardCommand] setEnabled:(enabled && YTCommandSkip != nil)];
    [[center nextTrackCommand] setEnabled:(enabled && YTCommandNext != nil)];
    [[center previousTrackCommand] setEnabled:(enabled && YTCommandPrev != nil)];
    if ([center respondsToSelector:@selector(changePlaybackPositionCommand)]) {
        [[center changePlaybackPositionCommand]
            setEnabled:(enabled && YTCommandSeek != nil)];
    }
}
+ (void)loadArtwork:(NSString *)url {
    if ([url length] == 0) {
        return;
    }
    NSString *wanted = [url copy];
    [YTImageLoader loadUrl:url targetWidth:300 completion:^(UIImage *image) {
        if (image == nil || ![YTCardArtworkUrl isEqualToString:wanted]) {
            return;
        }
        YTCardArtwork = image;
        NSDictionary *shown = [[MPNowPlayingInfoCenter defaultCenter] nowPlayingInfo];
        if ([shown count] == 0) {
            return;
        }
        NSMutableDictionary *card = [NSMutableDictionary dictionaryWithDictionary:shown];
        [card setObject:[[MPMediaItemArtwork alloc] initWithImage:image]
                 forKey:MPMediaItemPropertyArtwork];
        [[MPNowPlayingInfoCenter defaultCenter] setNowPlayingInfo:card];
    }];
}
@end
