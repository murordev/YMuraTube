#import <Foundation/Foundation.h>
@class YTFormat;
@class YTSabr;
@interface YTHlsProxy : NSObject
+ (YTHlsProxy *)shared;
- (NSString *)openWithVideo:(YTFormat *)video audio:(YTFormat *)audio;
- (void)setUrlRefresher:(NSDictionary *(^)(void))refresher;
- (NSString *)relayUrl:(NSString *)remote duration:(NSTimeInterval)duration;
- (NSString *)openWithSabr:(YTSabr *)sabr;
- (BOOL)hasAudio;
- (BOOL)isLive;
- (NSTimeInterval)liveStarvedSeconds;
- (BOOL)renewLiveSabr:(YTSabr *)sabr;
- (YTSabr *)liveSabr;
- (NSTimeInterval)liveLagSeconds;
- (NSTimeInterval)liveFilledSeconds;
- (void)endLive;
- (void)close;
- (BOOL)refusedByAddress;
- (NSString *)systemProxyNote;
- (NSUInteger)playerRequests;
- (NSTimeInterval)trackChangeAt:(NSTimeInterval)now;
- (void)forgetShownTrack;
- (BOOL)stepDownVideo;
- (BOOL)reviveListenerKeepingPort;
- (NSTimeInterval)duration;
@end
