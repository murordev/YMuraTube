#import "YTAppDelegate.h"
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import "YTApi.h"
#import "YTAuth.h"
#import "YTCrashWatch.h"
#import "YTMemoryCensus.h"
#import "YTWebAuth.h"
#import "YTNSig.h"
#import "YTPoToken.h"
#import "YTImageLoader.h"
#import "YTMAudioEngine.h"
#import "YTMiniPlayer.h"
#import "YTMLaunchOverlay.h"
#import "YTMModels.h"
#import "YTMNowPlayingViewController.h"
#import "YTRoundedImageView.h"
#import "YTShellViewController.h"
#import "YTTheme.h"
#import "YTUtil.h"
@implementation YTAppDelegate
- (BOOL)application:(UIApplication *)application
        didFinishLaunchingWithOptions:(NSDictionary *)options {
    signal(SIGPIPE, SIG_IGN);
    YTCrashWatchStart();
    YTMemoryCensusStart();
    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidReceiveMemoryWarningNotification
                    object:nil
                     queue:nil
                usingBlock:^(NSNotification *note) {
        NSLog(@"[YouTube/Память] Система просит освободить память (занято %.0f МБ)",
              YTResidentMegabytes());
        YTSetTightMemory();
        [[NSNotificationCenter defaultCenter]
            postNotificationName:YTReleaseHeavyNotification object:nil];
    }];
    [YTAuth restore];
    [YTWebAuth restoreSession];
    [[YTPoToken shared] prepare];
    [[YTNSig shared] prepare];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        YTAsync(^{ [YTApi flushPendingWatch]; });
    });
    [self configureAudioSession];
    self.window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    [self.window setBackgroundColor:[YTTheme background]];
    YTShellViewController *shell = [[YTShellViewController alloc] init];
    UINavigationController *navigation =
        [[YTNavigationController alloc] initWithRootViewController:shell];
    [navigation setNavigationBarHidden:YES];
    YTUseFullScreenLayout(navigation);
    [[navigation view] setBackgroundColor:[YTTheme background]];
    [YTNav setController:navigation];
    [self.window setRootViewController:navigation];
    [self.window makeKeyAndVisible];
    [YTMLaunchOverlay playInWindow:self.window];
    [[UIApplication sharedApplication] setStatusBarStyle:[YTTheme statusBarStyle]];
    return YES;
}
- (void)configureAudioSession {
    static NSString *const YTPlaybackCategory = @"AVAudioSessionCategoryPlayback";
    static NSString *const YTMoviePlaybackMode = @"AVAudioSessionModeMoviePlayback";
    AVAudioSession *session = [AVAudioSession sharedInstance];
    NSError *error = nil;
    if (![session setCategory:YTPlaybackCategory error:&error]) {
        NSLog(@"[YouTube/Звук] Категория не принята: %@", [error localizedDescription]);
    }
    if ([session respondsToSelector:@selector(setMode:error:)]) {
        error = nil;
        if (![session setMode:YTMoviePlaybackMode error:&error]) {
            NSLog(@"[YouTube/Звук] Режим кино не принят: %@", [error localizedDescription]);
        }
    }
    [session setActive:YES error:NULL];
}
- (void)remoteControlReceivedWithEvent:(UIEvent *)event {
    if ([event type] != UIEventTypeRemoteControl) {
        return;
    }
    YTMAudioEngine *eng = [YTMAudioEngine shared];
    if ([eng hasActiveTrack]) {
        switch ([event subtype]) {
            case UIEventSubtypeRemoteControlPlay:
                [eng play];
                break;
            case UIEventSubtypeRemoteControlPause:
                [eng pause];
                break;
            case UIEventSubtypeRemoteControlTogglePlayPause:
                [eng togglePlayPause];
                break;
            case UIEventSubtypeRemoteControlNextTrack:
                [eng playNext];
                break;
            case UIEventSubtypeRemoteControlPreviousTrack:
                [eng playPrevious];
                break;
            default:
                break;
        }
        return;
    }
    if (![YTMiniPlayer isActive]) {
        return;
    }
    switch ([event subtype]) {
        case UIEventSubtypeRemoteControlPlay:
            if (![YTMiniPlayer isPlaying]) {
                [YTMiniPlayer togglePlay];
            }
            break;
        case UIEventSubtypeRemoteControlPause:
            if ([YTMiniPlayer isPlaying]) {
                [YTMiniPlayer togglePlay];
            }
            break;
        case UIEventSubtypeRemoteControlTogglePlayPause:
            [YTMiniPlayer togglePlay];
            break;
        default:
            break;
    }
}
- (BOOL)application:(UIApplication *)application
            openURL:(NSURL *)url
  sourceApplication:(NSString *)source
         annotation:(id)annotation {
    NSString *text = [[url absoluteString] stringByReplacingPercentEscapesUsingEncoding:
        NSUTF8StringEncoding];
    NSString *videoId = nil;
#ifndef YT_NO_LOG
    if ([[url host] isEqualToString:@"debug"]) {
        if ([[url path] isEqualToString:@"/snapshot"]) {
            UIWindow *window = [[UIApplication sharedApplication] keyWindow];
            UIGraphicsBeginImageContextWithOptions([window bounds].size, YES, 0);
            [[window layer] renderInContext:UIGraphicsGetCurrentContext()];
            UIImage *shot = UIGraphicsGetImageFromCurrentImageContext();
            UIGraphicsEndImageContext();
            NSString *path = [[NSSearchPathForDirectoriesInDomains(
                NSDocumentDirectory, NSUserDomainMask, YES) objectAtIndex:0]
                stringByAppendingPathComponent:@"snapshot.png"];
            [UIImagePNGRepresentation(shot) writeToFile:path atomically:YES];
            NSLog(@"[YouTube/Отладка] Снимок окна: %@", path);
        } else if ([[url path] isEqualToString:@"/release"]) {
            YTSetTightMemory();
            [[NSNotificationCenter defaultCenter]
                postNotificationName:YTReleaseHeavyNotification object:nil];
            NSLog(@"[YouTube/Отладка] Тяжёлое отпущено по команде, занято %.0f МБ",
                  YTResidentMegabytes());
        } else if ([[url path] isEqualToString:@"/census"]) {
            YTMemoryCensusNow(@"по команде");
        } else if ([[url path] isEqualToString:@"/scroll"]) {
            NSRange y = [text rangeOfString:@"y="];
            CGFloat offset = (y.location != NSNotFound)
                ? [[text substringFromIndex:NSMaxRange(y)] floatValue] : 0;
            [[NSNotificationCenter defaultCenter]
                postNotificationName:@"YTDebugScroll"
                              object:[NSNumber numberWithFloat:offset]];
        }
        return YES;
    }
#endif
    NSRange v = [text rangeOfString:@"v="];
    if (v.location != NSNotFound) {
        videoId = [[[text substringFromIndex:NSMaxRange(v)]
            componentsSeparatedByCharactersInSet:
                [NSCharacterSet characterSetWithCharactersInString:@"&#?/"]] objectAtIndex:0];
    } else {
        NSRange short_ = [text rangeOfString:@"youtu.be/"];
        if (short_.location != NSNotFound) {
            videoId = [[[text substringFromIndex:NSMaxRange(short_)]
                componentsSeparatedByCharactersInSet:
                    [NSCharacterSet characterSetWithCharactersInString:@"&#?/"]] objectAtIndex:0];
        }
    }
    if ([videoId length] != 11) {
        NSLog(@"[YouTube] Ссылка не понята: %@", [url absoluteString]);
        return NO;
    }
    NSLog(@"[YMuraTube] Открываем по ссылке: %@", videoId);
    YTMItem *item = [[YTMItem alloc] init];
    item.kind = YTMItemSong;
    item.videoId = videoId;
    item.title = @"YouTube Music";
    [[YTMAudioEngine shared] playItem:item];
    [YTMNowPlayingViewController presentFrom:[YTNav controller]];
    return YES;
}
- (void)applicationDidReceiveMemoryWarning:(UIApplication *)application {
    [YTImageLoader trim];
    [YTRoundedImageView trimFrames];
}
- (void)applicationDidEnterBackground:(UIApplication *)application {
    if ([[NSProcessInfo processInfo] physicalMemory] < 768ULL * 1024 * 1024) {
        [YTImageLoader trim];
        [YTRoundedImageView trimFrames];
    }
    __block UIBackgroundTaskIdentifier bgTask = [application beginBackgroundTaskWithExpirationHandler:^{
        [application endBackgroundTask:bgTask];
        bgTask = UIBackgroundTaskInvalid;
    }];
    [YTWebAuth keepSession];
    YTCrashWatchForeground(NO);
    NSLog(@"[YouTube/Память] Ушли в фон — картинки отданы");
}
- (void)applicationWillEnterForeground:(UIApplication *)application {
    YTCrashWatchForeground(YES);
}
- (void)applicationWillTerminate:(UIApplication *)application {
    YTCrashWatchClean();
}
@end
