#import <Foundation/Foundation.h>
@class YTVideoItem;
@interface YTApi : NSObject
#pragma mark Лента
+ (NSDictionary *)homeFeed:(NSString *)continuation;
+ (NSArray *)homeCategories;
+ (BOOL)isUpcomingBroadcast:(NSDictionary *)json;
+ (NSDictionary *)liveFeed:(NSString *)continuation;
+ (NSDictionary *)homeFeedWithParams:(NSString *)params continuation:(NSString *)continuation;
typedef enum {
    YTSearchVideos = 0,
    YTSearchShorts,
    YTSearchChannels,
    YTSearchPlaylists
} YTSearchKind;
+ (NSDictionary *)search:(NSString *)query
            continuation:(NSString *)continuation
                    kind:(YTSearchKind)kind;
+ (NSDictionary *)search:(NSString *)query continuation:(NSString *)continuation;
+ (NSArray *)searchSuggestions:(NSString *)query;
#pragma mark Ролик
+ (NSDictionary *)videoDetails:(NSString *)videoId;
+ (NSDictionary *)videoDetails:(NSString *)videoId playlist:(NSString *)playlistId;
+ (NSDictionary *)liveChat:(NSString *)token;
+ (NSArray *)liveChatFiltersForVideo:(NSString *)videoId;
+ (NSDictionary *)comments:(NSString *)token;
+ (NSDictionary *)comments:(NSString *)token replies:(BOOL)replies;
+ (BOOL)postComment:(NSString *)text
              video:(NSString *)videoId
             params:(NSString *)params;
+ (BOOL)postComment:(NSString *)text
              video:(NSString *)videoId
             params:(NSString *)params
             reason:(NSString **)reason;
+ (BOOL)postComment:(NSString *)text
              video:(NSString *)videoId
             params:(NSString *)params
              token:(NSString *)commentsToken
             reason:(NSString **)reason;
+ (BOOL)replyComment:(NSString *)text
              params:(NSString *)params
              reason:(NSString **)reason;
+ (BOOL)editComment:(NSString *)text
             params:(NSString *)params
             reason:(NSString **)reason;
+ (NSString *)commentParamsForVideo:(NSString *)videoId;
+ (NSString *)commentParamsForToken:(NSString *)token;
+ (NSDictionary *)playerResponse:(NSString *)videoId;
+ (NSDictionary *)androidVrPlayerResponse:(NSString *)videoId;
+ (NSString *)mediaUserAgent;
+ (NSString *)playbackNonce;
+ (NSString *)playbackNonceForVideo:(NSString *)videoId;
+ (BOOL)isBotGate:(NSDictionary *)playerResponse;
+ (NSTimeInterval)scheduledStartIn:(NSDictionary *)json;
+ (NSString *)offlineSlateTextIn:(NSDictionary *)json;
+ (NSDictionary *)watchState:(NSString *)videoId;
+ (void)reportWatched:(NSDictionary *)playerResponse
             position:(NSTimeInterval)position;
+ (void)reportWatched:(NSDictionary *)playerResponse
             position:(NSTimeInterval)position
                 from:(NSTimeInterval)from
              elapsed:(NSTimeInterval)elapsed
                final:(BOOL)final;
+ (void)notePendingWatchPosition:(NSTimeInterval)position video:(NSString *)videoId;
+ (void)flushPendingWatch;
+ (BOOL)setSubscribed:(BOOL)subscribed channel:(NSString *)channelId;
typedef enum {
    YTNotificationsUnknown = 0,
    YTNotificationsPersonalized,
    YTNotificationsAll,
    YTNotificationsNone
} YTNotifications;
+ (BOOL)setNotifications:(NSInteger)state channel:(NSString *)channelId;
+ (BOOL)rate:(NSString *)videoId as:(NSString *)action params:(NSString *)params;
+ (NSArray *)playlistSaveStates:(NSString *)videoId;
+ (BOOL)setVideo:(NSString *)videoId saved:(BOOL)save inPlaylist:(NSString *)playlistId;
+ (NSArray *)accountsList;
+ (NSString *)activeAccountPage;
+ (void)setActiveAccountPage:(NSString *)page;
+ (void)setActiveAccountPage:(NSString *)page datasync:(NSString *)datasync;
+ (NSString *)activeAccountDatasync;
+ (NSString *)identityMark;
+ (NSString *)sessionBinding;
+ (NSString *)streamBinding;
+ (NSDictionary *)tvPlayerResponse:(NSString *)videoId reloadToken:(NSString *)token;
+ (NSDictionary *)refreshedPlayerResponse:(NSString *)videoId
                              reloadToken:(NSString *)token;
+ (NSString *)clientNumber:(NSString *)client;
+ (NSString *)clientVersion:(NSString *)client;
+ (NSString *)hl;
+ (NSString *)gl;
+ (NSDictionary *)streamClientInfo;
+ (NSString *)probeSeenIp;
#pragma mark Shorts
+ (NSDictionary *)shorts:(NSString *)sequence;
+ (NSDictionary *)shortsPlayerResponse:(NSString *)videoId;
+ (NSDictionary *)shortsPlayerResponse:(NSString *)videoId gate:(BOOL *)gate;
+ (NSDictionary *)shortsPlayback:(NSString *)videoId;
+ (NSDictionary *)shortsDetails:(NSString *)videoId known:(NSDictionary *)known;
#pragma mark Аккаунт
+ (NSString *)accountAvatarUrl;
+ (NSDictionary *)accountProfile;
+ (NSArray *)subscriptions;
+ (NSDictionary *)subscriptionsFeed:(NSString *)continuation;
+ (NSDictionary *)history:(NSString *)continuation;
+ (NSDictionary *)historyPage:(NSString *)continuation;
+ (NSArray *)myPlaylists;
+ (NSArray *)playlistsIn:(id)json;
#pragma mark Канал
+ (NSDictionary *)channel:(NSString *)channelId tab:(NSString *)tab;
+ (NSDictionary *)channel:(NSString *)channelId params:(NSString *)params;
#pragma mark Подборка
+ (NSDictionary *)playlist:(NSString *)playlistId;
+ (NSDictionary *)browseContinuation:(NSString *)continuation;
+ (NSDictionary *)playlistContinuation:(NSString *)continuation;
@end
